//go:build integration

// A signed-in request that passed the gate and finishes after its session
// ended (AU review): the gate reads the session before it reads the body, so
// a client can hold a request open for as long as it likes. Whatever changes
// how an account is signed in to asks again, under the locks.

package httpapi_test

import (
	"io"
	"net/http"
	"testing"
	"time"

	"lookly/internal/apierr"
	"lookly/internal/legal"
)

// heldRequest is a request the gate has let in, whose body has not arrived
// whole.
type heldRequest struct {
	a    *api
	rest *io.PipeWriter
	done chan answer
}

// hold sends the request with the first part of its body, and returns once
// the server reads the body: past the session check.
func (a *api) hold(c call, first string) *heldRequest {
	a.t.Helper()
	body, w := io.Pipe()
	c.mobile, c.body = true, io.Reader(body)
	h := &heldRequest{a: a, rest: w, done: make(chan answer, 1)}
	a.t.Cleanup(func() { _ = w.Close() })
	go func() { h.done <- a.do(c) }()
	read := make(chan error, 1)
	go func() { _, err := io.WriteString(w, first); read <- err }()
	select {
	case err := <-read:
		if err != nil {
			a.t.Fatal(err)
		}
	case got := <-h.done:
		a.t.Fatalf("%s was answered before its body arrived: %d %s", c.path, got.status, got.raw)
	case <-time.After(10 * time.Second):
		a.t.Fatalf("%s: the body is not read", c.path)
	}
	return h
}

// finish sends the rest of the body; the answer.
func (h *heldRequest) finish(rest string) answer {
	h.a.t.Helper()
	if _, err := io.WriteString(h.rest, rest); err != nil {
		h.a.t.Fatal(err)
	}
	_ = h.rest.Close()
	return h.a.finished(h.done)
}

// The thief holds both link requests open, the address's owner takes the
// account back, and the thief finishes them with a mailbox and a number of
// their own. No code is sent for the account, and a right code links nothing.
func TestALinkHeldOpenDuringTheTakeoverIsRefused(t *testing.T) {
	t.Parallel()
	const thiefsAddress = "ogri@test.local"
	for name, c := range map[string]struct {
		codePath, verifyPath, member, value string
		// code asks for a link code with the owner's session; the code sent.
		code func(a *api, sms *smsBox, bearer string) string
		rows string
	}{
		"an address": {emailLinkCodePath, emailLinkVerifyPath, "email", thiefsAddress,
			func(a *api, _ *smsBox, bearer string) string { return a.emailLinkCode(bearer, thiefsAddress) },
			`SELECT count(*)::int FROM "EmailCode" WHERE "purpose" = 'link'`},
		"a number": {linkCodePath, linkVerifyPath, "phone", testPhone,
			func(a *api, sms *smsBox, bearer string) string { return a.askLinkCode(sms, bearer, testPhone) },
			`SELECT count(*)::int FROM "PhoneCode" WHERE "purpose" = 'link'`},
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			a, sms := phoneAPI(t, apiOptions{})
			thief := a.mobileRegister(nil)
			id := a.userID(thief.email)
			code := a.emailCode(thief.email)
			ask := a.hold(call{path: c.codePath, bearer: thief.accessToken}, `{"`+c.member+`":"`+c.value)
			verify := a.hold(call{path: c.verifyPath, bearer: thief.accessToken}, `{"`+c.member+`":"`+c.value+`","code":"`)

			owner := a.verifyEmail(thief.email, code)
			a.is(owner, http.StatusOK, "")

			// The code asked for after the takeover: refused, nothing sent.
			jobs, sent := len(a.queued(signInCodeJob)), sms.count()
			a.is(ask.finish(`"}`), http.StatusUnauthorized, apierr.Unauthorized)
			if n := query[int](a, c.rows); n != 0 || len(a.queued(signInCodeJob)) != jobs || sms.count() != sent {
				t.Errorf("%d link codes, %d jobs and %d messages after the takeover", n, len(a.queued(signInCodeJob))-jobs, sms.count()-sent)
			}
			// Even with a code that is right, the ended session links nothing,
			// and costs the code no try.
			right := c.code(a, sms, a.consented(mobileSession{accessToken: owner.text("accessToken")}).accessToken)
			a.is(verify.finish(right+`"}`), http.StatusUnauthorized, apierr.Unauthorized)
			if n := query[int](a, `SELECT count(*)::int FROM "User" WHERE id = $1 AND email = $2 AND phone IS NULL`, id, thief.email); n != 1 {
				t.Error("the thief's address or number is on the account")
			}
			if n := query[int](a, c.rows); n != 1 {
				t.Errorf("%d link codes: the owner's code was used up", n)
			}
		})
	}
}

// The thief holds the consent step open and finishes it after the owner took
// the account back: the owner is still asked, and no birth date or consent of
// the thief's is on the account.
func TestAConsentStepHeldOpenDuringTheTakeoverIsRefused(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	thief := a.mobileRegister(nil)
	id := a.userID(thief.email)
	code := a.emailCode(thief.email)
	step := a.hold(call{path: "/api/v1/legal/consent", bearer: thief.accessToken},
		`{"acceptedLegalVersion":"`+legal.Version+`","ageConfirmed":true,"aiProcessingConsent":true,"crossBorderConsent":true,"birthDate":"`)
	owner := a.verifyEmail(thief.email, code)
	a.is(owner, http.StatusOK, "")
	a.is(step.finish(`1980-01-01"}`), http.StatusUnauthorized, apierr.Unauthorized)
	a.onlyTheOwner(id, owner)
}

// Once the owner has passed the step, a consent, a withdrawal and a profile
// change that the thief held open change nothing of what the owner gave.
func TestConsentsAndProfileHeldOpenDuringTheTakeoverAreRefused(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	thief := a.mobileRegister(nil)
	id := a.userID(thief.email)
	code := a.emailCode(thief.email)
	change := func(kind legal.Kind) call {
		c := changeConsent(thief, string(kind), true)
		return call{method: c.method, path: c.path, contract: c.contract, bearer: thief.accessToken}
	}
	give := a.hold(change(legal.AIProcessing), `{"acceptedLegalVersion":"`+legal.Version+`","granted":`)
	withdraw := a.hold(change(legal.CrossBorder), `{"granted":`)
	profile := a.hold(call{method: http.MethodPatch, path: "/api/v1/profile", bearer: thief.accessToken}, `{"name":"Begona","birthDate":"`)

	owner := a.verifyEmail(thief.email, code)
	a.is(owner, http.StatusOK, "")
	mine := a.consented(mobileSession{accessToken: owner.text("accessToken")})
	a.is(a.do(changeConsent(mine, string(legal.CrossBorder), true)), http.StatusOK, "")

	a.is(give.finish(`true}`), http.StatusUnauthorized, apierr.Unauthorized)
	a.is(withdraw.finish(`false}`), http.StatusUnauthorized, apierr.Unauthorized)
	a.is(profile.finish(`1980-01-01"}`), http.StatusUnauthorized, apierr.Unauthorized)
	given := a.consentList(a.do(readConsents(mine)))
	if given[string(legal.AIProcessing)]["granted"] != false || given[string(legal.CrossBorder)]["granted"] != true {
		t.Errorf("the owner's consents are %v", given)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "User" WHERE id = $1 AND "birthDate" = '2000-05-17' AND name IS DISTINCT FROM 'Begona'`, id); n != 1 {
		t.Error("the thief changed the owner's birth date or name")
	}
}

// A deletion of the thief's that was let in before the takeover and runs
// after it deletes nothing; the owner's own does.
func TestADeletionLetInBeforeTheTakeoverDeletesNothing(t *testing.T) {
	t.Parallel()
	h := &queryHook{}
	a := newAPI(t, apiOptions{tracer: h})
	thief := a.mobileRegister(nil)
	id := a.userID(thief.email)
	code := a.emailCode(thief.email)
	remove := func(bearer string) answer {
		return a.do(call{method: http.MethodDelete, path: "/api/v1/account", mobile: true, bearer: bearer})
	}
	var owner answer
	h.once("LockSessionFamiliesOfUser", func() { owner = a.verifyEmail(thief.email, code) })
	got := remove(thief.accessToken)
	h.ran(t)
	a.is(owner, http.StatusOK, "")
	a.is(got, http.StatusUnauthorized, apierr.Unauthorized)
	a.onlyTheOwner(id, owner)
	a.is(remove(owner.text("accessToken")), http.StatusOK, "")
}

// Two deletions at once: the second finds the account gone and says so
// (NOT_FOUND, which the app reads as deleted), not that the session ended.
func TestADeletionThatFindsTheAccountGoneSaysSo(t *testing.T) {
	t.Parallel()
	h := &queryHook{}
	a := newAPI(t, apiOptions{tracer: h})
	m := a.mobileRegister(nil)
	remove := func() answer {
		return a.do(call{method: http.MethodDelete, path: "/api/v1/account", mobile: true, bearer: m.accessToken})
	}
	var first answer
	h.once("LockSessionFamiliesOfUser", func() { first = remove() })
	second := remove()
	h.ran(t)
	a.is(first, http.StatusOK, "")
	a.is(second, http.StatusNotFound, apierr.NotFound)
}

// While a refresh holds the session's family, a consent, a withdrawal, the
// consent step and a profile change are "busy, try again" once the lock
// timeout passes, and change nothing; the app repeats them by itself.
func TestConsentAndProfileChangesAreBusyWhileTheSessionIsLocked(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{lockTimeout: 200 * time.Millisecond})
	m := a.mobileRegister(nil)
	id := a.userID(m.email)
	a.withdraw(m, legal.AIProcessing) // registered with both
	requests := map[string]call{
		"the consent step": {path: "/api/v1/legal/consent", mobile: true, bearer: m.accessToken,
			body: map[string]any{"acceptedLegalVersion": legal.Version, "ageConfirmed": true, "aiProcessingConsent": true}},
		"a consent":        changeConsent(m, string(legal.AIProcessing), true),
		"a withdrawal":     changeConsent(m, string(legal.CrossBorder), false),
		"a profile change": {method: http.MethodPatch, path: "/api/v1/profile", mobile: true, bearer: m.accessToken, body: map[string]any{"name": "Yangi"}},
	}
	refresh := begin(t, a)
	execIn(t, refresh, `SELECT 1 FROM "SessionFamily" WHERE id = $1 FOR UPDATE`, a.familyOf(m.refreshToken))
	for name, request := range requests {
		busy := a.do(request)
		if busy.status != http.StatusServiceUnavailable || busy.text("code") != string(apierr.SessionBusy) || busy.header.Get("Retry-After") != "1" {
			t.Errorf("%s: %d %s", name, busy.status, busy.raw)
		}
	}
	commit(t, refresh)
	given := a.consentList(a.do(readConsents(m)))
	if given[string(legal.AIProcessing)]["granted"] != false || given[string(legal.CrossBorder)]["granted"] != true ||
		query[int](a, `SELECT count(*)::int FROM "User" WHERE id = $1 AND name IS DISTINCT FROM 'Yangi'`, id) != 1 {
		t.Errorf("a busy request changed something: %v", given)
	}
	for name, request := range requests {
		if got := a.do(request); got.status != http.StatusOK {
			t.Errorf("%s once the session is free: %d %s", name, got.status, got.raw)
		}
	}
}
