//go:build integration

// E-mail sign-in under races, and the account of an address nobody had
// confirmed (AU, docs/plan/AU-one-sign-in.md): whoever registered it may not
// be the address's owner, so the owner's first sign-in by code ends every
// other way in, also the ones in flight (docs/architecture/sessions.md).

package httpapi_test

import (
	"context"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/legal"
)

// queryHook runs a function once, right before the server sends a named
// query: a moment between two steps of a request.
type queryHook struct {
	mu   sync.Mutex
	name string
	fn   func()
}

func (h *queryHook) once(name string, fn func()) {
	h.mu.Lock()
	defer h.mu.Unlock()
	h.name, h.fn = name, fn
}

// ran fails the test when the function did not run.
func (h *queryHook) ran(t *testing.T) {
	t.Helper()
	h.mu.Lock()
	defer h.mu.Unlock()
	if h.fn != nil {
		t.Fatalf("no %s was sent: this test shows nothing", h.name)
	}
}

func (h *queryHook) TraceQueryStart(ctx context.Context, _ *pgx.Conn, data pgx.TraceQueryStartData) context.Context {
	h.mu.Lock()
	fn := h.fn
	if fn != nil && strings.HasPrefix(data.SQL, "-- name: "+h.name+" ") {
		h.fn = nil
	} else {
		fn = nil
	}
	h.mu.Unlock()
	if fn != nil {
		fn()
	}
	return ctx
}

func (h *queryHook) TraceQueryEnd(context.Context, *pgx.Conn, pgx.TraceQueryEndData) {}

// liveFamilies are the account's sessions that still work.
func (a *api) liveFamilies(id string) int {
	a.t.Helper()
	return query[int](a, `SELECT count(*)::int FROM "SessionFamily" WHERE "userId" = $1 AND "revokedAt" IS NULL`, id)
}

// onlyTheOwner checks that nothing is left of whoever had the account before
// its owner's sign-in: one live session (the owner's), no password, no
// number, a confirmed address, no link or code, and the consent step to pass
// with a birth date of their own.
func (a *api) onlyTheOwner(id string, owner answer) {
	a.t.Helper()
	a.onlyThisSession(id, owner.text("accessToken"), "")
}

// onlyThisSession is onlyTheOwner for a session made before, and an account
// that has kept the number phone ("" for none).
func (a *api) onlyThisSession(id, bearer, phone string) {
	a.t.Helper()
	if n := a.liveFamilies(id); n != 1 {
		a.t.Errorf("%d live sessions, want the owner's only", n)
	}
	a.is(a.me(call{bearer: bearer, mobile: true}), http.StatusOK, "")
	if a.passwordHash(id) != "" || !a.emailConfirmed(id) {
		a.t.Error("a password is left, or the address is not confirmed")
	}
	if got := query[string](a, `SELECT coalesce(phone, '') FROM "User" WHERE id = $1`, id); got != phone {
		a.t.Errorf("the account's number is %q, want %q", got, phone)
	}
	if n := query[int](a, `SELECT ((SELECT count(*) FROM "PasswordResetToken" WHERE "userId" = $1) + (SELECT count(*) FROM "EmailCode" WHERE "userId" = $1) + (SELECT count(*) FROM "PhoneCode" WHERE "userId" = $1))::int`, id); n != 0 {
		a.t.Errorf("%d reset links and codes are left", n)
	}
	a.atTheConsentStep(id, bearer)
}

// atTheConsentStep checks that the account must pass the consent step again:
// nothing accepted or given before counts.
func (a *api) atTheConsentStep(id, bearer string) {
	a.t.Helper()
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/profile", mobile: true, bearer: bearer}), http.StatusForbidden, apierr.ConsentRequired)
	if n := query[int](a, `SELECT count(*)::int FROM "User" WHERE id = $1 AND "birthDate" IS NULL`, id); n != 1 {
		a.t.Error("the birth date somebody else gave is left")
	}
	if n := query[int](a, `SELECT count(*)::int FROM "LegalConsent" WHERE "userId" = $1 AND "endedAt" IS NULL`, id); n != 0 {
		a.t.Errorf("%d acceptances still count", n)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "UserConsent" WHERE "userId" = $1 AND "withdrawnAt" IS NULL`, id); n != 0 {
		a.t.Errorf("%d consents are in force", n)
	}
}

func TestTheOwnersFirstSignInTakesAnUnconfirmedAccountBack(t *testing.T) {
	t.Parallel()
	a, sms := phoneAPI(t, apiOptions{})
	// Somebody registers the victim's address with a password, twice signed
	// in, links their own number, and keeps every door open.
	thief := a.mobileRegister(nil)
	victim := thief.email
	id := a.userID(victim)
	second := a.webLoginAs(victim)
	a.is(a.confirmLink(thief.accessToken, testPhone, a.askLinkCode(sms, thief.accessToken, testPhone)), http.StatusOK, "")
	a.proves(id)
	phoneCode := a.askLinkCode(sms, thief.accessToken, secondTestNumber)
	emailCode := a.emailLinkCode(thief.accessToken, "ogri@test.local")
	link, resetCode := a.resetToken(victim), a.resetCode(victim)
	a.exec(`UPDATE "User" SET name = 'Eski ism' WHERE id = $1`, id)
	family := a.familyOf(thief.refreshToken)
	for _, kind := range legal.Kinds {
		a.is(a.do(changeConsent(thief, string(kind), true)), http.StatusOK, "")
	}

	// The thief signs out nobody and loses nothing by a wrong code.
	code := a.emailCode(victim)
	a.is(a.verifyEmail(victim, wrongCode(code)), http.StatusBadRequest, apierr.EmailCodeInvalid)
	a.is(a.me(call{bearer: thief.accessToken, mobile: true}), http.StatusOK, "")

	// The owner signs in: the same account, theirs alone.
	owner := a.verifyEmail(victim, code)
	a.is(owner, http.StatusOK, "")
	if userOf(owner)["id"] != id || userOf(owner)["phone"] != nil || userOf(owner)["name"] != "Eski ism" {
		t.Errorf("the owner's answer: %s", owner.raw)
	}
	a.onlyTheOwner(id, owner)
	if r := a.revokeReason(family); r != "email_confirmed" {
		t.Errorf("the family ended for %q", r)
	}
	a.keepsTheRecords(id)
	// The owner passes the step with a birth date of their own, for the same
	// texts, and no AI consent comes back with it.
	mine := a.consented(mobileSession{accessToken: owner.text("accessToken")})
	for kind, c := range a.consentList(a.do(readConsents(mine))) {
		if c["granted"] != false {
			t.Errorf("%s is in force without the owner's word", kind)
		}
	}

	// Every door is shut.
	a.is(a.me(call{bearer: thief.accessToken, mobile: true}), http.StatusUnauthorized, apierr.Unauthorized)
	a.is(a.refreshMobile(thief.refreshToken), http.StatusUnauthorized, apierr.SessionRevoked)
	a.is(a.refreshWeb(second.rt), http.StatusUnauthorized, apierr.SessionRevoked)
	a.is(a.do(call{path: "/api/v1/auth/login", mobile: true, body: map[string]any{"email": victim, "password": password}}), http.StatusUnauthorized, apierr.Unauthorized)
	a.is(a.do(resetWith(link, newPassword)), http.StatusBadRequest, apierr.ResetTokenInvalid)
	a.is(a.resetByCode(victim, resetCode, nextPassword), http.StatusBadRequest, apierr.EmailCodeExpired)
	a.is(a.confirmLink(owner.text("accessToken"), secondTestNumber, phoneCode), http.StatusBadRequest, apierr.PhoneCodeExpired)
	a.is(a.confirmEmail(owner.text("accessToken"), "ogri@test.local", emailCode), http.StatusBadRequest, apierr.EmailCodeExpired)
	a.afterResend()
	if byPhone := a.phoneSignIn(sms, testPhone); byPhone.status != http.StatusCreated || userOf(byPhone)["id"] == id {
		t.Errorf("the thief's number: %d %s", byPhone.status, byPhone.raw)
	}

	// Once only: confirmed now, the next sign-in changes nothing, and asks
	// for no consent again.
	again := a.verifyEmail(victim, a.emailCode(victim))
	a.is(again, http.StatusOK, "")
	if n := a.liveFamilies(id); n != 2 {
		t.Errorf("%d live sessions after the second sign-in", n)
	}
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/profile", mobile: true, bearer: again.text("accessToken")}), http.StatusOK, "")
	if logs := a.logs(); strings.Contains(logs, "@test.local") || !strings.Contains(logs, "the account secured for its owner") {
		t.Errorf("the logs:\n%s", logs)
	}
}

// The thief's requests that were let in before the owner's sign-in and
// finish after it: none leaves a session, a password or a number.
func TestTheThiefsRequestsInFlightLeaveNothing(t *testing.T) {
	t.Parallel()
	for name, c := range map[string]struct {
		// query is the first statement of the request after its proof was
		// checked: the owner signs in right before it.
		query string
		// prepare readies the thief's request.
		prepare func(a *api, sms *smsBox, thief mobileSession) func() answer
		status  int
		code    apierr.Code
	}{
		"a password sign-in": {"LockPasswordForSignIn", func(a *api, _ *smsBox, thief mobileSession) func() answer {
			return func() answer {
				return a.do(call{path: "/api/v1/auth/login", mobile: true, body: map[string]any{"email": thief.email, "password": password}})
			}
		}, http.StatusUnauthorized, apierr.Unauthorized},
		"a sign-in by the linked number": {"SharePhoneForSignIn", func(a *api, sms *smsBox, thief mobileSession) func() answer {
			a.is(a.confirmLink(thief.accessToken, testPhone, a.askLinkCode(sms, thief.accessToken, testPhone)), http.StatusOK, "")
			a.afterResend()
			a.is(a.askCode(testPhone), http.StatusOK, "")
			code := sms.lastCode(a.t, testPhone)
			return func() answer { return a.verifyCode(testPhone, code, true) }
		}, http.StatusBadRequest, apierr.PhoneCodeExpired},
		"linking a number": {"FindSessionFamilyOfUser", func(a *api, sms *smsBox, thief mobileSession) func() answer {
			code := a.askLinkCode(sms, thief.accessToken, testPhone)
			return func() answer { return a.confirmLink(thief.accessToken, testPhone, code) }
		}, http.StatusUnauthorized, apierr.Unauthorized},
		"replacing the address": {"LockSessionFamiliesOfUser", func(a *api, _ *smsBox, thief mobileSession) func() answer {
			code := a.emailLinkCode(thief.accessToken, "ogri@test.local")
			return func() answer { return a.confirmEmail(thief.accessToken, "ogri@test.local", code) }
		}, http.StatusUnauthorized, apierr.Unauthorized},
		"a password change": {"FindSessionFamilyOfUser", func(a *api, _ *smsBox, thief mobileSession) func() answer {
			return func() answer {
				return a.do(call{path: passwordPath, mobile: true, bearer: thief.accessToken, body: map[string]any{"currentPassword": password, "newPassword": nextPassword}})
			}
		}, http.StatusBadRequest, apierr.ValidationError},
		"a refresh": {"LockSessionFamily", func(a *api, _ *smsBox, thief mobileSession) func() answer {
			return func() answer { return a.refreshMobile(thief.refreshToken) }
		}, http.StatusUnauthorized, apierr.SessionRevoked},
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			h := &queryHook{}
			a, sms := phoneAPI(t, apiOptions{tracer: h})
			thief := a.mobileRegister(nil)
			id := a.userID(thief.email)
			request := c.prepare(a, sms, thief)
			code := a.emailCode(thief.email)
			var owner answer
			h.once(c.query, func() { owner = a.verifyEmail(thief.email, code) })
			got := request()
			h.ran(t)
			a.is(owner, http.StatusOK, "")
			a.is(got, c.status, c.code)
			a.onlyTheOwner(id, owner)
		})
	}
}

// A registration of the address whose session is made after the owner's
// sign-in: it does not get one, and is told the address is taken.
func TestARegistrationOvertakenByTheOwnersSignInGetsNoSession(t *testing.T) {
	t.Parallel()
	h := &queryHook{}
	a := newAPI(t, apiOptions{tracer: h})
	email := a.newEmail()
	code := a.emailCode(email)
	var owner answer
	h.once("LockPasswordForSignIn", func() { owner = a.verifyEmail(email, code) })
	got := a.do(call{path: "/api/v1/auth/register", mobile: true, body: registration(email)})
	h.ran(t)
	a.is(got, http.StatusConflict, apierr.Conflict)
	a.is(owner, http.StatusOK, "")
	a.onlyTheOwner(a.userID(email), owner)
}

// A registration with a password and a sign-in by code of one address at
// once, whichever is first: one account, the owner's alone.
func TestARegistrationAndASignInAtOnceGiveOneAccount(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	for range 8 {
		email := a.newEmail()
		code := a.emailCode(email)
		var (
			wg                sync.WaitGroup
			owner, registered answer
		)
		start := make(chan struct{})
		wg.Add(2)
		go func() { defer wg.Done(); <-start; owner = a.verifyEmail(email, code) }()
		go func() {
			defer wg.Done()
			<-start
			registered = a.do(call{path: "/api/v1/auth/register", mobile: true, body: registration(email)})
		}()
		close(start)
		wg.Wait()
		if owner.status != http.StatusOK && owner.status != http.StatusCreated {
			t.Fatalf("the sign-in: %d %s", owner.status, owner.raw)
		}
		if registered.status != http.StatusCreated && registered.text("code") != string(apierr.Conflict) {
			t.Fatalf("the registration: %d %s", registered.status, registered.raw)
		}
		if n := query[int](a, `SELECT count(*)::int FROM "User" WHERE email = $1`, email); n != 1 {
			t.Fatalf("%d accounts", n)
		}
		a.onlyTheOwner(a.userID(email), owner)
	}
}

// keepsTheRecords checks that what was accepted and given before the owner
// came is still on record, ended.
func (a *api) keepsTheRecords(id string) {
	a.t.Helper()
	if n := query[int](a, `SELECT count(*)::int FROM "LegalConsent" WHERE "userId" = $1 AND "endedAt" >= "acceptedAt"`, id); n != 1 {
		a.t.Errorf("%d ended acceptances, want the record of the one", n)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "UserConsent" WHERE "userId" = $1 AND "withdrawnVia" = 'server'`, id); n != len(legal.Kinds) {
		a.t.Errorf("%d consents withdrawn, want %d", n, len(legal.Kinds))
	}
}

// inBackground runs a request and returns its answer's channel.
func inBackground(request func() answer) chan answer {
	done := make(chan answer, 1)
	go func() { done <- request() }()
	return done
}

func (a *api) finished(done chan answer) answer {
	a.t.Helper()
	select {
	case got := <-done:
		return got
	case <-time.After(15 * time.Second):
		a.t.Fatal("the request did not finish")
		return answer{}
	}
}

// begin opens a transaction of another client.
func begin(t *testing.T, a *api) pgx.Tx {
	t.Helper()
	ctx := context.Background()
	tx, err := connectTo(t, a).Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = tx.Rollback(ctx) })
	return tx
}

func execIn(t *testing.T, tx pgx.Tx, sql string, args ...any) {
	t.Helper()
	if _, err := tx.Exec(context.Background(), sql, args...); err != nil {
		t.Fatalf("%s: %v", sql, err)
	}
}

func commit(t *testing.T, tx pgx.Tx) {
	t.Helper()
	if err := tx.Commit(context.Background()); err != nil {
		t.Fatal(err)
	}
}

// The address gets an account while the sign-in makes one for it: the
// sign-in's insert meets the unique address, its whole try is run again,
// and it signs in to that account (and takes it back: it is unconfirmed).
func TestASignInThatMeetsAnAddressJustRegisteredOpensThatAccount(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{lockTimeout: 10 * time.Second})
	email := a.newEmail()
	code := a.emailCode(email)
	other := begin(t, a)
	execIn(t, other, `INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('just-made', $1, 'x', now())`, email)
	done := inBackground(func() answer { return a.verifyEmail(email, code) })
	waitForALockWait(t, connectTo(t, a), "the sign-in")
	commit(t, other)
	got := a.finished(done)
	a.is(got, http.StatusOK, "")
	if userOf(got)["id"] != "just-made" {
		t.Errorf("signed in to %s", got.raw)
	}
	a.onlyTheOwner("just-made", got)
	if n := query[int](a, `SELECT count(*)::int FROM "EmailCode"`); n != 0 {
		t.Errorf("%d codes left: the right code was not used up", n)
	}
}

// The account is deleted while the sign-in waits for its row: the address
// has none any more, and gets a new one.
func TestASignInWhoseAccountIsJustDeletedMakesANewOne(t *testing.T) {
	t.Parallel()
	for _, confirmed := range []bool{true, false} {
		t.Run("confirmed "+strconv.FormatBool(confirmed), func(t *testing.T) {
			t.Parallel()
			a := newAPI(t, apiOptions{lockTimeout: 10 * time.Second})
			email := a.newEmail()
			if confirmed {
				a.emailSignIn(email)
				a.afterResend()
			} else {
				a.is(a.do(call{path: "/api/v1/auth/register", mobile: true, body: registration(email)}), http.StatusCreated, "")
			}
			id := a.userID(email)
			code := a.emailCode(email)
			deletion := begin(t, a)
			execIn(t, deletion, `DELETE FROM "User" WHERE id = $1`, id)
			done := inBackground(func() answer { return a.verifyEmail(email, code) })
			waitForALockWait(t, connectTo(t, a), "the sign-in")
			commit(t, deletion)
			got := a.finished(done)
			a.is(got, http.StatusCreated, "")
			if userOf(got)["id"] == id {
				t.Error("signed in to the deleted account")
			}
		})
	}
}

// Another address put on the account while the sign-in waits: the code's
// address has no account any more, so nobody signs in to that one.
func TestASignInWhoseAccountJustGotAnotherAddressMakesANewOne(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{lockTimeout: 10 * time.Second})
	m := a.emailSignIn(a.newEmail())
	id := a.userID(m.email)
	a.afterResend()
	code := a.emailCode(m.email)
	replacement := begin(t, a)
	execIn(t, replacement, `UPDATE "User" SET email = 'yangi@test.local' WHERE id = $1`, id)
	done := inBackground(func() answer { return a.verifyEmail(m.email, code) })
	waitForALockWait(t, connectTo(t, a), "the sign-in")
	commit(t, replacement)
	got := a.finished(done)
	a.is(got, http.StatusCreated, "")
	if userOf(got)["id"] == id || a.liveFamilies(id) != 1 {
		t.Errorf("signed in to the account of another address: %s", got.raw)
	}
}

// A block that commits while the right code is being used: the account is
// told it is blocked, gets no session, and an unconfirmed one keeps what it
// had.
func TestABlockDuringAnEmailSignInWins(t *testing.T) {
	t.Parallel()
	for _, confirmed := range []bool{true, false} {
		t.Run("confirmed "+strconv.FormatBool(confirmed), func(t *testing.T) {
			t.Parallel()
			a := newAPI(t, apiOptions{lockTimeout: 10 * time.Second})
			m := a.mobileRegister(nil)
			id := a.userID(m.email)
			if confirmed {
				a.exec(`UPDATE "User" SET "emailVerifiedAt" = now() WHERE id = $1`, id)
			}
			families := a.liveFamilies(id)
			code := a.emailCode(m.email)
			block := begin(t, a)
			execIn(t, block, `UPDATE "User" SET "blockedAt" = now(), "blockedReason" = 'spam' WHERE id = $1`, id)
			done := inBackground(func() answer { return a.verifyEmail(m.email, code) })
			waitForALockWait(t, connectTo(t, a), "the sign-in")
			commit(t, block)
			wantBlocked(t, "the sign-in", a.finished(done))
			if a.liveFamilies(id) != families || a.passwordHash(id) == "" || a.emailConfirmed(id) != confirmed {
				t.Error("the blocked account was changed")
			}
			a.is(a.verifyEmail(m.email, code), http.StatusBadRequest, apierr.EmailCodeExpired)
		})
	}
}

// The same right code several times at once: it works once, for a new
// address and for an account.
func TestOneEmailCodeAtOnceSignsInOnce(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	registered := a.mobileRegister(nil).email
	for name, email := range map[string]string{"a new address": a.newEmail(), "an unconfirmed account": registered} {
		code := a.emailCode(email)
		const racers = 5
		answers := make(chan answer, racers)
		for range racers {
			go func() { answers <- a.verifyEmail(email, code) }()
		}
		in, used := 0, 0
		for range racers {
			switch got := <-answers; {
			case got.status == http.StatusOK || got.status == http.StatusCreated:
				in++
			case got.text("code") == string(apierr.EmailCodeExpired):
				used++
			default:
				t.Errorf("%s: %d %s", name, got.status, got.raw)
			}
		}
		id := a.userID(email)
		if in != 1 || used != racers-1 || a.liveFamilies(id) != 1 {
			t.Errorf("%s: %d signed in, %d told the code is used, %d live sessions", name, in, used, a.liveFamilies(id))
		}
	}
	if n := query[int](a, `SELECT count(*)::int FROM "User"`); n != 2 {
		t.Errorf("%d accounts", n)
	}
}

func TestParallelGuessesAtAnEmailCodeNeverGetMoreThanFiveTries(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	email := a.newEmail()
	code := a.emailCode(email)
	const guesses = 12
	answers := make(chan answer, guesses)
	for range guesses {
		go func() { answers <- a.verifyEmail(email, wrongCode(code)) }()
	}
	count := map[string]int{}
	for range guesses {
		count[(<-answers).text("code")]++
	}
	if count["EMAIL_CODE_INVALID"] != 4 || count["EMAIL_CODE_EXPIRED"] != guesses-4 {
		t.Errorf("answers %v: want 4 wrong tries counted and the rest refused", count)
	}
	a.is(a.verifyEmail(email, code), http.StatusBadRequest, apierr.EmailCodeExpired)
}

// The lock order of docs/architecture/sessions.md: the code's row, then the
// account's families, then its row. While the sign-in waits for a family
// that a refresh holds, the account's row is free, so the refresh can
// finish.
func TestTakingAnAccountBackTakesTheFamiliesBeforeTheUsersRow(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{lockTimeout: 10 * time.Second})
	thief := a.mobileRegister(nil)
	id := a.userID(thief.email)
	code := a.emailCode(thief.email)
	refresh, observer := begin(t, a), connectTo(t, a)
	execIn(t, refresh, `SELECT 1 FROM "SessionFamily" WHERE id = $1 FOR UPDATE`, a.familyOf(thief.refreshToken))
	done := inBackground(func() answer { return a.verifyEmail(thief.email, code) })
	waitForALockWait(t, observer, "the sign-in")
	if _, err := observer.Exec(context.Background(), `SELECT 1 FROM "User" WHERE id = $1 FOR UPDATE NOWAIT`, id); err != nil {
		t.Errorf("the user's row is locked while the sign-in waits for the families: %v", err)
	}
	if _, err := observer.Exec(context.Background(), `SELECT 1 FROM "EmailCode" WHERE email = $1 FOR UPDATE NOWAIT`, thief.email); err == nil {
		t.Error("the code's row is not held while the sign-in waits for the families")
	}
	commit(t, refresh)
	owner := a.finished(done)
	a.is(owner, http.StatusOK, "")
	a.onlyTheOwner(id, owner)
}

// The account's address was confirmed while the sign-in waited for its locks
// (another sign-in was first, and its owner has set a password and linked a
// number since): this one is an ordinary sign-in and takes nothing away.
func TestAnAccountConfirmedWhileTheSignInWaitedKeepsWhatItHas(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{lockTimeout: 10 * time.Second})
	m := a.mobileRegister(nil)
	id := a.userID(m.email)
	code := a.emailCode(m.email)
	first := begin(t, a)
	execIn(t, first, `UPDATE "User" SET "emailVerifiedAt" = now(), phone = $2 WHERE id = $1`, id, testPhone)
	done := inBackground(func() answer { return a.verifyEmail(m.email, code) })
	waitForALockWait(t, connectTo(t, a), "the sign-in")
	commit(t, first)
	got := a.finished(done)
	a.is(got, http.StatusOK, "")
	if userOf(got)["phone"] != testPhone || query[string](a, `SELECT coalesce(phone, '') FROM "User" WHERE id = $1`, id) != testPhone || a.passwordHash(id) == "" {
		t.Errorf("the password or the number went: %s", got.raw)
	}
	if n := a.liveFamilies(id); n != 2 {
		t.Errorf("%d live sessions, want the earlier and the new one", n)
	}
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/profile", mobile: true, bearer: got.text("accessToken")}), http.StatusOK, "")
}

// The first confirmation in the profile secures the account as the sign-in
// does. The thief registered the address and linked their number; the owner
// has the password by a reset of an earlier server, which confirmed nothing,
// and confirms the address in the profile. The owner's session stays; the thief's number opens
// the account no more. A code sent to another address says nothing about the
// registered one, so then the number stays, and everything else goes as well.
func TestTheFirstConfirmationInTheProfileSecuresTheAccount(t *testing.T) {
	t.Parallel()
	for name, another := range map[string]bool{"the account's address": false, "another address": true} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			a, sms := phoneAPI(t, apiOptions{})
			thief := a.mobileRegister(nil)
			victim := thief.email
			id := a.userID(victim)
			a.is(a.confirmLink(thief.accessToken, testPhone, a.askLinkCode(sms, thief.accessToken, testPhone)), http.StatusOK, "")
			a.afterResend()
			byPhone := a.phoneSignIn(sms, testPhone)
			a.is(byPhone, http.StatusOK, "")

			owner := a.mobileLoginAs(victim).accessToken
			a.proves(id)
			for _, kind := range legal.Kinds {
				a.is(a.do(changeConsent(mobileSession{accessToken: owner}, string(kind), true)), http.StatusOK, "")
			}
			a.askLinkCode(sms, owner, secondTestNumber)
			link := a.resetToken(victim)
			address := victim
			if another {
				address = a.newEmail()
			}
			got := a.confirmEmail(owner, address, a.emailLinkCode(owner, address))
			a.is(got, http.StatusOK, "")
			if stored := query[string](a, `SELECT email FROM "User" WHERE id = $1`, id); stored != address {
				t.Errorf("the address is %q", stored)
			}
			kept, opens := "", http.StatusCreated
			if another {
				kept, opens = testPhone, http.StatusOK
			}
			a.onlyThisSession(id, owner, kept)
			a.keepsTheRecords(id)
			a.is(a.me(call{bearer: byPhone.text("accessToken"), mobile: true}), http.StatusUnauthorized, apierr.Unauthorized)
			if r := a.revokeReason(a.familyOf(byPhone.text("refreshToken"))); r != "email_confirmed" {
				t.Errorf("the thief's session ended for %q", r)
			}
			if a.loginStatus(address, password) != http.StatusUnauthorized {
				t.Error("the password is left")
			}
			a.is(a.do(resetWith(link, nextPassword)), http.StatusBadRequest, apierr.ResetTokenInvalid)
			a.afterResend()
			if again := a.phoneSignIn(sms, testPhone); again.status != opens || (userOf(again)["id"] == id) != another {
				t.Errorf("the number that was linked before: %d %s", again.status, again.raw)
			}

			// A number of the owner's is linked, after the consent step; it
			// takes the place of one that stayed.
			a.consented(mobileSession{accessToken: owner})
			a.afterResend()
			a.is(a.confirmLink(owner, secondTestNumber, a.askLinkCode(sms, owner, secondTestNumber)), http.StatusOK, "")
			if n := query[int](a, `SELECT count(*)::int FROM "User" WHERE id = $1 AND phone = $2`, id, secondTestNumber); n != 1 {
				t.Error("the owner's number is not the account's")
			}
			if logs := a.logs(); strings.Contains(logs, "@test.local") || !strings.Contains(logs, "confirmed for the first time") {
				t.Errorf("the logs:\n%s", logs)
			}
		})
	}
}

// Somebody who knows the password signs in to an account whose address was
// never confirmed and confirms an address of their own. The owner's sessions
// end and the password goes, but the owner still gets back into the same
// account with their number.
func TestTheOwnersNumberSurvivesAnotherAddressBeingConfirmed(t *testing.T) {
	t.Parallel()
	a, sms := phoneAPI(t, apiOptions{})
	owner := a.mobileRegister(nil)
	id := a.userID(owner.email)
	a.is(a.confirmLink(owner.accessToken, testPhone, a.askLinkCode(sms, owner.accessToken, testPhone)), http.StatusOK, "")
	stranger := a.mobileLoginWith(owner.email, password)
	const theirs = "begona@test.local"
	a.is(a.askEmailLink(stranger, theirs), http.StatusForbidden, apierr.MethodProofRequired)
	a.proves(id) // whatever proved one, the number stays
	a.is(a.confirmEmail(stranger, theirs, a.emailLinkCode(stranger, theirs)), http.StatusOK, "")
	a.is(a.me(call{bearer: owner.accessToken, mobile: true}), http.StatusUnauthorized, apierr.Unauthorized)

	a.afterResend()
	back := a.phoneSignIn(sms, testPhone)
	a.is(back, http.StatusOK, "")
	if userOf(back)["id"] != id {
		t.Errorf("the owner is in another account: %s", back.raw)
	}
	// And puts their own address back, which ends the stranger's way in.
	mine := a.consented(mobileSession{accessToken: back.text("accessToken")})
	a.is(a.confirmEmail(mine.accessToken, owner.email, a.emailLinkCode(mine.accessToken, owner.email)), http.StatusOK, "")
	fresh := a.verifyEmail(theirs, a.emailCode(theirs))
	a.is(fresh, http.StatusCreated, "")
	if userOf(fresh)["id"] == id {
		t.Error("the stranger's address still opens the account")
	}
}

// A session made between the family locks and the account's row (a password
// sign-in that was first) ends with the others.
func TestASessionMadeWhileTheOwnerWaitsEndsToo(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{lockTimeout: 10 * time.Second})
	thief := a.mobileRegister(nil)
	id := a.userID(thief.email)
	code := a.emailCode(thief.email)
	// The thief's sign-in holds the row FOR SHARE and has made its family.
	signIn := begin(t, a)
	execIn(t, signIn, `SELECT 1 FROM "User" WHERE id = $1 FOR SHARE`, id)
	execIn(t, signIn, `INSERT INTO "SessionFamily" (id, "userId", "clientType", "createdAt", "absoluteExpiresAt") VALUES ('late-family', $1, 'mobile', now(), now() + interval '1 day')`, id)
	done := inBackground(func() answer { return a.verifyEmail(thief.email, code) })
	waitForALockWait(t, connectTo(t, a), "the owner's sign-in")
	commit(t, signIn)
	owner := a.finished(done)
	a.is(owner, http.StatusOK, "")
	a.onlyTheOwner(id, owner)
	if r := a.revokeReason("late-family"); r != "email_confirmed" {
		t.Errorf("the late family ended for %q", r)
	}
}

// A sign-in or a link that waits longer than the session store's lock
// timeout is "busy, try again", changes nothing and costs no try.
func TestAnEmailTryThatWaitsTooLongIsBusyAndCostsNothing(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{lockTimeout: 200 * time.Millisecond})
	thief := a.mobileRegister(nil)
	id := a.userID(thief.email)
	code := a.emailCode(thief.email)
	target := a.newEmail()
	linkCode := a.emailLinkCode(thief.accessToken, target)
	holder := begin(t, a)
	execIn(t, holder, `SELECT 1 FROM "User" WHERE id = $1 FOR UPDATE`, id)
	for name, request := range map[string]func() answer{
		"the sign-in": func() answer { return a.verifyEmail(thief.email, code) },
		"the link":    func() answer { return a.confirmEmail(thief.accessToken, target, linkCode) },
	} {
		busy := a.finished(inBackground(request))
		if busy.status != http.StatusServiceUnavailable || busy.text("code") != string(apierr.SessionBusy) || busy.header.Get("Retry-After") != "1" {
			t.Errorf("%s: %d %s", name, busy.status, busy.raw)
		}
	}
	commit(t, holder)
	if n := query[int](a, `SELECT sum(attempts)::int FROM "EmailCode"`); n != 0 {
		t.Errorf("%d tries counted", n)
	}
	a.is(a.me(call{bearer: thief.accessToken, mobile: true}), http.StatusOK, "")
	a.is(a.confirmEmail(thief.accessToken, target, linkCode), http.StatusOK, "")
}

// Two links of one address at once, and a link that meets an account just
// made for the address: the second is told another account has it.
func TestALinkThatMeetsAnAddressJustTakenIsAConflict(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{lockTimeout: 10 * time.Second})
	m := a.mobileRegister(nil)
	target := a.newEmail()
	code := a.emailLinkCode(m.accessToken, target)
	other := begin(t, a)
	execIn(t, other, `INSERT INTO "User" (id, email, "updatedAt") VALUES ('just-made', $1, now())`, target)
	done := inBackground(func() answer { return a.confirmEmail(m.accessToken, target, code) })
	waitForALockWait(t, connectTo(t, a), "the link")
	commit(t, other)
	got := a.finished(done)
	a.is(got, http.StatusConflict, apierr.Conflict)
	if got.body["error"] != msgEmailOfOther {
		t.Errorf("the refusal: %s", got.raw)
	}
	if a.userID(m.email) == "" {
		t.Error("the account's own address changed")
	}
}

// A link that meets the account's deletion waits for its session's family
// holding nothing, as linking a number does.
func TestAnAddressLinkThatMeetsADeletionHoldsNothing(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{lockTimeout: 10 * time.Second})
	m := a.mobileRegister(nil)
	id := a.userID(m.email)
	target := a.newEmail()
	code := a.emailLinkCode(m.accessToken, target)
	deletion := begin(t, a)
	execIn(t, deletion, `SELECT 1 FROM "SessionFamily" WHERE "userId" = $1 FOR UPDATE`, id)
	execIn(t, deletion, `SELECT 1 FROM "User" WHERE id = $1 FOR UPDATE`, id)
	done := inBackground(func() answer { return a.confirmEmail(m.accessToken, target, code) })
	waitForALockWait(t, connectTo(t, a), "the link")
	execIn(t, deletion, `DELETE FROM "User" WHERE id = $1`, id)
	commit(t, deletion)
	a.is(a.finished(done), http.StatusUnauthorized, apierr.Unauthorized)
}

// The link takes the account's row before its code, and FOR UPDATE from the
// start (docs/architecture/sessions.md): while another transaction holds a
// row that refers to the user, the link waits without the code, and that
// transaction can lock the user's row after all.
func TestLinkingAnAddressTakesTheUsersRowBeforeTheCode(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{lockTimeout: 10 * time.Second})
	m := a.mobileRegister(nil)
	id := a.userID(m.email)
	target := a.newEmail()
	code := a.emailLinkCode(m.accessToken, target)
	other, observer := begin(t, a), connectTo(t, a)
	execIn(t, other, `INSERT INTO "LegalConsent" ("id", "userId", "version", "ageConfirmed") VALUES ('consent-lock-test', $1, 'v-test', true)`, id)
	done := inBackground(func() answer { return a.confirmEmail(m.accessToken, target, code) })
	waitForALockWait(t, observer, "the link")
	if _, err := observer.Exec(context.Background(), `SELECT 1 FROM "EmailCode" WHERE "userId" = $1 FOR UPDATE NOWAIT`, id); err != nil {
		t.Errorf("the link code is locked while the link waits for the user's row: %v", err)
	}
	execIn(t, other, `SELECT 1 FROM "User" WHERE id = $1 FOR NO KEY UPDATE`, id)
	commit(t, other)
	a.is(a.finished(done), http.StatusOK, "")
}
