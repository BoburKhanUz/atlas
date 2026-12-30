package admin

import (
	"context"
	"errors"
	"fmt"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/i18n"
	"lookly/internal/store"
	"lookly/internal/subscriptions"
)

// The audit log's actions on the users' Premium (B11).
const (
	// ActionUserSubscriptionViewed: an admin opened a user's Obuna section,
	// which shows how they paid (as opening the card).
	ActionUserSubscriptionViewed = "user.subscription_viewed"
	// ActionSubscriptionsListed: an admin read the list of subscriptions,
	// which names the users who pay.
	ActionSubscriptionsListed = "subscriptions.listed"
	// ActionUserPremiumEnded: a Super Admin ended a user's website-paid
	// Premium now (a Click, Payme or PayX refund made outside the system).
	ActionUserPremiumEnded = "user.premium_ended"
)

// MsgNoWebsitePremium: the user holds no website-paid Premium to end.
var MsgNoWebsitePremium = i18n.T("Foydalanuvchida sayt orqali to‘langan Premium yo‘q",
	"The user has no Premium paid on the website",
	"У пользователя нет Premium, оплаченного на сайте")

// MaxPremiumEndReason is the longest reason of an ended Premium, in
// characters.
const MaxPremiumEndReason = 500

// UserSubscriptionViewed records that the admin opened the user's Obuna
// section; NOT_FOUND for a user who does not exist.
func (s *Service) UserSubscriptionViewed(ctx context.Context, who Identity, userID string) error {
	return pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		row, err := q.UserByID(ctx, userID)
		if errors.Is(err, pgx.ErrNoRows) {
			return apierr.With(apierr.NotFound, MsgUserNotFound)
		}
		if err != nil {
			return fmt.Errorf("read the user: %w", err)
		}
		return audit(ctx, q, s.now(), Entry{
			AdminID: who.AdminID, AdminEmail: who.Email, Action: ActionUserSubscriptionViewed,
			TargetType: "user", TargetID: row.ID, TargetLabel: userLabel(row.Email, row.Phone), IP: who.IP,
		})
	})
}

// SubscriptionsListed records that the admin read a page of the
// subscriptions list, with its filters.
func (s *Service) SubscriptionsListed(ctx context.Context, who Identity, filters map[string]any) error {
	return pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		return audit(ctx, store.New(tx), s.now(), Entry{
			AdminID: who.AdminID, AdminEmail: who.Email, Action: ActionSubscriptionsListed,
			Details: filters, IP: who.IP,
		})
	})
}

// EndPremium ends the user's website-paid Premium now (B11): every Click
// or Payme grant that gives Premium now or later is taken back, with the
// Super Admin's reason in the audit log. CONFLICT when the user holds none
// (a store subscription is refunded through its store). It counts with
// block, unblock and delete against the admin's hourly limit.
func (u *UserActions) EndPremium(ctx context.Context, who Identity, userID, reason string) error {
	if who.Role != SuperAdmin {
		return apierr.New(apierr.Forbidden)
	}
	if err := u.take(ctx, who); err != nil {
		return err
	}
	return pgx.BeginTxFunc(ctx, u.service.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		row, err := lockUser(ctx, q, userID)
		if err != nil {
			return err
		}
		ended, err := subscriptions.EndWebsitePremium(ctx, q, row.ID)
		if err != nil {
			return err
		}
		if ended == 0 {
			return apierr.With(apierr.Conflict, MsgNoWebsitePremium)
		}
		return audit(ctx, q, u.service.now(), Entry{
			AdminID: who.AdminID, AdminEmail: who.Email, Action: ActionUserPremiumEnded,
			TargetType: "user", TargetID: row.ID, TargetLabel: userLabel(row.Email, row.Phone), IP: who.IP,
			Details: map[string]any{"reason": reason, "grants": ended},
		})
	})
}
