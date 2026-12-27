//go:build integration

package subscriptions_test

import (
	"context"
	"log/slog"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/apppolicy"
	"lookly/internal/appsettings"
	"lookly/internal/dbtest"
	"lookly/internal/subscriptions"
	"lookly/migrations"
)

// The order in which two words of a store about one purchase are recorded
// (Phase 0 proofs, property 2): the store service stamps a Google word with
// the time the server read the purchase from Google (stores.googleWord's
// SignedAt), so when Google's refund notification and the app's own
// submission of the purchase overlap, the refund can be read first and
// recorded second.

func newStoreWorld(t *testing.T) (*pgxpool.Pool, *subscriptions.Service, string) {
	t.Helper()
	pool := dbtest.Empty(t)
	if err := migrations.Apply(context.Background(), pool); err != nil {
		t.Fatal(err)
	}
	const user = "cstoreorderuser0000000000"
	if _, err := pool.Exec(context.Background(), `INSERT INTO "User" ("id","email","passwordHash","updatedAt") VALUES ($1, $1 || '@test.local', 'x', now())`, user); err != nil {
		t.Fatal(err)
	}
	return pool, subscriptions.New(pool, unsetPolicy{}, slog.New(slog.DiscardHandler)), user
}

// unsetPolicy is the app's policy with nothing saved: payments off, no test
// accounts.
type unsetPolicy struct{}

func (unsetPolicy) Current(context.Context) apppolicy.Snapshot {
	return apppolicy.Snapshot{Policy: appsettings.PolicyFrom(nil)}
}

// googleWords are the app's word on a purchase Google has refunded
// (cancelled, its period's end still in the future, as Google keeps a
// voided purchase) and the refund notification's word, read from Google
// refundRead and appRead.
func googleWords(refundRead, appRead time.Time) (app, refund subscriptions.StoreWord) {
	start := time.Now().Add(-time.Minute).Truncate(time.Second).UTC()
	app = subscriptions.StoreWord{
		Environment: subscriptions.Production, Source: subscriptions.GooglePlay, ExternalID: "gp-order-proof", ProductID: "premium:monthly", Plan: subscriptions.PlanMonthly,
		StartsAt: start, EndsAt: start.AddDate(0, 1, 0), StoreState: "SUBSCRIPTION_STATE_CANCELED", SignedAt: appRead,
	}
	refund = app
	refund.SignedAt, refund.RevokedAt = refundRead, &refundRead
	return app, refund
}

func stateOf(t *testing.T, pool *pgxpool.Pool, external string) (state string, premium bool) {
	t.Helper()
	err := pool.QueryRow(context.Background(), `SELECT state, (state = 'active' AND "startsAt" <= now() AND "endsAt" > now()) FROM "Subscription" WHERE source = 'google_play' AND "externalId" = $1`, external).Scan(&state, &premium)
	if err != nil {
		t.Fatal(err)
	}
	return state, premium
}

// The refund read from Google 200 ms before the app's read of the same
// purchase, but recorded after it, must still take the purchase back: a
// refund is the only word that says so (the app's read shows a cancelled
// purchase whose period has not ended).
func TestAGoogleRefundReadBeforeTheAppsReadButRecordedAfterIsKept(t *testing.T) {
	t.Parallel()
	pool, s, user := newStoreWorld(t)
	refundRead := time.Now().UTC()
	app, refund := googleWords(refundRead, refundRead.Add(200*time.Millisecond))
	premium, err := s.ApplyStoreWord(context.Background(), user, app, false)
	if err != nil || !premium {
		t.Fatalf("the app's submission: premium %v, %v", premium, err)
	}
	known, err := s.ApplyStoreToKnown(context.Background(), refund)
	if err != nil || !known {
		t.Fatalf("the refund: known %v, %v", known, err)
	}
	if state, premium := stateOf(t, pool, app.ExternalID); state != "revoked" || premium {
		t.Errorf("after the refund: state %q, Premium %v; want revoked, no Premium", state, premium)
	}
}

// The same two words recorded in the order they were read: the refund
// holds (the control of the test above).
func TestAGoogleRefundRecordedBeforeTheAppsLaterReadIsKept(t *testing.T) {
	t.Parallel()
	pool, s, user := newStoreWorld(t)
	refundRead := time.Now().UTC()
	app, refund := googleWords(refundRead, refundRead.Add(200*time.Millisecond))
	if _, err := s.ApplyStoreWord(context.Background(), user, refund, false); err != nil {
		t.Fatal(err)
	}
	premium, err := s.ApplyStoreWord(context.Background(), user, app, false)
	if err != nil || premium {
		t.Fatalf("the app's submission after the refund: premium %v, %v", premium, err)
	}
	if state, premium := stateOf(t, pool, app.ExternalID); state != "revoked" || premium {
		t.Errorf("after the app's submission: state %q, Premium %v; want revoked, no Premium", state, premium)
	}
}

// A test purchase recorded for an account off the test list gives nothing,
// and the store's service is told so.
func TestATestPurchaseOffTheListIsNoPremium(t *testing.T) {
	t.Parallel()
	_, s, user := newStoreWorld(t)
	now := time.Now().UTC()
	app, _ := googleWords(now, now)
	app.Environment = subscriptions.Sandbox
	if premium, err := s.ApplyStoreWord(context.Background(), user, app, false); err != nil || premium {
		t.Errorf("a test purchase off the list: premium %v, %v; want none", premium, err)
	}
}
