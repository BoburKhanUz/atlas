// Package payments takes the website's Premium payments (B11,
// docs/plan/B11.md): an order at the current price, Click's SHOP API
// (prepare and complete), Payme's Merchant API (JSON-RPC) and PayX's
// invoices that pay it, and the Premium a paid order gives. The ways' keys
// are connected in the admin panel (docs/plan/PX-payment-keys.md).
//
// Every callback is idempotent: the provider's transaction id is unique, the
// order and the transaction are locked while a callback changes them, and an
// order gives Premium once. Signatures and keys are compared in constant
// time. Money is integer tiyin.
package payments

import (
	"cmp"
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/url"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/config"
	"lookly/internal/platform"
	"lookly/internal/store"
	"lookly/internal/subscriptions"
)

// How long an order can be paid: Click's payment page is open for a day,
// Payme cancels a transaction after 12 hours (its own timeout).
const (
	clickOrderLifetime = 24 * time.Hour
	paymeOrderLifetime = 12 * time.Hour
	// paymeTimeout is Payme's transaction timeout: a transaction created
	// longer ago is cancelled with reason 4 instead of performed.
	paymeTimeout = 12 * time.Hour
)

// BillingSource is the payments' settings in force.
type BillingSource interface {
	Billing(ctx context.Context) appsettings.Billing
	// PaymentsEnabled says whether payments are on for the user.
	PaymentsEnabled(ctx context.Context, userID string) (bool, error)
}

// Service creates orders and answers the providers.
type Service struct {
	pool      *pgxpool.Pool
	q         *store.Queries
	server    Keys
	paymeTest bool
	seals     Seals
	money     Money
	payx      payxClient
	billing   BillingSource
	log       *slog.Logger
}

// Config is what a Service needs. Server are the keys of the server's own
// settings, with the checkout addresses and the website's origin. PayXOrigin
// replaces PayX's (tests).
type Config struct {
	Pool       *pgxpool.Pool
	Server     Keys
	Seals      Seals
	Money      Money
	PayXOrigin string
	Billing    BillingSource
	Log        *slog.Logger
}

// New returns the service.
func New(c Config) *Service {
	return &Service{
		pool: c.Pool, q: store.New(c.Pool), server: c.Server, paymeTest: config.PaymeTestCheckout(c.Server.PaymeCheckoutURL), seals: c.Seals, money: c.Money,
		payx: newPayXClient(cmp.Or(c.PayXOrigin, PayXAPI)), billing: c.Billing, log: c.Log,
	}
}

// Order is an order as the website shows it.
type Order struct {
	ID, Plan, Provider string
	AmountTiyin        int64
	// State: pending, paid, cancelled or expired.
	State     string
	CreatedAt time.Time
	PaidAt    *time.Time
	// PremiumEndsAt is the end of the Premium the order paid for, while
	// that grant runs.
	PremiumEndsAt *time.Time
}

func shownState(state string, expired bool) string {
	if expired {
		return "expired"
	}
	return state
}

// Checkout makes an order for the plan at the current price and returns it
// with the provider's checkout address.
func (s *Service) Checkout(ctx context.Context, userID, plan, provider string) (Order, string, error) {
	b := s.billing.Billing(ctx)
	on, err := s.billing.PaymentsEnabled(ctx, userID)
	if err != nil {
		return Order{}, "", err
	}
	if !on || b.MonthlyTiyin == nil || b.YearlyTiyin == nil {
		return Order{}, "", apierr.New(apierr.FeatureDisabled)
	}
	keys, _, err := s.keysNow(ctx)
	if err != nil {
		return Order{}, "", err
	}
	if !keys.ready(provider) {
		return Order{}, "", apierr.New(apierr.PaymentUnavailable)
	}
	amount := *b.MonthlyTiyin
	if plan == string(subscriptions.PlanYearly) {
		amount = *b.YearlyTiyin
	}
	lifetime := clickOrderLifetime
	switch provider {
	case Payme:
		lifetime = paymeOrderLifetime
	case PayX:
		lifetime = payxOrderLifetime
	}
	row, err := s.q.InsertPaymentOrder(ctx, store.InsertPaymentOrderParams{
		ID: platform.NewID(), UserID: &userID, Plan: plan, Provider: provider, AmountTiyin: amount, LifetimeMinutes: int32(lifetime / time.Minute),
	})
	if err != nil {
		return Order{}, "", fmt.Errorf("payments: make the order: %w", err)
	}
	link := checkoutURL(keys, row)
	if provider == PayX {
		if link, err = s.payxCheckout(ctx, keys, row); err != nil {
			return Order{}, "", err
		}
	}
	return orderOf(row.ID, row.Plan, row.Provider, row.AmountTiyin, row.State, false, row.CreatedAt, row.PaidAt), link, nil
}

func orderOf(id, plan, provider string, amount int64, state string, expired bool, created time.Time, paid *time.Time) Order {
	return Order{ID: id, Plan: plan, Provider: provider, AmountTiyin: amount, State: shownState(state, expired), CreatedAt: created.UTC(), PaidAt: paid}
}

// returnURL is the website's page the provider sends the buyer back to.
func (k Keys) returnURL(orderID string) string {
	return k.PublicBaseURL + "/premium/return?order=" + url.QueryEscape(orderID)
}

// checkoutURL is Click's or Payme's payment page for the order, as each
// provider's documentation builds it; "" for PayX, whose page comes with the
// invoice (payxCheckout).
func checkoutURL(k Keys, o store.PaymentOrder) string {
	switch o.Provider {
	case PayX:
		return ""
	case Click:
		q := url.Values{
			"service_id": {k.ClickServiceID}, "merchant_id": {k.ClickMerchantID}, "amount": {formatSom(o.AmountTiyin)},
			"transaction_param": {o.ID}, "return_url": {k.returnURL(o.ID)},
		}
		return k.ClickCheckoutURL + "?" + q.Encode()
	}
	// Payme: base64 of "m=<merchant>;ac.order_id=<order>;a=<tiyin>;c=<return>".
	params := fmt.Sprintf("m=%s;ac.order_id=%s;a=%d;l=uz;c=%s", k.PaymeMerchantID, o.ID, o.AmountTiyin, k.returnURL(o.ID))
	return k.PaymeCheckoutURL + "/" + base64Std(params)
}

// OrderOf is one of the user's orders; ok is false for none. PayX is asked
// about one of its own that is not known to be paid.
func (s *Service) OrderOf(ctx context.Context, userID, orderID string) (Order, bool, error) {
	key := store.PaymentOrderOfUserParams{ID: orderID, UserID: userID}
	row, err := s.q.PaymentOrderOfUser(ctx, key)
	if err == nil && row.Provider == PayX && row.State == "pending" {
		s.askPayX(ctx, row.ID)
		row, err = s.q.PaymentOrderOfUser(ctx, key)
	}
	switch {
	case errors.Is(err, pgx.ErrNoRows):
		return Order{}, false, nil
	case err != nil:
		return Order{}, false, fmt.Errorf("payments: read the order: %w", err)
	}
	o := orderOf(row.ID, row.Plan, row.Provider, row.AmountTiyin, row.State, row.Expired, row.CreatedAt, row.PaidAt)
	o.PremiumEndsAt = row.PremiumEndsAt
	return o, true, nil
}

// pay marks the order paid and gives its Premium, inside the callback's
// transaction (which holds the order). An order of a deleted account is
// paid with nothing to give.
func pay(ctx context.Context, q *store.Queries, order store.LockPaymentOrderRow) error {
	var subscriptionID *string
	if order.UserId != nil {
		row, err := subscriptions.GrantPaid(ctx, q, *order.UserId, subscriptions.Source(order.Provider), subscriptions.Plan(order.Plan), order.ID)
		if err != nil {
			return err
		}
		subscriptionID = &row.ID
	}
	if err := q.MarkPaymentOrderPaid(ctx, store.MarkPaymentOrderPaidParams{ID: order.ID, SubscriptionID: subscriptionID}); err != nil {
		return fmt.Errorf("payments: mark the order paid: %w", err)
	}
	return nil
}

// refund takes back what a paid order gave and cancels the order.
func refund(ctx context.Context, q *store.Queries, order store.LockPaymentOrderRow) error {
	if err := subscriptions.RevokePaid(ctx, q, subscriptions.Source(order.Provider), order.ID); err != nil {
		return err
	}
	if err := q.MarkPaymentOrderCancelled(ctx, order.ID); err != nil {
		return fmt.Errorf("payments: cancel the order: %w", err)
	}
	return nil
}

// inTx runs f in a transaction.
func (s *Service) inTx(ctx context.Context, f func(q *store.Queries) error) error {
	return pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		return f(store.New(tx))
	})
}
