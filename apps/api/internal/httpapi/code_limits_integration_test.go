//go:build integration

package httpapi_test

import (
	"net/http"
	"strconv"
	"testing"
	"time"

	"lookly/internal/apierr"
)

// A client past its own limit that keeps asking for codes to somebody
// else's mailbox or number is refused without touching what the owner needs:
// the 60 seconds between codes and the mailbox's or number's day are never
// held by a refused request, not even for the moment until they are given
// back.
func TestARefusedClientHoldsNothingOfTheOwners(t *testing.T) {
	t.Parallel()
	const stranger, owner = "10.0.7.1", "10.0.7.2"
	const evening = "2026-12-29T15:00:00Z"
	for name, c := range map[string]struct {
		path, member, value string
		// use uses the stranger's own limit up, with ask.
		use     func(ask func(value string), next func())
		message string
	}{
		"a sign-in code, past the mailbox's ten from one client": {emailCodePath, "email", "egasi@test.local", func(ask func(string), next func()) {
			for range 10 {
				ask("egasi@test.local")
				next()
			}
		}, msgMailboxDay},
		"a sign-in code, past the client's twenty an hour": {emailCodePath, "email", "egasi@test.local", func(ask func(string), _ func()) {
			for i := range 20 {
				ask("boshqa" + strconv.Itoa(i) + "@test.local")
			}
		}, apierr.RateLimited.Message().String()},
		"a reset code, past the client's ten an hour": {resetCodePath, "email", "egasi@test.local", func(ask func(string), _ func()) {
			for i := range 10 {
				ask("boshqa" + strconv.Itoa(i) + "@test.local")
			}
		}, apierr.RateLimited.Message().String()},
		"an SMS code, past the client's twenty a day": {authCodePath, "phone", testPhone, func(ask func(string), _ func()) {
			for i := range 20 {
				ask("+9989077700" + strconv.Itoa(10+i))
			}
		}, "Bugun juda ko‘p kod so‘raldi. Ertaga qayta urinib ko‘ring."},
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			h := &queryHook{}
			a, _ := phoneAPI(t, apiOptions{trustProxy: true, tracer: h})
			at, err := time.Parse(time.RFC3339, evening)
			if err != nil {
				t.Fatal(err)
			}
			clock := startClock(t, a, at)
			ask := func(value, from string) answer {
				return a.do(call{path: c.path, mobile: true, headers: map[string]string{"X-Forwarded-For": from}, body: map[string]any{c.member: value}})
			}
			c.use(func(value string) { a.is(ask(value, stranger), http.StatusOK, "") }, func() { clock.add(61 * time.Second) })

			// The owner asks at the moment the refused request would give
			// back what it held; right after it, when it gives nothing back.
			var got answer
			asked := false
			ownerAsks := func() { got, asked = ask(c.value, owner), true }
			h.once("RefundRateLimit", ownerAsks)
			refused := ask(c.value, stranger)
			if !asked {
				h.once("", nil)
				ownerAsks()
			}
			a.is(refused, http.StatusTooManyRequests, apierr.RateLimited)
			if refused.body["error"] != c.message {
				t.Errorf("the stranger is told %q, want %q", refused.body["error"], c.message)
			}
			a.is(got, http.StatusOK, "")
		})
	}
}

// With two limits reached at once the answer is about the one that ends the
// sooner, the 60 seconds between codes: its message and its wait, not the
// day's.
func TestOfTwoLimitsReachedTheFirstIsAnswered(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{trustProxy: true})
	clock := startClock(t, a, time.Date(2026, 12, 29, 15, 0, 0, 0, time.UTC))
	const mailbox, from = "ikkita@test.local", "10.0.7.3"
	for i := range 10 {
		if i > 0 {
			clock.add(61 * time.Second)
		}
		a.is(a.askEmailCode(mailbox, from), http.StatusOK, "")
	}
	clock.add(20 * time.Second)
	both := a.askEmailCode(mailbox, from)
	a.is(both, http.StatusTooManyRequests, apierr.RateLimited)
	if wait := both.header.Get("Retry-After"); both.body["error"] != msgResendSoon || wait != "40" {
		t.Errorf("both reached: %q after %s, want %q after 40", both.body["error"], wait, msgResendSoon)
	}
	clock.add(41 * time.Second)
	day := a.askEmailCode(mailbox, from)
	a.is(day, http.StatusTooManyRequests, apierr.RateLimited)
	if day.body["error"] != msgMailboxDay {
		t.Errorf("the day reached: %q, want %q", day.body["error"], msgMailboxDay)
	}
}
