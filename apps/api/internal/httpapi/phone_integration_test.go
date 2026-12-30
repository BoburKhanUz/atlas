//go:build integration

// Sign-in with a phone number and an SMS code, and linking a number from
// the profile (B9, docs/plan/B9.md). The SMS provider is a recording fake
// at the sender interface; nothing is ever sent.

package httpapi_test

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"lookly/internal/admin"
	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/dbtest"
	"lookly/internal/sms"
)

const (
	testPhone      = "+998901234567"
	testPhoneTyped = "+998 (90) 123-45-67"
	maskedPhone    = "+99890*****67"
	authCodePath   = "/api/v1/auth/phone/code"
	authVerifyPath = "/api/v1/auth/phone/verify"
	linkCodePath   = "/api/v1/profile/phone/code"
	linkVerifyPath = "/api/v1/profile/phone/verify"
	msgFiveWrong   = "Kod 5 marta noto‘g‘ri kiritildi. Yangi kod so‘rang."
)

// smsBox records the messages instead of sending them; fail makes every
// send fail without recording it; late records every message and then
// fails (a provider that delivers but answers too late).
type smsBox struct {
	mu   sync.Mutex
	sent []sentSMS
	fail error
	late error
}

type sentSMS struct{ phone, text string }

func (b *smsBox) Send(_ context.Context, phone, text string) error {
	b.mu.Lock()
	defer b.mu.Unlock()
	if b.fail != nil {
		return b.fail
	}
	b.sent = append(b.sent, sentSMS{phone, text})
	return b.late
}

func (b *smsBox) failing(err error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.fail = err
}

func (b *smsBox) answeringLate(err error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.late = err
}

func (b *smsBox) count() int {
	b.mu.Lock()
	defer b.mu.Unlock()
	return len(b.sent)
}

var sixDigits = regexp.MustCompile(`[0-9]{6}`)

// lastCode is the code of the last message to the number.
func (b *smsBox) lastCode(t *testing.T, phone string) string {
	t.Helper()
	b.mu.Lock()
	defer b.mu.Unlock()
	for i := len(b.sent) - 1; i >= 0; i-- {
		if b.sent[i].phone == phone {
			code := sixDigits.FindString(b.sent[i].text)
			if b.sent[i].text != sms.CodeText(code) {
				t.Fatalf("the message %q is not the code text", b.sent[i].text)
			}
			return code
		}
	}
	t.Fatalf("no message to %s", phone)
	return ""
}

// phoneAPI is a server with an SMS provider and the switch on.
func phoneAPI(t *testing.T, o apiOptions) (*api, *smsBox) {
	t.Helper()
	box := &smsBox{}
	o.sms = box
	a := newAPI(t, o)
	a.switchSMS(true)
	return a, box
}

// switchSMS stores the owner's switch and has the server read it at once.
func (a *api) switchSMS(on bool) {
	a.t.Helper()
	a.exec(`INSERT INTO "AppSetting" (key, value) VALUES ($1, $2) ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value`,
		appsettings.KeyFeatureSMSSignIn, strconv.FormatBool(on))
	a.policy.Refresh(context.Background())
}

func (a *api) askCode(phone string) answer {
	a.t.Helper()
	return a.do(call{path: authCodePath, mobile: true, body: map[string]any{"phone": phone}})
}

func (a *api) verifyCode(phone, code string, mobile bool) answer {
	a.t.Helper()
	return a.do(call{path: authVerifyPath, mobile: mobile, body: map[string]any{"phone": phone, "code": code}})
}

// phoneSignIn makes (or opens) the number's account in mobile mode.
func (a *api) phoneSignIn(box *smsBox, phone string) answer {
	a.t.Helper()
	a.is(a.askCode(phone), http.StatusOK, "")
	got := a.verifyCode(phone, box.lastCode(a.t, phone), true)
	if got.status != http.StatusOK && got.status != http.StatusCreated {
		a.t.Fatalf("phone sign-in: %d %s", got.status, got.raw)
	}
	return got
}

// wrongCode is a code that is not code.
func wrongCode(code string) string {
	if code == "000000" {
		return "111111"
	}
	return "000000"
}

func userOf(got answer) map[string]any {
	u, _ := got.body["user"].(map[string]any)
	return u
}

// tick moves the database clock to a moment after the last one used.
type tick struct {
	t   *testing.T
	a   *api
	now time.Time
}

func startClock(t *testing.T, a *api, at time.Time) *tick {
	c := &tick{t: t, a: a, now: at.UTC().Truncate(time.Millisecond)}
	dbtest.SetClock(t, a.pool, c.now)
	return c
}

func (c *tick) add(d time.Duration) {
	c.now = c.now.Add(d)
	dbtest.SetClock(c.t, c.a.pool, c.now)
}

// afterResend moves the database clock past the 60 seconds a number waits
// for a new code.
func (a *api) afterResend() {
	a.t.Helper()
	now := query[time.Time](a, `SELECT atlas_now()::timestamp(3)`)
	dbtest.SetClock(a.t, a.pool, now.Add(61*time.Second))
}

func TestPhoneSignInIsOffUntilSwitchedOnAndNeedsAProvider(t *testing.T) {
	t.Parallel()
	box := &smsBox{}
	a := newAPI(t, apiOptions{sms: box})
	m := a.mobileRegister(nil)
	smsFeature := func() any {
		got := a.appAsks("android", "1.2.0", "/api/v1/app/version")
		return got.body["features"].(map[string]any)["smsSignIn"]
	}
	// allRefused: the four phone routes answer FEATURE_DISABLED.
	allRefused := func(a *api, bearer, what string) {
		t.Helper()
		for _, c := range []call{
			{path: authCodePath, mobile: true, body: map[string]any{"phone": testPhone}},
			{path: authVerifyPath, mobile: true, body: map[string]any{"phone": testPhone, "code": "123456"}},
			{path: linkCodePath, mobile: true, bearer: bearer, body: map[string]any{"phone": testPhone}},
			{path: linkVerifyPath, mobile: true, bearer: bearer, body: map[string]any{"phone": testPhone, "code": "123456"}},
		} {
			got := a.do(c)
			if got.status != http.StatusServiceUnavailable || got.body["code"] != string(apierr.FeatureDisabled) {
				t.Errorf("%s: %s %d %s", what, c.path, got.status, got.raw)
			}
		}
	}
	routes := func(what string) { t.Helper(); allRefused(a, m.accessToken, what) }

	// Off by default (owner decision): refused, and the app is told.
	routes("off by default")
	if f := smsFeature(); f != false {
		t.Errorf("the app is offered SMS sign-in by default: %v", f)
	}
	// A value that is not valid keeps it off.
	a.exec(`INSERT INTO "AppSetting" (key, value) VALUES ($1, 'yes')`, appsettings.KeyFeatureSMSSignIn)
	a.policy.Refresh(context.Background())
	routes("an invalid value")

	// A Super Admin turns it on in the panel: the app is told at once.
	token := a.signedInAdmin()
	on := featureSwitches(true, true, true, true)
	on["smsSignIn"] = true
	saved := a.putSettings(token, "features", on)
	a.is(saved, http.StatusOK, "")
	if f := saved.body["features"].(map[string]any); f["smsSignIn"] != true || f["serverSms"] != true {
		t.Errorf("the panel after turning it on: %v", f)
	}
	if f := smsFeature(); f != true {
		t.Errorf("the app is not offered SMS sign-in when on: %v", f)
	}
	a.is(a.askCode(testPhone), http.StatusOK, "")
	var smsAudits [][3]any
	for _, r := range a.settingAudits() {
		if r[0] == appsettings.KeyFeatureSMSSignIn {
			smsAudits = append(smsAudits, r)
		}
	}
	sameAudits(t, smsAudits, [][3]any{{"features.smsSignIn", "yes", "true"}})

	// Off again: refused before anything is counted or sent.
	sent := box.count()
	a.is(a.putSettings(token, "features", featureSwitches(true, true, true, true)), http.StatusOK, "")
	routes("turned off")
	if box.count() != sent {
		t.Error("a message was sent while off")
	}

	// A server without a provider: the switch alone opens nothing.
	bare := newAPI(t, apiOptions{})
	bare.switchSMS(true)
	allRefused(bare, bare.mobileRegister(nil).accessToken, "no provider")
	if f := bare.appAsks("android", "1.2.0", "/api/v1/app/version").body["features"].(map[string]any)["smsSignIn"]; f != false {
		t.Errorf("no provider: the app is offered SMS sign-in: %v", f)
	}
	if f := bare.adminSettings(bare.signedInAdmin()).body["features"].(map[string]any); f["smsSignIn"] != true || f["serverSms"] != false {
		t.Errorf("no provider: the panel shows %v", f)
	}
}

func TestPhoneSignInCreatesAnAccountThatAcceptsTheTermsFirst(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})

	// The number in the form people type it; the answer and the message
	// carry it normalised.
	asked := a.askCode(testPhoneTyped)
	a.is(asked, http.StatusOK, "")
	if asked.text("phone") != testPhone || asked.body["expiresInSeconds"] != float64(300) || asked.body["resendAfterSeconds"] != float64(60) {
		t.Errorf("the answer: %s", asked.raw)
	}
	code := box.lastCode(t, testPhone)

	// Only a keyed hash of the code is stored.
	stored := query[string](a, `SELECT "codeHash" FROM "PhoneCode" WHERE "phone" = $1 AND "purpose" = 'sign_in'`, testPhone)
	if len(stored) != 64 || strings.Contains(stored, code) {
		t.Errorf("the stored code %q", stored)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "PhoneCode" WHERE "codeHash" = $1 OR "id" = $1`, code); n != 0 {
		t.Error("the code is stored as it is")
	}

	// The right code makes the account: 201, tokens in the body.
	got := a.verifyCode(testPhoneTyped, code, true)
	a.is(got, http.StatusCreated, "")
	user := userOf(got)
	if user["email"] != nil || user["phone"] != testPhone || user["name"] != nil || got.text("accessToken") == "" || got.text("refreshToken") == "" {
		t.Errorf("the new account: %s", got.raw)
	}
	id := user["id"].(string)
	// No e-mail, no password; the profile and preferences rows exist.
	if n := query[int](a, `SELECT count(*)::int FROM "User" WHERE id = $1 AND email IS NULL AND "passwordHash" IS NULL AND phone = $2`, id, testPhone); n != 1 {
		t.Error("the user row")
	}
	if n := query[int](a, `SELECT (SELECT count(*) FROM "UserProfile" WHERE "userId" = $1) + (SELECT count(*) FROM "UserPreferences" WHERE "userId" = $1)`, id); n != 2 {
		t.Errorf("%d companion rows", n)
	}
	// The access token carries no e-mail claim.
	claims, ok := a.tokens.Verify(got.text("accessToken"), time.Now())
	if !ok || claims.Sub != id || claims.Email != "" {
		t.Errorf("the access token: %+v %v", claims, ok)
	}
	// The code works once.
	a.is(a.verifyCode(testPhone, code, true), http.StatusBadRequest, apierr.PhoneCodeExpired)

	// The consent step comes first, as after an e-mail registration.
	bearer := got.text("accessToken")
	me := a.me(call{bearer: bearer})
	a.is(me, http.StatusOK, "")
	if me.body["consentRequired"] != true || me.body["ageStatus"] != "missing" || userOf(me)["phone"] != testPhone || userOf(me)["email"] != nil {
		t.Errorf("me: %s", me.raw)
	}
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/profile", bearer: bearer}), http.StatusForbidden, apierr.ConsentRequired)
	a.is(a.do(call{path: linkCodePath, bearer: bearer, body: map[string]any{"phone": "+998911111111"}}), http.StatusForbidden, apierr.ConsentRequired)
	a.is(a.do(call{path: "/api/v1/legal/consent", mobile: true, bearer: bearer, body: map[string]any{"acceptedLegalVersion": currentConsent["acceptedLegalVersion"], "ageConfirmed": true, "birthDate": "2000-05-17"}}), http.StatusOK, "")
	profile := a.do(call{method: http.MethodGet, path: "/api/v1/profile", bearer: bearer})
	a.is(profile, http.StatusOK, "")
	if userOf(profile)["phone"] != testPhone || userOf(profile)["email"] != nil || userOf(profile)["birthDate"] != "2000-05-17" {
		t.Errorf("the profile: %s", profile.raw)
	}
	// The birth date the step took is corrected in the profile.
	patched := a.do(call{method: http.MethodPatch, path: "/api/v1/profile", bearer: bearer, body: map[string]any{"birthDate": "2000-05-18"}})
	a.is(patched, http.StatusOK, "")
	if userOf(patched)["birthDate"] != "2000-05-18" || userOf(patched)["phone"] != testPhone {
		t.Errorf("after the birth date: %s", patched.raw)
	}

	// Web mode: cookies, no tokens in the body.
	const other = "+998935550011"
	a.is(a.askCode(other), http.StatusOK, "")
	web := a.verifyCode(other, box.lastCode(t, other), false)
	a.is(web, http.StatusCreated, "")
	if web.cookies["atlas_at"] == nil || web.cookies["atlas_rt"] == nil || web.body["accessToken"] != nil || userOf(web)["phone"] != other {
		t.Errorf("web sign-in: %v %s", web.cookies, web.raw)
	}

	// The log names the number masked, never in full, and never the code.
	logs := a.logs()
	for _, secret := range []string{testPhone, "998901234567", "901234567", code} {
		if strings.Contains(logs, secret) {
			t.Errorf("the log holds %q", secret)
		}
	}
	if !strings.Contains(logs, maskedPhone) {
		t.Error("the log does not name the masked number")
	}
}

func TestPhoneSignInOpensTheNumbersAccount(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	first := a.phoneSignIn(box, testPhone)
	if first.status != http.StatusCreated {
		t.Fatalf("first: %d", first.status)
	}
	a.afterResend()
	again := a.phoneSignIn(box, testPhone)
	if again.status != http.StatusOK || userOf(again)["id"] != userOf(first)["id"] {
		t.Errorf("again: %d %s", again.status, again.raw)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "User" WHERE phone = $1`, testPhone); n != 1 {
		t.Errorf("%d accounts for the number", n)
	}
}

func TestWrongCodesAndTheFifthTry(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	a.is(a.askCode(testPhone), http.StatusOK, "")
	code := box.lastCode(t, testPhone)
	for left := 4; left >= 1; left-- {
		got := a.verifyCode(testPhone, wrongCode(code), true)
		a.is(got, http.StatusBadRequest, apierr.PhoneCodeInvalid)
		if want := "Kod noto‘g‘ri. Yana " + strconv.Itoa(left) + " marta urinib ko‘rishingiz mumkin."; got.body["error"] != want {
			t.Errorf("error %q, want %q", got.body["error"], want)
		}
	}
	fifth := a.verifyCode(testPhone, wrongCode(code), true)
	a.is(fifth, http.StatusBadRequest, apierr.PhoneCodeExpired)
	if fifth.body["error"] != msgFiveWrong {
		t.Errorf("the fifth try: %s", fifth.raw)
	}
	// The right code no longer works, and the code is gone.
	a.is(a.verifyCode(testPhone, code, true), http.StatusBadRequest, apierr.PhoneCodeExpired)
	if n := query[int](a, `SELECT count(*)::int FROM "PhoneCode"`); n != 0 {
		t.Errorf("%d codes left", n)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "User" WHERE phone = $1`, testPhone); n != 0 {
		t.Error("an account was made")
	}
}

func TestParallelGuessesNeverGetMoreThanFiveTries(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	a.is(a.askCode(testPhone), http.StatusOK, "")
	code := box.lastCode(t, testPhone)
	body, _ := json.Marshal(map[string]any{"phone": testPhone, "code": wrongCode(code)})
	const guesses = 12
	codes := make(chan string, guesses)
	var wg sync.WaitGroup
	for range guesses {
		wg.Add(1)
		go func() {
			defer wg.Done()
			r := httptest.NewRequest(http.MethodPost, "http://app.example.uz"+authVerifyPath, bytes.NewReader(body))
			r.Header.Set("X-Atlas-Client", "mobile")
			w := httptest.NewRecorder()
			a.handler.ServeHTTP(w, r)
			var got struct{ Code string }
			_ = json.Unmarshal(w.Body.Bytes(), &got)
			codes <- got.Code
		}()
	}
	wg.Wait()
	close(codes)
	count := map[string]int{}
	for c := range codes {
		count[c]++
	}
	if count["PHONE_CODE_INVALID"] != 4 || count["PHONE_CODE_EXPIRED"] != guesses-4 {
		t.Errorf("answers %v: want 4 wrong tries counted and the rest refused", count)
	}
	a.is(a.verifyCode(testPhone, code, true), http.StatusBadRequest, apierr.PhoneCodeExpired)
}

func TestExpiredUsedAndMissingCodes(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	clock := startClock(t, a, time.Now().Add(time.Minute))

	// No code asked for.
	a.is(a.verifyCode(testPhone, "123456", true), http.StatusBadRequest, apierr.PhoneCodeExpired)

	// A code is valid for 5 minutes.
	a.is(a.askCode(testPhone), http.StatusOK, "")
	code := box.lastCode(t, testPhone)
	clock.add(5*time.Minute + time.Second)
	expired := a.verifyCode(testPhone, code, true)
	a.is(expired, http.StatusBadRequest, apierr.PhoneCodeExpired)
	if expired.body["error"] != apierr.PhoneCodeExpired.Message().String() {
		t.Errorf("the message: %s", expired.raw)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "PhoneCode"`); n != 0 {
		t.Error("the expired code was kept")
	}

	// Within the 5 minutes it works, once.
	a.is(a.askCode(testPhone), http.StatusOK, "")
	code = box.lastCode(t, testPhone)
	clock.add(4*time.Minute + 59*time.Second)
	a.is(a.verifyCode(testPhone, code, true), http.StatusCreated, "")
	a.is(a.verifyCode(testPhone, code, true), http.StatusBadRequest, apierr.PhoneCodeExpired)
}

func TestANewCodeAfterSixtySecondsReplacesTheOlder(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	clock := startClock(t, a, time.Now().Add(time.Minute))
	a.is(a.askCode(testPhone), http.StatusOK, "")
	older := box.lastCode(t, testPhone)

	clock.add(30 * time.Second)
	soon := a.askCode(testPhone)
	a.is(soon, http.StatusTooManyRequests, apierr.RateLimited)
	if soon.body["error"] != "Yangi kodni so‘rashdan oldin biroz kuting." || soon.header.Get("Retry-After") != "30" {
		t.Errorf("too soon: %s, Retry-After %q", soon.raw, soon.header.Get("Retry-After"))
	}
	if box.count() != 1 {
		t.Error("a message was sent too soon")
	}

	clock.add(31 * time.Second)
	a.is(a.askCode(testPhone), http.StatusOK, "")
	newer := box.lastCode(t, testPhone)
	if older != newer {
		a.is(a.verifyCode(testPhone, older, true), http.StatusBadRequest, apierr.PhoneCodeInvalid)
	}
	a.is(a.verifyCode(testPhone, newer, true), http.StatusCreated, "")
}

func TestTheDailyLimitsPerNumberAndPerAddress(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{trustProxy: true})
	from := func(address, phone string) answer {
		return a.do(call{path: authCodePath, mobile: true, headers: map[string]string{"X-Forwarded-For": address}, body: map[string]any{"phone": phone}})
	}
	// 15:00 in Tashkent: the day ends at 19:00 UTC.
	clock := startClock(t, a, time.Date(2026, 12, 7, 10, 0, 0, 0, time.UTC))
	for i := range 5 {
		a.is(from("10.0.0.1", testPhone), http.StatusOK, "")
		if i < 4 {
			clock.add(61 * time.Second)
		}
	}
	clock.add(61 * time.Second)
	sixth := from("10.0.0.2", testPhone)
	a.is(sixth, http.StatusTooManyRequests, apierr.RateLimited)
	untilMidnight := time.Date(2026, 12, 7, 19, 0, 0, 0, time.UTC).Sub(clock.now)
	if sixth.body["error"] != "Bugun bu raqamga yuboriladigan kodlar soni tugadi. Ertaga qayta urinib ko‘ring." ||
		sixth.header.Get("Retry-After") != strconv.Itoa(int(untilMidnight.Seconds())) {
		t.Errorf("the sixth: %s, Retry-After %q (want %d)", sixth.raw, sixth.header.Get("Retry-After"), int(untilMidnight.Seconds()))
	}
	// Another number from the same address is not affected.
	a.is(from("10.0.0.1", "+998935550011"), http.StatusOK, "")

	// The address: 20 a day, whatever the numbers.
	for i := range 20 {
		a.is(from("10.9.9.9", "+9989100000"+strconv.Itoa(10+i)), http.StatusOK, "")
	}
	addressFull := from("10.9.9.9", "+998912345678")
	a.is(addressFull, http.StatusTooManyRequests, apierr.RateLimited)
	if addressFull.body["error"] != "Bugun juda ko‘p kod so‘raldi. Ertaga qayta urinib ko‘ring." {
		t.Errorf("the address's 21st: %s", addressFull.raw)
	}
	// A refused request counted nowhere: the number is still free.
	a.is(from("10.9.9.8", "+998912345678"), http.StatusOK, "")
	sent := box.count()

	// A new Tashkent day.
	clock.now = time.Date(2026, 12, 7, 19, 0, 1, 0, time.UTC)
	dbtest.SetClock(t, a.pool, clock.now)
	a.is(from("10.0.0.1", testPhone), http.StatusOK, "")
	a.is(from("10.9.9.9", "+998977777777"), http.StatusOK, "")
	if box.count() != sent+2 {
		t.Errorf("%d messages, want %d", box.count(), sent+2)
	}
}

// A send the provider definitely did not make (it refused the message, or
// was never reached) gives every limit back and leaves no code.
func TestAFailedSendCountsNothingAndLeavesNoCode(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	box.failing(fmt.Errorf("%w: %w: send answered 400", sms.ErrNotSent, sms.ErrEskizRefused))
	for range 7 {
		got := a.askCode(testPhone)
		a.is(got, http.StatusServiceUnavailable, apierr.SmsUnavailable)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "PhoneCode"`); n != 0 {
		t.Errorf("%d codes left behind", n)
	}
	box.failing(nil)
	// Neither the 60 seconds nor the day's five were used up.
	a.is(a.askCode(testPhone), http.StatusOK, "")
	logs := a.logs()
	if !strings.Contains(logs, "sms: the code could not be sent") || !strings.Contains(logs, maskedPhone) || strings.Contains(logs, testPhone) {
		t.Error("the failure's log line")
	}
}

// A send whose outcome is unknown (a timeout, a server error, a cut
// connection) may still be delivered: it answers SMS_UNAVAILABLE, but the
// code stays valid and every limit stays counted, so a slow provider does
// not make SMS free of the limits (B9 review).
func TestASendWithAnUnknownOutcomeKeepsTheCodeAndTheLimits(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	clock := startClock(t, a, time.Date(2026, 12, 7, 10, 0, 0, 0, time.UTC))
	box.answeringLate(errors.New("sms: eskiz /message/sms/send: timed out"))

	got := a.askCode(testPhone)
	a.is(got, http.StatusServiceUnavailable, apierr.SmsUnavailable)
	// The 60 seconds are counted.
	a.is(a.askCode(testPhone), http.StatusTooManyRequests, apierr.RateLimited)
	// The message did arrive: its code works.
	code := box.lastCode(t, testPhone)
	a.is(a.verifyCode(testPhone, code, true), http.StatusCreated, "")

	// The day's five are counted too: the sixth is refused, though every
	// one of them answered SMS_UNAVAILABLE.
	for range 4 {
		clock.add(61 * time.Second)
		a.is(a.askCode(testPhone), http.StatusServiceUnavailable, apierr.SmsUnavailable)
	}
	clock.add(61 * time.Second)
	sixth := a.askCode(testPhone)
	a.is(sixth, http.StatusTooManyRequests, apierr.RateLimited)
	if sixth.body["error"] != "Bugun bu raqamga yuboriladigan kodlar soni tugadi. Ertaga qayta urinib ko‘ring." {
		t.Errorf("the sixth: %s", sixth.raw)
	}
	if box.count() != 5 {
		t.Errorf("%d messages, want 5", box.count())
	}
	logs := a.logs()
	if !strings.Contains(logs, "sms: the code could not be sent") || !strings.Contains(logs, `"outcome":"unknown"`) {
		t.Error("the failure's log line")
	}
}

func TestABlockedAccountIsToldAfterTheRightCode(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	id := userOf(a.phoneSignIn(box, testPhone))["id"].(string)
	a.markBlocked(id)
	sessions := query[int](a, `SELECT count(*)::int FROM "Session"`)

	// Asking for a code says nothing about the account.
	a.afterResend()
	a.is(a.askCode(testPhone), http.StatusOK, "")
	code := box.lastCode(t, testPhone)
	a.is(a.verifyCode(testPhone, wrongCode(code), true), http.StatusBadRequest, apierr.PhoneCodeInvalid)
	wantBlocked(t, "the right code", a.verifyCode(testPhone, code, true))
	if n := query[int](a, `SELECT count(*)::int FROM "Session"`); n != sessions {
		t.Error("a session was started")
	}
}

func TestLinkingANumberFromTheProfile(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	link := func(bearer, phone string) answer {
		return a.do(call{path: linkCodePath, mobile: true, bearer: bearer, body: map[string]any{"phone": phone}})
	}
	confirm := func(bearer, phone, code string) answer {
		return a.do(call{path: linkVerifyPath, mobile: true, bearer: bearer, body: map[string]any{"phone": phone, "code": code}})
	}

	// No session.
	a.is(a.do(call{path: linkCodePath, mobile: true, body: map[string]any{"phone": testPhone}}), http.StatusUnauthorized, apierr.Unauthorized)

	sent := link(m.accessToken, testPhoneTyped)
	a.is(sent, http.StatusOK, "")
	if sent.text("phone") != testPhone {
		t.Errorf("the answer: %s", sent.raw)
	}
	code := box.lastCode(t, testPhone)
	// A code sent to one number does not link another, and is not used up.
	a.is(confirm(m.accessToken, "+998935550011", code), http.StatusBadRequest, apierr.PhoneCodeExpired)
	a.is(confirm(m.accessToken, testPhone, wrongCode(code)), http.StatusBadRequest, apierr.PhoneCodeInvalid)
	linked := confirm(m.accessToken, testPhone, code)
	a.is(linked, http.StatusOK, "")
	if linked.text("phone") != testPhone {
		t.Errorf("linked: %s", linked.raw)
	}
	profile := a.do(call{method: http.MethodGet, path: "/api/v1/profile", bearer: m.accessToken})
	if userOf(profile)["phone"] != testPhone || userOf(profile)["email"] != m.email {
		t.Errorf("the profile: %s", profile.raw)
	}
	if me := a.me(call{bearer: m.accessToken}); userOf(me)["phone"] != testPhone || userOf(me)["email"] != m.email {
		t.Errorf("me: %s", me.raw)
	}

	// Signing in by the number opens the e-mail account.
	a.afterResend()
	byPhone := a.phoneSignIn(box, testPhone)
	if byPhone.status != http.StatusOK || userOf(byPhone)["id"] != a.userID(m.email) || userOf(byPhone)["email"] != m.email {
		t.Errorf("sign-in by the linked number: %d %s", byPhone.status, byPhone.raw)
	}
	// Its own number again: refused on the field, nothing sent.
	before := box.count()
	own := link(m.accessToken, testPhone)
	a.is(own, http.StatusBadRequest, apierr.ValidationError)
	if own.body["error"] != "Bu raqam hisobingizga allaqachon ulangan." || detailPaths(own)[0] != "phone" || box.count() != before {
		t.Errorf("its own number: %s", own.raw)
	}

	// Another account: asking for a code to the taken number says nothing;
	// the right code is refused without naming the account.
	other := a.mobileRegister(nil)
	a.afterResend()
	a.is(link(other.accessToken, testPhone), http.StatusOK, "")
	taken := confirm(other.accessToken, testPhone, box.lastCode(t, testPhone))
	a.is(taken, http.StatusConflict, apierr.PhoneInUse)
	if strings.Contains(string(taken.raw), m.email) || strings.Contains(string(taken.raw), a.userID(m.email)) {
		t.Errorf("the refusal names the account: %s", taken.raw)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "User" WHERE phone = $1`, testPhone); n != 1 {
		t.Error("the number is on two accounts")
	}

	// Linking another number replaces the first; the first is free again.
	const second = "+998935550011"
	a.proves(a.userID(m.email))
	a.is(link(m.accessToken, second), http.StatusOK, "")
	a.is(confirm(m.accessToken, second, box.lastCode(t, second)), http.StatusOK, "")
	if query[string](a, `SELECT phone FROM "User" WHERE email = $1`, m.email) != second {
		t.Error("the number was not replaced")
	}
	a.afterResend()
	if fresh := a.phoneSignIn(box, testPhone); fresh.status != http.StatusCreated {
		t.Errorf("the freed number: %d %s", fresh.status, fresh.raw)
	}
}

func TestPhoneOnlyAccountsInTheAdminPanel(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	id := userOf(a.phoneSignIn(box, testPhone))["id"].(string)
	a.newAdmin(adminEmail, adminPassword)
	token, key := a.adminFirstSignIn(adminEmail, adminPassword)

	// The list and the search by the digits of the number.
	for _, search := range []string{"90 123", "+998 90 123-45-67", "901234567"} {
		list := a.adminUsers(token, url.Values{"search": {search}})
		a.is(list, http.StatusOK, "")
		users := list.body["users"].([]any)
		if len(users) != 1 {
			t.Fatalf("search %q: %s", search, list.raw)
		}
		row := users[0].(map[string]any)
		if row["id"] != id || row["email"] != nil || row["phone"] != testPhone {
			t.Errorf("search %q: %v", search, row)
		}
	}
	card := a.adminCard(token, id)
	a.is(card, http.StatusOK, "")
	if u := card.body["user"].(map[string]any); u["email"] != nil || u["phone"] != testPhone {
		t.Errorf("the card: %s", card.raw)
	}

	// Deleting it is confirmed by its number, in any usual form.
	a.adminLater(30 * time.Second)
	code := authenticatorCode(t, key, a.adminNow())
	wrong := a.adminAction(token, id, "delete", map[string]any{"email": "+998 90 123 45 68", "code": code})
	wantError(t, wrong, http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgPhoneMismatch.String())
	a.is(a.adminAction(token, id, "delete", map[string]any{"email": "90 123 45 67", "code": code}), http.StatusOK, "")
	if a.userExists(id) {
		t.Error("the account was not deleted")
	}
	rows := a.adminAudit()
	if r := rows[len(rows)-1]; r.action != admin.ActionUserDeleted || r.target != testPhone {
		t.Errorf("the audit names %q for %s", r.target, r.action)
	}
}

func TestAPhoneOnlyAccountIsNeverReachedByEmail(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	id := userOf(a.phoneSignIn(box, testPhone))["id"].(string)
	sessions := func() int {
		return query[int](a, `SELECT count(*)::int FROM "Session" WHERE "userId" = $1`, id)
	}
	before := sessions()
	// An e-mail account beside it, tried the same way: the checks below
	// see an account an e-mail does reach.
	control := a.mobileRegister(nil)
	controlID := a.userID(control.email)

	// Whatever is typed as the e-mail (nothing, the number in its forms,
	// an address made of it), neither the e-mail sign-in nor the reset
	// request reaches the account: no session, no reset job with its id.
	for _, email := range []string{"", testPhone, "998901234567", "998901234567@lookly.uz", control.email} {
		for _, pw := range []string{"", "x", password} {
			if got := a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": email, "password": pw}}); got.status == http.StatusOK && email != control.email {
				t.Errorf("e-mail %q, password %q: signed in: %s", email, pw, got.raw)
			}
		}
		a.do(forgot(email))
	}
	if sessions() != before {
		t.Error("the e-mail sign-in started a session for the phone-only account")
	}
	var toAccount, toControl int
	for _, job := range a.queued("password_reset_mail") {
		switch job {
		case `{"userId": "` + id + `"}`:
			toAccount++
		case `{"userId": "` + controlID + `"}`:
			toControl++
		}
	}
	if toAccount != 0 || toControl != 1 {
		t.Errorf("reset jobs: %d for the phone-only account, %d for the e-mail account (want 0 and 1)", toAccount, toControl)
	}

	// The reset job for the account sends nothing.
	box2 := &outbox{}
	if err := a.mailer(box2).Send(context.Background(), id, time.Now()); err != nil || len(box2.messages) != 0 {
		t.Errorf("the reset job: %v, %d messages", err, len(box2.messages))
	}
	if n := a.resetTokens(id); n != 0 {
		t.Error("a reset token was made")
	}
}

// smsDayLines are the log's lines about the day's SMS ceiling.
func (a *api) smsDayLines() []string {
	a.t.Helper()
	var out []string
	for _, line := range strings.Split(a.logs(), "\n") {
		var l struct{ Level, Msg, State string }
		if json.Unmarshal([]byte(line), &l) == nil && l.Msg == "sms.day_ceiling" {
			out = append(out, l.Level+" "+l.State)
		}
	}
	return out
}

// The whole server sends a bounded number of codes a day, whoever asks and
// for whatever: signing in, linking and the Telegram proof. Past it every
// request is told to try tomorrow, and nothing is sent or counted; the log
// says once that the day nears its end, and once that it is reached.
func TestTheServersSMSDayIsBounded(t *testing.T) {
	t.Parallel()
	w := newTGWorld(t, apiOptions{trustProxy: true, smsPerDay: 5})
	a, box := w.api, w.sms
	m := a.mobileRegister(nil)
	clock := startClock(t, a, time.Date(2026, 12, 7, 10, 0, 0, 0, time.UTC))
	from := func(i int, path, bearer string, body map[string]any) answer {
		return a.do(call{path: path, mobile: true, bearer: bearer, headers: map[string]string{"X-Forwarded-For": "10.0.0." + strconv.Itoa(i)}, body: body})
	}
	// The number has an account, so the Telegram sign-in asks for an SMS.
	a.is(from(1, authCodePath, "", map[string]any{"phone": testPhone}), http.StatusOK, "")
	a.is(from(1, authVerifyPath, "", map[string]any{"phone": testPhone, "code": box.lastCode(t, testPhone)}), http.StatusCreated, "")
	clock.add(61 * time.Second)
	at, code := w.codeFor(500, testPhone)
	w.is(w.post(tgVerify, at.with(code)), http.StatusConflict, apierr.TelegramProofRequired)

	a.is(from(2, authCodePath, "", map[string]any{"phone": "+998901110001"}), http.StatusOK, "")
	a.is(from(3, linkCodePath, m.accessToken, map[string]any{"phone": "+998901110002"}), http.StatusOK, "")
	if got := a.smsDayLines(); len(got) != 0 {
		t.Errorf("at 3 of 5: %v", got)
	}
	a.is(from(4, tgSMSCode, "", at.with("")), http.StatusOK, "")
	// A send that failed for certain is given back: the ceiling is not
	// reached by it, and the warning is not repeated.
	box.failing(sms.ErrNotSent)
	a.is(from(5, authCodePath, "", map[string]any{"phone": "+998901110003"}), http.StatusServiceUnavailable, apierr.SmsUnavailable)
	box.failing(nil)
	a.is(from(5, authCodePath, "", map[string]any{"phone": "+998901110003"}), http.StatusOK, "")

	untilMidnight := strconv.Itoa(int(time.Date(2026, 12, 7, 19, 0, 0, 0, time.UTC).Sub(clock.now).Seconds()))
	for i, c := range []struct {
		path, bearer string
		body         map[string]any
	}{
		{authCodePath, "", map[string]any{"phone": "+998901110004"}},
		{linkCodePath, m.accessToken, map[string]any{"phone": "+998901110005"}},
	} {
		got := from(6+i, c.path, c.bearer, c.body)
		a.is(got, http.StatusTooManyRequests, apierr.RateLimited)
		if got.body["error"] != "Bugun SMS orqali kod yuborib bo‘lmaydi. Ertaga qayta urinib ko‘ring." || got.header.Get("Retry-After") != untilMidnight {
			t.Errorf("past the ceiling: %s, Retry-After %q", got.raw, got.header.Get("Retry-After"))
		}
	}
	if box.count() != 5 {
		t.Errorf("%d messages, want 5", box.count())
	}
	if got := strings.Join(a.smsDayLines(), ","); got != "WARN near,WARN reached" {
		t.Errorf("the log says %q", got)
	}
	// The next Tashkent day starts its own count.
	clock.now = time.Date(2026, 12, 7, 19, 0, 1, 0, time.UTC)
	dbtest.SetClock(t, a.pool, clock.now)
	a.is(from(6, authCodePath, "", map[string]any{"phone": "+998901110004"}), http.StatusOK, "")
}

// Requests at the same moment never pass the ceiling together.
func TestTheServersSMSDayHoldsForRequestsAtOnce(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{trustProxy: true, smsPerDay: 5})
	var wg sync.WaitGroup
	for i := range 15 {
		wg.Go(func() {
			a.do(call{path: authCodePath, mobile: true, headers: map[string]string{"X-Forwarded-For": "10.0.1." + strconv.Itoa(i)}, body: map[string]any{"phone": "+9989022200" + strconv.Itoa(10+i)}})
		})
	}
	wg.Wait()
	if box.count() != 5 {
		t.Errorf("%d messages, want 5", box.count())
	}
}
