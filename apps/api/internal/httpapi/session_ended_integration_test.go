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
func (a *api) hold(path, bearer, first string) *heldRequest {
	a.t.Helper()
	body, w := io.Pipe()
	h := &heldRequest{a: a, rest: w, done: make(chan answer, 1)}
	a.t.Cleanup(func() { _ = w.Close() })
	go func() { h.done <- a.do(call{path: path, mobile: true, bearer: bearer, body: io.Reader(body)}) }()
	read := make(chan error, 1)
	go func() { _, err := io.WriteString(w, first); read <- err }()
	select {
	case err := <-read:
		if err != nil {
			a.t.Fatal(err)
		}
	case got := <-h.done:
		a.t.Fatalf("%s was answered before its body arrived: %d %s", path, got.status, got.raw)
	case <-time.After(10 * time.Second):
		a.t.Fatalf("%s: the body is not read", path)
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
			ask := a.hold(c.codePath, thief.accessToken, `{"`+c.member+`":"`+c.value)
			verify := a.hold(c.verifyPath, thief.accessToken, `{"`+c.member+`":"`+c.value+`","code":"`)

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
