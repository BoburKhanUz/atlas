// Package payments takes the website's Premium payments (B11,
// docs/plan/B11.md): an order at the current price, Click's SHOP API
// (prepare and complete) and Payme's Merchant API (JSON-RPC) that pay it,
// and the Premium a paid order gives.
//
// Every callback is idempotent: the provider's transaction id is unique, the
// order and the transaction are locked while a callback changes them, and an
// order gives Premium once. Signatures and keys are compared in constant
// time. Money is integer tiyin.
package payments

import (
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
	"lookly/internal/platform"
	"lookly/internal/store"
	"lookly/internal/subscriptions"
)

// Providers.
const (
	Click = "click"
	Payme = "payme"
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

// Keys are the providers' configuration (config.Payments).
type Keys struct {
	ClickServiceID, ClickMerchantID, ClickSecretKey, ClickCheckoutURL string
	PaymeMerchantID, PaymeKey, PaymeCheckoutURL                       string
	// PublicBaseURL is the website's origin: the providers send the buyer
	// back to its return page.
	PublicBaseURL string
}

// BillingSource is the payments' settings in force.
type BillingSource interface {
	Billing(ctx context.Context) appsettings.Billing
}

// Service creates orders and answers the providers.
type Service struct {
	pool    *pgxpool.Pool
	q       *store.Queries
	keys    Keys
	billing BillingSource
	log     *slog.Logger
}

// New returns the service.
func New(pool *pgxpool.Pool, keys Keys, billing BillingSource, log *slog.Logger) *Service {
	return &Service{pool: pool, q: store.New(pool), keys: keys, billing: billing, log: log}
}

// Configured says whether a provider has its keys (and the website its
// origin, for the return page).
func (s *Service) Configured(provider string) bool {
	if s.keys.PublicBaseURL == "" {
		return false
	}
	switch provider {
	case Click:
		return s.keys.ClickSecretKey != ""
	case Payme:
		return s.keys.PaymeKey != ""
	}
	return false
}

// Providers are the configured providers, in the order the website shows
// them.
func (s *Service) Providers() []string {
	out := []string{}
	for _, p := range []string{Click, Payme} {
		if s.Configured(p) {
			out = append(out, p)
		}
	}
	return out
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
	if !b.OnFor(userID) || b.MonthlyTiyin == nil || b.YearlyTiyin == nil {
		return Order{}, "", apierr.New(apierr.FeatureDisabled)
	}
	if !s.Configured(provider) {
		return Order{}, "", apierr.New(apierr.PaymentUnavailable)
	}
	amount := *b.MonthlyTiyin
	if plan == string(subscriptions.PlanYearly) {
		amount = *b.YearlyTiyin
	}
	lifetime := clickOrderLifetime
	if provider == Payme {
		lifetime = paymeOrderLifetime
	}
	row, err := s.q.InsertPaymentOrder(ctx, store.InsertPaymentOrderParams{
		ID: platform.NewID(), UserID: &userID, Plan: plan, Provider: provider, AmountTiyin: amount, LifetimeMinutes: int32(lifetime / time.Minute),
	})
	if err != nil {
		return Order{}, "", fmt.Errorf("payments: make the order: %w", err)
	}
	return orderOf(row.ID, row.Plan, row.Provider, row.AmountTiyin, row.State, false, row.CreatedAt, row.PaidAt), s.checkoutURL(row), nil
}

func orderOf(id, plan, provider string, amount int64, state string, expired bool, created time.Time, paid *time.Time) Order {
	return Order{ID: id, Plan: plan, Provider: provider, AmountTiyin: amount, State: shownState(state, expired), CreatedAt: created.UTC(), PaidAt: paid}
}

// returnURL is the website's page the provider sends the buyer back to.
func (s *Service) returnURL(orderID string) string {
	return s.keys.PublicBaseURL + "/premium/return?order=" + url.QueryEscape(orderID)
}

// checkoutURL is the provider's payment page for the order, as each
// provider's documentation builds it.
func (s *Service) checkoutURL(o store.PaymentOrder) string {
	if o.Provider == Click {
		q := url.Values{
			"service_id": {s.keys.ClickServiceID}, "merchant_id": {s.keys.ClickMerchantID}, "amount": {formatSom(o.AmountTiyin)},
			"transaction_param": {o.ID}, "return_url": {s.returnURL(o.ID)},
		}
		return s.keys.ClickCheckoutURL + "?" + q.Encode()
	}
	// Payme: base64 of "m=<merchant>;ac.order_id=<order>;a=<tiyin>;c=<return>".
	params := fmt.Sprintf("m=%s;ac.order_id=%s;a=%d;l=uz;c=%s", s.keys.PaymeMerchantID, o.ID, o.AmountTiyin, s.returnURL(o.ID))
	return s.keys.PaymeCheckoutURL + "/" + base64Std(params)
}

// OrderOf is one of the user's orders; ok is false for none.
func (s *Service) OrderOf(ctx context.Context, userID, orderID string) (Order, bool, error) {
	row, err := s.q.PaymentOrderOfUser(ctx, store.PaymentOrderOfUserParams{ID: orderID, UserID: userID})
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
