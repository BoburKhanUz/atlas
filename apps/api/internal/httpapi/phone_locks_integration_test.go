//go:build integration

// The lock order of linking a number (B9 review): the account's row before
// its link code, as an account deletion takes them (its families, the
// user's row, then the codes its cascade removes;
// docs/architecture/sessions.md).

package httpapi_test

import (
	"context"
	"net/http"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/dbtest"
)

// connectTo is a connection of its own to the test's database.
func connectTo(t *testing.T, a *api) *pgx.Conn {
	t.Helper()
	ctx := context.Background()
	conn, err := pgx.Connect(ctx, dbtest.URL(a.pool))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { conn.Close(ctx) })
	return conn
}

// waitForALockWait returns once a backend of the test's database waits
// for a lock.
func waitForALockWait(t *testing.T, observer *pgx.Conn, what string) {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for {
		var waiting int
		if err := observer.QueryRow(context.Background(), `SELECT count(*) FROM pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock'`).Scan(&waiting); err != nil {
			t.Fatal(err)
		}
		if waiting > 0 {
			return
		}
		if time.Now().After(deadline) {
			t.Fatalf("%s did not wait for a lock", what)
		}
		time.Sleep(20 * time.Millisecond)
	}
}

// askLinkCode asks for a link code for the session's account and returns
// the code sent.
func (a *api) askLinkCode(box *smsBox, bearer, phone string) string {
	a.t.Helper()
	a.is(a.do(call{path: linkCodePath, mobile: true, bearer: bearer, body: map[string]any{"phone": phone}}), http.StatusOK, "")
	return box.lastCode(a.t, phone)
}

func (a *api) confirmLink(bearer, phone, code string) answer {
	a.t.Helper()
	return a.do(call{path: linkVerifyPath, mobile: true, bearer: bearer, body: map[string]any{"phone": phone, "code": code}})
}

// A link that meets an account deletion waits for its session's family, which
// the deletion takes first, holding nothing: the deletion's cascade removes
// the code, the deletion commits, and the link is told the account is gone.
// (That the user's row comes before the code is the next test's.)
func TestALinkThatMeetsADeletionHoldsNothing(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{lockTimeout: 10 * time.Second})
	m := a.mobileRegister(nil)
	id := a.userID(m.email)
	code := a.askLinkCode(box, m.accessToken, testPhone)
	ctx := context.Background()
	deletion, observer := connectTo(t, a), connectTo(t, a)

	// The deletion holds the account's families and the user's row.
	held, err := deletion.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = held.Rollback(ctx) }()
	if _, err := held.Exec(ctx, `SELECT 1 FROM "SessionFamily" WHERE "userId" = $1 FOR UPDATE`, id); err != nil {
		t.Fatal(err)
	}
	if _, err := held.Exec(ctx, `SELECT 1 FROM "User" WHERE "id" = $1 FOR UPDATE`, id); err != nil {
		t.Fatal(err)
	}
	done := make(chan answer, 1)
	go func() { done <- a.confirmLink(m.accessToken, testPhone, code) }()
	waitForALockWait(t, observer, "the link")

	// The link code is not held while the link waits.
	if _, err := observer.Exec(ctx, `SELECT 1 FROM "PhoneCode" WHERE "userId" = $1 FOR UPDATE NOWAIT`, id); err != nil {
		t.Errorf("the link code is locked while the link waits for the deletion: %v", err)
	}
	// The deletion goes on: its cascade removes the link code.
	if _, err := held.Exec(ctx, `DELETE FROM "User" WHERE "id" = $1`, id); err != nil {
		t.Errorf("the deletion: %v", err)
	}
	if err := held.Commit(ctx); err != nil {
		t.Errorf("the deletion's commit: %v", err)
	}
	select {
	case got := <-done:
		a.is(got, http.StatusUnauthorized, apierr.Unauthorized)
	case <-time.After(15 * time.Second):
		t.Fatal("the link did not finish")
	}
	if a.userExists(id) {
		t.Error("the account was not deleted")
	}
}

// Linking changes the user's number, a unique key, so its update takes the
// user's row FOR UPDATE. Were the link to lock the row more weakly first
// (FOR NO KEY UPDATE) and strengthen it at the update, a transaction that
// holds a row referring to the user (a foreign key's FOR KEY SHARE) and
// then locks the user's row itself would deadlock with it. Taken FOR
// UPDATE from the start, the link waits without holding anything of the
// account but its session's family: the link code comes after the user's row.
func TestLinkingTakesTheUsersRowForUpdateFromTheStart(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{lockTimeout: 10 * time.Second})
	m := a.mobileRegister(nil)
	id := a.userID(m.email)
	code := a.askLinkCode(box, m.accessToken, testPhone)
	ctx := context.Background()
	other, observer := connectTo(t, a), connectTo(t, a)

	// Another transaction adds a row that refers to the user...
	held, err := other.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = held.Rollback(ctx) }()
	if _, err := held.Exec(ctx, `INSERT INTO "LegalConsent" ("id", "userId", "version", "ageConfirmed") VALUES ('consent-lock-test', $1, 'v-test', true)`, id); err != nil {
		t.Fatal(err)
	}
	done := make(chan answer, 1)
	go func() { done <- a.confirmLink(m.accessToken, testPhone, code) }()
	waitForALockWait(t, observer, "the link")
	if _, err := observer.Exec(ctx, `SELECT 1 FROM "PhoneCode" WHERE "userId" = $1 FOR UPDATE NOWAIT`, id); err != nil {
		t.Errorf("the link code is locked while the link waits for the user's row: %v", err)
	}
	// ...and then locks the user's row, as a consent or profile change does.
	if _, err := held.Exec(ctx, `SELECT 1 FROM "User" WHERE "id" = $1 FOR NO KEY UPDATE`, id); err != nil {
		t.Errorf("the other transaction's lock: %v", err)
	}
	if err := held.Commit(ctx); err != nil {
		t.Errorf("the other transaction's commit: %v", err)
	}
	select {
	case got := <-done:
		a.is(got, http.StatusOK, "")
	case <-time.After(15 * time.Second):
		t.Fatal("the link did not finish")
	}
}

// A sign-in that waits for its code longer than the session store's lock
// timeout is "busy, try again" (SESSION_BUSY), and the try is not counted.
func TestASignInThatWaitsTooLongIsBusyAndCostsNoTry(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{lockTimeout: 200 * time.Millisecond})
	a.is(a.askCode(testPhone), http.StatusOK, "")
	code := box.lastCode(t, testPhone)
	ctx := context.Background()
	other := connectTo(t, a)
	held, err := other.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = held.Rollback(ctx) }()
	if _, err := held.Exec(ctx, `SELECT 1 FROM "PhoneCode" WHERE "phone" = $1 FOR UPDATE`, testPhone); err != nil {
		t.Fatal(err)
	}
	done := make(chan answer, 1)
	go func() { done <- a.verifyCode(testPhone, wrongCode(code), true) }()
	var busy answer
	select {
	case busy = <-done:
	case <-time.After(5 * time.Second):
		_ = held.Rollback(ctx)
		<-done
		t.Fatal("the sign-in waited for the code without a lock timeout")
	}
	if err := held.Rollback(ctx); err != nil {
		t.Fatal(err)
	}
	a.is(busy, http.StatusServiceUnavailable, apierr.SessionBusy)
	if busy.header.Get("Retry-After") != "1" {
		t.Errorf("Retry-After %q", busy.header.Get("Retry-After"))
	}
	if n := query[int](a, `SELECT "attempts" FROM "PhoneCode" WHERE "phone" = $1`, testPhone); n != 0 {
		t.Errorf("%d tries counted", n)
	}
	a.is(a.verifyCode(testPhone, code, true), http.StatusCreated, "")
}

// A link that waits for the user's row longer than the session store's
// lock timeout is "busy, try again" (SESSION_BUSY), not an internal error,
// and the try is not counted.
func TestALinkThatWaitsTooLongIsBusyAndCostsNoTry(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{lockTimeout: 200 * time.Millisecond})
	m := a.mobileRegister(nil)
	id := a.userID(m.email)
	code := a.askLinkCode(box, m.accessToken, testPhone)
	ctx := context.Background()
	other := connectTo(t, a)
	held, err := other.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := held.Exec(ctx, `SELECT 1 FROM "User" WHERE "id" = $1 FOR UPDATE`, id); err != nil {
		t.Fatal(err)
	}
	busy := a.confirmLink(m.accessToken, testPhone, wrongCode(code))
	if err := held.Rollback(ctx); err != nil {
		t.Fatal(err)
	}
	a.is(busy, http.StatusServiceUnavailable, apierr.SessionBusy)
	if busy.header.Get("Retry-After") != "1" {
		t.Errorf("Retry-After %q", busy.header.Get("Retry-After"))
	}
	if n := query[int](a, `SELECT "attempts" FROM "PhoneCode" WHERE "userId" = $1`, id); n != 0 {
		t.Errorf("%d tries counted", n)
	}
	a.is(a.confirmLink(m.accessToken, testPhone, code), http.StatusOK, "")
}
