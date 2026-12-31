//go:build integration

package httpapi_test

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"lookly/internal/accounts"
	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/dbtest"
	"lookly/internal/i18n"
	"lookly/internal/ratelimit"
	"lookly/internal/session"
)

// The e-mail codes and the password change (B9, docs/plan/B9-email.md).
// A code is made by the job that mails it: the tests run the worker's side
// (CodeMailer) for the queued job and read the code from the mail, never
// from storage.

const (
	registerCodePath = "/api/v1/auth/register/code"
	resetCodePath    = "/api/v1/auth/password/code"
	resetByCodePath  = "/api/v1/auth/password/reset-code"
	passwordPath     = "/api/v1/profile/password"
	nextPassword     = "yangi-parol-99"

	msgWrongCode4   = "Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin."
	msgResendSoon   = "Yangi kodni so‘rashdan oldin biroz kuting."
	msgMailboxDay   = "Bugun bu emailga yuboriladigan kodlar soni tugadi. Ertaga qayta urinib ko‘ring."
	msgCodeMissing  = "Emailga yuborilgan kodni kiriting."
	msgWrongCurrent = "Hozirgi parol noto‘g‘ri."
	msgNoPassword   = "Bu hisobda parol o‘rnatilmagan."
)

var (
	mailedCode    = regexp.MustCompile(`: ([0-9]{6})\n`)
	errSendFailed = errors.New("smtp: 421 try later")
)

// mobileLoginAs signs the account in once more, in mobile mode: a session
// family of its own.
func (a *api) mobileLoginAs(email string) mobileSession {
	a.t.Helper()
	got := a.do(call{path: "/api/v1/auth/login", mobile: true, body: map[string]any{"email": email, "password": password}})
	a.is(got, http.StatusOK, "")
	return mobileSession{email: email, accessToken: got.text("accessToken"), refreshToken: got.text("refreshToken"), answer: got}
}

// emailAPI is a server with the owner's e-mail code switch on.
func emailAPI(t *testing.T, o apiOptions) *api {
	t.Helper()
	a := newAPI(t, o)
	a.switchEmailCode(true)
	return a
}

// switchEmailCode stores the owner's switch and has the server read it at once.
func (a *api) switchEmailCode(on bool) {
	a.t.Helper()
	a.exec(`INSERT INTO "AppSetting" (key, value) VALUES ($1, $2) ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value`,
		appsettings.KeyFeatureEmailCode, strconv.FormatBool(on))
	a.policy.Refresh(context.Background())
}

// codeMailer is the worker's side of a code request, sending into box,
// with the server's code key.
func (a *api) codeMailer(box *outbox) *accounts.CodeMailer {
	return accounts.NewCodeMailer(a.pool, box, []byte("http-test-secret-http-test-secret-http"), a.workerLog())
}

func (a *api) workerLog() *slog.Logger {
	return slog.New(slog.NewJSONHandler(lockedWriter{a.logMu, a.log}, nil))
}

// lastJob is the arguments of the newest queued job of kind.
func (a *api) lastJob(kind string) map[string]string {
	a.t.Helper()
	jobs := a.queued(kind)
	if len(jobs) == 0 {
		a.t.Fatalf("no %s job queued", kind)
	}
	var args map[string]string
	if err := json.Unmarshal([]byte(jobs[len(jobs)-1]), &args); err != nil {
		a.t.Fatalf("job arguments %s: %v", jobs[len(jobs)-1], err)
	}
	return args
}

// codeOf is the code in the one message box holds, sent to email.
func codeOf(t *testing.T, box *outbox, email, subject string) string {
	t.Helper()
	if len(box.messages) != 1 || box.messages[0].To != email || box.messages[0].Subject != subject {
		t.Fatalf("messages %+v", box.messages)
	}
	m := mailedCode.FindStringSubmatch(box.messages[0].Text)
	if m == nil {
		t.Fatalf("no code in %q", box.messages[0].Text)
	}
	return m[1]
}

// registerCode asks for a registration code for email and runs its job;
// the code mailed.
func (a *api) registerCode(email string) string {
	a.t.Helper()
	a.is(a.askRegisterCode(email, ""), http.StatusOK, "")
	box := &outbox{}
	if err := a.codeMailer(box).SendRegisterCode(context.Background(), a.lastJob("register_code_mail")["codeId"], i18n.Uzbek, time.Now()); err != nil {
		a.t.Fatal(err)
	}
	return codeOf(a.t, box, email, "Lookly: tasdiqlash kodi")
}

func (a *api) askRegisterCode(email, from string) answer {
	a.t.Helper()
	c := call{path: registerCodePath, mobile: true, body: map[string]any{"email": email}}
	if from != "" {
		c.headers = map[string]string{"X-Forwarded-For": from}
	}
	return a.do(c)
}

// resetCode asks for a reset code for email and runs its job; the code
// mailed.
func (a *api) resetCode(email string) string {
	a.t.Helper()
	a.is(a.do(call{path: resetCodePath, mobile: true, body: map[string]any{"email": email}}), http.StatusOK, "")
	box := &outbox{}
	if err := a.codeMailer(box).SendResetCode(context.Background(), a.lastJob("password_reset_code_mail")["userId"], time.Now()); err != nil {
		a.t.Fatal(err)
	}
	return codeOf(a.t, box, email, "Lookly: parolni tiklash kodi")
}

func (a *api) registerWithCode(email, code string) answer {
	a.t.Helper()
	body := registration(email)
	body["emailCode"] = code
	return a.do(call{path: "/api/v1/auth/register", mobile: true, body: body})
}

func (a *api) resetByCode(email, code, password string) answer {
	a.t.Helper()
	return a.do(call{path: resetByCodePath, mobile: true, body: map[string]any{"email": email, "code": code, "password": password}})
}

// refusedOnly checks a VALIDATION_ERROR naming one member with message.
func refusedOnly(t *testing.T, got answer, member, message string) {
	t.Helper()
	details, _ := got.body["details"].([]any)
	if got.status != http.StatusBadRequest || got.body["code"] != "VALIDATION_ERROR" || len(details) != 1 {
		t.Fatalf("%d %s, want 400 VALIDATION_ERROR on %s", got.status, got.raw, member)
	}
	d, _ := details[0].(map[string]any)
	if d["path"] != member || d["message"] != message || got.body["error"] != message {
		t.Errorf("%s, want %s: %q", got.raw, member, message)
	}
}

func TestRegistrationNeedsTheEmailedCodeWhileTheSwitchIsOn(t *testing.T) {
	t.Parallel()
	a := emailAPI(t, apiOptions{})
	email := a.newEmail()

	// Without the code: the app is told to ask for it (an older app gets
	// this until the owner raises the minimum version).
	refusedOnly(t, a.do(call{path: "/api/v1/auth/register", mobile: true, body: registration(email)}), "emailCode", msgCodeMissing)

	// The request: the address as stored, the code's life and the wait.
	asked := a.askRegisterCode(strings.ToUpper(email), "")
	a.is(asked, http.StatusOK, "")
	if asked.body["email"] != email || asked.body["expiresInSeconds"] != 600.0 || asked.body["resendAfterSeconds"] != 60.0 {
		t.Errorf("the answer: %s", asked.raw)
	}
	// The job carries the code row's id and the request's language only:
	// no address, no code.
	jobs := a.queued("register_code_mail")
	if args := a.lastJob("register_code_mail"); len(jobs) != 1 || strings.Contains(jobs[0], "@") || len(args) != 2 || args["codeId"] == "" || args["language"] != "uz" {
		t.Fatalf("jobs %v", jobs)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "EmailCode" WHERE "codeHash" IS NULL AND email = $1 AND purpose = 'register'`, email); n != 1 {
		t.Errorf("%d pending code rows", n)
	}
	box := &outbox{}
	if err := a.codeMailer(box).SendRegisterCode(context.Background(), a.lastJob("register_code_mail")["codeId"], i18n.Uzbek, time.Now()); err != nil {
		t.Fatal(err)
	}
	code := codeOf(t, box, email, "Lookly: tasdiqlash kodi")
	want := "Salom!\n\nLookly’da ro‘yxatdan o‘tish uchun kodingiz: " + code + "\n\nKod 10 daqiqa amal qiladi. Agar siz ro‘yxatdan o‘tmagan bo‘lsangiz, bu xatni e’tiborsiz qoldiring."
	if box.messages[0].Text != want {
		t.Errorf("the mail: %q", box.messages[0].Text)
	}
	// The code is stored only as its keyed hash.
	stored := query[string](a, `SELECT row_to_json(c)::text FROM "EmailCode" c WHERE email = $1`, email)
	if strings.Contains(stored, code) || !strings.Contains(stored, `"sentAt":"20`) {
		t.Errorf("the stored row holds the code or was not marked sent: %s", stored)
	}

	// A wrong code: no account; the try counts.
	wrong := a.registerWithCode(email, wrongCode(code))
	a.is(wrong, http.StatusBadRequest, apierr.EmailCodeInvalid)
	if wrong.body["error"] != msgWrongCode4 {
		t.Errorf("the wrong code: %s", wrong.raw)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "User"`); n != 0 {
		t.Fatalf("%d accounts after a wrong code", n)
	}
	// A malformed code is refused by the body's rule.
	refusedOnly(t, a.registerWithCode(email, "12345"), "emailCode", "Kod 6 ta raqamdan iborat bo‘lishi kerak.")

	// The right code: the account, its address confirmed, the code gone.
	created := a.registerWithCode(email, code)
	a.is(created, http.StatusCreated, "")
	if created.text("accessToken") == "" {
		t.Errorf("registration: %s", created.raw)
	}
	if !query[bool](a, `SELECT "emailVerifiedAt" IS NOT NULL FROM "User" WHERE email = $1`, email) {
		t.Error("the address is not recorded as confirmed")
	}
	if n := query[int](a, `SELECT count(*)::int FROM "EmailCode"`); n != 0 {
		t.Errorf("%d code rows left", n)
	}

	// The address has an account now: a code request is CONFLICT, as
	// registration answers; the code is not asked again.
	a.afterResend()
	taken := a.askRegisterCode(email, "")
	a.is(taken, http.StatusConflict, apierr.Conflict)
	if taken.body["error"] != "Bu email allaqachon ro‘yxatdan o‘tgan" {
		t.Errorf("taken: %s", taken.raw)
	}
	if len(a.queued("register_code_mail")) != 1 {
		t.Error("a job was queued for a taken address")
	}

	// Neither the address nor the code went into a log.
	if logs := a.logs(); strings.Contains(logs, email) || strings.Contains(logs, code) || strings.Contains(logs, "@test.local") {
		t.Errorf("the logs hold the address or the code:\n%s", logs)
	}
}

func TestTheEmailCodeIsIgnoredWhileTheSwitchIsOffOrTheServerHasNoMail(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	version := func(a *api) any {
		got := a.appAsks("android", "1.2.0", "/api/v1/app/version")
		f, _ := got.body["features"].(map[string]any)
		return f["emailVerification"]
	}
	// Off by default: registration as before, the code ignored.
	if v := version(a); v != false {
		t.Errorf("the app is told %v", v)
	}
	off := a.askRegisterCode(a.newEmail(), "")
	a.is(off, http.StatusServiceUnavailable, apierr.FeatureDisabled)
	email := a.newEmail()
	a.is(a.registerWithCode(email, "123456"), http.StatusCreated, "")
	if query[bool](a, `SELECT "emailVerifiedAt" IS NOT NULL FROM "User" WHERE email = $1`, email) {
		t.Error("an address recorded as confirmed without a code")
	}
	a.is(a.do(call{path: "/api/v1/auth/register", mobile: true, body: registration(a.newEmail())}), http.StatusCreated, "")
	if n := len(a.queued("register_code_mail")); n != 0 {
		t.Errorf("%d jobs queued while off", n)
	}

	// On, and the server sends mail: the app is told.
	a.switchEmailCode(true)
	if v := version(a); v != true {
		t.Errorf("the app is told %v while on", v)
	}

	// On, but the server cannot send mail: off in effect.
	bare := newAPI(t, apiOptions{mailDisabled: true})
	bare.switchEmailCode(true)
	if v := version(bare); v != false {
		t.Errorf("the app is told %v without mail", v)
	}
	bare.is(bare.askRegisterCode(bare.newEmail(), ""), http.StatusServiceUnavailable, apierr.FeatureDisabled)
	bare.is(bare.do(call{path: "/api/v1/auth/register", mobile: true, body: registration(bare.newEmail())}), http.StatusCreated, "")
	// The reset by code needs mail too.
	bare.is(bare.do(call{path: resetCodePath, mobile: true, body: map[string]any{"email": "a@test.local"}}), http.StatusServiceUnavailable, apierr.PasswordResetUnavailable)
}

func TestAnEmailCodeEndsAfterFiveWrongTriesAndAfterTenMinutes(t *testing.T) {
	t.Parallel()
	a := emailAPI(t, apiOptions{})
	clock := startClock(t, a, time.Now().Add(time.Minute))

	// No code asked for.
	missing := a.registerWithCode(a.newEmail(), "123456")
	a.is(missing, http.StatusBadRequest, apierr.EmailCodeExpired)
	if missing.body["error"] != "Kod eskirgan yoki ishlatilgan. Yangi kod so‘rang." {
		t.Errorf("no code: %s", missing.raw)
	}

	// Five wrong tries: the fifth ends the code, which then does not work.
	email := a.newEmail()
	code := a.registerCode(email)
	for left := 4; left >= 1; left-- {
		got := a.registerWithCode(email, wrongCode(code))
		a.is(got, http.StatusBadRequest, apierr.EmailCodeInvalid)
		if want := "Kod noto‘g‘ri. Yana " + strconv.Itoa(left) + " marta urinib ko‘rishingiz mumkin."; got.body["error"] != want {
			t.Errorf("try %d: %s", 5-left, got.raw)
		}
	}
	fifth := a.registerWithCode(email, wrongCode(code))
	a.is(fifth, http.StatusBadRequest, apierr.EmailCodeExpired)
	if fifth.body["error"] != msgFiveWrong {
		t.Errorf("the fifth: %s", fifth.raw)
	}
	a.is(a.registerWithCode(email, code), http.StatusBadRequest, apierr.EmailCodeExpired)

	// A new code works again.
	clock.add(61 * time.Second)
	code = a.registerCode(email)

	// It works 10 minutes.
	clock.add(10*time.Minute + time.Second)
	a.is(a.registerWithCode(email, code), http.StatusBadRequest, apierr.EmailCodeExpired)

	// A newer code replaces the earlier one.
	older := a.registerCode(email)
	clock.add(61 * time.Second)
	newer := a.registerCode(email)
	if older != newer {
		a.is(a.registerWithCode(email, older), http.StatusBadRequest, apierr.EmailCodeInvalid)
	}
	clock.add(9 * time.Minute)
	a.is(a.registerWithCode(email, newer), http.StatusCreated, "")
	if n := query[int](a, `SELECT count(*)::int FROM "User" WHERE email = $1`, email); n != 1 {
		t.Errorf("%d accounts", n)
	}
}

func TestTheEarlierCodeWorksUntilTheNewerIsMailedAndAFailedSendEndsTheCode(t *testing.T) {
	t.Parallel()
	a := emailAPI(t, apiOptions{})
	clock := startClock(t, a, time.Now().Add(time.Minute))
	email := a.newEmail()
	code := a.registerCode(email)

	// A second request whose mail fails: the code it made does not work,
	// and the job is tried again.
	clock.add(61 * time.Second)
	a.is(a.askRegisterCode(email, ""), http.StatusOK, "")
	failing := &outbox{fail: errSendFailed}
	if err := a.codeMailer(failing).SendRegisterCode(context.Background(), a.lastJob("register_code_mail")["codeId"], i18n.Uzbek, time.Now()); err == nil {
		t.Fatal("a failed send reported success")
	}
	a.is(a.registerWithCode(email, code), http.StatusBadRequest, apierr.EmailCodeExpired)

	// Its retry mails a new code, which works.
	box := &outbox{}
	if err := a.codeMailer(box).SendRegisterCode(context.Background(), a.lastJob("register_code_mail")["codeId"], i18n.Uzbek, time.Now()); err != nil {
		t.Fatal(err)
	}
	retried := codeOf(t, box, email, "Lookly: tasdiqlash kodi")

	// A request whose job has not run yet leaves the code mailed working.
	clock.add(61 * time.Second)
	a.is(a.askRegisterCode(email, ""), http.StatusOK, "")
	a.is(a.registerWithCode(email, retried), http.StatusCreated, "")
	// The job of that request then does nothing: the address has an account.
	late := &outbox{}
	if err := a.codeMailer(late).SendRegisterCode(context.Background(), a.lastJob("register_code_mail")["codeId"], i18n.Uzbek, time.Now()); err != nil || len(late.messages) != 0 {
		t.Errorf("the late job: %v, %d messages", err, len(late.messages))
	}
	// A request older than a code's life is not answered.
	stale := &outbox{}
	if err := a.codeMailer(stale).SendRegisterCode(context.Background(), a.lastJob("register_code_mail")["codeId"], i18n.Uzbek, time.Now().Add(-11*time.Minute)); err != nil || len(stale.messages) != 0 {
		t.Errorf("the stale job: %v, %d messages", err, len(stale.messages))
	}
}

func TestEmailCodeRequestsAreLimitedPerAddressPerDayAndPerClient(t *testing.T) {
	t.Parallel()
	a := emailAPI(t, apiOptions{trustProxy: true})
	// 23:00 in Tashkent: the day ends at 19:00 UTC.
	clock := startClock(t, a, time.Date(2026, 12, 22, 18, 0, 0, 0, time.UTC))
	email := a.newEmail()

	a.is(a.askRegisterCode(email, "10.0.0.1"), http.StatusOK, "")
	clock.add(30 * time.Second)
	soon := a.askRegisterCode(email, "10.0.0.2")
	a.is(soon, http.StatusTooManyRequests, apierr.RateLimited)
	if soon.body["error"] != msgResendSoon || soon.header.Get("Retry-After") != "30" {
		t.Errorf("too soon: %s, Retry-After %q", soon.raw, soon.header.Get("Retry-After"))
	}
	// The reset code has limits of its own for the same address.
	a.is(a.do(call{path: resetCodePath, mobile: true, headers: map[string]string{"X-Forwarded-For": "10.0.0.1"}, body: map[string]any{"email": email}}), http.StatusOK, "")

	for range 4 {
		clock.add(61 * time.Second)
		a.is(a.askRegisterCode(email, "10.0.0.1"), http.StatusOK, "")
	}
	clock.add(61 * time.Second)
	sixth := a.askRegisterCode(email, "10.0.0.3")
	a.is(sixth, http.StatusTooManyRequests, apierr.RateLimited)
	untilMidnight := time.Date(2026, 12, 22, 19, 0, 0, 0, time.UTC).Sub(clock.now)
	if sixth.body["error"] != msgMailboxDay || sixth.header.Get("Retry-After") != strconv.Itoa(int(untilMidnight.Seconds())) {
		t.Errorf("the sixth: %s, Retry-After %q (want %d)", sixth.raw, sixth.header.Get("Retry-After"), int(untilMidnight.Seconds()))
	}
	if n := len(a.queued("register_code_mail")); n != 5 {
		t.Errorf("%d jobs for five codes", n)
	}
	// A new Tashkent day.
	clock.now = time.Date(2026, 12, 22, 19, 0, 1, 0, time.UTC)
	dbtest.SetClock(t, a.pool, clock.now)
	a.is(a.askRegisterCode(email, "10.0.0.1"), http.StatusOK, "")

	// A client address: 20 registration codes an hour, whatever the
	// mailboxes; a refused request counted nowhere.
	for i := range 20 {
		a.is(a.askRegisterCode("many"+strconv.Itoa(i)+"@test.local", "10.9.9.9"), http.StatusOK, "")
	}
	full := a.askRegisterCode("last@test.local", "10.9.9.9")
	a.is(full, http.StatusTooManyRequests, apierr.RateLimited)
	if full.body["error"] != apierr.RateLimited.Message().String() || full.header.Get("Retry-After") == "" {
		t.Errorf("the address's 21st: %s", full.raw)
	}
	a.is(a.askRegisterCode("last@test.local", "10.9.9.8"), http.StatusOK, "")

	// Reset codes: 10 an hour from one client address.
	for i := range 10 {
		a.is(a.do(call{path: resetCodePath, mobile: true, headers: map[string]string{"X-Forwarded-For": "10.7.7.7"}, body: map[string]any{"email": "r" + strconv.Itoa(i) + "@test.local"}}), http.StatusOK, "")
	}
	a.is(a.do(call{path: resetCodePath, mobile: true, headers: map[string]string{"X-Forwarded-For": "10.7.7.7"}, body: map[string]any{"email": "r10@test.local"}}), http.StatusTooManyRequests, apierr.RateLimited)
}

func TestWithoutATrustedProxyTheCodeLimitsAreShared(t *testing.T) {
	t.Parallel()
	a := emailAPI(t, apiOptions{})
	ctx := context.Background()
	for range accounts.RegisterCodeShared.Limit {
		if d, err := a.limiter.Take(ctx, accounts.RegisterCodeShared.For("all")); err != nil || !d.Allowed {
			t.Fatalf("fill the shared bucket: %+v %v", d, err)
		}
	}
	a.is(a.askRegisterCode(a.newEmail(), "10.0.0.9"), http.StatusTooManyRequests, apierr.RateLimited)
	// The reset code's shared bucket is another.
	a.is(a.do(call{path: resetCodePath, mobile: true, body: map[string]any{"email": a.newEmail()}}), http.StatusOK, "")
}

func TestWrongEmailCodesAreLimitedPerClient(t *testing.T) {
	t.Parallel()
	a := emailAPI(t, apiOptions{trustProxy: true})
	clock := startClock(t, a, time.Now().Add(time.Minute))
	const client = "10.5.5.5"
	from := func(address, path string, body map[string]any) answer {
		return a.do(call{path: path, mobile: true, headers: map[string]string{"X-Forwarded-For": address}, body: body})
	}
	register := func(address, email, code string) answer {
		body := registration(email)
		body["emailCode"] = code
		return from(address, "/api/v1/auth/register", body)
	}
	reset := func(email, code string) answer {
		return from(client, resetByCodePath, map[string]any{"email": email, "code": code, "password": nextPassword})
	}
	// 30 wrong codes an hour from a client address, across registration
	// and the reset by code: 4 wrong at registration...
	guess := a.newEmail()
	right := a.registerCode(guess)
	for range 4 {
		a.is(register(client, guess, wrongCode(right)), http.StatusBadRequest, apierr.EmailCodeInvalid)
	}
	// ...and 4 at the reset by code.
	owner := a.newEmail()
	clock.add(time.Second)
	body := registration(owner)
	body["emailCode"] = a.registerCode(owner)
	a.is(a.do(call{path: "/api/v1/auth/register", mobile: true, body: body}), http.StatusCreated, "")
	code := a.resetCode(owner)
	for range 4 {
		a.is(reset(owner, wrongCode(code)), http.StatusBadRequest, apierr.EmailCodeInvalid)
	}
	// Tries on no code (expired) are not wrong codes: given back.
	for range 3 {
		a.is(reset(a.newEmail(), "123456"), http.StatusBadRequest, apierr.EmailCodeExpired)
	}
	// Twenty-one more from elsewhere fill all but one.
	ctx := context.Background()
	hit := accounts.EmailVerifyPerAddress.For(ratelimit.AddressSubject(netip.MustParseAddr(client)))
	for range accounts.EmailVerifyPerAddress.Limit - 9 {
		if d, err := a.limiter.Take(ctx, hit); err != nil || !d.Allowed {
			t.Fatalf("fill the bucket: %+v %v", d, err)
		}
	}
	// The thirtieth wrong code (the reset code's fifth, which ends it) is
	// answered; then even a right one is refused before it is looked at.
	fifth := reset(owner, wrongCode(code))
	a.is(fifth, http.StatusBadRequest, apierr.EmailCodeExpired)
	if fifth.body["error"] != msgFiveWrong {
		t.Errorf("the fifth: %s", fifth.raw)
	}
	limited := register(client, guess, right)
	a.is(limited, http.StatusTooManyRequests, apierr.RateLimited)
	if limited.header.Get("Retry-After") == "" {
		t.Error("no Retry-After")
	}
	a.is(reset(owner, wrongCode(code)), http.StatusTooManyRequests, apierr.RateLimited)
	// From another client address the right code works: the refusals did
	// not touch the code.
	a.is(register("10.5.5.6", guess, right), http.StatusCreated, "")
}

func TestThePasswordResetByCode(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	web := a.webLogin()
	m := a.mobileLoginAs(web.email)
	id := a.userID(web.email)
	link := a.resetToken(web.email)
	if a.resetTokens(id) != 1 || link == "" {
		t.Fatal("no reset link")
	}

	// An address without an account: the same answer, a job that sends
	// nothing.
	stranger := a.newEmail()
	unknown := a.do(call{path: resetCodePath, mobile: true, body: map[string]any{"email": stranger}})
	a.is(unknown, http.StatusOK, "")
	if unknown.body["email"] != stranger || unknown.body["expiresInSeconds"] != 600.0 || unknown.body["resendAfterSeconds"] != 60.0 {
		t.Errorf("the answer: %s", unknown.raw)
	}
	if args := a.lastJob("password_reset_code_mail"); len(args) != 1 || args["userId"] != "" {
		t.Errorf("the job of an unknown address: %v", args)
	}
	nothing := &outbox{}
	if err := a.codeMailer(nothing).SendResetCode(context.Background(), "", time.Now()); err != nil || len(nothing.messages) != 0 {
		t.Errorf("the unknown address's job: %v, %d messages", err, len(nothing.messages))
	}
	a.is(a.resetByCode(stranger, "123456", nextPassword), http.StatusBadRequest, apierr.EmailCodeExpired)

	// The account's address: a code mailed, its job carrying the account's id.
	box := &outbox{}
	a.is(a.do(call{path: resetCodePath, mobile: true, body: map[string]any{"email": strings.ToUpper(web.email)}}), http.StatusOK, "")
	if args := a.lastJob("password_reset_code_mail"); len(args) != 1 || args["userId"] != id {
		t.Errorf("the job: %v", args)
	}
	if err := a.codeMailer(box).SendResetCode(context.Background(), id, time.Now()); err != nil {
		t.Fatal(err)
	}
	code := codeOf(t, box, web.email, "Lookly: parolni tiklash kodi")
	if want := "Salom!\n\nParolingizni tiklash uchun kod: " + code + "\n\nKod 10 daqiqa amal qiladi. Agar siz so‘ramagan bo‘lsangiz, bu xatni e’tiborsiz qoldiring: parolingiz o‘zgarmaydi."; box.messages[0].Text != want {
		t.Errorf("the mail: %q", box.messages[0].Text)
	}
	// The code belongs to its address and purpose.
	a.is(a.resetByCode(stranger, code, nextPassword), http.StatusBadRequest, apierr.EmailCodeExpired)
	a.is(a.registerWithCode(web.email, code), http.StatusConflict, apierr.Conflict)

	// A wrong code changes nothing; a weak password is refused first.
	wrong := a.resetByCode(web.email, wrongCode(code), nextPassword)
	a.is(wrong, http.StatusBadRequest, apierr.EmailCodeInvalid)
	if wrong.body["error"] != msgWrongCode4 {
		t.Errorf("wrong: %s", wrong.raw)
	}
	refusedOnly(t, a.resetByCode(web.email, code, "parol"), "password", "Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.")
	a.is(a.me(call{bearer: m.accessToken}), http.StatusOK, "")

	// The right code: the new password, every device signed out, the reset
	// links and codes gone.
	ok := a.resetByCode(web.email, code, nextPassword)
	a.is(ok, http.StatusOK, "")
	if ok.body["ok"] != true {
		t.Errorf("the reset: %s", ok.raw)
	}
	a.is(a.me(call{bearer: m.accessToken, mobile: true}), http.StatusUnauthorized, apierr.Unauthorized)
	a.is(a.refreshWeb(web.rt), http.StatusUnauthorized, apierr.SessionRevoked)
	if r := a.revokeReason(a.familyOf(web.rt)); r != "password_reset" {
		t.Errorf("the web family's revoke reason %q", r)
	}
	if a.resetTokens(id) != 0 || query[int](a, `SELECT count(*)::int FROM "EmailCode"`) != 0 {
		t.Error("reset links or codes left")
	}
	a.is(a.do(resetWith(link, "boshqa-parol-1")), http.StatusBadRequest, apierr.ResetTokenInvalid)
	a.is(a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": web.email, "password": password}}), http.StatusUnauthorized, apierr.Unauthorized)
	a.is(a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": web.email, "password": nextPassword}}), http.StatusOK, "")
	// The code worked once.
	a.is(a.resetByCode(web.email, code, "uchinchi-parol-3"), http.StatusBadRequest, apierr.EmailCodeExpired)

	// Neither address nor code in a log.
	if logs := a.logs(); strings.Contains(logs, "@test.local") || strings.Contains(logs, code) {
		t.Errorf("the logs hold an address or the code:\n%s", logs)
	}
}

func TestAResetCodeOfADeletedAccountIsGone(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	id := a.userID(m.email)
	code := a.resetCode(m.email)
	a.exec(`DELETE FROM "User" WHERE id = $1`, id)
	if n := query[int](a, `SELECT count(*)::int FROM "EmailCode"`); n != 0 {
		t.Errorf("%d codes left after the account went", n)
	}
	a.is(a.resetByCode(m.email, code, nextPassword), http.StatusBadRequest, apierr.EmailCodeExpired)
	// Its job, run late, sends nothing.
	box := &outbox{}
	if err := a.codeMailer(box).SendResetCode(context.Background(), id, time.Now()); err != nil || len(box.messages) != 0 {
		t.Errorf("the late job: %v, %d messages", err, len(box.messages))
	}
}

func TestChangingThePasswordKeepsThisDeviceAndSignsTheOthersOut(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	web := a.webLoginAs(m.email)
	other := a.mobileLoginAs(m.email)
	id := a.userID(m.email)
	link := a.resetToken(m.email)
	a.resetCode(m.email)
	change := func(current, next string) answer {
		return a.do(call{path: passwordPath, mobile: true, bearer: m.accessToken, body: map[string]any{"currentPassword": current, "newPassword": next}})
	}

	// The rules of the body.
	refusedOnly(t, change(password, "faqatharflar"), "newPassword", "Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.")
	refusedOnly(t, change(password, strings.Repeat("я", 36)+"1"), "newPassword", accounts.MsgPasswordTooLong.String())
	// Without a session.
	a.is(a.do(call{path: passwordPath, mobile: true, body: map[string]any{"currentPassword": password, "newPassword": nextPassword}}), http.StatusUnauthorized, apierr.Unauthorized)

	// A wrong present password: refused, nothing changed.
	refusedOnly(t, change("notogri-parol-1", nextPassword), "currentPassword", msgWrongCurrent)
	a.is(a.me(call{cookies: map[string]string{"atlas_at": web.at}}), http.StatusOK, "")

	ok := change(password, nextPassword)
	a.is(ok, http.StatusOK, "")
	if ok.body["ok"] != true {
		t.Errorf("the change: %s", ok.raw)
	}
	// This device stays signed in, and its refresh token still works.
	a.is(a.me(call{bearer: m.accessToken, mobile: true}), http.StatusOK, "")
	a.is(a.refreshMobile(m.refreshToken), http.StatusOK, "")
	// The others sign in again.
	a.is(a.refreshWeb(web.rt), http.StatusUnauthorized, apierr.SessionRevoked)
	a.is(a.me(call{bearer: other.accessToken, mobile: true}), http.StatusUnauthorized, apierr.Unauthorized)
	if r := a.revokeReason(a.familyOf(web.rt)); r != session.ReasonPasswordChange {
		t.Errorf("revoke reason %q", r)
	}
	if r := a.revokeReason(a.familyOf(m.refreshToken)); r != "" {
		t.Errorf("this device's family was revoked: %q", r)
	}
	// The reset links and codes are gone; the new password signs in.
	if a.resetTokens(id) != 0 || query[int](a, `SELECT count(*)::int FROM "EmailCode"`) != 0 {
		t.Error("reset links or codes left")
	}
	a.is(a.do(resetWith(link, "boshqa-parol-1")), http.StatusBadRequest, apierr.ResetTokenInvalid)
	a.is(a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": m.email, "password": password}}), http.StatusUnauthorized, apierr.Unauthorized)
	a.is(a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": m.email, "password": nextPassword}}), http.StatusOK, "")
	if logs := a.logs(); !strings.Contains(logs, `"msg":"password changed"`) || strings.Contains(logs, nextPassword) || strings.Contains(logs, m.email) {
		t.Errorf("the logs:\n%s", logs)
	}
}

func TestAWrongPresentPasswordCountsAgainstTheSignInLimit(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	change := func(current string) answer {
		return a.do(call{path: passwordPath, mobile: true, bearer: m.accessToken, body: map[string]any{"currentPassword": current, "newPassword": nextPassword}})
	}
	for range 10 {
		refusedOnly(t, change("notogri-parol-1"), "currentPassword", msgWrongCurrent)
	}
	limited := change(nextPassword)
	a.is(limited, http.StatusTooManyRequests, apierr.RateLimited)
	if limited.header.Get("Retry-After") == "" {
		t.Error("no Retry-After")
	}
	// The same bucket as sign-in: signing in is limited too.
	a.is(a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": m.email, "password": nextPassword}}), http.StatusTooManyRequests, apierr.RateLimited)
}

// Every change that reaches the password check counts against the
// account's 10 an hour, right or wrong (it bounds the bcrypt work); a right
// present password is still given back to the sign-in limit.
func TestPasswordChangesAreLimitedPerAccount(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	clock := startClock(t, a, time.Now().Add(time.Minute))
	m := a.mobileRegister(nil)
	other := a.mobileRegister(nil)
	change := func(s mobileSession, current, next string) answer {
		return a.do(call{path: passwordPath, mobile: true, bearer: s.accessToken, body: map[string]any{"currentPassword": current, "newPassword": next}})
	}
	refusedOnly(t, change(m, "notogri-parol-1", nextPassword), "currentPassword", msgWrongCurrent)
	current := password
	for i := range 9 {
		next := "yangi-parol-" + strconv.Itoa(10+i)
		a.is(change(m, current, next), http.StatusOK, "")
		current = next
	}
	// A body refused by its rules never reaches the check: not counted.
	refusedOnly(t, change(m, current, "qisqa"), "newPassword", "Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.")

	eleventh := change(m, current, nextPassword)
	a.is(eleventh, http.StatusTooManyRequests, apierr.RateLimited)
	if retry, err := strconv.Atoi(eleventh.header.Get("Retry-After")); err != nil || retry <= 0 || retry > 3600 {
		t.Errorf("Retry-After %q", eleventh.header.Get("Retry-After"))
	}
	// Nothing changed, and the account still signs in: the right present
	// passwords were given back to the sign-in limit.
	a.is(a.do(call{path: "/api/v1/auth/login", mobile: true, body: map[string]any{"email": m.email, "password": current}}), http.StatusOK, "")
	a.is(a.me(call{bearer: m.accessToken, mobile: true}), http.StatusOK, "")
	// Another account is not affected.
	a.is(change(other, password, nextPassword), http.StatusOK, "")

	// An hour later the account may change it again.
	clock.add(time.Hour + time.Second)
	a.is(change(m, current, nextPassword), http.StatusOK, "")
	a.is(a.do(call{path: "/api/v1/auth/login", mobile: true, body: map[string]any{"email": m.email, "password": nextPassword}}), http.StatusOK, "")
}

func TestAnAccountWithoutAPasswordCannotChangeIt(t *testing.T) {
	t.Parallel()
	a, box := phoneAPI(t, apiOptions{})
	got := a.phoneSignIn(box, testPhone)
	bearer := got.text("accessToken")
	a.is(a.do(call{path: "/api/v1/legal/consent", mobile: true, bearer: bearer, body: map[string]any{"acceptedLegalVersion": currentConsent["acceptedLegalVersion"], "ageConfirmed": true, "birthDate": "2000-05-17"}}), http.StatusOK, "")
	refusedOnly(t, a.do(call{path: passwordPath, mobile: true, bearer: bearer, body: map[string]any{"currentPassword": "biror-parol-1", "newPassword": nextPassword}}), "currentPassword", msgNoPassword)
	// The consent gate comes first for an account that has not accepted.
	fresh := a.phoneSignIn(box, "+998935550022")
	a.is(a.do(call{path: passwordPath, mobile: true, bearer: fresh.text("accessToken"), body: map[string]any{"currentPassword": "biror-parol-1", "newPassword": nextPassword}}), http.StatusForbidden, apierr.ConsentRequired)
}

func TestTheOwnerTurnsTheEmailCodeOnAndTheSwitchIsAudited(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	features := func(a *api, token string) map[string]any {
		got := a.adminSettings(token)
		a.is(got, http.StatusOK, "")
		f, _ := got.body["features"].(map[string]any)
		return f
	}
	if f := features(a, token); f["emailVerification"] != false || f["serverMail"] != true {
		t.Errorf("before: %v", f)
	}

	// A save from a page that does not know the switch leaves it as it is.
	a.is(a.putSettings(token, "features", featureSwitches(true, true, true, true)), http.StatusOK, "")
	a.switchEmailCode(true)
	a.is(a.putSettings(token, "features", featureSwitches(true, true, true, true)), http.StatusOK, "")
	if f := features(a, token); f["emailVerification"] != true {
		t.Errorf("a save without the switch changed it: %v", f)
	}

	// The owner turns it off and on again: each change audited.
	body := featureSwitches(true, true, true, true)
	body["emailVerification"] = false
	saved := a.putSettings(token, "features", body)
	a.is(saved, http.StatusOK, "")
	if f := saved.body["features"].(map[string]any); f["emailVerification"] != false {
		t.Errorf("after turning it off: %v", f)
	}
	a.is(a.askRegisterCode(a.newEmail(), ""), http.StatusServiceUnavailable, apierr.FeatureDisabled)
	body["emailVerification"] = true
	a.is(a.putSettings(token, "features", body), http.StatusOK, "")
	if v := a.appAsks("android", "1.2.0", "/api/v1/app/version"); section(t, v, "features") != `{"buyingAdvisor":false,"colorProfile":false,"demoSignIn":false,"emailSignIn":true,"emailVerification":true,"smsSignIn":false,"stylist":true,"telegramNotifications":false,"telegramSignIn":false}` {
		t.Errorf("the app: %s", v.raw)
	}
	a.is(a.askRegisterCode(a.newEmail(), ""), http.StatusOK, "")
	a.refused(a.putSettings(token, "features", map[string]any{"stylist": true, "colorProfile": true, "visionAi": true, "outfitAi": true, "smsSignIn": false, "emailVerification": "on"}), "emailVerification", "Yoqilgan yoki o‘chirilgan bo‘lsin")

	sameAudits(t, a.settingAudits(), [][3]any{
		{"features.colorProfile", nil, "false"}, // this server has no flag for it
		{"features.outfitAi", nil, "true"},
		{"features.smsSignIn", nil, "false"},
		{"features.stylist", nil, "true"},
		{"features.visionAi", nil, "true"},
		{"features.emailVerification", "true", "false"},
		{"features.emailVerification", "false", "true"},
	})

	// Without mail the page says so, and the switch does nothing.
	bare := newAPI(t, apiOptions{mailDisabled: true})
	bareToken := bare.signedInAdmin()
	bare.is(bare.putSettings(bareToken, "features", body), http.StatusOK, "")
	if f := features(bare, bareToken); f["emailVerification"] != true || f["serverMail"] != false {
		t.Errorf("without mail: %v", f)
	}
	bare.is(bare.do(call{path: "/api/v1/auth/register", mobile: true, body: registration(bare.newEmail())}), http.StatusCreated, "")
}

// ─── Review follow-ups ───────────────────────────────────────────────────

// While the switch is on, a taken address is CONFLICT before its code is
// judged, and no try is spent.
func TestATakenAddressIsAConflictBeforeItsCodeIsJudged(t *testing.T) {
	t.Parallel()
	a := emailAPI(t, apiOptions{trustProxy: true})
	email := a.newEmail()
	code := a.registerCode(email)
	// Registered meanwhile by another way (the switch was off a moment).
	a.switchEmailCode(false)
	a.is(a.do(call{path: "/api/v1/auth/register", mobile: true, body: registration(email)}), http.StatusCreated, "")
	a.switchEmailCode(true)
	for _, c := range []string{wrongCode(code), code, "123456"} {
		got := a.registerWithCode(email, c)
		a.is(got, http.StatusConflict, apierr.Conflict)
		if got.body["error"] != "Bu email allaqachon ro‘yxatdan o‘tgan" {
			t.Errorf("%s: %s", c, got.raw)
		}
	}
	// No try was counted on the code.
	if n := query[int](a, `SELECT attempts FROM "EmailCode" WHERE email = $1`, email); n != 0 {
		t.Errorf("%d tries counted", n)
	}
	// Nor in the client's wrong-code bucket: 30 are still free.
	hit := accounts.EmailVerifyPerAddress.For(ratelimit.AddressSubject(netip.MustParseAddr("192.0.2.1")))
	for range accounts.EmailVerifyPerAddress.Limit {
		if d, err := a.limiter.Take(context.Background(), hit); err != nil || !d.Allowed {
			t.Fatalf("the wrong-code bucket was used: %+v %v", d, err)
		}
	}
}

// Two registrations with the same right code at once: one account, one use
// of the code; the other is told the address is taken.
func TestTwoRegistrationsWithOneCodeAtOnceGiveOneAccount(t *testing.T) {
	t.Parallel()
	a := emailAPI(t, apiOptions{})
	email := a.newEmail()
	code := a.registerCode(email)
	body := registration(email)
	body["emailCode"] = code
	raw, _ := json.Marshal(body)
	const racers = 4
	results := make(chan string, racers)
	var wg sync.WaitGroup
	for range racers {
		wg.Add(1)
		go func() {
			defer wg.Done()
			r := httptest.NewRequest(http.MethodPost, "http://app.example.uz/api/v1/auth/register", bytes.NewReader(raw))
			r.Header.Set("X-Atlas-Client", "mobile")
			w := httptest.NewRecorder()
			a.handler.ServeHTTP(w, r)
			var got struct{ Code string }
			_ = json.Unmarshal(w.Body.Bytes(), &got)
			results <- strconv.Itoa(w.Code) + " " + got.Code
		}()
	}
	wg.Wait()
	close(results)
	count := map[string]int{}
	for r := range results {
		count[r]++
	}
	if count["201 "] != 1 || count["409 CONFLICT"] != racers-1 {
		t.Errorf("answers %v", count)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "User" WHERE email = $1`, email); n != 1 {
		t.Errorf("%d accounts", n)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "EmailCode"`); n != 0 {
		t.Errorf("%d codes left", n)
	}
}

// A queue that fails: 500, no code row, and the request counted nowhere.
func TestACodeRequestTheQueueRefusesLeavesNothingAndCountsNothing(t *testing.T) {
	t.Parallel()
	a := emailAPI(t, apiOptions{queue: brokenQueue{}, trustProxy: true})
	email := a.newEmail()
	// 21 in a row from one client address: past the mailbox's wait and day
	// and the client's hour, had any been counted.
	for i := range accounts.RegisterCodePerAddress.Limit + 1 {
		got := a.askRegisterCode(email, "10.1.1.1")
		if got.status != http.StatusInternalServerError || got.body["code"] != "INTERNAL" {
			t.Fatalf("register code request %d: %d %s", i+1, got.status, got.raw)
		}
	}
	if n := query[int](a, `SELECT count(*)::int FROM "EmailCode"`); n != 0 {
		t.Errorf("%d code rows", n)
	}
	for i := range accounts.ResetCodePerAddress.Limit + 1 {
		got := a.do(call{path: resetCodePath, mobile: true, headers: map[string]string{"X-Forwarded-For": "10.1.1.1"}, body: map[string]any{"email": email}})
		if got.status != http.StatusInternalServerError || got.body["code"] != "INTERNAL" {
			t.Fatalf("reset code request %d: %d %s", i+1, got.status, got.raw)
		}
	}
	if logs := a.logs(); strings.Contains(logs, email) {
		t.Errorf("the logs hold the address:\n%s", logs)
	}
}

// The reset code's wait and daily limit answer an address with an account
// and one without alike.
func TestTheResetCodeLimitsAnswerEveryAddressAlike(t *testing.T) {
	t.Parallel()
	a := emailAPI(t, apiOptions{trustProxy: true})
	// 22:00 in Tashkent: the day ends at 19:00 UTC.
	clock := startClock(t, a, time.Date(2026, 12, 22, 17, 0, 0, 0, time.UTC))
	known := a.accountWithoutCode().email
	unknown := a.newEmail()
	ask := func(email, from string) answer {
		return a.do(call{path: resetCodePath, mobile: true, headers: map[string]string{"X-Forwarded-For": from}, body: map[string]any{"email": email}})
	}
	// What a client can see: status, code, message, Retry-After.
	seen := func(got answer) string {
		return strconv.Itoa(got.status) + " " + got.text("code") + " " + got.text("error") + " " + got.header.Get("Retry-After") +
			" " + strconv.FormatFloat(asFloat(got.body["expiresInSeconds"]), 'f', 0, 64)
	}
	both := func(from string) (string, string) { return seen(ask(known, from)), seen(ask(unknown, from)) }
	first := "200    600"
	if k, u := both("10.2.0.1"); k != first || u != first {
		t.Fatalf("first: %q / %q", k, u)
	}
	clock.add(30 * time.Second)
	soon := "429 RATE_LIMITED " + msgResendSoon + " 30 0"
	if k, u := both("10.2.0.2"); k != soon || u != soon {
		t.Errorf("too soon: %q / %q", k, u)
	}
	for range 4 {
		clock.add(61 * time.Second)
		if k, u := both("10.2.0.3"); k != first || u != first {
			t.Fatalf("within the day: %q / %q", k, u)
		}
	}
	clock.add(61 * time.Second)
	untilMidnight := int(time.Date(2026, 12, 22, 19, 0, 0, 0, time.UTC).Sub(clock.now).Seconds())
	day := "429 RATE_LIMITED " + msgMailboxDay + " " + strconv.Itoa(untilMidnight) + " 0"
	if k, u := both("10.2.0.4"); k != day || u != day {
		t.Errorf("the sixth: %q / %q", k, u)
	}
	// Each request queued one job, an account's or none.
	jobs := a.queued("password_reset_code_mail")
	if len(jobs) != 10 {
		t.Errorf("%d jobs", len(jobs))
	}
}

// accountWithoutCode registers an account with the switch off a moment.
func (a *api) accountWithoutCode() mobileSession {
	a.t.Helper()
	a.switchEmailCode(false)
	defer a.switchEmailCode(true)
	return a.mobileRegister(nil)
}

func asFloat(v any) float64 {
	f, _ := v.(float64)
	return f
}

// The shared buckets: without a trusted proxy the reset codes share 200 an
// hour, and the wrong codes 200.
func TestTheSharedBucketsOfTheResetCodesAndTheWrongCodes(t *testing.T) {
	t.Parallel()
	a := emailAPI(t, apiOptions{})
	ctx := context.Background()
	fill := func(rule ratelimit.Rule) {
		for range rule.Limit {
			if d, err := a.limiter.Take(ctx, rule.For("all")); err != nil || !d.Allowed {
				t.Fatalf("fill %s: %+v %v", rule.Name, d, err)
			}
		}
	}
	email := a.newEmail()
	code := a.registerCode(email)

	fill(accounts.ResetCodeShared)
	a.is(a.do(call{path: resetCodePath, mobile: true, body: map[string]any{"email": a.newEmail()}}), http.StatusTooManyRequests, apierr.RateLimited)

	fill(accounts.EmailVerifyShared)
	a.is(a.registerWithCode(email, code), http.StatusTooManyRequests, apierr.RateLimited)
	a.is(a.resetByCode(email, "123456", nextPassword), http.StatusTooManyRequests, apierr.RateLimited)
	if n := query[int](a, `SELECT count(*)::int FROM "User"`); n != 0 {
		t.Errorf("%d accounts", n)
	}
}

// The reset by code counts every attempt against the reset link's limit:
// 20 an hour from a client address (300 shared), right code or wrong.
func TestTheResetByCodeSharesTheResetLinksLimit(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{trustProxy: true})
	m := a.mobileRegister(nil)
	code := a.resetCode(m.email)
	from := func(address, email, c string) answer {
		return a.do(call{path: resetByCodePath, mobile: true, headers: map[string]string{"X-Forwarded-For": address}, body: map[string]any{"email": email, "code": c, "password": nextPassword}})
	}
	// Tries on no code (given back from the wrong-code bucket) still count here.
	for range accounts.ResetPerAddress.Limit {
		a.is(from("10.3.3.3", a.newEmail(), "123456"), http.StatusBadRequest, apierr.EmailCodeExpired)
	}
	a.is(from("10.3.3.3", m.email, wrongCode(code)), http.StatusTooManyRequests, apierr.RateLimited)
	a.is(from("10.3.3.3", m.email, code), http.StatusTooManyRequests, apierr.RateLimited)
	// The code is untouched: it works from another client address.
	a.is(from("10.3.3.4", m.email, code), http.StatusOK, "")

	// Without a trusted proxy: the shared 300.
	shared := newAPI(t, apiOptions{})
	for range accounts.ResetShared.Limit {
		if d, err := shared.limiter.Take(context.Background(), accounts.ResetShared.For("all")); err != nil || !d.Allowed {
			t.Fatalf("fill: %+v %v", d, err)
		}
	}
	shared.is(shared.resetByCode(shared.newEmail(), "123456", nextPassword), http.StatusTooManyRequests, apierr.RateLimited)
}

// A registration with a wrong code is a registration attempt: it uses up
// the client address's 10 an hour.
func TestWrongCodeRegistrationsUseUpTheRegistrationLimit(t *testing.T) {
	t.Parallel()
	a := emailAPI(t, apiOptions{trustProxy: true})
	clock := startClock(t, a, time.Now().Add(time.Minute))
	try := func(email, code string) answer {
		body := registration(email)
		body["emailCode"] = code
		return a.do(call{path: "/api/v1/auth/register", mobile: true, headers: map[string]string{"X-Forwarded-For": "10.4.4.4"}, body: body})
	}
	var email, code string
	for i := range accounts.RegisterPerAddress.Limit {
		if i%4 == 0 {
			email = a.newEmail()
			code = a.registerCode(email)
			clock.add(time.Second)
		}
		a.is(try(email, wrongCode(code)), http.StatusBadRequest, apierr.EmailCodeInvalid)
	}
	a.is(try(email, code), http.StatusTooManyRequests, apierr.RateLimited)
	// The code was not touched by the refusal.
	body := registration(email)
	body["emailCode"] = code
	a.is(a.do(call{path: "/api/v1/auth/register", mobile: true, headers: map[string]string{"X-Forwarded-For": "10.4.4.5"}, body: body}), http.StatusCreated, "")
}

// A mail server's refusal quoting the address: neither the job's error nor
// the logs hold it, and the code it made does not work.
func TestASendFailureNeverCarriesTheAddress(t *testing.T) {
	t.Parallel()
	a := emailAPI(t, apiOptions{})
	m := a.accountWithoutCode()
	email := a.newEmail()
	a.is(a.askRegisterCode(email, ""), http.StatusOK, "")
	quoting := func(address string) *outbox {
		return &outbox{fail: errors.New("550 5.1.1 <" + strings.ToUpper(address) + ">: no such mailbox " + address)}
	}
	err := a.codeMailer(quoting(email)).SendRegisterCode(context.Background(), a.lastJob("register_code_mail")["codeId"], i18n.Uzbek, time.Now())
	if err == nil || strings.Contains(strings.ToLower(err.Error()), email) || !strings.Contains(err.Error(), "[recipient]") {
		t.Errorf("the registration code's error: %v", err)
	}
	a.is(a.do(call{path: resetCodePath, mobile: true, body: map[string]any{"email": m.email}}), http.StatusOK, "")
	err = a.codeMailer(quoting(m.email)).SendResetCode(context.Background(), a.userID(m.email), time.Now())
	if err == nil || strings.Contains(strings.ToLower(err.Error()), m.email) || !strings.Contains(err.Error(), "[recipient]") {
		t.Errorf("the reset code's error: %v", err)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "EmailCode" WHERE "codeHash" IS NOT NULL`); n != 0 {
		t.Errorf("%d codes that were not sent still work", n)
	}
	if logs := strings.ToLower(a.logs()); strings.Contains(logs, email) || strings.Contains(logs, m.email) {
		t.Errorf("the logs hold an address:\n%s", a.logs())
	}
}

// racingHasher runs onHash when it hashes a new password: the moment
// between the password check and the change's transaction.
type racingHasher struct {
	quickHasher
	onHash func(plain string)
}

func (h *racingHasher) Hash(plain string) (string, error) {
	if h.onHash != nil {
		h.onHash(plain)
	}
	return h.quickHasher.Hash(plain)
}

// A change or reset that commits between the check of the present
// password and the change's transaction wins: the change is refused as a
// wrong present password and nothing else changes.
func TestAPasswordChangedMeanwhileWins(t *testing.T) {
	t.Parallel()
	h := &racingHasher{}
	a := newAPI(t, apiOptions{hasher: h})
	m := a.mobileRegister(nil)
	other := a.mobileLoginAs(m.email)
	h.onHash = func(plain string) {
		if plain != nextPassword {
			return
		}
		competing, err := h.quickHasher.Hash("raqib-parol-1")
		if err != nil {
			t.Error(err)
			return
		}
		a.exec(`UPDATE "User" SET "passwordHash" = $1 WHERE email = $2`, competing, m.email)
	}
	refusedOnly(t, a.do(call{path: passwordPath, mobile: true, bearer: m.accessToken, body: map[string]any{"currentPassword": password, "newPassword": nextPassword}}),
		"currentPassword", msgWrongCurrent)
	a.is(a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": m.email, "password": nextPassword}}), http.StatusUnauthorized, apierr.Unauthorized)
	a.is(a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": m.email, "password": "raqib-parol-1"}}), http.StatusOK, "")
	a.is(a.me(call{bearer: other.accessToken, mobile: true}), http.StatusOK, "")
}

// The caller's own family ended (a logout, a reuse, a block) after the gate
// let the change in: 401, and nothing changes.
func TestAPasswordChangeFromASessionThatEndedIsRefused(t *testing.T) {
	t.Parallel()
	h := &racingHasher{}
	a := newAPI(t, apiOptions{hasher: h})
	m := a.mobileRegister(nil)
	other := a.mobileLoginAs(m.email)
	family := a.familyOf(m.refreshToken)
	change := func() answer {
		return a.do(call{path: passwordPath, mobile: true, bearer: m.accessToken, body: map[string]any{"currentPassword": password, "newPassword": nextPassword}})
	}
	h.onHash = func(plain string) {
		if plain == nextPassword {
			a.exec(`UPDATE "SessionFamily" SET "revokedAt" = now(), "revokeReason" = 'logout' WHERE id = $1`, family)
		}
	}
	a.is(change(), http.StatusUnauthorized, apierr.Unauthorized)
	// The password and the other device are as they were.
	a.is(a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": m.email, "password": password}}), http.StatusOK, "")
	a.is(a.me(call{bearer: other.accessToken, mobile: true}), http.StatusOK, "")
	if r := a.revokeReason(a.familyOf(other.refreshToken)); r != "" {
		t.Errorf("the other family was revoked: %q", r)
	}
	// Ended before the request: the gate refuses it.
	h.onHash = nil
	if got := change(); got.status != http.StatusUnauthorized {
		t.Errorf("after the logout: %d %s", got.status, got.raw)
	}
}

// A code request whose look-up of the address fails after its limits were
// taken gives them back: the next request is not refused for them. The
// look-up is made to fail by hiding the account table a moment.
func TestACodeRequestWhoseLookUpFailsCountsNothing(t *testing.T) {
	t.Parallel()
	a := emailAPI(t, apiOptions{trustProxy: true})
	email := a.newEmail()
	hide := func() { a.exec(`ALTER TABLE "User" RENAME TO "UserHidden"`) }
	show := func() { a.exec(`ALTER TABLE "UserHidden" RENAME TO "User"`) }

	hide()
	got := a.askRegisterCode(email, "10.6.6.6")
	reset := a.do(call{path: resetCodePath, mobile: true, headers: map[string]string{"X-Forwarded-For": "10.6.6.6"}, body: map[string]any{"email": email}})
	show()
	for name, g := range map[string]answer{"register code": got, "reset code": reset} {
		if g.status != http.StatusInternalServerError || g.body["code"] != "INTERNAL" {
			t.Fatalf("%s while the look-up fails: %d %s", name, g.status, g.raw)
		}
	}
	// Within the 60 seconds: had the failed requests been counted, these
	// would be RATE_LIMITED.
	a.is(a.askRegisterCode(email, "10.6.6.6"), http.StatusOK, "")
	a.is(a.do(call{path: resetCodePath, mobile: true, headers: map[string]string{"X-Forwarded-For": "10.6.6.6"}, body: map[string]any{"email": email}}), http.StatusOK, "")
	if n := len(a.queued("register_code_mail")); n != 1 {
		t.Errorf("%d registration jobs", n)
	}
}

// racingVerifier runs onVerified once, right after it verified a password
// as right: the moment between a sign-in's check and its session.
type racingVerifier struct {
	quickHasher
	armed      atomic.Bool
	onVerified func()
}

func (h *racingVerifier) Verify(plain, hash string) bool {
	ok := h.quickHasher.Verify(plain, hash)
	if ok && h.armed.CompareAndSwap(true, false) {
		h.onVerified()
	}
	return ok
}

// A sign-in that checked the old password while a change or reset
// committed is refused, counted as a failed sign-in, and leaves no family.
func TestASignInWithThePasswordChangedMeanwhileIsRefused(t *testing.T) {
	t.Parallel()
	for name, change := range map[string]func(a *api, changer mobileSession){
		"a password change": func(a *api, changer mobileSession) {
			a.is(a.do(call{path: passwordPath, mobile: true, bearer: changer.accessToken, body: map[string]any{"currentPassword": password, "newPassword": nextPassword}}), http.StatusOK, "")
		},
		"a reset by code": func(a *api, changer mobileSession) {
			a.is(a.resetByCode(changer.email, a.resetCode(changer.email), nextPassword), http.StatusOK, "")
		},
		"a reset by link": func(a *api, changer mobileSession) {
			a.is(a.do(resetWith(a.resetToken(changer.email), nextPassword)), http.StatusOK, "")
		},
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			h := &racingVerifier{}
			a := newAPI(t, apiOptions{hasher: h})
			m := a.mobileRegister(nil)
			id := a.userID(m.email)
			h.onVerified = func() { change(a, m) }
			before := query[int](a, `SELECT count(*)::int FROM "SessionFamily" WHERE "userId" = $1`, id)

			h.armed.Store(true)
			got := a.do(call{path: "/api/v1/auth/login", mobile: true, body: map[string]any{"email": m.email, "password": password}})
			a.is(got, http.StatusUnauthorized, apierr.Unauthorized)
			if got.body["error"] != "Email yoki parol noto‘g‘ri" {
				t.Errorf("the answer: %s", got.raw)
			}
			if h.armed.Load() {
				t.Fatal("the change did not run between the check and the session")
			}
			// No family was made for the sign-in, and none is live but the
			// changer's own after a change.
			if after := query[int](a, `SELECT count(*)::int FROM "SessionFamily" WHERE "userId" = $1`, id); after != before {
				t.Errorf("families %d → %d", before, after)
			}
			live := query[int](a, `SELECT count(*)::int FROM "SessionFamily" WHERE "userId" = $1 AND "revokedAt" IS NULL`, id)
			if want := map[bool]int{true: 1, false: 0}[name == "a password change"]; live != want {
				t.Errorf("%d live families, want %d", live, want)
			}
			// It counted as a failed sign-in: 9 more wrong ones fill the
			// account's 10, and then even the new password waits.
			for range 9 {
				a.is(a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": m.email, "password": "notogri-parol-1"}}), http.StatusUnauthorized, apierr.Unauthorized)
			}
			a.is(a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": m.email, "password": nextPassword}}), http.StatusTooManyRequests, apierr.RateLimited)
		})
	}
}
