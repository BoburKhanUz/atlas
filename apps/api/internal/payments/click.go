package payments

import (
	"context"
	"crypto/md5" //nolint:gosec // Click's SHOP API signs its callbacks with MD5; it is its protocol, not our choice.
	"crypto/subtle"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"net/url"
	"strconv"
	"strings"

	"github.com/jackc/pgx/v5"

	"lookly/internal/store"
)

// Click's error codes (SHOP API).
const (
	clickOK              = 0
	clickSignFailed      = -1
	clickBadAmount       = -2
	clickActionNotFound  = -3
	clickAlreadyPaid     = -4
	clickOrderNotFound   = -5
	clickTxNotFound      = -6
	clickUpdateFailed    = -7
	clickBadRequest      = -8
	clickTxCancelled     = -9
	clickActionPrepare   = "0"
	clickActionComplete  = "1"
	clickExternalIDLimit = 64
)

var clickNotes = map[int]string{
	clickOK: "Success", clickSignFailed: "SIGN CHECK FAILED!", clickBadAmount: "Incorrect parameter amount",
	clickActionNotFound: "Action not found", clickAlreadyPaid: "Already paid", clickOrderNotFound: "Order does not exist",
	clickTxNotFound: "Transaction does not exist", clickUpdateFailed: "Failed to update order",
	clickBadRequest: "Error in request from click", clickTxCancelled: "Transaction cancelled",
}

// ClickAnswer is the JSON Click reads back (always HTTP 200).
type ClickAnswer struct {
	ClickTransID      int64  `json:"click_trans_id"`
	MerchantTransID   string `json:"merchant_trans_id"`
	MerchantPrepareID *int64 `json:"merchant_prepare_id,omitempty"`
	MerchantConfirmID *int64 `json:"merchant_confirm_id,omitempty"`
	Error             int    `json:"error"`
	ErrorNote         string `json:"error_note"`
}

type clickRequest struct {
	transID                          int64
	rawTransID, serviceID, orderID   string
	rawPrepareID, amount             string
	action, errorCode, signTime, sig string
	tiyin                            int64
}

func answer(r clickRequest, code int) ClickAnswer {
	return ClickAnswer{ClickTransID: r.transID, MerchantTransID: r.orderID, Error: code, ErrorNote: clickNotes[code]}
}

// readClick reads and checks a callback's form: every field present, the
// signature right (compared in constant time), the action the endpoint's.
func readClick(k Keys, form url.Values, action string) (clickRequest, int) {
	r := clickRequest{
		rawTransID: form.Get("click_trans_id"), serviceID: form.Get("service_id"), orderID: form.Get("merchant_trans_id"),
		rawPrepareID: form.Get("merchant_prepare_id"), amount: form.Get("amount"), action: form.Get("action"),
		errorCode: form.Get("error"), signTime: form.Get("sign_time"), sig: form.Get("sign_string"),
	}
	r.transID, _ = strconv.ParseInt(r.rawTransID, 10, 64)
	if r.rawTransID == "" || r.serviceID == "" || r.orderID == "" || r.amount == "" || r.action == "" || r.errorCode == "" || r.signTime == "" || r.sig == "" ||
		(r.action == clickActionComplete && r.rawPrepareID == "") {
		return r, clickBadRequest
	}
	// Signed as the form's action is signed; then the action must be the
	// endpoint's.
	signed := r.rawTransID + r.serviceID + k.ClickSecretKey + r.orderID
	if r.action == clickActionComplete {
		signed += r.rawPrepareID
	}
	signed += r.amount + r.action + r.signTime
	sum := md5.Sum([]byte(signed)) //nolint:gosec // Click's protocol
	want := hex.EncodeToString(sum[:])
	if subtle.ConstantTimeCompare([]byte(strings.ToLower(r.sig)), []byte(want)) != 1 || r.serviceID != k.ClickServiceID {
		return r, clickSignFailed
	}
	if r.action != action {
		return r, clickActionNotFound
	}
	if r.transID <= 0 || len(r.rawTransID) > clickExternalIDLimit {
		return r, clickBadRequest
	}
	tiyin, ok := parseSom(r.amount)
	if !ok {
		return r, clickBadAmount
	}
	r.tiyin = tiyin
	return r, clickOK
}

// ClickPrepare answers Click's prepare: the order can be paid with this
// amount; Click's transaction is recorded (merchant_prepare_id).
func (s *Service) ClickPrepare(ctx context.Context, form url.Values) ClickAnswer {
	keys, _, err := s.keysNow(ctx)
	if err != nil {
		s.log.ErrorContext(ctx, "click: prepare failed", "error", err)
		return ClickAnswer{Error: clickUpdateFailed, ErrorNote: clickNotes[clickUpdateFailed]}
	}
	if keys.ClickSecretKey == "" {
		return ClickAnswer{Error: clickBadRequest, ErrorNote: clickNotes[clickBadRequest]}
	}
	r, code := readClick(keys, form, clickActionPrepare)
	if code != clickOK {
		return answer(r, code)
	}
	out := answer(r, clickOK)
	billing := s.billing.Billing(ctx)
	err = s.inTx(ctx, func(q *store.Queries) error {
		order, err := q.LockPaymentOrder(ctx, r.orderID)
		switch {
		case errors.Is(err, pgx.ErrNoRows):
			out = answer(r, clickOrderNotFound)
			return nil
		case err != nil:
			return err
		}
		tx, err := q.LockPaymentTransaction(ctx, store.LockPaymentTransactionParams{Provider: Click, ExternalID: r.rawTransID})
		if err == nil {
			// Click repeats a prepare it has no answer to: the same answer.
			switch {
			case tx.OrderId != order.ID:
				out = answer(r, clickBadRequest)
			case tx.State < 0:
				out = answer(r, clickTxCancelled)
			case tx.State == 2:
				out = answer(r, clickAlreadyPaid)
			default:
				out.MerchantPrepareID = &tx.ID
			}
			return nil
		}
		if !errors.Is(err, pgx.ErrNoRows) {
			return err
		}
		switch {
		case order.Provider != Click || order.UserId == nil:
			out = answer(r, clickOrderNotFound)
			return nil
		case order.State == "paid":
			out = answer(r, clickAlreadyPaid)
			return nil
		case order.State == "cancelled" || order.Expired:
			out = answer(r, clickTxCancelled)
			return nil
		case r.tiyin != order.AmountTiyin:
			out = answer(r, clickBadAmount)
			return nil
		case !billing.OnFor(*order.UserId):
			// Payments are off for the buyer: no new payment starts (one Click prepared
			// before is still completed).
			out = answer(r, clickTxCancelled)
			return nil
		}
		now, err := q.PaymentNowMillis(ctx)
		if err != nil {
			return err
		}
		// A new attempt replaces one Click prepared and never completed.
		live, err := q.LivePaymentTransactionOfOrder(ctx, order.ID)
		switch {
		case err == nil && live.State == 2:
			out = answer(r, clickAlreadyPaid)
			return nil
		case err == nil:
			replaced := int32(clickTxCancelled)
			if _, err := q.CancelPaymentTransaction(ctx, store.CancelPaymentTransactionParams{ID: live.ID, CancelTime: &now, Reason: &replaced}); err != nil {
				return err
			}
		case !errors.Is(err, pgx.ErrNoRows):
			return err
		}
		tx, err = q.InsertPaymentTransaction(ctx, store.InsertPaymentTransactionParams{
			Provider: Click, ExternalID: r.rawTransID, OrderID: order.ID, AmountTiyin: order.AmountTiyin, CreateTime: now,
		})
		if err != nil {
			return err
		}
		out.MerchantPrepareID = &tx.ID
		return nil
	})
	if err != nil {
		s.log.ErrorContext(ctx, "click: prepare failed", "error", err)
		return answer(r, clickUpdateFailed)
	}
	return out
}

// ClickComplete answers Click's complete: a successful payment pays the
// order and gives its Premium once; Click's error cancels the attempt.
func (s *Service) ClickComplete(ctx context.Context, form url.Values) ClickAnswer {
	keys, _, err := s.keysNow(ctx)
	if err != nil {
		s.log.ErrorContext(ctx, "click: complete failed", "error", err)
		return ClickAnswer{Error: clickUpdateFailed, ErrorNote: clickNotes[clickUpdateFailed]}
	}
	if keys.ClickSecretKey == "" {
		return ClickAnswer{Error: clickBadRequest, ErrorNote: clickNotes[clickBadRequest]}
	}
	r, code := readClick(keys, form, clickActionComplete)
	if code != clickOK {
		return answer(r, code)
	}
	prepareID, err := strconv.ParseInt(r.rawPrepareID, 10, 64)
	if err != nil || prepareID <= 0 {
		return answer(r, clickTxNotFound)
	}
	clickError, err := strconv.Atoi(r.errorCode)
	if err != nil {
		return answer(r, clickBadRequest)
	}
	out := answer(r, clickOK)
	err = s.inTx(ctx, func(q *store.Queries) error {
		order, err := q.LockPaymentOrder(ctx, r.orderID)
		switch {
		case errors.Is(err, pgx.ErrNoRows):
			out = answer(r, clickOrderNotFound)
			return nil
		case err != nil:
			return err
		}
		tx, err := q.LockPaymentTransactionByID(ctx, prepareID)
		switch {
		case errors.Is(err, pgx.ErrNoRows):
			out = answer(r, clickTxNotFound)
			return nil
		case err != nil:
			return err
		}
		if tx.Provider != Click || tx.ExternalId != r.rawTransID || tx.OrderId != order.ID {
			out = answer(r, clickTxNotFound)
			return nil
		}
		if r.tiyin != tx.AmountTiyin {
			out = answer(r, clickBadAmount)
			return nil
		}
		switch tx.State {
		case 2: // Click repeats a complete it has no answer to: the same answer, nothing given twice
			out.MerchantConfirmID = &tx.ID
			return nil
		case -1, -2:
			out = answer(r, clickTxCancelled)
			return nil
		}
		now, err := q.PaymentNowMillis(ctx)
		if err != nil {
			return err
		}
		if clickError < 0 {
			// Click could not take the money: the attempt ends.
			reason := int32(clickError)
			if _, err := q.CancelPaymentTransaction(ctx, store.CancelPaymentTransactionParams{ID: tx.ID, CancelTime: &now, Reason: &reason}); err != nil {
				return err
			}
			out = answer(r, clickTxCancelled)
			return nil
		}
		if order.State == "paid" {
			out = answer(r, clickAlreadyPaid)
			return nil
		}
		if _, err := q.PerformPaymentTransaction(ctx, store.PerformPaymentTransactionParams{ID: tx.ID, PerformTime: &now}); err != nil {
			return err
		}
		// Click took the money: the order is paid even if it expired or
		// payments were turned off meanwhile.
		if err := pay(ctx, q, order); err != nil {
			return err
		}
		out.MerchantConfirmID = &tx.ID
		return nil
	})
	if err != nil {
		s.log.ErrorContext(ctx, "click: complete failed", "error", err)
		return answer(r, clickUpdateFailed)
	}
	return out
}

func base64Std(s string) string { return base64.StdEncoding.EncodeToString([]byte(s)) }
