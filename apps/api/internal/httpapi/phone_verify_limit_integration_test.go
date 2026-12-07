//go:build integration

// The limit on wrong codes per client address (B9 review): 30 wrong tries
// an hour per address (an IPv6 address by its /64), across sign-in and
// linking; without a trusted proxy, one shared bucket of 300.

package httpapi_test

import (
	"fmt"
	"net/http"
	"testing"
	"time"

	"lookly/internal/apierr"
)

// verifyFrom tries a sign-in code from an address (through the trusted
// proxy).
func (a *api) verifyFrom(address, phone, code string) answer {
	a.t.Helper()
	return a.do(call{path: authVerifyPath, mobile: true, headers: map[string]string{"X-Forwarded-For": address}, body: map[string]any{"phone": phone, "code": code}})
}

// confirmLinkFrom tries a link code from an address.
func (a *api) confirmLinkFrom(address, bearer, phone, code string) answer {
	a.t.Helper()
	return a.do(call{path: linkVerifyPath, mobile: true, bearer: bearer, headers: map[string]string{"X-Forwarded-For": address}, body: map[string]any{"phone": phone, "code": code}})
}

func TestWrongCodesAreLimitedPerAddress(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{trustProxy: true})
	startClock(t, a, time.Now())
	// Two addresses of one IPv6 /64 count together.
	addresses := []string{"2001:db8:1:2::a", "2001:db8:1:2::b"}
	from := func(i int) string { return addresses[i%2] }
	tries := 0

	// What is not a wrong try is not counted: a right code, and a try with
	// no code to try.
	a.is(a.askCode("+998901000000"), http.StatusOK, "")
	a.is(a.verifyFrom(from(0), "+998901000000", box.lastCode(t, "+998901000000")), http.StatusCreated, "")
	a.is(a.verifyFrom(from(1), "+998901000099", "123456"), http.StatusBadRequest, apierr.PhoneCodeExpired)

	// 20 wrong sign-in tries (4 numbers, 5 each)...
	for n := range 4 {
		phone := fmt.Sprintf("+99890100000%d", n+1)
		a.is(a.askCode(phone), http.StatusOK, "")
		code := box.lastCode(t, phone)
		for range 5 {
			got := a.verifyFrom(from(tries), phone, wrongCode(code))
			if got.status != http.StatusBadRequest {
				t.Fatalf("wrong try %d: %d %s", tries+1, got.status, got.raw)
			}
			tries++
		}
	}
	// ...and 10 wrong link tries (2 accounts, 5 each): 30 in all.
	for n := range 2 {
		m := a.mobileRegister(nil)
		phone := fmt.Sprintf("+99893100000%d", n)
		code := a.askLinkCode(box, m.accessToken, phone)
		for range 5 {
			got := a.confirmLinkFrom(from(tries), m.accessToken, phone, wrongCode(code))
			if got.status != http.StatusBadRequest {
				t.Fatalf("wrong try %d: %d %s", tries+1, got.status, got.raw)
			}
			tries++
		}
	}

	// The 31st is refused before the code is compared, on either route,
	// even with the right code; the code's tries are not used.
	const last = "+998901000009"
	a.is(a.askCode(last), http.StatusOK, "")
	code := box.lastCode(t, last)
	refused := a.verifyFrom(from(0), last, code)
	a.is(refused, http.StatusTooManyRequests, apierr.RateLimited)
	if refused.header.Get("Retry-After") != "3600" {
		t.Errorf("Retry-After %q, want 3600", refused.header.Get("Retry-After"))
	}
	m := a.mobileRegister(nil)
	linkCode := a.askLinkCode(box, m.accessToken, "+998931000009")
	a.is(a.confirmLinkFrom(from(1), m.accessToken, "+998931000009", linkCode), http.StatusTooManyRequests, apierr.RateLimited)
	if n := query[int](a, `SELECT count(*)::int FROM "PhoneCode" WHERE "attempts" > 0 AND "phone" IN ($1, '+998931000009')`, last); n != 0 {
		t.Errorf("%d refused requests used a code's tries", n)
	}

	// Another /64 is not affected; the refused codes still work there.
	a.is(a.verifyFrom("2001:db8:1:3::1", last, code), http.StatusCreated, "")
	a.is(a.confirmLinkFrom("2001:db8:1:3::1", m.accessToken, "+998931000009", linkCode), http.StatusOK, "")
}

// Without a trusted proxy no address can be trusted: every wrong try counts
// against one shared bucket, ten times the address limit (as the code
// requests' shared bucket is ten times theirs).
func TestWrongCodesWithoutATrustedProxyShareOneBucket(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	startClock(t, a, time.Now())
	for n := range 60 {
		phone := fmt.Sprintf("+9989120%05d", n)
		a.is(a.askCode(phone), http.StatusOK, "")
		code := box.lastCode(t, phone)
		for range 5 {
			// The forwarded address is not trusted: it changes nothing.
			if got := a.verifyFrom(fmt.Sprintf("10.1.%d.1", n), phone, wrongCode(code)); got.status != http.StatusBadRequest {
				t.Fatalf("number %d: %d %s", n, got.status, got.raw)
			}
		}
	}
	const last = "+998912099999"
	a.is(a.askCode(last), http.StatusOK, "")
	a.is(a.verifyFrom("10.2.0.1", last, box.lastCode(t, last)), http.StatusTooManyRequests, apierr.RateLimited)
}
