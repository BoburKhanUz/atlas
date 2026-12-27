//go:build integration

package httpapi_test

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"maps"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/config"
	"lookly/internal/config/configtest"
	"lookly/internal/dbtest"
	"lookly/internal/stores/storestest"
)

// Proofs of four properties of the payments (Phase 0, the owner's request
// of 2026-12-24), each against the real PostgreSQL and through the real
// router:
//
//  1. Race: the same callback twice at the same moment gives Premium once.
//  2. Out of order: a refund before or after the purchase ends refunded,
//     and a later replay of the purchase does not bring Premium back.
//  3. Integrity: a payment and the Premium it gives are written in one
//     transaction (proved by making the database refuse one of the writes).
//  4. Test purchases: refused from every account that is not a test
//     account, with production's settings and with staging's.
//
// Every expected value is worked out by hand from the providers' protocols
// and the database state, never read from the code under test.

const (
	// proofRounds of each race run free (the calls released together by a
	// barrier); gatedRounds more run with the test holding the lock both
	// calls must take until both wait for it inside their transactions, so
	// they overlap for certain.
	proofRounds = 20
	gatedRounds = 2
)

// proofUser is a new account. The hour's registration and sign-in limits
// are cleared first: a proof makes many accounts on one server.
func (a *api) proofUser() mobileSession {
	a.t.Helper()
	a.exec(`DELETE FROM "RateLimitBucket"`)
	return a.mobileRegister(nil)
}

// hold is a row lock the test takes before a race: every call of the race
// must take it too (in the query named wait), so the calls wait for it
// together inside their transactions until the test lets go.
type hold struct {
	sql, arg, wait string
}

func orderHold(order string) *hold {
	return &hold{sql: `SELECT id FROM "PaymentOrder" WHERE id = $1 FOR UPDATE`, arg: order, wait: "LockPaymentOrder"}
}

func userHold(user string) *hold {
	return &hold{sql: `SELECT id FROM "User" WHERE id = $1 FOR NO KEY UPDATE`, arg: user, wait: "LockUser"}
}

// gated is h on the gated rounds, nil on the free ones.
func gated(round int, h *hold) *hold {
	if round < proofRounds {
		return nil
	}
	return h
}

// together runs the calls on their own goroutines, released at once. With a
// hold, the test takes the lock first and lets go only when every call
// waits for it in the database.
func (a *api) together(h *hold, calls ...func()) {
	a.t.Helper()
	ctx := context.Background()
	var held pgx.Tx
	if h != nil {
		conn, err := pgx.Connect(ctx, dbtest.URL(a.pool))
		if err != nil {
			a.t.Fatal(err)
		}
		defer func() { _ = conn.Close(ctx) }()
		if held, err = conn.Begin(ctx); err != nil {
			a.t.Fatal(err)
		}
		if _, err := held.Exec(ctx, h.sql, h.arg); err != nil {
			a.t.Fatal(err)
		}
	}
	var ready, done sync.WaitGroup
	start := make(chan struct{})
	ready.Add(len(calls))
	done.Add(len(calls))
	for _, call := range calls {
		go func() {
			defer done.Done()
			ready.Done()
			<-start
			call()
		}()
	}
	ready.Wait()
	close(start)
	if h != nil {
		deadline := time.Now().Add(20 * time.Second)
		for {
			n := query[int](a, `SELECT count(*)::int FROM pg_stat_activity
				 WHERE datname = current_database() AND wait_event_type = 'Lock' AND query LIKE '%' || $1 || '%'`, "-- name: "+h.wait+" ")
			if n >= len(calls) {
				break
			}
			if time.Now().After(deadline) {
				a.t.Errorf("only %d of %d calls wait in %s: the race did not overlap", n, len(calls), h.wait)
				break
			}
			time.Sleep(2 * time.Millisecond)
		}
		if err := held.Rollback(ctx); err != nil {
			a.t.Error(err)
		}
	}
	done.Wait()
}

// --- the database's own word ---

type grantRow struct {
	id, user, source, state string
	external                *string
	starts, ends            time.Time
	revokedAt               *time.Time
}

// grantsOf are the grants that match the condition, as the database holds
// them.
func (a *api) grantsOf(where string, args ...any) []grantRow {
	a.t.Helper()
	rows, err := a.pool.Query(context.Background(), `SELECT id, "userId", source, state, "externalId", "startsAt", "endsAt", "revokedAt" FROM "Subscription" WHERE `+where+` ORDER BY "createdAt"`, args...)
	if err != nil {
		a.t.Fatal(err)
	}
	out, err := pgx.CollectRows(rows, func(r pgx.CollectableRow) (grantRow, error) {
		var g grantRow
		err := r.Scan(&g.id, &g.user, &g.source, &g.state, &g.external, &g.starts, &g.ends, &g.revokedAt)
		return g, err
	})
	if err != nil {
		a.t.Fatal(err)
	}
	return out
}

// premiumNow says whether the user holds Premium now, by the definition of
// docs/plan/B11.md: an active grant whose period holds the current time.
func (a *api) premiumNow(user string) bool {
	a.t.Helper()
	return query[bool](a, `SELECT EXISTS (SELECT 1 FROM "Subscription" WHERE "userId" = $1 AND state = 'active' AND "startsAt" <= now() AND "endsAt" > now())`, user)
}

func (a *api) events(user, kind string) int {
	a.t.Helper()
	return query[int](a, `SELECT count(*)::int FROM "SubscriptionEvent" WHERE "userId" = $1 AND kind = $2`, user, kind)
}

type orderRow struct {
	state        string
	subscription *string
	paidAt       *time.Time
}

func (a *api) orderOf(id string) orderRow {
	a.t.Helper()
	var o orderRow
	if err := a.pool.QueryRow(context.Background(), `SELECT state, "subscriptionId", "paidAt" FROM "PaymentOrder" WHERE id = $1`, id).Scan(&o.state, &o.subscription, &o.paidAt); err != nil {
		a.t.Fatal(err)
	}
	return o
}

// txStates are the order's provider transactions' states, oldest first.
func (a *api) txStates(order string) string {
	a.t.Helper()
	return query[string](a, `SELECT coalesce(string_agg(state::text, ',' ORDER BY id), '') FROM "PaymentTransaction" WHERE "orderId" = $1`, order)
}

// paidOnce checks an order is paid once: one performed transaction, the
// order paid and tied to the user's one grant, one month of Premium that
// starts now (not queued after a second period), one purchase in the
// history.
func (a *api) paidOnce(round int, user, order string) {
	a.t.Helper()
	t := a.t
	o := a.orderOf(order)
	grants := a.grantsOf(`"userId" = $1`, user)
	if states := a.txStates(order); states != "2" {
		t.Errorf("round %d: transactions %q, want one performed (2)", round, states)
	}
	if len(grants) != 1 {
		t.Fatalf("round %d: %d grants, want 1: %+v", round, len(grants), grants)
	}
	g := grants[0]
	if o.state != "paid" || o.paidAt == nil || o.subscription == nil || *o.subscription != g.id {
		t.Errorf("round %d: order %+v, want paid with the grant %s", round, o, g.id)
	}
	if g.state != "active" || g.external == nil || *g.external != order {
		t.Errorf("round %d: grant %+v, want active for the order %s", round, g, order)
	}
	if d := time.Since(g.starts); d < -time.Minute || d > 2*time.Minute {
		t.Errorf("round %d: the grant starts %s, want now (a second period would start a month later)", round, g.starts)
	}
	if days := g.ends.Sub(g.starts).Hours() / 24; days < 28 || days > 31 {
		t.Errorf("round %d: the grant lasts %.1f days, want one month", round, days)
	}
	if n := a.events(user, "purchased"); n != 1 {
		t.Errorf("round %d: %d purchases in the history, want 1", round, n)
	}
	if !a.premiumNow(user) {
		t.Errorf("round %d: the user is not Premium", round)
	}
}

// --- the providers' calls, safe on any goroutine (no Fatal) ---

func (a *api) clickCall(path, form string) answer {
	return a.do(call{path: path, body: form, headers: map[string]string{"Content-Type": "application/x-www-form-urlencoded"}})
}

func (a *api) paymeCall(method string, params map[string]any) answer {
	return a.do(call{path: paymePath, body: map[string]any{"jsonrpc": "2.0", "id": 77, "method": method, "params": params}, headers: map[string]string{"Authorization": paymeAuth(testPaymeKey)}})
}

func (a *api) googleSubmit(m mobileSession, token string) answer {
	return a.do(call{path: "/api/v1/subscription/google", mobile: true, bearer: m.accessToken, body: map[string]any{"productId": "premium", "purchaseToken": token}})
}

func (a *api) appleSubmit(m mobileSession, jws string) answer {
	return a.do(call{path: "/api/v1/subscription/apple", mobile: true, bearer: m.accessToken, body: map[string]any{"signedTransaction": jws}})
}

func (a *api) googlePush(google *storestest.Google, notification map[string]any) int {
	return a.rawPost(rtdnPath, storestest.Push(a.t, notification), map[string]string{
		"Authorization": "Bearer " + google.PushToken(a.t, testRTDNAudience, testRTDNPusher, nil), "Content-Type": "application/json",
	}).Code
}

func voided(token string) map[string]any {
	return map[string]any{"version": "1.0", "packageName": testBundleID, "eventTimeMillis": strconv.FormatInt(time.Now().UnixMilli(), 10),
		"voidedPurchaseNotification": map[string]any{"purchaseToken": token, "orderId": "GPA.proof", "productType": 1, "refundType": 1}}
}

// appleNotice is an App Store Server Notification V2 request body.
func appleNotice(t *testing.T, chain *storestest.AppleChain, kind, environment string, appID int64, transaction map[string]any) []byte {
	t.Helper()
	data := map[string]any{"bundleId": testBundleID, "environment": environment, "signedTransactionInfo": chain.Sign(t, transaction)}
	if appID != 0 {
		data["appAppleId"] = appID
	}
	n := map[string]any{"notificationType": kind, "notificationUUID": "0f3b1f0e-4444-4c4c-9e9e-" + fmt.Sprintf("%012d", time.Now().UnixNano()%1e12),
		"signedDate": time.Now().UnixMilli(), "data": data}
	body, err := json.Marshal(map[string]any{"signedPayload": chain.Sign(t, n)})
	if err != nil {
		t.Fatal(err)
	}
	return body
}

func (a *api) appleNotify(body []byte) int {
	return a.rawPost(applePath, body, map[string]string{"Content-Type": "application/json"}).Code
}

// --- set-ups ---

// clickPrepared makes a monthly Click order for a new user and has Click
// prepare it: the user, the order, and Click's complete for it.
func (a *api) clickPrepared(transID string) (string, string, string) {
	a.t.Helper()
	m := a.proofUser()
	order := a.checkout(a.webOf(m), "monthly", "click").body["order"].(map[string]any)["id"].(string)
	prepared := a.click(clickPrepare, clickForm("0", transID, order, "", "49000.00", "0", testClickSecret))
	clickError(a.t, prepared, 0)
	prepareID := strconv.FormatFloat(prepared.body["merchant_prepare_id"].(float64), 'f', 0, 64)
	return a.userID(m.email), order, clickForm("1", transID, order, prepareID, "49000.00", "0", testClickSecret)
}

// paymeOrder makes a monthly Payme order for a new user: the user and the
// order.
func (a *api) paymeOrder() (string, string) {
	a.t.Helper()
	m := a.proofUser()
	order := a.checkout(a.webOf(m), "monthly", "payme").body["order"].(map[string]any)["id"].(string)
	return a.userID(m.email), order
}

// paymeCreated is paymeOrder with Payme's transaction id created.
func (a *api) paymeCreated(id string) (string, string) {
	a.t.Helper()
	user, order := a.paymeOrder()
	paymeCode(a.t, a.payme(paymeAuth(testPaymeKey), "CreateTransaction", map[string]any{
		"id": id, "time": time.Now().UnixMilli(), "amount": monthlyTiyin, "account": map[string]any{"order_id": order},
	}), 0)
	return user, order
}

// storeUser is a new user, their id and store account token.
func (a *api) storeUser() (mobileSession, string, string) {
	a.t.Helper()
	m := a.proofUser()
	return m, a.userID(m.email), a.entitlement(m)["storeAccountToken"].(string)
}

// period is a store period that started a minute ago, in whole seconds (the
// database keeps microseconds; whole seconds compare exactly).
func period(months int) (time.Time, time.Time) {
	start := time.Now().Add(-time.Minute).Truncate(time.Second).UTC()
	return start, start.AddDate(0, months, 0)
}

// storeGrantOnce checks the purchase gave one active grant to the user,
// with the store's period, recorded as one purchase.
func (a *api) storeGrantOnce(round int, user, source, external string, ends time.Time) {
	a.t.Helper()
	grants := a.grantsOf(`source = $1 AND "externalId" = $2`, source, external)
	if len(grants) != 1 {
		a.t.Fatalf("round %d: %d grants of the purchase, want 1: %+v", round, len(grants), grants)
	}
	if g := grants[0]; g.user != user || g.state != "active" || !g.ends.Equal(ends) {
		a.t.Errorf("round %d: grant %+v, want the user's, active, ending %s", round, g, ends)
	}
	if n := len(a.grantsOf(`"userId" = $1`, user)); n != 1 {
		a.t.Errorf("round %d: the user has %d grants, want 1", round, n)
	}
	if n := a.events(user, "purchased"); n != 1 {
		a.t.Errorf("round %d: %d purchases in the history, want 1", round, n)
	}
	if !a.premiumNow(user) {
		a.t.Errorf("round %d: the user is not Premium", round)
	}
}

func tierOf(got answer) any {
	s, _ := got.body["subscription"].(map[string]any)
	return s["tier"]
}

// ============================================================
// 1. Race: the same callback twice at the same moment.
// ============================================================

// Click sends "complete" twice at once (it repeats a call it has no answer
// to): both get the same success, the order is paid once, one month of
// Premium is given once.
func TestProofClickCompleteTwiceAtOncePaysOnce(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.paymentsOn(a.premiumAdmin())
	for round := range proofRounds + gatedRounds {
		user, order, complete := a.clickPrepared(strconv.Itoa(810_000 + round))
		var first, second answer
		a.together(gated(round, orderHold(order)),
			func() { first = a.clickCall(clickDone, complete) },
			func() { second = a.clickCall(clickDone, complete) })
		txID := float64(query[int64](a, `SELECT id FROM "PaymentTransaction" WHERE "orderId" = $1`, order))
		for _, got := range []answer{first, second} {
			if got.status != http.StatusOK || got.body["error"] != 0.0 || got.body["merchant_confirm_id"] != txID {
				t.Errorf("round %d: Click's complete answered %d %s, want success confirming %v", round, got.status, got.raw, txID)
			}
		}
		a.paidOnce(round, user, order)
	}
}

// Payme sends PerformTransaction twice at once: both get the same result
// (Payme's protocol: a repeated call is answered as the first), Premium is
// given once.
func TestProofPaymePerformTwiceAtOncePaysOnce(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.paymentsOn(a.premiumAdmin())
	for round := range proofRounds + gatedRounds {
		id := fmt.Sprintf("pm-race-%d", round)
		user, order := a.paymeCreated(id)
		var first, second answer
		a.together(gated(round, orderHold(order)),
			func() { first = a.paymeCall("PerformTransaction", map[string]any{"id": id}) },
			func() { second = a.paymeCall("PerformTransaction", map[string]any{"id": id}) })
		for _, got := range []answer{first, second} {
			if got.status != http.StatusOK || got.body["error"] != nil || result(got)["state"] != 2.0 {
				t.Errorf("round %d: PerformTransaction answered %d %s, want state 2", round, got.status, got.raw)
			}
		}
		if result(first)["transaction"] != result(second)["transaction"] || result(first)["perform_time"] != result(second)["perform_time"] {
			t.Errorf("round %d: two different answers: %s / %s", round, first.raw, second.raw)
		}
		a.paidOnce(round, user, order)
	}
}

// Two Payme transactions for one order created at once: one is created, the
// other is refused as the order being paid (-31051); one payment at most.
func TestProofTwoPaymeTransactionsForOneOrderAtOnce(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.paymentsOn(a.premiumAdmin())
	for round := range proofRounds + gatedRounds {
		user, order := a.paymeOrder()
		ids := []string{fmt.Sprintf("pm-a-%d", round), fmt.Sprintf("pm-b-%d", round)}
		answers := make([]answer, 2)
		create := func(i int) func() {
			return func() {
				answers[i] = a.paymeCall("CreateTransaction", map[string]any{"id": ids[i], "time": time.Now().UnixMilli(), "amount": monthlyTiyin, "account": map[string]any{"order_id": order}})
			}
		}
		a.together(gated(round, orderHold(order)), create(0), create(1))
		winner := -1
		for i, got := range answers {
			e, _ := got.body["error"].(map[string]any)
			switch {
			case e == nil && result(got)["state"] == 1.0:
				if winner >= 0 {
					t.Errorf("round %d: both transactions were created", round)
				}
				winner = i
			case e != nil && e["code"] == -31051.0:
			default:
				t.Errorf("round %d: CreateTransaction answered %s", round, got.raw)
			}
		}
		if winner < 0 {
			t.Fatalf("round %d: no transaction was created", round)
		}
		if states := a.txStates(order); states != "1" {
			t.Errorf("round %d: transactions %q, want one created (1)", round, states)
		}
		paymeCode(t, a.payme(paymeAuth(testPaymeKey), "PerformTransaction", map[string]any{"id": ids[winner]}), 0)
		paymeCode(t, a.payme(paymeAuth(testPaymeKey), "PerformTransaction", map[string]any{"id": ids[1-winner]}), -31003)
		a.paidOnce(round, user, order)
	}
}

// Payme's PerformTransaction and CancelTransaction of the same transaction
// at once: either it is paid and then refunded, or cancelled and never
// paid. Never Premium kept with a cancelled order.
func TestProofPaymePerformAndCancelAtOnce(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.paymentsOn(a.premiumAdmin())
	outcomes := map[string]int{}
	for round := range proofRounds + gatedRounds {
		id := fmt.Sprintf("pm-pc-%d", round)
		user, order := a.paymeCreated(id)
		var perform, cancel answer
		a.together(gated(round, orderHold(order)),
			func() { perform = a.paymeCall("PerformTransaction", map[string]any{"id": id}) },
			func() { cancel = a.paymeCall("CancelTransaction", map[string]any{"id": id, "reason": 5}) })
		pe, _ := perform.body["error"].(map[string]any)
		o, grants, states := a.orderOf(order), a.grantsOf(`"userId" = $1`, user), a.txStates(order)
		switch {
		case pe == nil && result(perform)["state"] == 2.0 && result(cancel)["state"] == -2.0:
			outcomes["paid, then refunded"]++
			if states != "-2" || o.state != "cancelled" || len(grants) != 1 || grants[0].state != "revoked" || a.events(user, "refunded") != 1 {
				t.Errorf("round %d: paid then refunded, but transactions %q, order %+v, grants %+v", round, states, o, grants)
			}
		case pe != nil && pe["code"] == -31008.0 && result(cancel)["state"] == -1.0:
			outcomes["cancelled, never paid"]++
			if states != "-1" || o.state != "cancelled" || len(grants) != 0 {
				t.Errorf("round %d: cancelled before payment, but transactions %q, order %+v, grants %+v", round, states, o, grants)
			}
		default:
			t.Errorf("round %d: perform %s, cancel %s", round, perform.raw, cancel.raw)
		}
		if a.premiumNow(user) {
			t.Errorf("round %d: Premium kept after the cancellation (order %s)", round, o.state)
		}
		if n := query[int](a, `SELECT count(*)::int FROM "PaymentOrder" o JOIN "Subscription" s ON s."externalId" = o.id
			WHERE o.state = 'cancelled' AND s.state = 'active'`); n != 0 {
			t.Errorf("round %d: %d active grants of cancelled orders", round, n)
		}
	}
	t.Logf("outcomes over %d rounds: %v", proofRounds+gatedRounds, outcomes)
}

// The same Google Play purchase sent twice at once by the app: one grant,
// one purchase in the history.
func TestProofTheSameGooglePurchaseTwiceAtOnce(t *testing.T) {
	t.Parallel()
	google := storestest.NewGoogle(t)
	a := newAPI(t, apiOptions{google: google})
	a.paymentsOn(a.premiumAdmin())
	for round := range proofRounds + gatedRounds {
		m, user, account := a.storeUser()
		token := fmt.Sprintf("gp-race-%d", round)
		start, end := period(1)
		google.SetSubscription(testBundleID, token, storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", account, start, end, true))
		var first, second answer
		a.together(gated(round, userHold(user)), func() { first = a.googleSubmit(m, token) }, func() { second = a.googleSubmit(m, token) })
		for _, got := range []answer{first, second} {
			if got.status != http.StatusOK || tierOf(got) != "premium" {
				t.Errorf("round %d: the purchase answered %d %s", round, got.status, got.raw)
			}
		}
		a.storeGrantOnce(round, user, "google_play", token, end)
	}
}

// The same Google Play purchase sent at once by the account it was bought
// for and by another account: the owner gets it, the other is refused with
// PURCHASE_IN_USE and gets nothing.
func TestProofAGooglePurchaseFromTwoAccountsAtOnce(t *testing.T) {
	t.Parallel()
	google := storestest.NewGoogle(t)
	a := newAPI(t, apiOptions{google: google})
	a.paymentsOn(a.premiumAdmin())
	for round := range proofRounds {
		owner, ownerID, account := a.storeUser()
		other, otherID, _ := a.storeUser()
		token := fmt.Sprintf("gp-two-%d", round)
		start, end := period(1)
		google.SetSubscription(testBundleID, token, storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", account, start, end, true))
		var mine, theirs answer
		a.together(nil, func() { mine = a.googleSubmit(owner, token) }, func() { theirs = a.googleSubmit(other, token) })
		if mine.status != http.StatusOK || tierOf(mine) != "premium" {
			t.Errorf("round %d: the owner's purchase answered %d %s", round, mine.status, mine.raw)
		}
		if theirs.status != http.StatusConflict || theirs.body["code"] != "PURCHASE_IN_USE" {
			t.Errorf("round %d: the other account's claim answered %d %s, want 409 PURCHASE_IN_USE", round, theirs.status, theirs.raw)
		}
		a.storeGrantOnce(round, ownerID, "google_play", token, end)
		if n := len(a.grantsOf(`"userId" = $1`, otherID)); n != 0 || a.premiumNow(otherID) {
			t.Errorf("round %d: the other account has %d grants", round, n)
		}
	}
}

// The same App Store transaction sent twice at once: one grant.
func TestProofTheSameAppleTransactionTwiceAtOnce(t *testing.T) {
	t.Parallel()
	chain := storestest.NewAppleChain(t, storestest.Options{})
	a := newAPI(t, apiOptions{apple: chain})
	a.paymentsOn(a.premiumAdmin())
	for round := range proofRounds + gatedRounds {
		m, user, account := a.storeUser()
		original := strconv.Itoa(3_000_000_000 + round)
		start, end := period(1)
		jws := chain.Sign(t, storestest.Transaction(testBundleID, "Production", "uz.lookly.premium.monthly", original, account, start, end))
		var first, second answer
		a.together(gated(round, userHold(user)), func() { first = a.appleSubmit(m, jws) }, func() { second = a.appleSubmit(m, jws) })
		for _, got := range []answer{first, second} {
			if got.status != http.StatusOK || tierOf(got) != "premium" {
				t.Errorf("round %d: the transaction answered %d %s", round, got.status, got.raw)
			}
		}
		a.storeGrantOnce(round, user, "app_store", original, end)
	}
}

// The store's notification of a purchase and the app's own submission of
// it at once: one grant, one purchase in the history (Apple's SUBSCRIBED,
// Google's SUBSCRIPTION_PURCHASED).
func TestProofAStoreNotificationAndTheAppsSubmissionAtOnce(t *testing.T) {
	t.Parallel()
	google, chain := storestest.NewGoogle(t), storestest.NewAppleChain(t, storestest.Options{})
	a := newAPI(t, apiOptions{google: google, apple: chain})
	a.paymentsOn(a.premiumAdmin())
	for round := range proofRounds + gatedRounds {
		// Apple.
		m, user, account := a.storeUser()
		original := strconv.Itoa(3_100_000_000 + round)
		start, end := period(1)
		tx := storestest.Transaction(testBundleID, "Production", "uz.lookly.premium.monthly", original, account, start, end)
		jws, notice := chain.Sign(t, tx), appleNotice(t, chain, "SUBSCRIBED", "Production", 0, tx)
		var submitted answer
		var notified int
		a.together(gated(round, userHold(user)), func() { submitted = a.appleSubmit(m, jws) }, func() { notified = a.appleNotify(notice) })
		if submitted.status != http.StatusOK || tierOf(submitted) != "premium" || notified != http.StatusOK {
			t.Errorf("round %d: Apple: the app's submission %d %s, the notification %d", round, submitted.status, submitted.raw, notified)
		}
		a.storeGrantOnce(round, user, "app_store", original, end)

		// Google.
		m, user, account = a.storeUser()
		token := fmt.Sprintf("gp-notified-%d", round)
		google.SetSubscription(testBundleID, token, storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", account, start, end, true))
		a.together(gated(round, userHold(user)), func() { submitted = a.googleSubmit(m, token) }, func() { notified = a.googlePush(google, rtdn(token, 4)) })
		if submitted.status != http.StatusOK || tierOf(submitted) != "premium" || notified != http.StatusOK {
			t.Errorf("round %d: Google: the app's submission %d %s, the notification %d", round, submitted.status, submitted.raw, notified)
		}
		a.storeGrantOnce(round, user, "google_play", token, end)
		if google.Acknowledged(token) < 1 {
			t.Errorf("round %d: the purchase was never acknowledged", round)
		}
	}
}

// ============================================================
// 2. Out of order: a refund before or after the purchase.
// ============================================================

// revokedOnly checks the purchase is recorded once for the user, taken
// back, and gives no Premium.
func (a *api) revokedOnly(what, user, source, external string) {
	a.t.Helper()
	grants := a.grantsOf(`source = $1 AND "externalId" = $2`, source, external)
	if len(grants) != 1 || grants[0].user != user || grants[0].state != "revoked" || grants[0].revokedAt == nil {
		a.t.Errorf("%s: grants %+v, want one, the user's, revoked; the store's word recorded: %s; the history: %s", what, grants,
			query[string](a, `SELECT coalesce(string_agg("storeState" || ' signed ' || to_char("storeSignedAt", 'HH24:MI:SS.US'), '; '), '') FROM "Subscription" WHERE source = $1 AND "externalId" = $2`, source, external),
			query[string](a, `SELECT coalesce(string_agg(kind, ',' ORDER BY at, id), '') FROM "SubscriptionEvent" WHERE "userId" = $1`, user))
	}
	if a.premiumNow(user) {
		a.t.Errorf("%s: the user is Premium", what)
	}
}

// Google refunds a purchase (voidedPurchaseNotification, or
// SUBSCRIPTION_REVOKED) before the app sends it: the refund is recorded
// for the account the purchase names, and the app's submission, a restore,
// later notifications and Google still reporting the purchase as active
// with the same period give nothing back. After the purchase, the same
// refund ends it.
func TestProofAGoogleRefundBeforeOrAfterThePurchase(t *testing.T) {
	t.Parallel()
	google := storestest.NewGoogle(t)
	a := newAPI(t, apiOptions{google: google})
	a.paymentsOn(a.premiumAdmin())
	start, end := period(1)
	restore := func(m mobileSession, token string) answer {
		return a.do(call{path: "/api/v1/subscription/restore", mobile: true, bearer: m.accessToken, body: map[string]any{
			"platform": "android", "purchases": []any{map[string]any{"productId": "premium", "purchaseToken": token}},
		}})
	}

	// Voided before the app's submission.
	m, user, account := a.storeUser()
	google.SetSubscription(testBundleID, "gp-void-first", storestest.Subscription("SUBSCRIPTION_STATE_CANCELED", "monthly", account, start, end, false))
	if code := a.googlePush(google, voided("gp-void-first")); code != http.StatusOK {
		t.Fatalf("the refund: %d", code)
	}
	a.revokedOnly("the refund before the purchase", user, "google_play", "gp-void-first")
	got := a.googleSubmit(m, "gp-void-first")
	a.is(got, http.StatusOK, "")
	if tierOf(got) != "free" {
		t.Errorf("the app's submission after the refund: %s", got.raw)
	}
	if r := restore(m, "gp-void-first"); r.status != http.StatusOK || r.body["restored"] != 0.0 || r.body["skipped"] != 1.0 {
		t.Errorf("a restore after the refund: %d %s", r.status, r.raw)
	}
	if code := a.googlePush(google, rtdn("gp-void-first", 3)); code != http.StatusOK {
		t.Errorf("a cancellation after the refund: %d", code)
	}
	// Google reports the purchase as active again with the refunded period
	// (a stale read): still nothing.
	google.SetSubscription(testBundleID, "gp-void-first", storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", account, start, end, true))
	a.is(a.googleSubmit(m, "gp-void-first"), http.StatusOK, "")
	a.revokedOnly("the refund before the purchase, after the replays", user, "google_play", "gp-void-first")

	// SUBSCRIPTION_REVOKED (12) before the app's submission: Google ends the
	// period at the revocation.
	m, user, account = a.storeUser()
	google.SetSubscription(testBundleID, "gp-revoke-first", storestest.Subscription("SUBSCRIPTION_STATE_EXPIRED", "monthly", account, start, time.Now().Add(-time.Second), false))
	if code := a.googlePush(google, rtdn("gp-revoke-first", 12)); code != http.StatusOK {
		t.Fatalf("the revocation: %d", code)
	}
	a.revokedOnly("the revocation before the purchase", user, "google_play", "gp-revoke-first")
	if got := a.googleSubmit(m, "gp-revoke-first"); got.status != http.StatusOK || tierOf(got) != "free" {
		t.Errorf("the app's submission after the revocation: %d %s", got.status, got.raw)
	}
	a.revokedOnly("the revocation before the purchase, after the submission", user, "google_play", "gp-revoke-first")

	// After: bought, refunded, sent again.
	m, user, account = a.storeUser()
	google.SetSubscription(testBundleID, "gp-void-after", storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", account, start, end, true))
	if got := a.googleSubmit(m, "gp-void-after"); tierOf(got) != "premium" {
		t.Fatalf("the purchase: %s", got.raw)
	}
	google.SetSubscription(testBundleID, "gp-void-after", storestest.Subscription("SUBSCRIPTION_STATE_CANCELED", "monthly", account, start, end, false))
	if code := a.googlePush(google, voided("gp-void-after")); code != http.StatusOK {
		t.Fatalf("the refund: %d", code)
	}
	if got := a.googleSubmit(m, "gp-void-after"); tierOf(got) != "free" {
		t.Errorf("the purchase sent again after the refund: %s", got.raw)
	}
	a.revokedOnly("the refund after the purchase", user, "google_play", "gp-void-after")
}

// Google's refund notification and the app's submission of the same
// purchase at once: whichever is recorded first, the purchase ends
// refunded and gives no Premium.
func TestProofAGoogleRefundAndTheAppsSubmissionAtOnce(t *testing.T) {
	t.Parallel()
	google := storestest.NewGoogle(t)
	a := newAPI(t, apiOptions{google: google})
	a.paymentsOn(a.premiumAdmin())
	start, end := period(1)
	for round := range proofRounds + gatedRounds {
		m, user, account := a.storeUser()
		token := fmt.Sprintf("gp-void-race-%d", round)
		google.SetSubscription(testBundleID, token, storestest.Subscription("SUBSCRIPTION_STATE_CANCELED", "monthly", account, start, end, false))
		var submitted answer
		var pushed int
		a.together(gated(round, userHold(user)), func() { submitted = a.googleSubmit(m, token) }, func() { pushed = a.googlePush(google, voided(token)) })
		if submitted.status != http.StatusOK || pushed != http.StatusOK {
			t.Errorf("round %d: the submission %d %s, the refund %d", round, submitted.status, submitted.raw, pushed)
		}
		a.revokedOnly(fmt.Sprintf("round %d", round), user, "google_play", token)
	}
}

// Apple refunds a transaction (REFUND) before the app submits it: the
// refund is recorded for the account the transaction names, and the app's
// submission and a restore of the transaction as it was signed before the
// refund give nothing. After the purchase, the refund ends it. At once, the
// end is the same.
func TestProofAnAppleRefundBeforeOrAfterThePurchase(t *testing.T) {
	t.Parallel()
	chain := storestest.NewAppleChain(t, storestest.Options{})
	a := newAPI(t, apiOptions{apple: chain})
	a.paymentsOn(a.premiumAdmin())
	start, end := period(1)
	transactions := func(original, account string) (string, []byte) {
		tx := storestest.Transaction(testBundleID, "Production", "uz.lookly.premium.monthly", original, account, start, end)
		refunded := maps.Clone(tx)
		refunded["revocationDate"] = time.Now().UnixMilli()
		refunded["revocationReason"] = 0
		refunded["signedDate"] = time.Now().Add(time.Second).UnixMilli()
		return chain.Sign(t, tx), appleNotice(t, chain, "REFUND", "Production", 0, refunded)
	}

	// Before.
	m, user, account := a.storeUser()
	jws, refund := transactions("3200000001", account)
	if code := a.appleNotify(refund); code != http.StatusOK {
		t.Fatalf("the refund: %d", code)
	}
	a.revokedOnly("the refund before the purchase", user, "app_store", "3200000001")
	if got := a.appleSubmit(m, jws); got.status != http.StatusOK || tierOf(got) != "free" {
		t.Errorf("the app's submission after the refund: %d %s", got.status, got.raw)
	}
	restored := a.do(call{path: "/api/v1/subscription/restore", mobile: true, bearer: m.accessToken, body: map[string]any{
		"platform": "ios", "purchases": []any{map[string]any{"signedTransaction": jws}},
	}})
	if restored.status != http.StatusOK || restored.body["restored"] != 0.0 || restored.body["skipped"] != 1.0 {
		t.Errorf("a restore after the refund: %d %s", restored.status, restored.raw)
	}
	a.revokedOnly("the refund before the purchase, after the replays", user, "app_store", "3200000001")

	// After.
	m, user, account = a.storeUser()
	jws, refund = transactions("3200000002", account)
	if got := a.appleSubmit(m, jws); tierOf(got) != "premium" {
		t.Fatalf("the purchase: %s", got.raw)
	}
	if code := a.appleNotify(refund); code != http.StatusOK {
		t.Fatalf("the refund: %d", code)
	}
	if got := a.appleSubmit(m, jws); tierOf(got) != "free" {
		t.Errorf("the purchase sent again after the refund: %s", got.raw)
	}
	a.revokedOnly("the refund after the purchase", user, "app_store", "3200000002")

	// At once.
	for round := range proofRounds + gatedRounds {
		m, user, account := a.storeUser()
		original := strconv.Itoa(3_300_000_000 + round)
		jws, refund := transactions(original, account)
		var submitted answer
		var notified int
		a.together(gated(round, userHold(user)), func() { submitted = a.appleSubmit(m, jws) }, func() { notified = a.appleNotify(refund) })
		if submitted.status != http.StatusOK || notified != http.StatusOK {
			t.Errorf("round %d: the submission %d %s, the refund %d", round, submitted.status, submitted.raw, notified)
		}
		a.revokedOnly(fmt.Sprintf("round %d", round), user, "app_store", original)
	}
}

// Payme cancels a transaction, then asks to perform it: refused (-31008),
// the order stays cancelled and cannot be paid by a new transaction, no
// Premium. Click reports a failed payment, then repeats the attempt as a
// success: refused (-9), nothing given.
func TestProofAPaymentAfterItsCancellationIsRefused(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.paymentsOn(a.premiumAdmin())
	key := paymeAuth(testPaymeKey)

	user, order := a.paymeCreated("pm-cancel-first")
	cancelled := a.payme(key, "CancelTransaction", map[string]any{"id": "pm-cancel-first", "reason": 3})
	if result(cancelled)["state"] != -1.0 {
		t.Fatalf("the cancellation: %s", cancelled.raw)
	}
	paymeCode(t, a.payme(key, "PerformTransaction", map[string]any{"id": "pm-cancel-first"}), -31008)
	paymeCode(t, a.payme(key, "CreateTransaction", map[string]any{"id": "pm-cancel-next", "time": time.Now().UnixMilli(), "amount": monthlyTiyin, "account": map[string]any{"order_id": order}}), -31052)
	if r := result(a.payme(key, "CheckTransaction", map[string]any{"id": "pm-cancel-first"})); r["state"] != -1.0 || r["perform_time"] != 0.0 {
		t.Errorf("the transaction after a perform following its cancellation: %v", r)
	}
	if o, states := a.orderOf(order), a.txStates(order); o.state != "cancelled" || o.paidAt != nil || states != "-1" {
		t.Errorf("order %+v, transactions %q, want cancelled, never paid", o, states)
	}
	if n := len(a.grantsOf(`"userId" = $1`, user)); n != 0 || a.premiumNow(user) {
		t.Errorf("%d grants after a perform following the cancellation", n)
	}

	user, order, complete := a.clickPrepared("820001")
	failed := strings.Replace(complete, "error=0", "error=-5017", 1)
	if failed == complete {
		t.Fatal("the form has no error field to change")
	}
	// The signature does not cover "error": Click's protocol.
	clickError(t, a.click(clickDone, failed), -9)
	clickError(t, a.click(clickDone, complete), -9)
	if o, states := a.orderOf(order), a.txStates(order); o.state != "pending" || o.paidAt != nil || states != "-1" {
		t.Errorf("order %+v, transactions %q, want pending with the attempt cancelled", o, states)
	}
	if n := len(a.grantsOf(`"userId" = $1`, user)); n != 0 || a.premiumNow(user) {
		t.Errorf("%d grants after a success following a failed attempt", n)
	}
}

// ============================================================
// 3. Integrity: the payment and its Premium in one transaction.
// ============================================================

// failOn makes the database refuse a write: a trigger that raises an
// error. The returned function drops it.
func (a *api) failOn(table, when string) func() {
	a.t.Helper()
	a.exec(`CREATE OR REPLACE FUNCTION proof_fault() RETURNS trigger LANGUAGE plpgsql AS $$
		BEGIN RAISE EXCEPTION 'proof: the write to % is refused', TG_TABLE_NAME; END $$`)
	a.exec(`CREATE TRIGGER proof_fault ` + when + ` ON "` + table + `" FOR EACH ROW EXECUTE FUNCTION proof_fault()`)
	return func() { a.exec(`DROP TRIGGER proof_fault ON "` + table + `"`) }
}

// faults are the writes of a payment the database is made to refuse: the
// grant, its history entry, and the order marked paid (the last write of
// the payment, after the grant is written).
var faults = []struct{ name, table, when string }{
	{"the grant", "Subscription", "BEFORE INSERT"},
	{"the grant's history entry", "SubscriptionEvent", "BEFORE INSERT"},
	{"the order marked paid", "PaymentOrder", "BEFORE UPDATE OF state"},
}

// nothingPaid checks a refused payment left the order unpaid, its attempt
// as it was, and no Premium.
func (a *api) nothingPaid(what, user, order, wantStates string) {
	a.t.Helper()
	if o, states := a.orderOf(order), a.txStates(order); o.state != "pending" || o.paidAt != nil || o.subscription != nil || states != wantStates {
		a.t.Errorf("%s: order %+v, transactions %q, want pending, unpaid, transactions %q", what, o, states, wantStates)
	}
	if n := len(a.grantsOf(`"userId" = $1`, user)); n != 0 || a.events(user, "purchased") != 0 || a.premiumNow(user) {
		a.t.Errorf("%s: %d grants written by a refused payment", what, n)
	}
}

// Click's complete with one of its writes refused: Click is answered -7
// (it retries), nothing is paid or given; once the database takes the
// writes again, the retry pays once.
func TestProofAClickPaymentAndItsPremiumAreOneTransaction(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.paymentsOn(a.premiumAdmin())
	for i, f := range faults {
		user, order, complete := a.clickPrepared(strconv.Itoa(830_000 + i))
		restore := a.failOn(f.table, f.when)
		clickError(t, a.click(clickDone, complete), -7)
		a.nothingPaid("Click, "+f.name+" refused", user, order, "1")
		restore()
		clickError(t, a.click(clickDone, complete), 0)
		clickError(t, a.click(clickDone, complete), 0)
		a.paidOnce(i, user, order)
	}
}

// Payme's PerformTransaction with one of its writes refused: Payme is
// answered -32400 (it retries), nothing is paid or given; the retry pays
// once. A refund (CancelTransaction after the payment) with the order's
// cancellation refused takes nothing back; its retry takes the Premium
// back once.
func TestProofAPaymePaymentAndItsPremiumAreOneTransaction(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.paymentsOn(a.premiumAdmin())
	key := paymeAuth(testPaymeKey)
	for i, f := range faults {
		id := fmt.Sprintf("pm-fault-%d", i)
		user, order := a.paymeCreated(id)
		restore := a.failOn(f.table, f.when)
		paymeCode(t, a.payme(key, "PerformTransaction", map[string]any{"id": id}), -32400)
		a.nothingPaid("Payme, "+f.name+" refused", user, order, "1")
		restore()
		paymeCode(t, a.payme(key, "PerformTransaction", map[string]any{"id": id}), 0)
		a.paidOnce(i, user, order)
	}

	id := "pm-fault-refund"
	user, order := a.paymeCreated(id)
	paymeCode(t, a.payme(key, "PerformTransaction", map[string]any{"id": id}), 0)
	for _, f := range []struct{ name, table, when string }{
		{"the grant taken back", "Subscription", "BEFORE UPDATE OF state"},
		{"the refund's history entry", "SubscriptionEvent", "BEFORE INSERT"},
		{"the order cancelled", "PaymentOrder", "BEFORE UPDATE OF state"},
	} {
		restore := a.failOn(f.table, f.when)
		paymeCode(t, a.payme(key, "CancelTransaction", map[string]any{"id": id, "reason": 5}), -32400)
		restore()
		if o, states, grants := a.orderOf(order), a.txStates(order), a.grantsOf(`"userId" = $1`, user); o.state != "paid" || states != "2" ||
			len(grants) != 1 || grants[0].state != "active" || !a.premiumNow(user) || a.events(user, "refunded") != 0 {
			t.Errorf("a refund with %s refused: order %+v, transactions %q, grants %+v", f.name, o, states, grants)
		}
	}
	if got := a.payme(key, "CancelTransaction", map[string]any{"id": id, "reason": 5}); result(got)["state"] != -2.0 {
		t.Fatalf("the refund retried: %s", got.raw)
	}
	if o, states, grants := a.orderOf(order), a.txStates(order), a.grantsOf(`"userId" = $1`, user); o.state != "cancelled" || states != "-2" ||
		len(grants) != 1 || grants[0].state != "revoked" || a.premiumNow(user) || a.events(user, "refunded") != 1 {
		t.Errorf("after the refund retried: order %+v, transactions %q, grants %+v", o, states, grants)
	}
}

// A store purchase with its history entry refused: the app is answered
// 500 and the grant written before it is gone too (Google is not
// acknowledged); the retry records it once. A store's refund notification
// with its write refused is answered 503 (the store sends it again) and
// takes nothing back; the store's retry takes the Premium back.
func TestProofAStorePurchaseIsRecordedInOneTransaction(t *testing.T) {
	t.Parallel()
	google, chain := storestest.NewGoogle(t), storestest.NewAppleChain(t, storestest.Options{})
	a := newAPI(t, apiOptions{google: google, apple: chain})
	a.paymentsOn(a.premiumAdmin())
	start, end := period(1)

	m, user, account := a.storeUser()
	google.SetSubscription(testBundleID, "gp-fault", storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", account, start, end, true))
	restore := a.failOn("SubscriptionEvent", "BEFORE INSERT")
	a.is(a.googleSubmit(m, "gp-fault"), http.StatusInternalServerError, "INTERNAL")
	if n := len(a.grantsOf(`"userId" = $1`, user)); n != 0 || a.premiumNow(user) || google.Acknowledged("gp-fault") != 0 {
		t.Errorf("Google: a refused purchase left %d grants (acknowledged %d)", n, google.Acknowledged("gp-fault"))
	}
	restore()
	a.is(a.googleSubmit(m, "gp-fault"), http.StatusOK, "")
	a.storeGrantOnce(0, user, "google_play", "gp-fault", end)

	google.SetSubscription(testBundleID, "gp-fault", storestest.Subscription("SUBSCRIPTION_STATE_EXPIRED", "monthly", account, start, end, false))
	restore = a.failOn("SubscriptionEvent", "BEFORE INSERT")
	if code := a.googlePush(google, rtdn("gp-fault", 12)); code != http.StatusServiceUnavailable {
		t.Errorf("Google: a revocation whose write is refused: %d, want 503", code)
	}
	if !a.premiumNow(user) || a.grantsOf(`"userId" = $1`, user)[0].state != "active" {
		t.Error("Google: a refused revocation took Premium back")
	}
	restore()
	if code := a.googlePush(google, rtdn("gp-fault", 12)); code != http.StatusOK {
		t.Errorf("Google: the revocation retried: %d", code)
	}
	a.revokedOnly("Google: the revocation retried", user, "google_play", "gp-fault")

	m, user, account = a.storeUser()
	tx := storestest.Transaction(testBundleID, "Production", "uz.lookly.premium.monthly", "3400000001", account, start, end)
	jws := chain.Sign(t, tx)
	restore = a.failOn("SubscriptionEvent", "BEFORE INSERT")
	a.is(a.appleSubmit(m, jws), http.StatusInternalServerError, "INTERNAL")
	if n := len(a.grantsOf(`"userId" = $1`, user)); n != 0 || a.premiumNow(user) {
		t.Errorf("Apple: a refused purchase left %d grants", n)
	}
	restore()
	a.is(a.appleSubmit(m, jws), http.StatusOK, "")
	a.storeGrantOnce(0, user, "app_store", "3400000001", end)

	refunded := maps.Clone(tx)
	refunded["revocationDate"] = time.Now().UnixMilli()
	refunded["signedDate"] = time.Now().Add(time.Second).UnixMilli()
	notice := appleNotice(t, chain, "REFUND", "Production", 0, refunded)
	restore = a.failOn("Subscription", "BEFORE UPDATE")
	if code := a.appleNotify(notice); code != http.StatusServiceUnavailable {
		t.Errorf("Apple: a refund whose write is refused: %d, want 503", code)
	}
	if !a.premiumNow(user) {
		t.Error("Apple: a refused refund took Premium back")
	}
	restore()
	if code := a.appleNotify(notice); code != http.StatusOK {
		t.Errorf("Apple: the refund retried: %d", code)
	}
	a.revokedOnly("Apple: the refund retried", user, "app_store", "3400000001")
}

// ============================================================
// 4. Test purchases: taken from the test accounts only (ADR 0023).
// ============================================================

const proofAppleAppID = 1234567890

// storeSettings loads the stores' settings with config.Load for the
// environment, as the server does at startup, with the fakes' keys.
func storeSettings(t *testing.T, env, appleEnvironment string, google *storestest.Google, chain *storestest.AppleChain) (config.Payments, error) {
	t.Helper()
	dir := t.TempDir()
	account, err := json.Marshal(map[string]string{
		"type": "service_account", "client_email": google.ClientEmail, "private_key": google.ServiceAccountKey, "token_uri": "https://oauth2.googleapis.com/token",
	})
	if err != nil {
		t.Fatal(err)
	}
	accountFile, rootFile := filepath.Join(dir, "play.json"), filepath.Join(dir, "root.pem")
	if err := os.WriteFile(accountFile, account, 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(rootFile, chain.RootPEM(), 0o600); err != nil {
		t.Fatal(err)
	}
	sum := sha256.Sum256(chain.Root.Raw)
	c, err := config.Load(configtest.Getenv(map[string]string{
		"LOOKLY_ENV": env, "DATABASE_URL": "postgresql://lookly@localhost:5432/lookly?sslmode=disable", "AI_LLM_PROVIDER": "mock", "AI_VISION_PROVIDER": "mock", "AI_ALLOW_MOCK_IN_PRODUCTION": "1",
		"LOOKLY_GOOGLE_PLAY_SERVICE_ACCOUNT_FILE": accountFile, "LOOKLY_GOOGLE_RTDN_AUDIENCE": testRTDNAudience, "LOOKLY_GOOGLE_RTDN_SERVICE_ACCOUNT": testRTDNPusher,
		"LOOKLY_APPLE_ROOT_CA_FILE": rootFile, "LOOKLY_APPLE_ROOT_CA_SHA256": hex.EncodeToString(sum[:]),
		"LOOKLY_APPLE_ENVIRONMENT": appleEnvironment, "LOOKLY_APPLE_APP_ID": strconv.Itoa(proofAppleAppID),
	}))
	return c.Payments, err
}

func testPurchase(sub map[string]any) map[string]any {
	sub["testPurchase"] = map[string]any{}
	return sub
}

// With production's settings nobody but a test account gets Premium from a
// Google test purchase or an App Store Sandbox transaction: the account it was made
// for and every other account are refused with PURCHASE_INVALID, a restore
// skips it, the store's notification of it records nothing. The same
// purchases made for real are taken (the refusal is the test purchase's),
// and the test purchases themselves once their accounts are listed.
// A production server cannot be set to Apple's Sandbox at all.
func TestProofProductionRefusesTestPurchases(t *testing.T) {
	t.Parallel()
	google, chain := storestest.NewGoogle(t), storestest.NewAppleChain(t, storestest.Options{})
	if _, err := storeSettings(t, "production", "Sandbox", google, chain); err == nil || !strings.Contains(err.Error(), "LOOKLY_APPLE_ENVIRONMENT") {
		t.Errorf("production set to Apple's Sandbox: %v, want refused at startup", err)
	}
	settings, err := storeSettings(t, "production", "Production", google, chain)
	if err != nil {
		t.Fatal(err)
	}
	if !settings.GoogleRealPurchases || settings.AppleEnvironment != "Production" {
		t.Fatalf("production's settings: %+v", settings)
	}
	a := newAPI(t, apiOptions{env: config.Production, google: google, apple: chain, storeConfig: &settings})
	admin := a.premiumAdmin()
	a.paymentsOn(admin)
	first, firstID, firstAccount := a.storeUser()
	second, secondID, secondAccount := a.storeUser()
	third, thirdID, _ := a.storeUser()
	everyone := []mobileSession{first, second, third}
	start, end := period(1)

	google.SetSubscription(testBundleID, "gp-test", testPurchase(storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", firstAccount, start, end, true)))
	for i, m := range everyone {
		if got := a.googleSubmit(m, "gp-test"); got.status != http.StatusUnprocessableEntity || got.body["code"] != "PURCHASE_INVALID" {
			t.Errorf("account %d: a Google test purchase answered %d %s, want 422 PURCHASE_INVALID", i, got.status, got.raw)
		}
	}
	restored := a.do(call{path: "/api/v1/subscription/restore", mobile: true, bearer: first.accessToken, body: map[string]any{
		"platform": "android", "purchases": []any{map[string]any{"productId": "premium", "purchaseToken": "gp-test"}},
	}})
	if restored.status != http.StatusOK || restored.body["restored"] != 0.0 || restored.body["skipped"] != 1.0 {
		t.Errorf("a restore of a Google test purchase: %d %s", restored.status, restored.raw)
	}
	if code := a.googlePush(google, rtdn("gp-test", 4)); code != http.StatusOK {
		t.Errorf("Google's notification of a test purchase: %d", code)
	}

	sandbox := storestest.Transaction(testBundleID, "Sandbox", "uz.lookly.premium.monthly", "3500000001", secondAccount, start, end)
	for i, m := range everyone {
		if got := a.appleSubmit(m, chain.Sign(t, sandbox)); got.status != http.StatusUnprocessableEntity || got.body["code"] != "PURCHASE_INVALID" {
			t.Errorf("account %d: a Sandbox transaction answered %d %s, want 422 PURCHASE_INVALID", i, got.status, got.raw)
		}
	}
	restored = a.do(call{path: "/api/v1/subscription/restore", mobile: true, bearer: second.accessToken, body: map[string]any{
		"platform": "ios", "purchases": []any{map[string]any{"signedTransaction": chain.Sign(t, sandbox)}},
	}})
	if restored.status != http.StatusOK || restored.body["restored"] != 0.0 || restored.body["skipped"] != 1.0 {
		t.Errorf("a restore of a Sandbox transaction: %d %s", restored.status, restored.raw)
	}
	if code := a.appleNotify(appleNotice(t, chain, "SUBSCRIBED", "Sandbox", proofAppleAppID, sandbox)); code != http.StatusOK {
		t.Errorf("Apple's notification of a Sandbox transaction: %d", code)
	}

	if n := query[int](a, `SELECT count(*)::int FROM "Subscription"`); n != 0 {
		t.Fatalf("%d grants from test purchases", n)
	}
	for _, user := range []string{firstID, secondID, thirdID} {
		if a.premiumNow(user) {
			t.Errorf("%s is Premium from a test purchase", user)
		}
	}

	// The same purchases made for real are taken.
	google.SetSubscription(testBundleID, "gp-real", storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", firstAccount, start, end, true))
	if got := a.googleSubmit(first, "gp-real"); got.status != http.StatusOK || tierOf(got) != "premium" {
		t.Errorf("a real Google purchase in production: %d %s", got.status, got.raw)
	}
	bought := storestest.Transaction(testBundleID, "Production", "uz.lookly.premium.monthly", "3500000002", secondAccount, start, end)
	if got := a.appleSubmit(second, chain.Sign(t, bought)); got.status != http.StatusOK || tierOf(got) != "premium" {
		t.Errorf("a real App Store purchase in production: %d %s", got.status, got.raw)
	}

	// The test account's own test purchase is taken here too: the App
	// Store's reviewer and the owner's licence tester buy from production.
	a.testAccounts(admin, thirdID)
	thirdAccount := a.entitlement(third)["storeAccountToken"].(string)
	google.SetSubscription(testBundleID, "gp-listed", testPurchase(storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", thirdAccount, start, end, true)))
	if got := a.googleSubmit(third, "gp-listed"); got.status != http.StatusOK || tierOf(got) != "premium" {
		t.Errorf("a test account's Google test purchase in production: %d %s", got.status, got.raw)
	}
	a.is(a.googleSubmit(first, "gp-listed"), http.StatusUnprocessableEntity, "PURCHASE_INVALID")
}

// With staging's settings (Apple's Sandbox) Google's test purchases and
// Sandbox transactions are taken from the test accounts, each for the
// account it was made for only; a real App Store transaction or Google purchase is not (staging
// takes no real money; a staging server cannot be set to Apple's
// Production at all).
func TestProofStagingTakesTestPurchases(t *testing.T) {
	t.Parallel()
	google, chain := storestest.NewGoogle(t), storestest.NewAppleChain(t, storestest.Options{})
	if _, err := storeSettings(t, "staging", "Production", google, chain); err == nil || !strings.Contains(err.Error(), "LOOKLY_APPLE_ENVIRONMENT: Production takes real purchases") {
		t.Errorf("a staging server set to Production: %v, want a refusal naming LOOKLY_APPLE_ENVIRONMENT", err)
	}
	settings, err := storeSettings(t, "staging", "Sandbox", google, chain)
	if err != nil {
		t.Fatal(err)
	}
	if settings.GoogleRealPurchases || settings.AppleEnvironment != "Sandbox" {
		t.Fatalf("staging's settings: %+v", settings)
	}
	a := newAPI(t, apiOptions{env: config.Staging, google: google, apple: chain, storeConfig: &settings})
	admin := a.premiumAdmin()
	first, second, third := a.proofUser(), a.proofUser(), a.proofUser()
	thirdID := a.userID(third.email)
	a.paymentsListed(admin, a.userID(first.email), a.userID(second.email), thirdID)
	account := func(m mobileSession) string { return a.entitlement(m)["storeAccountToken"].(string) }
	firstAccount, secondAccount, thirdAccount := account(first), account(second), account(third)
	start, end := period(1)

	google.SetSubscription(testBundleID, "gp-test", testPurchase(storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", firstAccount, start, end, true)))
	a.is(a.googleSubmit(third, "gp-test"), http.StatusConflict, "PURCHASE_IN_USE")
	if got := a.googleSubmit(first, "gp-test"); got.status != http.StatusOK || tierOf(got) != "premium" {
		t.Errorf("a Google test purchase on staging: %d %s", got.status, got.raw)
	}
	sandbox := chain.Sign(t, storestest.Transaction(testBundleID, "Sandbox", "uz.lookly.premium.monthly", "3600000001", secondAccount, start, end))
	a.is(a.appleSubmit(third, sandbox), http.StatusConflict, "PURCHASE_IN_USE")
	if got := a.appleSubmit(second, sandbox); got.status != http.StatusOK || tierOf(got) != "premium" {
		t.Errorf("a Sandbox transaction on staging: %d %s", got.status, got.raw)
	}
	bought := chain.Sign(t, storestest.Transaction(testBundleID, "Production", "uz.lookly.premium.monthly", "3600000002", thirdAccount, start, end))
	a.is(a.appleSubmit(third, bought), http.StatusUnprocessableEntity, "PURCHASE_INVALID")
	// A real Google purchase neither: staging takes no real money.
	google.SetSubscription(testBundleID, "gp-real", storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", thirdAccount, start, end, true))
	a.is(a.googleSubmit(third, "gp-real"), http.StatusUnprocessableEntity, "PURCHASE_INVALID")
	if a.premiumNow(thirdID) {
		t.Error("the third account is Premium")
	}
}
