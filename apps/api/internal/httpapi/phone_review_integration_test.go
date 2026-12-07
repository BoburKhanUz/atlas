//go:build integration

// Cases of phone sign-in and linking the B9 review found untested: the
// races on the unique number, parallel right codes, what a code request
// reveals, the shared limits.

package httpapi_test

import (
	"context"
	"fmt"
	"net/http"
	"strconv"
	"sync"
	"testing"
	"time"

	"lookly/internal/apierr"
)

// A number linked to another account while a sign-in was making a new
// account for it: the sign-in's insert meets the unique number, its whole
// try is run again, and it signs in to that account instead.
func TestASignInThatMeetsANumberJustLinkedOpensThatAccount(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	other := a.userID(m.email)
	a.is(a.askCode(testPhone), http.StatusOK, "")
	code := box.lastCode(t, testPhone)
	ctx := context.Background()
	linker, observer := connectTo(t, a), connectTo(t, a)

	// The link is made but not yet committed: the sign-in does not see it
	// when it looks the number up, and waits for it at its insert.
	held, err := linker.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = held.Rollback(ctx) }()
	if _, err := held.Exec(ctx, `UPDATE "User" SET "phone" = $1 WHERE "id" = $2`, testPhone, other); err != nil {
		t.Fatal(err)
	}
	done := make(chan answer, 1)
	go func() { done <- a.verifyCode(testPhone, code, true) }()
	waitForALockWait(t, observer, "the sign-in")
	if err := held.Commit(ctx); err != nil {
		t.Fatal(err)
	}
	select {
	case got := <-done:
		a.is(got, http.StatusOK, "")
		if userOf(got)["id"] != other || userOf(got)["email"] != m.email {
			t.Errorf("signed in to %s", got.raw)
		}
	case <-time.After(15 * time.Second):
		t.Fatal("the sign-in did not finish")
	}
	if n := query[int](a, `SELECT count(*)::int FROM "User" WHERE "phone" = $1`, testPhone); n != 1 {
		t.Errorf("%d accounts have the number", n)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "PhoneCode"`); n != 0 {
		t.Errorf("%d codes left: the right code was not used up", n)
	}
}

// Two links of one number at once: the one that commits second meets the
// unique number at its update and is told the number is in use.
func TestALinkThatMeetsANumberJustLinkedElsewhereIsInUse(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	other := a.mobileRegister(nil)
	code := a.askLinkCode(box, m.accessToken, testPhone)
	ctx := context.Background()
	linker, observer := connectTo(t, a), connectTo(t, a)

	held, err := linker.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = held.Rollback(ctx) }()
	if _, err := held.Exec(ctx, `UPDATE "User" SET "phone" = $1 WHERE "id" = $2`, testPhone, a.userID(other.email)); err != nil {
		t.Fatal(err)
	}
	done := make(chan answer, 1)
	go func() { done <- a.confirmLink(m.accessToken, testPhone, code) }()
	waitForALockWait(t, observer, "the link")
	if err := held.Commit(ctx); err != nil {
		t.Fatal(err)
	}
	select {
	case got := <-done:
		a.is(got, http.StatusConflict, apierr.PhoneInUse)
	case <-time.After(15 * time.Second):
		t.Fatal("the link did not finish")
	}
	if n := query[int](a, `SELECT count(*)::int FROM "User" WHERE "phone" = $1`, testPhone); n != 1 {
		t.Errorf("%d accounts have the number", n)
	}
	if query[*string](a, `SELECT "phone" FROM "User" WHERE "email" = $1`, m.email) != nil {
		t.Error("the number was linked to both accounts")
	}
}

// The right code sent many times at once makes one account and one
// session; every other request finds the code used.
func TestParallelRightCodesMakeOneAccountAndOneSession(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	a.is(a.askCode(testPhone), http.StatusOK, "")
	code := box.lastCode(t, testPhone)
	const requests = 8
	answers := make(chan answer, requests)
	var wg sync.WaitGroup
	for range requests {
		wg.Add(1)
		go func() {
			defer wg.Done()
			answers <- a.verifyCode(testPhone, code, true)
		}()
	}
	wg.Wait()
	close(answers)
	count := map[string]int{}
	for got := range answers {
		key := strconv.Itoa(got.status)
		if c, _ := got.body["code"].(string); c != "" {
			key += " " + c
		}
		count[key]++
	}
	if count["201"] != 1 || count["400 PHONE_CODE_EXPIRED"] != requests-1 {
		t.Errorf("answers %v: want one 201 and the rest PHONE_CODE_EXPIRED", count)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "User" WHERE "phone" = $1`, testPhone); n != 1 {
		t.Errorf("%d accounts", n)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "Session" s JOIN "User" u ON u.id = s."userId" WHERE u."phone" = $1`, testPhone); n != 1 {
		t.Errorf("%d sessions", n)
	}
}

// Asking for a sign-in code answers byte for byte the same, with the same
// headers (but the request id), whether the number has an account or not.
func TestASignInCodeAnswersTheSameWithAndWithoutAnAccount(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	without := a.askCode(testPhone)
	a.is(without, http.StatusOK, "")
	a.is(a.verifyCode(testPhone, box.lastCode(t, testPhone), true), http.StatusCreated, "")
	a.afterResend()
	with := a.askCode(testPhone)
	a.is(with, http.StatusOK, "")

	if string(with.raw) != string(without.raw) {
		t.Errorf("bodies differ:\nwithout: %s\nwith:    %s", without.raw, with.raw)
	}
	headers := func(got answer) http.Header {
		h := got.header.Clone()
		h.Del("X-Request-Id")
		h.Del("Date")
		return h
	}
	hw, hn := headers(with), headers(without)
	if len(hw) != len(hn) {
		t.Errorf("headers differ:\nwithout: %v\nwith:    %v", hn, hw)
	}
	for name, values := range hn {
		if fmt.Sprint(hw[name]) != fmt.Sprint(values) {
			t.Errorf("header %s: without %v, with %v", name, values, hw[name])
		}
	}
	if without.header.Get("X-Request-Id") == "" || without.header.Get("X-Request-Id") == with.header.Get("X-Request-Id") {
		t.Error("the request ids")
	}
}

// Without a trusted proxy no address can be trusted: every code request
// counts against one shared bucket of 200 a Tashkent day, whatever the
// forwarded address says.
func TestCodeRequestsWithoutATrustedProxyShareOneBucket(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	// 15:00 in Tashkent: the day ends at 19:00 UTC.
	startClock(t, a, time.Date(2026, 12, 7, 10, 0, 0, 0, time.UTC))
	ask := func(address, phone string) answer {
		return a.do(call{path: authCodePath, mobile: true, headers: map[string]string{"X-Forwarded-For": address}, body: map[string]any{"phone": phone}})
	}
	for n := range 200 {
		if got := ask(fmt.Sprintf("10.3.%d.%d", n/250, n%250+1), fmt.Sprintf("+9989130%05d", n)); got.status != http.StatusOK {
			t.Fatalf("request %d: %d %s", n+1, got.status, got.raw)
		}
	}
	full := ask("10.4.0.1", "+998913099999")
	a.is(full, http.StatusTooManyRequests, apierr.RateLimited)
	if full.body["error"] != "Bugun juda ko‘p kod so‘raldi. Ertaga qayta urinib ko‘ring." || full.header.Get("Retry-After") != strconv.Itoa(9*3600) {
		t.Errorf("the 201st: %s, Retry-After %q", full.raw, full.header.Get("Retry-After"))
	}
	if box.count() != 200 {
		t.Errorf("%d messages", box.count())
	}
}

// Sign-in and linking share the number's limits: the 60 seconds and the
// day's five.
func TestSignInAndLinkingShareTheNumbersLimits(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	link := func() answer {
		return a.do(call{path: linkCodePath, mobile: true, bearer: m.accessToken, body: map[string]any{"phone": testPhone}})
	}
	// 15:00 in Tashkent: the day ends at 19:00 UTC.
	clock := startClock(t, a, time.Date(2026, 12, 7, 10, 0, 0, 0, time.UTC))

	a.is(a.askCode(testPhone), http.StatusOK, "")
	soon := link()
	a.is(soon, http.StatusTooManyRequests, apierr.RateLimited)
	if soon.body["error"] != "Yangi kodni so‘rashdan oldin biroz kuting." || soon.header.Get("Retry-After") != "60" {
		t.Errorf("a link code within 60 s of a sign-in code: %s, Retry-After %q", soon.raw, soon.header.Get("Retry-After"))
	}
	clock.add(61 * time.Second)
	a.is(link(), http.StatusOK, "")
	clock.add(30 * time.Second)
	a.is(a.askCode(testPhone), http.StatusTooManyRequests, apierr.RateLimited)

	// The day's five, alternating: sign-in, link, sign-in, link, sign-in.
	for _, ask := range []func() answer{func() answer { return a.askCode(testPhone) }, link, func() answer { return a.askCode(testPhone) }} {
		clock.add(61 * time.Second)
		a.is(ask(), http.StatusOK, "")
	}
	clock.add(61 * time.Second)
	sixth := link()
	a.is(sixth, http.StatusTooManyRequests, apierr.RateLimited)
	untilMidnight := time.Date(2026, 12, 7, 19, 0, 0, 0, time.UTC).Sub(clock.now)
	if sixth.body["error"] != "Bugun bu raqamga yuboriladigan kodlar soni tugadi. Ertaga qayta urinib ko‘ring." ||
		sixth.header.Get("Retry-After") != strconv.Itoa(int(untilMidnight.Seconds())) {
		t.Errorf("the sixth: %s, Retry-After %q", sixth.raw, sixth.header.Get("Retry-After"))
	}
	if box.count() != 5 {
		t.Errorf("%d messages, want 5", box.count())
	}
}
