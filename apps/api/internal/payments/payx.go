package payments

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/store"
	"lookly/internal/subscriptions"
)

// PayX (payx.uz) takes a payment for us through Payme, Click and others
// (docs/plan/PX-payment-keys.md; its API description, version 1.2.0). We
// make an invoice for an order and send the buyer to its page. PayX then
// calls our webhook, signed. A payment counts only when PayX's own answer
// about the invoice (GET /invoice/{uuid}) says so: the call is only a reason
// to ask. We ask as well when the buyer looks at the order, and from the
// worker, so a call that never comes loses no payment.
//
// PayX tells nobody of a refund made in its cabinet: the Premium it paid for
// is ended by hand (the user's card in the admin panel).

const (
	// PayXAPI is PayX's origin.
	PayXAPI = "https://backend.payx.uz"
	// payxPayHost is the host of the page a buyer pays an invoice at.
	payxPayHost = "payx.uz"
	payxTimeout = 8 * time.Second
	// payxMaxAnswer bounds how much of an answer is read; the documented
	// ones are a few hundred bytes.
	payxMaxAnswer = 64 << 10
	// payxWindow is how far from now a call's timestamp may be.
	payxWindow        = 5 * time.Minute
	payxOrderLifetime = 24 * time.Hour
	// payxRunLimit is the most invoices one run of the worker asks about.
	payxRunLimit = 30
	// payxRunTime is how long a run goes on starting calls, and
	// payxRunFailures how many in a row may fail before it gives up.
	payxRunTime     = 45 * time.Second
	payxRunFailures = 3
	// The invoice that checks a new token: it is never shown to a buyer.
	payxTrialSom       = 10_000
	payxTrialReference = "lookly-key-check"
)

// What can go wrong with PayX. None of the errors holds a token or an answer.
var (
	ErrPayXKey         = errors.New("payx: the token was refused")
	ErrPayXUnavailable = errors.New("payx: no usable answer")
	// ErrPayXTerms: PayX took the token and refused the invoice itself, such
	// as a sum outside the limits it keeps for the project.
	ErrPayXTerms = errors.New("payx: the invoice was refused (422): the sum may be outside the project's limits")
	// ErrPayXSignature: a call that is not PayX's, or too old.
	ErrPayXSignature = errors.New("payx: the call is not signed by PayX")
	// ErrPayXCall: a signed call that cannot be read.
	ErrPayXCall = errors.New("payx: the call cannot be read")
	// errPayXUnknown: PayX has no such invoice (made with the keys of another
	// project, before those were replaced).
	errPayXUnknown = errors.New("payx: no such invoice")
	// errPayXUnpaid: PayX's answer about the invoice does not say it is paid.
	errPayXUnpaid = errors.New("payx: the invoice is not paid")
	// errPayXMismatch: it is paid, but not as our order asks.
	errPayXMismatch = errors.New("payx: the invoice does not match the order")
)

var payxUUID = regexp.MustCompile(`^[0-9A-Za-z-]{1,64}$`)

// payxClient calls PayX's API.
type payxClient struct {
	origin string
	http   *http.Client
}

func newPayXClient(origin string) payxClient {
	return payxClient{origin: origin, http: &http.Client{
		Timeout: payxTimeout,
		// A redirect is not PayX's documented answer, and following one
		// could take the token elsewhere.
		CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse },
	}}
}

// do sends one call and reads its JSON answer into out. want is the
// documented status of success.
func (c payxClient) do(ctx context.Context, token, method, path string, body any, want int, out any) error {
	var payload io.Reader
	if body != nil {
		raw, err := json.Marshal(body)
		if err != nil {
			return fmt.Errorf("payx: encode the call: %w", err)
		}
		payload = bytes.NewReader(raw)
	}
	req, err := http.NewRequestWithContext(ctx, method, c.origin+"/api/v1"+path, payload)
	if err != nil {
		return fmt.Errorf("payx: make the call: %w", err)
	}
	req.Header.Set("Authorization", "Bearer "+token)
	req.Header.Set("Accept", "application/json")
	if body != nil {
		req.Header.Set("Content-Type", "application/json")
	}
	res, err := c.http.Do(req)
	if err != nil {
		return fmt.Errorf("%w: %w", ErrPayXUnavailable, err)
	}
	defer res.Body.Close()
	switch res.StatusCode {
	case want:
	case http.StatusUnauthorized, http.StatusForbidden:
		return ErrPayXKey
	case http.StatusNotFound:
		return errPayXUnknown
	case http.StatusUnprocessableEntity:
		return ErrPayXTerms
	default:
		return fmt.Errorf("%w: status %d", ErrPayXUnavailable, res.StatusCode)
	}
	if err := json.NewDecoder(io.LimitReader(res.Body, payxMaxAnswer)).Decode(out); err != nil {
		return fmt.Errorf("%w: the answer is not JSON", ErrPayXUnavailable)
	}
	return nil
}

// payxCreated is a new invoice: its id, the page to pay it at, and whether
// it is a sandbox project's.
type payxCreated struct {
	UUID    string `json:"uuid"`
	PayURL  string `json:"pay_url"`
	Sandbox bool   `json:"sandbox"`
}

func (c payxClient) create(ctx context.Context, token, reference string, som int64, description string) (payxCreated, error) {
	var out payxCreated
	err := c.do(ctx, token, http.MethodPost, "/invoice", map[string]any{"payer_reference": reference, "amount": som, "description": description}, http.StatusCreated, &out)
	if err != nil {
		return payxCreated{}, err
	}
	page, err := url.Parse(out.PayURL)
	if err != nil || page.Scheme != "https" || page.Host != payxPayHost || page.User != nil || !payxUUID.MatchString(out.UUID) {
		return payxCreated{}, fmt.Errorf("%w: not an invoice", ErrPayXUnavailable)
	}
	return out, nil
}

// payxInvoice is what PayX says of an invoice.
type payxInvoice struct {
	UUID      string      `json:"uuid"`
	Status    string      `json:"status"`
	Amount    json.Number `json:"amount"`
	Reference string      `json:"payer_reference"`
	// Sandbox: a test payment. Nil when PayX does not say, which is taken
	// for neither.
	Sandbox *bool `json:"is_sandbox"`
}

func (c payxClient) invoice(ctx context.Context, token, uuid string) (payxInvoice, error) {
	var out struct {
		Data payxInvoice `json:"data"`
	}
	err := c.do(ctx, token, http.MethodGet, "/invoice/"+url.PathEscape(uuid), nil, http.StatusOK, &out)
	return out.Data, err
}

// TryPayX checks a token by making one small invoice nobody is sent to, the
// only way PayX's API shows both that a token is right and whether its
// payments are tests. ErrPayXKey: PayX refused it. The kind is read from the
// invoice itself, as at a payment.
func (s *Service) TryPayX(ctx context.Context, token string) (test bool, err error) {
	made, err := s.payx.create(ctx, token, payxTrialReference, payxTrialSom, "Lookly: kalit tekshiruvi")
	var said payxInvoice
	if err == nil {
		said, err = s.payx.invoice(ctx, token, made.UUID)
	}
	if err == nil && (said.Sandbox == nil || *said.Sandbox != made.Sandbox) {
		err = fmt.Errorf("%w: it does not say whether the invoice is a test", ErrPayXUnavailable)
	}
	if err != nil {
		s.log.WarnContext(ctx, "payx: a key could not be checked", "error", err)
		return false, err
	}
	return *said.Sandbox, nil
}

// TakesPayX says whether this server takes the payments of such a token.
func (s *Service) TakesPayX(test bool) bool { return s.money.takes(test) }

// payxCheckout makes the order's invoice and records it, and returns the page
// to pay it at. Only the order's id goes to PayX, nothing of the buyer.
func (s *Service) payxCheckout(ctx context.Context, keys Keys, o store.PaymentOrder) (string, error) {
	if o.AmountTiyin%100 != 0 {
		return "", fmt.Errorf("payx: the price of order %s is not in whole so‘m", o.ID)
	}
	description := "Lookly Premium: 1 oy"
	if o.Plan == string(subscriptions.PlanYearly) {
		description = "Lookly Premium: 1 yil"
	}
	made, err := s.payx.create(ctx, keys.PayXToken, o.ID, o.AmountTiyin/100, description)
	if err == nil && !s.money.takes(made.Sandbox) {
		err = errors.New("payx: the project's payments are not of the kind this server takes (test or real): connect it again")
	}
	if err != nil {
		s.log.ErrorContext(ctx, "payx: no invoice for an order", "orderId", o.ID, "error", err)
		return "", apierr.New(apierr.PaymentUnavailable)
	}
	now, err := s.q.PaymentNowMillis(ctx)
	if err != nil {
		return "", fmt.Errorf("payx: the time: %w", err)
	}
	if _, err := s.q.InsertPaymentTransaction(ctx, store.InsertPaymentTransactionParams{
		Provider: PayX, ExternalID: made.UUID, OrderID: o.ID, AmountTiyin: o.AmountTiyin, CreateTime: now,
	}); err != nil {
		return "", fmt.Errorf("payx: record the invoice: %w", err)
	}
	return made.PayURL, nil
}

// PayXCall is a call to the webhook: the headers that sign it and its body
// as it came.
type PayXCall struct {
	Timestamp, Signature string
	Body                 []byte
}

// recent is the signature the call carries, when it has one and is of now:
// what can be told without the keys.
func (c PayXCall) recent(now time.Time) (sum []byte, ok bool) {
	seconds, err := strconv.ParseInt(c.Timestamp, 10, 64)
	if err != nil || now.Sub(time.Unix(seconds, 0)).Abs() > payxWindow {
		return nil, false
	}
	given, ok := strings.CutPrefix(c.Signature, "sha256=")
	if !ok {
		return nil, false
	}
	sum, err = hex.DecodeString(given)
	return sum, err == nil
}

// signedWith checks the signature (in constant time).
func (c PayXCall) signedWith(secret string, sum []byte) bool {
	mac := hmac.New(sha256.New, []byte(secret))
	mac.Write([]byte(c.Timestamp + "."))
	mac.Write(c.Body)
	return hmac.Equal(sum, mac.Sum(nil))
}

// PayXPaid takes PayX's call that an invoice was paid. nil: handled, or not
// ours to handle. ErrPayXSignature and ErrPayXCall: refused. Any other
// error: PayX is to call again.
func (s *Service) PayXPaid(ctx context.Context, call PayXCall) error {
	sum, ok := call.recent(time.Now())
	if !ok {
		return ErrPayXSignature
	}
	keys, _, err := s.keysNow(ctx)
	if err != nil {
		return err
	}
	secret := keys.PayXWebhookSecret
	if secret == "" {
		secret = keys.PayXToken
	}
	if secret == "" || !call.signedWith(secret, sum) {
		return ErrPayXSignature
	}
	var event struct {
		Event string `json:"event"`
		UUID  string `json:"invoice_uuid"`
	}
	if json.Unmarshal(call.Body, &event) != nil || !payxUUID.MatchString(event.UUID) {
		return ErrPayXCall
	}
	if event.Event != "payment.completed" {
		return nil
	}
	return s.settlePayX(ctx, keys, event.UUID)
}

// settlePayX asks PayX about one of our invoices and, when it is paid, pays
// its order once. An invoice that is not ours, or was settled before, is
// nothing to do.
func (s *Service) settlePayX(ctx context.Context, keys Keys, uuid string) error {
	key := store.PaymentTransactionByExternalParams{Provider: PayX, ExternalID: uuid}
	seen, err := s.q.PaymentTransactionByExternal(ctx, key)
	switch {
	case errors.Is(err, pgx.ErrNoRows):
		// The cabinet's trial call, or money for an invoice deleted long ago:
		// PayX need not call again, but someone may have to look.
		s.log.WarnContext(ctx, "payx: a payment for an invoice this server does not have: look at it in PayX's cabinet", "invoice", uuid)
		return nil
	case err != nil:
		return fmt.Errorf("payx: read the invoice's record: %w", err)
	case seen.State != 1:
		return nil
	}
	said, err := s.payx.invoice(ctx, keys.PayXToken, uuid)
	if err != nil {
		return err
	}
	if said.Status != "paid" {
		return errPayXUnpaid
	}
	paid, ok := parseSom(said.Amount.String())
	if !ok || paid != seen.AmountTiyin || said.UUID != uuid || said.Reference != seen.OrderId || said.Sandbox == nil || !s.money.takes(*said.Sandbox) {
		s.log.ErrorContext(ctx, "payx: an invoice was paid otherwise than its order asks: look at it in PayX's cabinet", "orderId", seen.OrderId, "invoice", uuid)
		return errPayXMismatch
	}
	return s.inTx(ctx, func(q *store.Queries) error {
		// The order first, then the transaction, as every other callback.
		order, err := q.LockPaymentOrder(ctx, seen.OrderId)
		if err != nil {
			return fmt.Errorf("payx: lock the order: %w", err)
		}
		tx, err := q.LockPaymentTransaction(ctx, store.LockPaymentTransactionParams(key))
		if err != nil {
			return fmt.Errorf("payx: lock the invoice's record: %w", err)
		}
		if tx.State != 1 {
			return nil // settled meanwhile
		}
		now, err := q.PaymentNowMillis(ctx)
		if err != nil {
			return fmt.Errorf("payx: the time: %w", err)
		}
		if _, err := q.PerformPaymentTransaction(ctx, store.PerformPaymentTransactionParams{ID: tx.ID, PerformTime: &now}); err != nil {
			return fmt.Errorf("payx: record the payment: %w", err)
		}
		// PayX took the money: the order is paid even if it expired or
		// payments were turned off meanwhile.
		return pay(ctx, q, order)
	})
}

// askPayX asks about the unpaid order's invoice, at most once in ten seconds
// however often the buyer's page looks. What fails is only logged: the
// order is shown as it stands.
func (s *Service) askPayX(ctx context.Context, orderID string) {
	uuid, err := s.q.ClaimPayXCheckOfOrder(ctx, orderID)
	if errors.Is(err, pgx.ErrNoRows) {
		return
	}
	if err == nil {
		var keys Keys
		if keys, _, err = s.keysNow(ctx); err == nil && keys.PayXToken != "" {
			err = s.settlePayX(ctx, keys, uuid)
		}
	}
	if err != nil && !errors.Is(err, errPayXUnpaid) {
		s.log.WarnContext(ctx, "payx: an order's invoice could not be checked", "orderId", orderID, "error", err)
	}
}

// CheckPayX asks about the invoices that are due, the newest first (the
// worker's job). One PayX gives no answer about is left for a later run; when
// several in a row are, the run ends. That is logged and no failure of the
// job: the worker is well. A key PayX refuses is one: it stays so until
// somebody connects PayX again, and the system status shows it.
func (s *Service) CheckPayX(ctx context.Context) error {
	keys, _, err := s.keysNow(ctx)
	if err != nil || keys.PayXToken == "" {
		return err
	}
	began, failures := time.Now(), 0
	for range payxRunLimit {
		if time.Since(began) > payxRunTime {
			return nil
		}
		uuid, err := s.q.ClaimNextPayXCheck(ctx)
		if errors.Is(err, pgx.ErrNoRows) {
			return nil
		}
		if err != nil {
			return fmt.Errorf("payx: the next invoice to check: %w", err)
		}
		err = s.settlePayX(ctx, keys, uuid)
		switch {
		case errors.Is(err, ErrPayXUnavailable), errors.Is(err, ErrPayXTerms):
			s.log.WarnContext(ctx, "payx: no answer about an invoice", "invoice", uuid, "error", err)
			if failures++; failures == payxRunFailures {
				return nil
			}
		case err == nil, errors.Is(err, errPayXUnpaid), errors.Is(err, errPayXMismatch), errors.Is(err, errPayXUnknown):
			failures = 0
		default:
			return err
		}
	}
	return nil
}
