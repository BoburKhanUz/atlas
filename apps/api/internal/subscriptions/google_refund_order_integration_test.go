//go:build integration

package subscriptions_test

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/subscriptions"
)

// A Google refund is never lost to the order in which words about the
// purchase are recorded. Google's words are stamped with the time the
// server read the purchase (stores.googleWord), so a refund can be read
// before, and recorded after, another word about the same purchase: the
// app's submission or restore, or another notification. The cases the
// owner named on 2026-12-24 are each a test below; every check reads
// PostgreSQL.

// grantRow is the stored grant of a purchase, as the database has it.
type grantRow struct {
	id            string
	state         string
	revokedAt     *time.Time
	autoRenew     bool
	endsAt        time.Time
	storeSignedAt *time.Time
	storeState    *string
}

func grantOf(t *testing.T, pool *pgxpool.Pool, source subscriptions.Source, external string) grantRow {
	t.Helper()
	var g grantRow
	err := pool.QueryRow(context.Background(),
		`SELECT id, state, "revokedAt", "autoRenew", "endsAt", "storeSignedAt", "storeState" FROM "Subscription" WHERE source = $1 AND "externalId" = $2`,
		string(source), external).Scan(&g.id, &g.state, &g.revokedAt, &g.autoRenew, &g.endsAt, &g.storeSignedAt, &g.storeState)
	if err != nil {
		t.Fatal(err)
	}
	return g
}

// logLines are the records a JSON log handler wrote, one per line.
func logLines(s string) []string {
	return strings.FieldsFunc(s, func(r rune) bool { return r == '\n' })
}

// kindsOf counts the user's history entries by kind, read from the table.
func kindsOf(t *testing.T, pool *pgxpool.Pool, user string) map[string]int {
	t.Helper()
	rows, err := pool.Query(context.Background(), `SELECT kind FROM "SubscriptionEvent" WHERE "userId" = $1`, user)
	if err != nil {
		t.Fatal(err)
	}
	defer rows.Close()
	out := map[string]int{}
	for rows.Next() {
		var kind string
		if err := rows.Scan(&kind); err != nil {
			t.Fatal(err)
		}
		out[kind]++
	}
	if err := rows.Err(); err != nil {
		t.Fatal(err)
	}
	return out
}

func premiumNow(t *testing.T, s *subscriptions.Service, user string) bool {
	t.Helper()
	st, err := s.StatusOfUser(context.Background(), user)
	if err != nil {
		t.Fatal(err)
	}
	return st.Premium
}

func sameKinds(got, want map[string]int) bool {
	if len(got) != len(want) {
		return false
	}
	for k, n := range want {
		if got[k] != n {
			return false
		}
	}
	return true
}

// mustRevoked checks the grant is taken back by the refund word: revoked at
// the refund's time, no renewal, and the user without Premium.
func mustRevoked(t *testing.T, pool *pgxpool.Pool, s *subscriptions.Service, user string, refund subscriptions.StoreWord) {
	t.Helper()
	g := grantOf(t, pool, refund.Source, refund.ExternalID)
	if g.state != "revoked" || g.revokedAt == nil || !g.revokedAt.Equal(refund.RevokedAt.Truncate(time.Microsecond)) || g.autoRenew {
		t.Errorf("the grant: state %q, revokedAt %v, autoRenew %v; want revoked at %v, no renewal", g.state, g.revokedAt, g.autoRenew, *refund.RevokedAt)
	}
	if premiumNow(t, s, user) {
		t.Error("the user is Premium after the refund")
	}
}

// Purchase, then a refund read before it but recorded after it: Premium
// ends at once, the refund is recorded once, and the grant keeps the newer
// word's stamp so an older word still changes nothing.
func TestALateGoogleRefundTakesPremiumAtOnce(t *testing.T) {
	t.Parallel()
	pool, s, user := newStoreWorld(t)
	refundRead := time.Now().UTC()
	app, refund := googleWords(refundRead, refundRead.Add(200*time.Millisecond))
	if premium, err := s.ApplyStoreWord(context.Background(), user, app, false); err != nil || !premium {
		t.Fatalf("the app's submission: premium %v, %v", premium, err)
	}
	if known, err := s.ApplyStoreToKnown(context.Background(), refund); err != nil || !known {
		t.Fatalf("the refund: known %v, %v", known, err)
	}
	mustRevoked(t, pool, s, user, refund)
	g := grantOf(t, pool, app.Source, app.ExternalID)
	if g.storeSignedAt == nil || !g.storeSignedAt.Equal(app.SignedAt.Truncate(time.Microsecond)) {
		t.Errorf("storeSignedAt %v; want the newer word's %v", g.storeSignedAt, app.SignedAt)
	}
	if got := kindsOf(t, pool, user); !sameKinds(got, map[string]int{"purchased": 1, "refunded": 1}) {
		t.Errorf("history %v; want one purchased and one refunded", got)
	}
}

// Purchase, then a refund read after it: the plain order.
func TestAGoogleRefundAfterThePurchaseTakesPremium(t *testing.T) {
	t.Parallel()
	pool, s, user := newStoreWorld(t)
	appRead := time.Now().UTC()
	app, refund := googleWords(appRead.Add(200*time.Millisecond), appRead)
	if _, err := s.ApplyStoreWord(context.Background(), user, app, false); err != nil {
		t.Fatal(err)
	}
	if known, err := s.ApplyStoreToKnown(context.Background(), refund); err != nil || !known {
		t.Fatalf("the refund: known %v, %v", known, err)
	}
	mustRevoked(t, pool, s, user, refund)
	if got := kindsOf(t, pool, user); !sameKinds(got, map[string]int{"purchased": 1, "refunded": 1}) {
		t.Errorf("history %v; want one purchased and one refunded", got)
	}
}

// Refund, then the purchase: the refund recorded first (for the account
// the purchase names) holds against the app's later submission.
func TestAGoogleRefundBeforeThePurchaseHolds(t *testing.T) {
	t.Parallel()
	pool, s, user := newStoreWorld(t)
	refundRead := time.Now().UTC()
	app, refund := googleWords(refundRead, refundRead.Add(200*time.Millisecond))
	if _, err := s.ApplyStoreWord(context.Background(), user, refund, false); err != nil {
		t.Fatal(err)
	}
	if premium, err := s.ApplyStoreWord(context.Background(), user, app, false); err != nil || premium {
		t.Fatalf("the app's submission after the refund: premium %v, %v", premium, err)
	}
	mustRevoked(t, pool, s, user, refund)
	if got := kindsOf(t, pool, user); !sameKinds(got, map[string]int{"revoked": 1}) {
		t.Errorf("history %v; want one revoked", got)
	}
}

// Refund, then the same refund again (Google resends a notification it
// thinks was not taken), in order and late: recorded once.
func TestAGoogleRefundTwiceIsRecordedOnce(t *testing.T) {
	t.Parallel()
	for _, late := range []bool{false, true} {
		pool, s, user := newStoreWorld(t)
		now := time.Now().UTC()
		refundRead, appRead := now.Add(200*time.Millisecond), now
		if late {
			refundRead, appRead = now, now.Add(200*time.Millisecond)
		}
		app, refund := googleWords(refundRead, appRead)
		if _, err := s.ApplyStoreWord(context.Background(), user, app, false); err != nil {
			t.Fatal(err)
		}
		for i := range 3 {
			if known, err := s.ApplyStoreToKnown(context.Background(), refund); err != nil || !known {
				t.Fatalf("late %v, refund %d: known %v, %v", late, i+1, known, err)
			}
		}
		mustRevoked(t, pool, s, user, refund)
		if got := kindsOf(t, pool, user); !sameKinds(got, map[string]int{"purchased": 1, "refunded": 1}) {
			t.Errorf("late %v: history %v; want one purchased and one refunded", late, got)
		}
	}
}

// A refund read before a cancellation notification of the same purchase
// but recorded after it (two notifications handled at once) still takes
// the purchase back.
func TestAGoogleRefundRecordedAfterALaterCancellationIsKept(t *testing.T) {
	t.Parallel()
	pool, s, user := newStoreWorld(t)
	purchaseRead := time.Now().UTC()
	app, refund := googleWords(purchaseRead.Add(100*time.Millisecond), purchaseRead)
	app.StoreState, app.AutoRenew = "SUBSCRIPTION_STATE_ACTIVE", true
	if _, err := s.ApplyStoreWord(context.Background(), user, app, false); err != nil {
		t.Fatal(err)
	}
	cancelled := app
	cancelled.StoreState, cancelled.AutoRenew, cancelled.SignedAt = "SUBSCRIPTION_STATE_CANCELED", false, purchaseRead.Add(300*time.Millisecond)
	if known, err := s.ApplyStoreToKnown(context.Background(), cancelled); err != nil || !known {
		t.Fatalf("the cancellation: known %v, %v", known, err)
	}
	if known, err := s.ApplyStoreToKnown(context.Background(), refund); err != nil || !known {
		t.Fatalf("the refund: known %v, %v", known, err)
	}
	mustRevoked(t, pool, s, user, refund)
	if got := kindsOf(t, pool, user); !sameKinds(got, map[string]int{"purchased": 1, "renewal_off": 1, "refunded": 1}) {
		t.Errorf("history %v; want purchased, renewal_off and refunded once each", got)
	}
}

// Old words sent again after a late refund give nothing back: the app's
// own older read, and a later read of the same refunded period that does
// not mention the refund (Google keeps a voided purchase's period).
func TestOldGoogleWordsAfterALateRefundGiveNothingBack(t *testing.T) {
	t.Parallel()
	pool, s, user := newStoreWorld(t)
	refundRead := time.Now().UTC()
	app, refund := googleWords(refundRead, refundRead.Add(200*time.Millisecond))
	if _, err := s.ApplyStoreWord(context.Background(), user, app, false); err != nil {
		t.Fatal(err)
	}
	if _, err := s.ApplyStoreToKnown(context.Background(), refund); err != nil {
		t.Fatal(err)
	}
	if premium, err := s.ApplyStoreWord(context.Background(), user, app, true); err != nil || premium {
		t.Fatalf("the app's word again (a restore): premium %v, %v", premium, err)
	}
	stale := app
	stale.StoreState, stale.AutoRenew, stale.SignedAt = "SUBSCRIPTION_STATE_ACTIVE", true, refundRead.Add(time.Second)
	if premium, err := s.ApplyStoreWord(context.Background(), user, stale, true); err != nil || premium {
		t.Fatalf("a later word of the refunded period: premium %v, %v", premium, err)
	}
	mustRevoked(t, pool, s, user, refund)
	if got := kindsOf(t, pool, user); !sameKinds(got, map[string]int{"purchased": 1, "refunded": 1}) {
		t.Errorf("history %v; want one purchased and one refunded", got)
	}
}

// A late refund whose write the database refuses changes nothing and
// returns the error (the webhook then answers 503 and Google resends it);
// the resent refund is applied once.
func TestALateGoogleRefundThatFailsIsAppliedWhenResent(t *testing.T) {
	t.Parallel()
	for _, fault := range []struct{ when, table string }{
		{"BEFORE UPDATE", "Subscription"},
		{"BEFORE INSERT", "SubscriptionEvent"},
	} {
		pool, s, user := newStoreWorld(t)
		refundRead := time.Now().UTC()
		app, refund := googleWords(refundRead, refundRead.Add(200*time.Millisecond))
		if _, err := s.ApplyStoreWord(context.Background(), user, app, false); err != nil {
			t.Fatal(err)
		}
		exec := func(sql string) {
			t.Helper()
			if _, err := pool.Exec(context.Background(), sql); err != nil {
				t.Fatal(err)
			}
		}
		exec(`CREATE FUNCTION refund_fault() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'refused by the test'; END $$`)
		exec(`CREATE TRIGGER refund_fault ` + fault.when + ` ON "` + fault.table + `" FOR EACH ROW EXECUTE FUNCTION refund_fault()`)
		if _, err := s.ApplyStoreToKnown(context.Background(), refund); err == nil {
			t.Fatalf("%s %s refused: the refund returned no error", fault.when, fault.table)
		}
		if g := grantOf(t, pool, app.Source, app.ExternalID); g.state != "active" || g.revokedAt != nil || !premiumNow(t, s, user) {
			t.Errorf("%s %s refused: state %q, revokedAt %v; want the purchase untouched", fault.when, fault.table, g.state, g.revokedAt)
		}
		if got := kindsOf(t, pool, user); !sameKinds(got, map[string]int{"purchased": 1}) {
			t.Errorf("%s %s refused: history %v; want only purchased", fault.when, fault.table, got)
		}
		exec(`DROP TRIGGER refund_fault ON "` + fault.table + `"`)
		if known, err := s.ApplyStoreToKnown(context.Background(), refund); err != nil || !known {
			t.Fatalf("%s %s: the resent refund: known %v, %v", fault.when, fault.table, known, err)
		}
		mustRevoked(t, pool, s, user, refund)
		if got := kindsOf(t, pool, user); !sameKinds(got, map[string]int{"purchased": 1, "refunded": 1}) {
			t.Errorf("%s %s: history %v; want one purchased and one refunded", fault.when, fault.table, got)
		}
	}
}

// A refund of one purchase, late or in order, leaves the user's other
// purchases alone: another Google subscription and an App Store one stay
// active and the user stays Premium.
func TestAGoogleRefundLeavesTheUsersOtherPurchasesAlone(t *testing.T) {
	t.Parallel()
	for _, late := range []bool{false, true} {
		pool, s, user := newStoreWorld(t)
		now := time.Now().UTC()
		refundRead, appRead := now.Add(200*time.Millisecond), now
		if late {
			refundRead, appRead = now, now.Add(200*time.Millisecond)
		}
		app, refund := googleWords(refundRead, appRead)
		other := app
		other.ExternalID, other.StoreState, other.AutoRenew = "gp-order-other", "SUBSCRIPTION_STATE_ACTIVE", true
		other.EndsAt = app.EndsAt.AddDate(0, 1, 0)
		apple := subscriptions.StoreWord{
			Environment: subscriptions.Production, Source: subscriptions.AppStore, ExternalID: "2000000000000001", ProductID: "uz.lookly.premium.yearly", Plan: subscriptions.PlanYearly,
			StartsAt: app.StartsAt, EndsAt: app.StartsAt.AddDate(1, 0, 0), AutoRenew: true, StoreState: "transaction", SignedAt: now,
		}
		for _, w := range []subscriptions.StoreWord{app, other, apple} {
			if _, err := s.ApplyStoreWord(context.Background(), user, w, false); err != nil {
				t.Fatal(err)
			}
		}
		if known, err := s.ApplyStoreToKnown(context.Background(), refund); err != nil || !known {
			t.Fatalf("late %v: the refund: known %v, %v", late, known, err)
		}
		if g := grantOf(t, pool, refund.Source, refund.ExternalID); g.state != "revoked" {
			t.Errorf("late %v: the refunded purchase: state %q; want revoked", late, g.state)
		}
		for _, w := range []subscriptions.StoreWord{other, apple} {
			if g := grantOf(t, pool, w.Source, w.ExternalID); g.state != "active" || g.revokedAt != nil || !g.autoRenew {
				t.Errorf("late %v: %s %s: state %q, revokedAt %v, autoRenew %v; want untouched", late, w.Source, w.ExternalID, g.state, g.revokedAt, g.autoRenew)
			}
		}
		if !premiumNow(t, s, user) {
			t.Errorf("late %v: the user lost Premium although two purchases still run", late)
		}
		if got := kindsOf(t, pool, user); !sameKinds(got, map[string]int{"purchased": 3, "refunded": 1}) {
			t.Errorf("late %v: history %v; want three purchased and one refunded", late, got)
		}
	}
}

// A refund read before a renewal of the same purchase was recorded, and
// recorded after it, is about the period the renewal replaced: the new
// paid period stays (the rule a Google refund already follows the other
// way round: only a period ending past the refunded one clears a refund).
func TestALateGoogleRefundOfAReplacedPeriodKeepsTheRenewal(t *testing.T) {
	t.Parallel()
	pool, s, user := newStoreWorld(t)
	refundRead := time.Now().UTC()
	app, refund := googleWords(refundRead, refundRead.Add(200*time.Millisecond))
	app.StoreState, app.AutoRenew = "SUBSCRIPTION_STATE_ACTIVE", true
	app.EndsAt = refund.EndsAt.AddDate(0, 1, 0) // the renewal's period
	if _, err := s.ApplyStoreWord(context.Background(), user, app, false); err != nil {
		t.Fatal(err)
	}
	// The refund changes nothing, so Google will not send it again: the
	// server logs it (without the purchase token) to leave a trace.
	var logs bytes.Buffer
	logged := subscriptions.New(pool, unsetPolicy{}, slog.New(slog.NewJSONHandler(&logs, nil)))
	if known, err := logged.ApplyStoreToKnown(context.Background(), refund); err != nil || !known {
		t.Fatalf("the refund: known %v, %v", known, err)
	}
	if g := grantOf(t, pool, app.Source, app.ExternalID); g.state != "active" || g.revokedAt != nil || !g.endsAt.Equal(app.EndsAt) {
		t.Errorf("the renewed grant: state %q, revokedAt %v, ends %v; want active to %v", g.state, g.revokedAt, g.endsAt, app.EndsAt)
	}
	if !premiumNow(t, s, user) {
		t.Error("the user lost the renewed period")
	}
	if got := kindsOf(t, pool, user); !sameKinds(got, map[string]int{"purchased": 1}) {
		t.Errorf("history %v; want only purchased", got)
	}
	if strings.Contains(logs.String(), app.ExternalID) {
		t.Errorf("the log holds the purchase token: %s", logs.String())
	}
	lines := logLines(logs.String())
	if len(lines) != 1 {
		t.Fatalf("log lines %q; want one for the refund that changed nothing", lines)
	}
	var rec struct {
		Level, Msg     string
		Grant, Source  string
		RefundedEndsAt time.Time `json:"refundedEndsAt"`
		RecordedEndsAt time.Time `json:"recordedEndsAt"`
	}
	if err := json.Unmarshal([]byte(lines[0]), &rec); err != nil {
		t.Fatalf("the log line %q: %v", lines[0], err)
	}
	g := grantOf(t, pool, app.Source, app.ExternalID)
	if rec.Level != "INFO" || !strings.Contains(rec.Msg, "late Google refund") || rec.Grant != g.id ||
		rec.Source != string(subscriptions.GooglePlay) || !rec.RefundedEndsAt.Equal(refund.EndsAt) || !rec.RecordedEndsAt.Equal(app.EndsAt) {
		t.Errorf("the log line %+v; want the refund kept with no change, grant %s, ends %v and %v", rec, g.id, refund.EndsAt, app.EndsAt)
	}
	// An older word that is not a refund changes nothing and logs nothing.
	old := app
	old.SignedAt = refundRead.Add(-time.Second)
	if _, err := logged.ApplyStoreToKnown(context.Background(), old); err != nil {
		t.Fatal(err)
	}
	if n := len(logLines(logs.String())); n != 1 {
		t.Errorf("log lines after an older plain word: %d; want still one", n)
	}
}

// The app's submission and a refund read before it, handled at once, many
// times: whichever is recorded first, the purchase ends revoked and the
// refund is in the history once. A refund that finds no grant yet is
// recorded for the account the purchase names, as the stores' service does.
func TestALateGoogleRefundAndThePurchaseAtOnce(t *testing.T) {
	t.Parallel()
	const rounds = 30
	pool, s, user := newStoreWorld(t)
	for round := range rounds {
		refundRead := time.Now().UTC()
		app, refund := googleWords(refundRead, refundRead.Add(200*time.Millisecond))
		app.ExternalID = fmt.Sprintf("%s-%d", app.ExternalID, round)
		refund.ExternalID = app.ExternalID
		var wg sync.WaitGroup
		start := make(chan struct{}) // both calls leave together
		errs := make([]error, 2)
		wg.Add(2)
		go func() {
			defer wg.Done()
			<-start
			_, errs[0] = s.ApplyStoreWord(context.Background(), user, app, false)
		}()
		go func() {
			defer wg.Done()
			<-start
			known, err := s.ApplyStoreToKnown(context.Background(), refund)
			if err == nil && !known {
				_, err = s.ApplyStoreWord(context.Background(), user, refund, false)
			}
			errs[1] = err
		}()
		close(start)
		wg.Wait()
		if errs[0] != nil || errs[1] != nil {
			t.Fatalf("round %d: the app's submission %v, the refund %v", round, errs[0], errs[1])
		}
		if g := grantOf(t, pool, app.Source, app.ExternalID); g.state != "revoked" || g.revokedAt == nil || g.autoRenew {
			t.Errorf("round %d: state %q, revokedAt %v, autoRenew %v; want revoked", round, g.state, g.revokedAt, g.autoRenew)
		}
		var refunds int
		if err := pool.QueryRow(context.Background(),
			`SELECT count(*) FROM "SubscriptionEvent" e JOIN "Subscription" g ON g.id = e."subscriptionId" WHERE g."externalId" = $1 AND e.kind IN ('refunded', 'revoked')`,
			app.ExternalID).Scan(&refunds); err != nil {
			t.Fatal(err)
		}
		if refunds != 1 {
			t.Errorf("round %d: %d refund entries; want one", round, refunds)
		}
	}
	if premiumNow(t, s, user) {
		t.Error("the user is Premium after every purchase was refunded")
	}
}

// Apple keeps its own order: Apple signs each word when it is made, so an
// older revocation recorded after a newer word without it changes nothing
// (the newer word is Apple's, such as a refund reversed).
func TestAnOlderAppleRevocationStaysOlder(t *testing.T) {
	t.Parallel()
	pool, s, user := newStoreWorld(t)
	now := time.Now().UTC()
	start := now.Add(-time.Minute).Truncate(time.Second)
	newer := subscriptions.StoreWord{
		Environment: subscriptions.Production, Source: subscriptions.AppStore, ExternalID: "2000000000000002", ProductID: "uz.lookly.premium.monthly", Plan: subscriptions.PlanMonthly,
		StartsAt: start, EndsAt: start.AddDate(0, 1, 0), AutoRenew: true, StoreState: "transaction", SignedAt: now,
	}
	if _, err := s.ApplyStoreWord(context.Background(), user, newer, false); err != nil {
		t.Fatal(err)
	}
	older := newer
	revoked := now.Add(-time.Second)
	older.SignedAt, older.RevokedAt, older.AutoRenew = revoked, &revoked, false
	if known, err := s.ApplyStoreToKnown(context.Background(), older); err != nil || !known {
		t.Fatalf("the older revocation: known %v, %v", known, err)
	}
	if g := grantOf(t, pool, newer.Source, newer.ExternalID); g.state != "active" || g.revokedAt != nil || !g.autoRenew {
		t.Errorf("the grant: state %q, revokedAt %v, autoRenew %v; want the newer word's, active", g.state, g.revokedAt, g.autoRenew)
	}
	if !premiumNow(t, s, user) {
		t.Error("an older Apple word took Premium")
	}
	if got := kindsOf(t, pool, user); !sameKinds(got, map[string]int{"purchased": 1}) {
		t.Errorf("history %v; want only purchased", got)
	}
}

// The refund of an older App Store transaction than the recorded one changes
// nothing, and the log says so, naming no transaction. An older word that
// is no refund logs nothing.
func TestAnOlderAppleRefundLeavesALogLine(t *testing.T) {
	t.Parallel()
	pool, _, user := newStoreWorld(t)
	var logs bytes.Buffer
	s := subscriptions.New(pool, unsetPolicy{}, slog.New(slog.NewJSONHandler(&logs, nil)))
	now := time.Now().UTC().Truncate(time.Second)
	bought := now.AddDate(0, 0, -5)
	running := subscriptions.StoreWord{
		Environment: subscriptions.Production, Source: subscriptions.AppStore, ExternalID: "2000000000000005", ProductID: "uz.lookly.premium.monthly", Plan: subscriptions.PlanMonthly,
		StartsAt: bought, EndsAt: bought.AddDate(0, 0, 30), StoreState: "transaction", SignedAt: now, PurchasedAt: bought, Charge: "2000000000000007",
	}
	if _, err := s.ApplyStoreWord(context.Background(), user, running, false); err != nil {
		t.Fatal(err)
	}
	older := running
	older.PurchasedAt, older.EndsAt, older.SignedAt, older.Charge = bought.AddDate(0, 0, -30), bought, now.Add(time.Second), "2000000000000006"
	refund := older
	refund.RevokedAt = &now
	for _, w := range []subscriptions.StoreWord{older, refund} {
		if known, err := s.ApplyStoreToKnown(context.Background(), w); err != nil || !known {
			t.Fatalf("known %v, %v", known, err)
		}
	}
	lines := logLines(logs.String())
	if len(lines) != 1 {
		t.Fatalf("log lines %q; want one, for the refund", lines)
	}
	var rec struct {
		Level, Msg, Grant, Source string
		RefundedAt                time.Time `json:"refundedAt"`
		RefundedEndsAt            time.Time `json:"refundedEndsAt"`
		RecordedEndsAt            time.Time `json:"recordedEndsAt"`
	}
	if err := json.Unmarshal([]byte(lines[0]), &rec); err != nil {
		t.Fatal(err)
	}
	g := grantOf(t, pool, running.Source, running.ExternalID)
	if g.state != "active" || rec.Level != "INFO" || !strings.Contains(rec.Msg, "older App Store transaction") || rec.Grant != g.id || rec.Source != "app_store" ||
		!rec.RefundedAt.Equal(now) || !rec.RefundedEndsAt.Equal(older.EndsAt) || !rec.RecordedEndsAt.Equal(running.EndsAt) {
		t.Errorf("grant %+v, log line %+v", g, rec)
	}
	if strings.Contains(logs.String(), "200000000000000") {
		t.Errorf("the log names a transaction: %s", logs.String())
	}
}

// revokedWords are the words about a purchase Google revoked (a
// SUBSCRIPTION_REVOKED notification): Google ends the period at the
// revocation, so the refund's word reads EXPIRED, ending when it was
// revoked. stale is a read of the same purchase from before the revocation
// took effect at Google: ACTIVE, renewing, ending a month on.
func revokedWords(revoked, staleRead time.Time) (refund, stale subscriptions.StoreWord) {
	start := time.Now().Add(-time.Hour).Truncate(time.Second).UTC()
	stale = subscriptions.StoreWord{
		Environment: subscriptions.Production, Source: subscriptions.GooglePlay, ExternalID: "gp-revoked-proof", ProductID: "premium:monthly", Plan: subscriptions.PlanMonthly,
		StartsAt: start, EndsAt: start.AddDate(0, 1, 0), StoreState: "SUBSCRIPTION_STATE_ACTIVE", AutoRenew: true, SignedAt: staleRead,
	}
	refund = stale
	refund.StoreState, refund.AutoRenew, refund.EndsAt = "SUBSCRIPTION_STATE_EXPIRED", false, revoked
	refund.SignedAt, refund.RevokedAt = revoked.Add(100*time.Millisecond), &revoked
	return refund, stale
}

// A revocation (the period ended at it) recorded after a stale read of the
// running purchase, read later: the purchase is taken back.
func TestAGoogleRevocationRecordedAfterAStaleReadTakesPremium(t *testing.T) {
	t.Parallel()
	pool, s, user := newStoreWorld(t)
	revoked := time.Now().UTC()
	refund, stale := revokedWords(revoked, revoked.Add(time.Second))
	if premium, err := s.ApplyStoreWord(context.Background(), user, stale, false); err != nil || !premium {
		t.Fatalf("the stale read: premium %v, %v", premium, err)
	}
	if known, err := s.ApplyStoreToKnown(context.Background(), refund); err != nil || !known {
		t.Fatalf("the revocation: known %v, %v", known, err)
	}
	mustRevoked(t, pool, s, user, refund)
	g := grantOf(t, pool, refund.Source, refund.ExternalID)
	if !g.endsAt.Equal(refund.EndsAt.Truncate(time.Microsecond)) || g.storeState == nil || *g.storeState != refund.StoreState {
		t.Errorf("the grant: ends %v, store state %v; want the revocation's %v, %s", g.endsAt, g.storeState, refund.EndsAt, refund.StoreState)
	}
	if got := kindsOf(t, pool, user); !sameKinds(got, map[string]int{"purchased": 1, "refunded": 1}) {
		t.Errorf("history %v; want one purchased and one refunded", got)
	}
}

// A revocation recorded first holds against a stale read of the running
// purchase recorded after it: a revoked purchase never renews, so its
// later words give nothing back.
func TestAGoogleRevocationHoldsAgainstAStaleRead(t *testing.T) {
	t.Parallel()
	pool, s, user := newStoreWorld(t)
	revoked := time.Now().UTC()
	refund, stale := revokedWords(revoked, revoked.Add(time.Second))
	if _, err := s.ApplyStoreWord(context.Background(), user, refund, false); err != nil {
		t.Fatal(err)
	}
	if premium, err := s.ApplyStoreWord(context.Background(), user, stale, true); err != nil || premium {
		t.Fatalf("the stale read after the revocation: premium %v, %v", premium, err)
	}
	if _, err := s.ApplyStoreToKnown(context.Background(), stale); err != nil {
		t.Fatal(err)
	}
	g := grantOf(t, pool, refund.Source, refund.ExternalID)
	if !g.endsAt.Equal(refund.EndsAt.Truncate(time.Microsecond)) || g.storeState == nil || *g.storeState != refund.StoreState {
		t.Errorf("after the stale reads: ends %v, store state %v; want the revocation's %v, %s", g.endsAt, g.storeState, refund.EndsAt, refund.StoreState)
	}
	further := stale
	further.EndsAt, further.SignedAt = stale.EndsAt.Add(2*time.Minute), stale.SignedAt.Add(time.Second)
	if _, err := s.ApplyStoreToKnown(context.Background(), further); err != nil {
		t.Fatal(err)
	}
	mustRevoked(t, pool, s, user, refund)
	if got := kindsOf(t, pool, user); !sameKinds(got, map[string]int{"revoked": 1}) {
		t.Errorf("history %v; want one revoked", got)
	}
}

// Both words of a revoked purchase read after the revocation (both EXPIRED,
// ending at it), the refund recorded late: taken back, recorded once.
func TestAGoogleRevocationReadTwiceAfterItIsKept(t *testing.T) {
	t.Parallel()
	pool, s, user := newStoreWorld(t)
	revoked := time.Now().UTC()
	refund, _ := revokedWords(revoked, revoked)
	app := refund
	app.RevokedAt, app.SignedAt = nil, refund.SignedAt.Add(200*time.Millisecond)
	if premium, err := s.ApplyStoreWord(context.Background(), user, app, false); err != nil || premium {
		t.Fatalf("the app's read of the revoked purchase: premium %v, %v", premium, err)
	}
	if known, err := s.ApplyStoreToKnown(context.Background(), refund); err != nil || !known {
		t.Fatalf("the revocation: known %v, %v", known, err)
	}
	mustRevoked(t, pool, s, user, refund)
	if got := kindsOf(t, pool, user); !sameKinds(got, map[string]int{"purchased": 1, "refunded": 1}) {
		t.Errorf("history %v; want one purchased and one refunded", got)
	}
}

// lapsedWords: a refund Google reports while the purchase is EXPIRED with
// its period's end still ahead (a lapse), and a cancelled read of the same
// period two minutes later.
func lapsedWords(refundRead time.Time) (refund, later subscriptions.StoreWord) {
	start := time.Now().Add(-time.Hour).Truncate(time.Second).UTC()
	refund = subscriptions.StoreWord{
		Environment: subscriptions.Production, Source: subscriptions.GooglePlay, ExternalID: "gp-lapsed-proof", ProductID: "premium:monthly", Plan: subscriptions.PlanMonthly,
		StartsAt: start, EndsAt: start.AddDate(0, 1, 0), StoreState: "SUBSCRIPTION_STATE_EXPIRED", SignedAt: refundRead,
		RevokedAt: &refundRead, Lapsed: true,
	}
	later = refund
	later.StoreState, later.Lapsed, later.RevokedAt, later.SignedAt = "SUBSCRIPTION_STATE_CANCELED", false, nil, refundRead.Add(2*time.Minute)
	return refund, later
}

// A lapsed refund holds in either order against a later word of the same
// period: the refunded period is the purchase's own end, not the time the
// refund was read.
func TestALapsedGoogleRefundHoldsInEitherOrder(t *testing.T) {
	t.Parallel()
	for _, late := range []bool{false, true} {
		pool, s, user := newStoreWorld(t)
		refund, later := lapsedWords(time.Now().UTC().Add(-3 * time.Minute))
		first, second := refund, later
		if late {
			first, second = later, refund
		}
		if _, err := s.ApplyStoreWord(context.Background(), user, first, false); err != nil {
			t.Fatal(err)
		}
		if known, err := s.ApplyStoreToKnown(context.Background(), second); err != nil || !known {
			t.Fatalf("late %v: the second word: known %v, %v", late, known, err)
		}
		mustRevoked(t, pool, s, user, refund)
		want := map[string]int{"revoked": 1}
		if late {
			want = map[string]int{"purchased": 1, "refunded": 1}
		}
		if got := kindsOf(t, pool, user); !sameKinds(got, want) {
			t.Errorf("late %v: history %v; want %v", late, got, want)
		}
	}
}

// A late refund of a period Google kept (a refunded order), then a genuine
// renewal of the purchase: the new paid period gives Premium again.
func TestARenewalAfterALateGoogleRefundGivesPremiumAgain(t *testing.T) {
	t.Parallel()
	pool, s, user := newStoreWorld(t)
	refundRead := time.Now().UTC()
	app, refund := googleWords(refundRead, refundRead.Add(200*time.Millisecond))
	if _, err := s.ApplyStoreWord(context.Background(), user, app, false); err != nil {
		t.Fatal(err)
	}
	if _, err := s.ApplyStoreToKnown(context.Background(), refund); err != nil {
		t.Fatal(err)
	}
	mustRevoked(t, pool, s, user, refund)
	renewal := app
	renewal.StoreState, renewal.AutoRenew, renewal.SignedAt = "SUBSCRIPTION_STATE_ACTIVE", true, refundRead.Add(time.Hour)
	renewal.EndsAt = app.EndsAt.AddDate(0, 1, 0)
	if known, err := s.ApplyStoreToKnown(context.Background(), renewal); err != nil || !known {
		t.Fatalf("the renewal: known %v, %v", known, err)
	}
	if g := grantOf(t, pool, app.Source, app.ExternalID); g.state != "active" || g.revokedAt != nil || !g.endsAt.Equal(renewal.EndsAt) {
		t.Errorf("after the renewal: state %q, revokedAt %v, ends %v; want active to %v", g.state, g.revokedAt, g.endsAt, renewal.EndsAt)
	}
	if !premiumNow(t, s, user) {
		t.Error("the renewal gave no Premium")
	}
}

// The minute's margin: a recorded word ending within a minute past the
// refunded period is the same period (the refund applies); two minutes past
// is a new period (it stays).
func TestALateGoogleRefundMargin(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		past   time.Duration
		revoke bool
	}{{30 * time.Second, true}, {2 * time.Minute, false}} {
		pool, s, user := newStoreWorld(t)
		refundRead := time.Now().UTC()
		app, refund := googleWords(refundRead, refundRead.Add(200*time.Millisecond))
		app.EndsAt = refund.EndsAt.Add(c.past)
		if _, err := s.ApplyStoreWord(context.Background(), user, app, false); err != nil {
			t.Fatal(err)
		}
		if _, err := s.ApplyStoreToKnown(context.Background(), refund); err != nil {
			t.Fatal(err)
		}
		g := grantOf(t, pool, app.Source, app.ExternalID)
		if (g.state == "revoked") != c.revoke || !g.endsAt.Equal(app.EndsAt) {
			t.Errorf("ending %v past the refunded period: state %q, ends %v; want revoked %v, ends %v", c.past, g.state, g.endsAt, c.revoke, app.EndsAt)
		}
		if !c.revoke {
			continue
		}
		// A word ending 75 s past the refund's own end is within the
		// margin of the period kept (30 s past it): the refund holds.
		next := app
		next.EndsAt, next.SignedAt = refund.EndsAt.Add(75*time.Second), app.SignedAt.Add(time.Second)
		if _, err := s.ApplyStoreToKnown(context.Background(), next); err != nil {
			t.Fatal(err)
		}
		if g := grantOf(t, pool, app.Source, app.ExternalID); g.state != "revoked" || !g.endsAt.Equal(app.EndsAt) {
			t.Errorf("a word within the margin of the period kept: state %q, ends %v; want revoked, the period kept (%v)", g.state, g.endsAt, app.EndsAt)
		}
		// A word ending 120 s past the refund's own end is past the margin
		// of the period kept (90 s): a new period, which clears the refund.
		renewed := app
		renewed.EndsAt, renewed.SignedAt = refund.EndsAt.Add(120*time.Second), next.SignedAt.Add(time.Second)
		if _, err := s.ApplyStoreToKnown(context.Background(), renewed); err != nil {
			t.Fatal(err)
		}
		if g := grantOf(t, pool, app.Source, app.ExternalID); g.state != "active" {
			t.Errorf("a word past the margin of the period kept: state %q; want active", g.state)
		}
	}
}

// keptPeriodRefund is a refund of an order whose purchase Google lets run
// on (a chargeback of an earlier month), read in Google's state then, with
// the purchase's period ending at end; recovered is the next paid period of
// the same purchase, read later.
func keptPeriodRefund(storeState string, end, refundRead time.Time, lapsed bool) (refund, recovered subscriptions.StoreWord) {
	start := time.Now().AddDate(0, -2, 0).Truncate(time.Second).UTC()
	refund = subscriptions.StoreWord{
		Environment: subscriptions.Production, Source: subscriptions.GooglePlay, ExternalID: "gp-kept-proof", ProductID: "premium:monthly", Plan: subscriptions.PlanMonthly,
		StartsAt: start, EndsAt: end, StoreState: storeState, SignedAt: refundRead, RevokedAt: &refundRead, Lapsed: lapsed,
	}
	recovered = refund
	recovered.StoreState, recovered.AutoRenew, recovered.Lapsed, recovered.RevokedAt = "SUBSCRIPTION_STATE_ACTIVE", true, false, nil
	recovered.EndsAt, recovered.SignedAt = end.AddDate(0, 1, 0), refundRead.Add(time.Second)
	return refund, recovered
}

// A refund while the purchase is on hold (its period ended, the payment
// failing) or near its period's end, then a new paid period of the same
// purchase (recovered, renewed): Premium again, in either order. Only a
// purchase Google ended (EXPIRED) stays revoked whatever follows.
func TestAGoogleRefundOfAPurchaseThatRunsOnGivesWayToItsNextPeriod(t *testing.T) {
	t.Parallel()
	now := time.Now().UTC()
	for _, c := range []struct {
		name, state string
		end         time.Time
	}{
		{"on hold", "SUBSCRIPTION_STATE_ON_HOLD", now.Add(-24 * time.Hour)},
		{"near the end", "SUBSCRIPTION_STATE_ACTIVE", now.Add(30 * time.Second)},
	} {
		for _, late := range []bool{false, true} {
			pool, s, user := newStoreWorld(t)
			refund, recovered := keptPeriodRefund(c.state, c.end, time.Now().UTC(), c.state == "SUBSCRIPTION_STATE_ON_HOLD")
			first, second := refund, recovered
			if late {
				first, second = recovered, refund
			}
			if _, err := s.ApplyStoreWord(context.Background(), user, first, false); err != nil {
				t.Fatal(err)
			}
			if known, err := s.ApplyStoreToKnown(context.Background(), second); err != nil || !known {
				t.Fatalf("%s, late %v: known %v, %v", c.name, late, known, err)
			}
			g := grantOf(t, pool, recovered.Source, recovered.ExternalID)
			if g.state != "active" || g.revokedAt != nil || !g.endsAt.Equal(recovered.EndsAt.Truncate(time.Microsecond)) {
				t.Errorf("%s, late %v: state %q, revokedAt %v, ends %v; want active to %v", c.name, late, g.state, g.revokedAt, g.endsAt, recovered.EndsAt)
			}
			if !premiumNow(t, s, user) {
				t.Errorf("%s, late %v: the next paid period gave no Premium", c.name, late)
			}
		}
	}
}

// A refund while the purchase is paused (its period's end ahead, no access
// now) holds against a later word of the same period: the refunded period
// is the purchase's own end, not the time of the read.
func TestAGoogleRefundWhilePausedHoldsAgainstTheSamePeriod(t *testing.T) {
	t.Parallel()
	pool, s, user := newStoreWorld(t)
	refundRead := time.Now().UTC().Add(-3 * time.Minute)
	refund, _ := keptPeriodRefund("SUBSCRIPTION_STATE_PAUSED", time.Now().UTC().AddDate(0, 0, 20), refundRead, true)
	if _, err := s.ApplyStoreWord(context.Background(), user, refund, false); err != nil {
		t.Fatal(err)
	}
	resumed := refund
	resumed.StoreState, resumed.Lapsed, resumed.RevokedAt, resumed.SignedAt = "SUBSCRIPTION_STATE_CANCELED", false, nil, time.Now().UTC()
	if premium, err := s.ApplyStoreWord(context.Background(), user, resumed, true); err != nil || premium {
		t.Fatalf("a later word of the same period: premium %v, %v", premium, err)
	}
	mustRevoked(t, pool, s, user, refund)
	if got := kindsOf(t, pool, user); !sameKinds(got, map[string]int{"revoked": 1}) {
		t.Errorf("history %v; want one revoked", got)
	}
}
