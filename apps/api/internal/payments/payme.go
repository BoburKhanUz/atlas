package payments

import (
	"bytes"
	"context"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"strconv"
	"strings"

	"github.com/jackc/pgx/v5"

	"lookly/internal/appsettings"
	"lookly/internal/store"
)

// Payme's error codes (Merchant API).
const (
	paymeUnauthorized    = -32504
	paymeParseError      = -32700
	paymeInvalidRequest  = -32600
	paymeMethodNotFound  = -32601
	paymeSystemError     = -32400
	paymeWrongAmount     = -31001
	paymeTxNotFound      = -31003
	paymeCannotPerform   = -31008
	paymeOrderNotFound   = -31050
	paymeOrderBusy       = -31051
	paymeOrderUnpayable  = -31052
	paymeReasonTimeout   = 4
	paymeAccountField    = "order_id"
	paymeExternalIDLimit = 64
)

// PaymeMessage is an error's message in Payme's three languages.
type PaymeMessage struct {
	RU string `json:"ru"`
	UZ string `json:"uz"`
	EN string `json:"en"`
}

var paymeMessages = map[int]PaymeMessage{
	paymeUnauthorized:   {"Недостаточно привилегий для выполнения метода", "Usulni bajarish uchun huquq yetarli emas", "Insufficient privileges to perform the method"},
	paymeParseError:     {"Ошибка разбора JSON", "JSON tahlilida xato", "JSON parse error"},
	paymeInvalidRequest: {"Неверный запрос", "Noto‘g‘ri so‘rov", "Invalid request"},
	paymeMethodNotFound: {"Метод не найден", "Usul topilmadi", "Method not found"},
	paymeSystemError:    {"Системная ошибка", "Tizim xatosi", "System error"},
	paymeWrongAmount:    {"Неверная сумма", "Noto‘g‘ri summa", "Incorrect amount"},
	paymeTxNotFound:     {"Транзакция не найдена", "Tranzaksiya topilmadi", "Transaction not found"},
	paymeCannotPerform:  {"Невозможно выполнить операцию", "Amalni bajarib bo‘lmaydi", "Unable to perform the operation"},
	paymeOrderNotFound:  {"Заказ не найден", "Buyurtma topilmadi", "Order not found"},
	paymeOrderBusy:      {"Заказ уже оплачен или ожидает оплаты", "Buyurtma allaqachon to‘langan yoki to‘lov kutilmoqda", "The order is already paid or awaiting payment"},
	paymeOrderUnpayable: {"Заказ отменён или его срок истёк", "Buyurtma bekor qilingan yoki muddati tugagan", "The order is cancelled or has expired"},
}

// PaymeError is a JSON-RPC error as Payme reads it.
type PaymeError struct {
	Code    int          `json:"code"`
	Message PaymeMessage `json:"message"`
	Data    string       `json:"data,omitempty"`
}

// PaymeAnswer is the JSON-RPC answer (always HTTP 200).
type PaymeAnswer struct {
	JSONRPC string          `json:"jsonrpc"`
	ID      json.RawMessage `json:"id"`
	Result  any             `json:"result,omitempty"`
	Error   *PaymeError     `json:"error,omitempty"`
}

func paymeError(code int, data string) *PaymeError {
	return &PaymeError{Code: code, Message: paymeMessages[code], Data: data}
}

type paymeParams struct {
	ID      string          `json:"id"`
	Time    *int64          `json:"time"`
	Amount  json.Number     `json:"amount"`
	Account json.RawMessage `json:"account"`
	Reason  *int32          `json:"reason"`
	From    *int64          `json:"from"`
	To      *int64          `json:"to"`
}

// authorized checks Payme's Basic authorization (login Paycom, the merchant
// key) in constant time.
func paymeAuthorized(key, header string) bool {
	given, ok := strings.CutPrefix(header, "Basic ")
	if !ok {
		return false
	}
	raw, err := base64.StdEncoding.DecodeString(strings.TrimSpace(given))
	if err != nil {
		return false
	}
	// Equal-length digests: the comparison's time says nothing of the key.
	a, b := sha256.Sum256(raw), sha256.Sum256([]byte("Paycom:"+key))
	return subtle.ConstantTimeCompare(a[:], b[:]) == 1
}

// Payme answers one Merchant API call.
func (s *Service) Payme(ctx context.Context, authorization string, body []byte) PaymeAnswer {
	out := PaymeAnswer{JSONRPC: "2.0", ID: json.RawMessage("null")}
	var req struct {
		ID     json.RawMessage `json:"id"`
		Method string          `json:"method"`
		Params json.RawMessage `json:"params"`
	}
	dec := json.NewDecoder(bytes.NewReader(body))
	dec.UseNumber()
	parseErr := dec.Decode(&req)
	if len(req.ID) > 0 && len(req.ID) <= 64 {
		out.ID = req.ID
	}
	keys, _, err := s.keysNow(ctx)
	if err != nil {
		s.log.ErrorContext(ctx, "payme: a call failed", "error", err)
		out.Error = paymeError(paymeSystemError, "")
		return out
	}
	if keys.PaymeKey == "" || !paymeAuthorized(keys.PaymeKey, authorization) {
		out.Error = paymeError(paymeUnauthorized, "")
		return out
	}
	if parseErr != nil {
		out.Error = paymeError(paymeParseError, "")
		return out
	}
	if req.Method == "" || len(req.Params) == 0 {
		out.Error = paymeError(paymeInvalidRequest, "")
		return out
	}
	var p paymeParams
	pdec := json.NewDecoder(bytes.NewReader(req.Params))
	pdec.UseNumber()
	if pdec.Decode(&p) != nil {
		out.Error = paymeError(paymeInvalidRequest, "")
		return out
	}
	var (
		result any
		perr   *PaymeError
	)
	switch req.Method {
	case "CheckPerformTransaction":
		result, perr, err = s.paymeCheckPerform(ctx, p)
	case "CreateTransaction":
		result, perr, err = s.paymeCreate(ctx, p)
	case "PerformTransaction":
		result, perr, err = s.paymePerform(ctx, p)
	case "CancelTransaction":
		result, perr, err = s.paymeCancel(ctx, p)
	case "CheckTransaction":
		result, perr, err = s.paymeCheck(ctx, p)
	case "GetStatement":
		result, perr, err = s.paymeStatement(ctx, p)
	default:
		// ChangePassword included: the key is changed in the admin panel (or
		// the server's settings), never by a call.
		out.Error = paymeError(paymeMethodNotFound, req.Method)
		return out
	}
	switch {
	case err != nil:
		s.log.ErrorContext(ctx, "payme: a call failed", "method", req.Method, "error", err)
		out.Error = paymeError(paymeSystemError, "")
	case perr != nil:
		out.Error = perr
	default:
		out.Result = result
	}
	return out
}

// amountOf reads Payme's amount: a whole number of tiyin.
func amountOf(n json.Number) (int64, bool) {
	v, err := strconv.ParseInt(string(n), 10, 64)
	return v, err == nil && v > 0
}

func orderIDOf(account json.RawMessage) (string, bool) {
	var a map[string]json.RawMessage
	if json.Unmarshal(account, &a) != nil {
		return "", false
	}
	var id string
	if json.Unmarshal(a[paymeAccountField], &id) != nil || id == "" || len(id) > 64 {
		return "", false
	}
	return id, true
}

// checkOrder is CheckPerformTransaction's checks on a locked order: while
// payments are off for its buyer, no new payment starts (a transaction
// created before is still performed).
func checkOrder(order store.LockPaymentOrderRow, amount int64, billing appsettings.Billing) *PaymeError {
	switch {
	case order.Provider != Payme || order.UserId == nil:
		return paymeError(paymeOrderNotFound, paymeAccountField)
	case amount != order.AmountTiyin:
		return paymeError(paymeWrongAmount, "")
	case order.State == "paid":
		return paymeError(paymeOrderBusy, paymeAccountField)
	case order.State == "cancelled" || order.Expired || !billing.OnFor(*order.UserId):
		return paymeError(paymeOrderUnpayable, paymeAccountField)
	}
	return nil
}

// lockOrder locks the order the call's account names.
func lockOrder(ctx context.Context, q *store.Queries, p paymeParams) (store.LockPaymentOrderRow, int64, *PaymeError, error) {
	amount, ok := amountOf(p.Amount)
	if !ok {
		return store.LockPaymentOrderRow{}, 0, paymeError(paymeWrongAmount, ""), nil
	}
	id, ok := orderIDOf(p.Account)
	if !ok {
		return store.LockPaymentOrderRow{}, 0, paymeError(paymeOrderNotFound, paymeAccountField), nil
	}
	order, err := q.LockPaymentOrder(ctx, id)
	if errors.Is(err, pgx.ErrNoRows) {
		return store.LockPaymentOrderRow{}, 0, paymeError(paymeOrderNotFound, paymeAccountField), nil
	}
	return order, amount, nil, err
}

func (s *Service) paymeCheckPerform(ctx context.Context, p paymeParams) (any, *PaymeError, error) {
	var perr *PaymeError
	err := s.inTx(ctx, func(q *store.Queries) error {
		order, amount, e, err := lockOrder(ctx, q, p)
		if e != nil || err != nil {
			perr = e
			return err
		}
		if perr = checkOrder(order, amount, s.billing.Billing(ctx)); perr != nil {
			return nil
		}
		if _, err := q.LivePaymentTransactionOfOrder(ctx, order.ID); err == nil {
			perr = paymeError(paymeOrderBusy, paymeAccountField)
		} else if !errors.Is(err, pgx.ErrNoRows) {
			return err
		}
		return nil
	})
	if perr != nil || err != nil {
		return nil, perr, err
	}
	return map[string]any{"allow": true}, nil, nil
}

func txResult(tx store.PaymentTransaction) map[string]any {
	return map[string]any{"create_time": tx.CreateTime, "transaction": strconv.FormatInt(tx.ID, 10), "state": tx.State}
}

// timedOut cancels a created transaction past Payme's timeout.
func timedOut(ctx context.Context, q *store.Queries, tx store.PaymentTransaction, now int64) (bool, error) {
	if tx.State != 1 || now-tx.CreateTime <= paymeTimeout.Milliseconds() {
		return false, nil
	}
	reason := int32(paymeReasonTimeout)
	_, err := q.CancelPaymentTransaction(ctx, store.CancelPaymentTransactionParams{ID: tx.ID, CancelTime: &now, Reason: &reason})
	return true, err
}

func (s *Service) paymeCreate(ctx context.Context, p paymeParams) (any, *PaymeError, error) {
	if p.ID == "" || len(p.ID) > paymeExternalIDLimit || p.Time == nil {
		return nil, paymeError(paymeInvalidRequest, ""), nil
	}
	var (
		result any
		perr   *PaymeError
	)
	err := s.inTx(ctx, func(q *store.Queries) error {
		// The order first, then the transaction: every call locks in this
		// order, so two calls never wait on each other's locks.
		order, amount, e, err := lockOrder(ctx, q, p)
		if err != nil {
			return err
		}
		now, err := q.PaymentNowMillis(ctx)
		if err != nil {
			return err
		}
		tx, err := q.LockPaymentTransaction(ctx, store.LockPaymentTransactionParams{Provider: Payme, ExternalID: p.ID})
		if err == nil {
			// Payme repeats a CreateTransaction: the same answer while it
			// can still be performed.
			if tx.State != 1 {
				perr = paymeError(paymeCannotPerform, "")
				return nil
			}
			if expired, err := timedOut(ctx, q, tx, now); err != nil || expired {
				perr = paymeError(paymeCannotPerform, "")
				return err
			}
			result = txResult(tx)
			return nil
		}
		if !errors.Is(err, pgx.ErrNoRows) {
			return err
		}
		if e != nil {
			perr = e
			return nil
		}
		if perr = checkOrder(order, amount, s.billing.Billing(ctx)); perr != nil {
			return nil
		}
		if _, err := q.LivePaymentTransactionOfOrder(ctx, order.ID); err == nil {
			perr = paymeError(paymeOrderBusy, paymeAccountField) // another Payme transaction pays it
			return nil
		} else if !errors.Is(err, pgx.ErrNoRows) {
			return err
		}
		// Payme's own time of the transaction past the timeout: it can no
		// longer be performed, so it is not created.
		if now-*p.Time > paymeTimeout.Milliseconds() {
			perr = paymeError(paymeCannotPerform, "")
			return nil
		}
		tx, err = q.InsertPaymentTransaction(ctx, store.InsertPaymentTransactionParams{
			Provider: Payme, ExternalID: p.ID, OrderID: order.ID, AmountTiyin: amount, ProviderTime: p.Time, CreateTime: now,
		})
		if err != nil {
			return err
		}
		result = txResult(tx)
		return nil
	})
	return result, perr, err
}

// lockTx locks the Payme transaction's order, then the transaction: the
// same order of locks as every other callback, so two never wait on each
// other.
func lockTx(ctx context.Context, q *store.Queries, paymeID string) (store.PaymentTransaction, store.LockPaymentOrderRow, bool, error) {
	key := store.PaymentTransactionByExternalParams{Provider: Payme, ExternalID: paymeID}
	seen, err := q.PaymentTransactionByExternal(ctx, key)
	if errors.Is(err, pgx.ErrNoRows) {
		return store.PaymentTransaction{}, store.LockPaymentOrderRow{}, false, nil
	}
	if err != nil {
		return store.PaymentTransaction{}, store.LockPaymentOrderRow{}, false, err
	}
	order, err := q.LockPaymentOrder(ctx, seen.OrderId)
	if err != nil {
		return store.PaymentTransaction{}, store.LockPaymentOrderRow{}, false, err
	}
	tx, err := q.LockPaymentTransaction(ctx, store.LockPaymentTransactionParams(key))
	if err != nil {
		return store.PaymentTransaction{}, store.LockPaymentOrderRow{}, false, err
	}
	return tx, order, true, nil
}

func (s *Service) paymePerform(ctx context.Context, p paymeParams) (any, *PaymeError, error) {
	var (
		result any
		perr   *PaymeError
	)
	err := s.inTx(ctx, func(q *store.Queries) error {
		tx, order, found, err := lockTx(ctx, q, p.ID)
		if err != nil {
			return err
		}
		if !found {
			perr = paymeError(paymeTxNotFound, "")
			return nil
		}
		switch tx.State {
		case 2: // repeated: the same answer
			result = map[string]any{"transaction": strconv.FormatInt(tx.ID, 10), "perform_time": *tx.PerformTime, "state": tx.State}
			return nil
		case 1:
		default:
			perr = paymeError(paymeCannotPerform, "")
			return nil
		}
		now, err := q.PaymentNowMillis(ctx)
		if err != nil {
			return err
		}
		if expired, err := timedOut(ctx, q, tx, now); err != nil || expired {
			perr = paymeError(paymeCannotPerform, "")
			return err
		}
		if order.State != "pending" {
			perr = paymeError(paymeCannotPerform, "")
			return nil
		}
		done, err := q.PerformPaymentTransaction(ctx, store.PerformPaymentTransactionParams{ID: tx.ID, PerformTime: &now})
		if err != nil {
			return err
		}
		// Payme took the money: the order is paid even if it expired or
		// payments were turned off meanwhile.
		if err := pay(ctx, q, order); err != nil {
			return err
		}
		result = map[string]any{"transaction": strconv.FormatInt(done.ID, 10), "perform_time": now, "state": done.State}
		return nil
	})
	return result, perr, err
}

func (s *Service) paymeCancel(ctx context.Context, p paymeParams) (any, *PaymeError, error) {
	if p.Reason == nil {
		return nil, paymeError(paymeInvalidRequest, ""), nil
	}
	var (
		result any
		perr   *PaymeError
	)
	err := s.inTx(ctx, func(q *store.Queries) error {
		tx, order, found, err := lockTx(ctx, q, p.ID)
		if err != nil {
			return err
		}
		if !found {
			perr = paymeError(paymeTxNotFound, "")
			return nil
		}
		if tx.State < 0 { // repeated: the same answer
			result = map[string]any{"transaction": strconv.FormatInt(tx.ID, 10), "cancel_time": *tx.CancelTime, "state": tx.State}
			return nil
		}
		now, err := q.PaymentNowMillis(ctx)
		if err != nil {
			return err
		}
		done, err := q.CancelPaymentTransaction(ctx, store.CancelPaymentTransactionParams{ID: tx.ID, CancelTime: &now, Reason: p.Reason})
		if err != nil {
			return err
		}
		switch tx.State {
		case 2:
			// A refund after the payment: the Premium it gave is taken back.
			if err := refund(ctx, q, order); err != nil {
				return err
			}
		case 1:
			// Cancelled before it was performed: the order is cancelled too
			// (Payme's protocol: the order cannot be paid afterwards). A paid
			// order (paid otherwise meanwhile) stays paid.
			if err := q.MarkPendingPaymentOrderCancelled(ctx, order.ID); err != nil {
				return fmt.Errorf("payments: cancel the order: %w", err)
			}
		}
		result = map[string]any{"transaction": strconv.FormatInt(done.ID, 10), "cancel_time": now, "state": done.State}
		return nil
	})
	return result, perr, err
}

func zeroIfNil(v *int64) int64 {
	if v == nil {
		return 0
	}
	return *v
}

func (s *Service) paymeCheck(ctx context.Context, p paymeParams) (any, *PaymeError, error) {
	tx, err := s.q.PaymentTransactionByExternal(ctx, store.PaymentTransactionByExternalParams{Provider: Payme, ExternalID: p.ID})
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, paymeError(paymeTxNotFound, ""), nil
	}
	if err != nil {
		return nil, nil, err
	}
	return map[string]any{
		"create_time": tx.CreateTime, "perform_time": zeroIfNil(tx.PerformTime), "cancel_time": zeroIfNil(tx.CancelTime),
		"transaction": strconv.FormatInt(tx.ID, 10), "state": tx.State, "reason": tx.Reason,
	}, nil, nil
}

func (s *Service) paymeStatement(ctx context.Context, p paymeParams) (any, *PaymeError, error) {
	if p.From == nil || p.To == nil || *p.To < *p.From {
		return nil, paymeError(paymeInvalidRequest, ""), nil
	}
	rows, err := s.q.PaymeStatement(ctx, store.PaymeStatementParams{FromMs: *p.From, ToMs: *p.To})
	if err != nil {
		return nil, nil, err
	}
	list := make([]map[string]any, 0, len(rows))
	for _, r := range rows {
		list = append(list, map[string]any{
			"id": r.ExternalId, "time": zeroIfNil(r.ProviderTime), "amount": r.AmountTiyin, "account": map[string]string{paymeAccountField: r.OrderRef},
			"create_time": r.CreateTime, "perform_time": zeroIfNil(r.PerformTime), "cancel_time": zeroIfNil(r.CancelTime),
			"transaction": strconv.FormatInt(r.ID, 10), "state": r.State, "reason": r.Reason, "receivers": nil,
		})
	}
	return map[string]any{"transactions": list}, nil, nil
}
