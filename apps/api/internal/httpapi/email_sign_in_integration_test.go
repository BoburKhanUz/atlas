//go:build integration

// Sign-in with a code sent to an e-mail address, and linking an address
// (AU, docs/plan/AU-one-sign-in.md). The races and the takeover of an
// address nobody had confirmed are in email_takeover_integration_test.go.

package httpapi_test

import (
	"context"
	"errors"
	"net/http"
	"net/netip"
	"slices"
	"strconv"
	"strings"
	"testing"
	"time"

	"lookly/internal/accounts"
	"lookly/internal/apierr"
	"lookly/internal/dbtest"
	"lookly/internal/i18n"
	"lookly/internal/ratelimit"
)

const (
	emailCodePath       = "/api/v1/auth/email/code"
	emailVerifyPath     = "/api/v1/auth/email/verify"
	emailLinkCodePath   = "/api/v1/profile/email/code"
	emailLinkVerifyPath = "/api/v1/profile/email/verify"
	signInCodeJob       = "sign_in_code_mail"

	signInSubject    = "Lookly: kirish kodi"
	linkSubject      = "Lookly: emailni bog‘lash kodi"
	msgCodeGone      = "Kod eskirgan yoki ishlatilgan. Yangi kod so‘rang."
	msgEmailYours    = "Bu email hisobingizga allaqachon bog‘langan."
	msgEmailOfOther  = "Bu email boshqa hisobga bog‘langan."
	msgBadLogin      = "Email yoki parol noto‘g‘ri"
	anotherClient    = "10.8.8.8"
	secondTestNumber = "+998935550011"
)

func (a *api) askEmailCode(email, from string) answer {
	a.t.Helper()
	c := call{path: emailCodePath, mobile: true, body: map[string]any{"email": email}}
	if from != "" {
		c.headers = map[string]string{"X-Forwarded-For": from}
	}
	return a.do(c)
}

func (a *api) askEmailLink(bearer, email string) answer {
	a.t.Helper()
	return a.do(call{path: emailLinkCodePath, mobile: true, bearer: bearer, body: map[string]any{"email": email}})
}

// mailSignInCode runs the newest sign-in or link code job; the code mailed.
func (a *api) mailSignInCode(email, subject string) string {
	a.t.Helper()
	box := &outbox{}
	if err := a.codeMailer(box).SendSignInCode(context.Background(), a.lastJob(signInCodeJob)["codeId"], i18n.Uzbek, time.Now()); err != nil {
		a.t.Fatal(err)
	}
	return codeOf(a.t, box, email, subject)
}

// emailCode asks for a sign-in code for email; the code mailed.
func (a *api) emailCode(email string) string {
	a.t.Helper()
	a.is(a.askEmailCode(email, ""), http.StatusOK, "")
	return a.mailSignInCode(email, signInSubject)
}

func (a *api) verifyEmail(email, code string) answer {
	a.t.Helper()
	return a.do(call{path: emailVerifyPath, mobile: true, body: map[string]any{"email": email, "code": code}})
}

// emailSignIn makes (or opens) the address's account in mobile mode.
func (a *api) emailSignIn(email string) mobileSession {
	a.t.Helper()
	got := a.verifyEmail(email, a.emailCode(email))
	if got.status != http.StatusOK && got.status != http.StatusCreated {
		a.t.Fatalf("e-mail sign-in: %d %s", got.status, got.raw)
	}
	return mobileSession{email: email, accessToken: got.text("accessToken"), refreshToken: got.text("refreshToken"), answer: got}
}

// consented is an e-mail sign-in's account past the consent step.
func (a *api) consented(m mobileSession) mobileSession {
	a.t.Helper()
	a.is(a.do(call{path: "/api/v1/legal/consent", mobile: true, bearer: m.accessToken,
		body: map[string]any{"acceptedLegalVersion": currentConsent["acceptedLegalVersion"], "ageConfirmed": true, "birthDate": "2000-05-17"}}), http.StatusOK, "")
	return m
}

func (a *api) emailLinkCode(bearer, email string) string {
	a.t.Helper()
	a.is(a.askEmailLink(bearer, email), http.StatusOK, "")
	return a.mailSignInCode(email, linkSubject)
}

func (a *api) confirmEmail(bearer, email, code string) answer {
	a.t.Helper()
	return a.do(call{path: emailLinkVerifyPath, mobile: true, bearer: bearer, body: map[string]any{"email": email, "code": code}})
}

// passwordHash is the account's stored hash, "" for none.
func (a *api) passwordHash(id string) string {
	a.t.Helper()
	return query[string](a, `SELECT coalesce("passwordHash", '') FROM "User" WHERE id = $1`, id)
}

func (a *api) emailConfirmed(id string) bool {
	a.t.Helper()
	return query[bool](a, `SELECT "emailVerifiedAt" IS NOT NULL FROM "User" WHERE id = $1`, id)
}

func TestEmailSignInCreatesAnAccountThatAcceptsTheTermsFirst(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	email := a.newEmail()

	// The address as people type it; the answer carries it as stored.
	asked := a.askEmailCode(strings.ToUpper(email), "")
	a.is(asked, http.StatusOK, "")
	if asked.body["email"] != email || asked.body["expiresInSeconds"] != 600.0 || asked.body["resendAfterSeconds"] != 60.0 {
		t.Errorf("the answer: %s", asked.raw)
	}
	// The job carries the code row's id and the request's language only.
	jobs := a.queued(signInCodeJob)
	if args := a.lastJob(signInCodeJob); len(jobs) != 1 || strings.Contains(jobs[0], "@") || len(args) != 2 || args["codeId"] == "" || args["language"] != "uz" {
		t.Fatalf("jobs %v", jobs)
	}
	box := &outbox{}
	if err := a.codeMailer(box).SendSignInCode(context.Background(), a.lastJob(signInCodeJob)["codeId"], i18n.Uzbek, time.Now()); err != nil {
		t.Fatal(err)
	}
	code := codeOf(t, box, email, signInSubject)
	stored := query[string](a, `SELECT row_to_json(c)::text FROM "EmailCode" c WHERE email = $1`, email)
	if strings.Contains(stored, code) || !strings.Contains(stored, `"purpose":"sign_in"`) {
		t.Errorf("the stored row: %s", stored)
	}

	// The right code makes the account: 201, tokens in the body.
	got := a.do(call{path: emailVerifyPath, mobile: true, body: map[string]any{"email": strings.ToUpper(email), "code": code, "deviceName": "Pixel", "language": "ru"}})
	a.is(got, http.StatusCreated, "")
	user := userOf(got)
	if user["email"] != email || user["phone"] != nil || user["name"] != nil || got.text("accessToken") == "" || got.text("refreshToken") == "" {
		t.Errorf("the new account: %s", got.raw)
	}
	id := user["id"].(string)
	if a.passwordHash(id) != "" || !a.emailConfirmed(id) {
		t.Error("the new account has a password, or an address not confirmed")
	}
	if n := query[int](a, `SELECT (SELECT count(*) FROM "UserProfile" WHERE "userId" = $1) + (SELECT count(*) FROM "UserPreferences" WHERE "userId" = $1 AND language = 'ru')`, id); n != 2 {
		t.Errorf("%d companion rows in the chosen language", n)
	}
	if name := query[string](a, `SELECT coalesce("deviceName", '') FROM "Session" WHERE "userId" = $1`, id); name != "Pixel" {
		t.Errorf("the device's name %q", name)
	}
	claims, ok := a.tokens.Verify(got.text("accessToken"), time.Now())
	if !ok || claims.Sub != id || claims.Email != email {
		t.Errorf("the access token: %+v %v", claims, ok)
	}
	// The code works once.
	used := a.verifyEmail(email, code)
	a.is(used, http.StatusBadRequest, apierr.EmailCodeExpired)
	if used.body["error"] != msgCodeGone {
		t.Errorf("a used code: %s", used.raw)
	}

	// The consent step comes first, with the birth date; someone under 18
	// is refused there.
	bearer := got.text("accessToken")
	me := a.me(call{bearer: bearer})
	a.is(me, http.StatusOK, "")
	if me.body["consentRequired"] != true || me.body["ageStatus"] != "missing" || userOf(me)["email"] != email {
		t.Errorf("me: %s", me.raw)
	}
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/profile", bearer: bearer}), http.StatusForbidden, apierr.ConsentRequired)
	a.is(a.askEmailLink(bearer, "boshqa@test.local"), http.StatusForbidden, apierr.ConsentRequired)
	a.is(a.confirmEmail(bearer, "boshqa@test.local", "123456"), http.StatusForbidden, apierr.ConsentRequired)
	young := time.Now().UTC().AddDate(-17, 0, 0).Format(time.DateOnly)
	a.is(a.do(call{path: "/api/v1/legal/consent", mobile: true, bearer: bearer, body: map[string]any{
		"acceptedLegalVersion": currentConsent["acceptedLegalVersion"], "ageConfirmed": true, "birthDate": young}}), http.StatusBadRequest, apierr.ValidationError)
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/profile", bearer: bearer}), http.StatusForbidden, apierr.ConsentRequired)
	a.consented(mobileSession{accessToken: bearer})
	profile := a.do(call{method: http.MethodGet, path: "/api/v1/profile", bearer: bearer})
	a.is(profile, http.StatusOK, "")
	if userOf(profile)["email"] != email || userOf(profile)["birthDate"] != "2000-05-17" {
		t.Errorf("the profile: %s", profile.raw)
	}

	// Web mode: cookies, no tokens in the body.
	other := a.newEmail()
	web := a.do(call{path: emailVerifyPath, body: map[string]any{"email": other, "code": a.emailCode(other)}})
	a.is(web, http.StatusCreated, "")
	if web.cookies["atlas_at"] == nil || web.cookies["atlas_rt"] == nil || web.body["accessToken"] != nil || userOf(web)["email"] != other {
		t.Errorf("web sign-in: %v %s", web.cookies, web.raw)
	}

	// Neither an address nor a code went into a log.
	if logs := a.logs(); strings.Contains(logs, "@test.local") || strings.Contains(logs, code) || !strings.Contains(logs, "e-mail sign-in: account created") {
		t.Errorf("the logs:\n%s", logs)
	}
}

func TestEmailSignInOpensTheAddresssAccount(t *testing.T) {
	t.Parallel()
	a, sms := phoneAPI(t, apiOptions{})
	first := a.consented(a.emailSignIn(a.newEmail()))
	id := userOf(first.answer)["id"].(string)
	a.is(a.confirmLink(first.accessToken, testPhone, a.askLinkCode(sms, first.accessToken, testPhone)), http.StatusOK, "")
	a.afterResend()

	// The language chosen in the app is a new account's only.
	again := a.do(call{path: emailVerifyPath, mobile: true, body: map[string]any{"email": first.email, "code": a.emailCode(first.email), "language": "en"}})
	a.is(again, http.StatusOK, "")
	if userOf(again)["id"] != id || userOf(again)["phone"] != testPhone {
		t.Errorf("again: %s", again.raw)
	}
	if lang := query[string](a, `SELECT language FROM "UserPreferences" WHERE "userId" = $1`, id); lang != "uz" {
		t.Errorf("the language became %q", lang)
	}
	// A confirmed address: nothing of the account is touched, the other
	// device stays signed in.
	a.is(a.me(call{bearer: first.accessToken, mobile: true}), http.StatusOK, "")
	if n := query[int](a, `SELECT count(*)::int FROM "User"`); n != 1 {
		t.Errorf("%d accounts", n)
	}

	// Registered with a password and the e-mailed code: confirmed then, so
	// the password and the sessions stay.
	a.switchEmailCode(true)
	email := a.newEmail()
	registered := a.registerWithCode(email, a.registerCode(email))
	a.is(registered, http.StatusCreated, "")
	a.is(a.verifyEmail(email, a.emailCode(email)), http.StatusOK, "")
	a.is(a.me(call{bearer: registered.text("accessToken"), mobile: true}), http.StatusOK, "")
	if a.loginStatus(email, password) != http.StatusOK {
		t.Error("the password of a confirmed address went")
	}
}

// What a client sees, and what the server does, must not tell an address
// with an account from one without.
func TestEmailSignInSaysNothingAboutAccounts(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{trustProxy: true})
	clock := startClock(t, a, time.Now().Add(time.Minute))
	known := a.mobileRegister(nil).email
	blocked := a.mobileRegister(nil).email
	a.markBlocked(a.userID(blocked))
	unknown := a.newEmail()
	all := []string{known, blocked, unknown}

	// What a client can see of an answer about email.
	seen := func(got answer, email string) string {
		body := strings.ReplaceAll(string(got.raw), email, "<email>")
		if id, _ := got.body["requestId"].(string); id != "" {
			body = strings.ReplaceAll(body, id, "<id>")
		}
		return strconv.Itoa(got.status) + " " + got.header.Get("Retry-After") + " " + body
	}
	same := func(what string, ask func(email string) answer) {
		t.Helper()
		answers := map[string]string{}
		for _, email := range all {
			answers[email] = seen(ask(email), email)
		}
		if answers[known] != answers[unknown] || answers[blocked] != answers[unknown] {
			t.Errorf("%s: %v", what, answers)
		}
	}
	codes := map[string]string{}
	same("asking for a code", func(email string) answer {
		got := a.askEmailCode(email, anotherClient)
		a.is(got, http.StatusOK, "")
		box := &outbox{}
		if err := a.codeMailer(box).SendSignInCode(context.Background(), a.lastJob(signInCodeJob)["codeId"], i18n.Uzbek, time.Now()); err != nil {
			t.Fatal(err)
		}
		codes[email] = codeOf(t, box, email, signInSubject) // the same mail
		return got
	})
	if n := len(a.queued(signInCodeJob)); n != len(all) {
		t.Errorf("%d jobs", n)
	}
	same("asking again too soon", func(email string) answer { return a.askEmailCode(email, anotherClient) })
	same("a wrong code", func(email string) answer { return a.verifyEmail(email, wrongCode(codes[email])) })
	clock.add(11 * time.Minute)
	same("an expired code", func(email string) answer { return a.verifyEmail(email, codes[email]) })
	// The code rows look alike as well: none names an account.
	if n := query[int](a, `SELECT count(*)::int FROM "EmailCode" WHERE purpose = 'sign_in' AND "userId" IS NULL`); n != len(all) {
		t.Errorf("%d rows without an account", n)
	}
}

func TestAnEmailSignInCodeEndsAfterFiveWrongTriesAndAfterTenMinutes(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	clock := startClock(t, a, time.Now().Add(time.Minute))
	email := a.newEmail()

	// None asked for, and one asked for whose mail has not left yet.
	a.is(a.verifyEmail(email, "123456"), http.StatusBadRequest, apierr.EmailCodeExpired)
	a.is(a.askEmailCode(email, ""), http.StatusOK, "")
	a.is(a.verifyEmail(email, "123456"), http.StatusBadRequest, apierr.EmailCodeExpired)
	code := a.mailSignInCode(email, signInSubject)
	for left := 4; left >= 1; left-- {
		got := a.verifyEmail(email, wrongCode(code))
		a.is(got, http.StatusBadRequest, apierr.EmailCodeInvalid)
		if want := "Kod noto‘g‘ri. Yana " + strconv.Itoa(left) + " marta urinib ko‘rishingiz mumkin."; got.body["error"] != want {
			t.Errorf("try %d: %s", 5-left, got.raw)
		}
	}
	fifth := a.verifyEmail(email, wrongCode(code))
	a.is(fifth, http.StatusBadRequest, apierr.EmailCodeExpired)
	if fifth.body["error"] != msgFiveWrong {
		t.Errorf("the fifth: %s", fifth.raw)
	}
	a.is(a.verifyEmail(email, code), http.StatusBadRequest, apierr.EmailCodeExpired)

	// A new code replaces an earlier one, with five tries of its own; the
	// earlier one works until the newer is mailed.
	clock.add(61 * time.Second)
	second := a.emailCode(email)
	clock.add(61 * time.Second)
	a.is(a.askEmailCode(email, ""), http.StatusOK, "")
	third := a.mailSignInCode(email, signInSubject)
	if third != second {
		a.is(a.verifyEmail(email, second), http.StatusBadRequest, apierr.EmailCodeInvalid)
	}
	clock.add(10 * time.Minute)
	a.is(a.verifyEmail(email, third), http.StatusBadRequest, apierr.EmailCodeExpired)
	clock.add(61 * time.Second)
	fourth := a.emailCode(email)
	clock.add(9*time.Minute + 59*time.Second)
	a.is(a.verifyEmail(email, fourth), http.StatusCreated, "")

	// A code of another kind does not sign in, though it is the address's.
	a.switchEmailCode(true)
	fresh := a.newEmail()
	registration := a.registerCode(fresh)
	a.is(a.verifyEmail(fresh, registration), http.StatusBadRequest, apierr.EmailCodeExpired)
	reset := a.resetCode(email)
	a.is(a.verifyEmail(email, reset), http.StatusBadRequest, apierr.EmailCodeExpired)
}

func TestASignInCodeThatIsNotSentDoesNotWork(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	ctx := context.Background()
	email := a.newEmail()
	a.is(a.askEmailCode(email, ""), http.StatusOK, "")
	id := a.lastJob(signInCodeJob)["codeId"]
	hashes := func() int {
		return query[int](a, `SELECT count(*)::int FROM "EmailCode" WHERE "codeHash" IS NOT NULL`)
	}

	err := a.codeMailer(&outbox{fail: errors.New("550 5.1.1 <" + strings.ToUpper(email) + ">: no such mailbox " + email)}).SendSignInCode(ctx, id, i18n.Uzbek, time.Now())
	if err == nil || strings.Contains(strings.ToLower(err.Error()), email) || !strings.Contains(err.Error(), "[recipient]") {
		t.Errorf("the error: %v", err)
	}
	if hashes() != 0 {
		t.Error("a code that was not sent works")
	}
	// A request that waited too long, a row that is gone, no row: nothing.
	box := &outbox{}
	for name, err := range map[string]error{
		"waited too long": a.codeMailer(box).SendSignInCode(ctx, id, i18n.Uzbek, time.Now().Add(-accounts.EmailCodeRequestMaxAge-time.Second)),
		"a row gone":      a.codeMailer(box).SendSignInCode(ctx, "yoq", i18n.Uzbek, time.Now()),
		"no row":          a.codeMailer(box).SendSignInCode(ctx, "", i18n.Uzbek, time.Now()),
	} {
		if err != nil {
			t.Errorf("%s: %v", name, err)
		}
	}
	if len(box.messages) != 0 || hashes() != 0 {
		t.Errorf("%d messages, %d codes", len(box.messages), hashes())
	}
	// The registration code's job never fills a sign-in row.
	if err := a.codeMailer(box).SendRegisterCode(ctx, id, i18n.Uzbek, time.Now()); err != nil || len(box.messages) != 0 || hashes() != 0 {
		t.Errorf("a registration job for a sign-in row: %v, %d messages", err, len(box.messages))
	}
	if logs := strings.ToLower(a.logs()); strings.Contains(logs, email) {
		t.Errorf("the logs hold the address:\n%s", a.logs())
	}
}

func TestTheSignInCodesAreInTheRequestsLanguage(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(map[string]any{"language": "en"})
	ctx := context.Background()
	for _, c := range []struct {
		accept, lang, subject string
		link                  bool
		message               func(to, code string, lang i18n.Lang) string
	}{
		// An existing account's own language would tell that it exists.
		{"ru-RU,ru;q=0.9", "ru", "Lookly: код для входа", false, nil},
		{"en", "en", "Lookly: code to link your email", true, nil},
	} {
		ask := call{path: emailCodePath, mobile: true, body: map[string]any{"email": m.email}, headers: map[string]string{"Accept-Language": c.accept}}
		if c.link {
			ask.path, ask.bearer = emailLinkCodePath, m.accessToken
			ask.body = map[string]any{"email": a.newEmail()}
		}
		a.is(a.do(ask), http.StatusOK, "")
		job := a.lastJob(signInCodeJob)
		if job["language"] != c.lang {
			t.Fatalf("job %v", job)
		}
		box := &outbox{}
		if err := a.codeMailer(box).SendSignInCode(ctx, job["codeId"], i18n.Lang(job["language"]), time.Now()); err != nil {
			t.Fatal(err)
		}
		to := ask.body.(map[string]any)["email"].(string)
		code := codeOf(t, box, to, c.subject)
		want := accounts.SignInCodeEmail(to, code, i18n.Lang(c.lang))
		if c.link {
			want = accounts.LinkCodeEmail(to, code, i18n.Lang(c.lang))
		}
		if box.messages[0] != want {
			t.Errorf("%s: %+v", c.accept, box.messages[0])
		}
	}
}

func TestSignInAndLinkCodesShareTheirLimits(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{trustProxy: true})
	m := a.mobileRegister(nil)
	// 22:00 in Tashkent: the day ends at 19:00 UTC.
	clock := startClock(t, a, time.Date(2026, 12, 29, 17, 0, 0, 0, time.UTC))
	email := a.newEmail()
	link := func(address, from string) answer {
		return a.do(call{path: emailLinkCodePath, mobile: true, bearer: m.accessToken, headers: map[string]string{"X-Forwarded-For": from}, body: map[string]any{"email": address}})
	}
	limited := func(what string, got answer, message string, wait time.Duration) {
		t.Helper()
		a.is(got, http.StatusTooManyRequests, apierr.RateLimited)
		if got.body["error"] != message || got.header.Get("Retry-After") != strconv.Itoa(int(wait.Seconds())) {
			t.Errorf("%s: %s, Retry-After %q, want %q %v", what, got.raw, got.header.Get("Retry-After"), message, wait)
		}
	}

	// 60 seconds between codes to one mailbox, whichever of the two.
	a.is(a.askEmailCode(email, "10.0.0.3"), http.StatusOK, "")
	clock.add(20 * time.Second)
	limited("a link code too soon", link(email, "10.0.0.2"), msgResendSoon, 40*time.Second)
	limited("a sign-in code too soon", a.askEmailCode(strings.ToUpper(email), "10.0.0.2"), msgResendSoon, 40*time.Second)

	// Ten a day for one mailbox from one client, the two together.
	for i := range 9 {
		clock.add(61 * time.Second)
		ask := link
		if i%2 == 0 {
			ask = a.askEmailCode
		}
		a.is(ask(email, "10.0.0.3"), http.StatusOK, "")
	}
	clock.add(61 * time.Second)
	midnight := time.Date(2026, 12, 29, 19, 0, 0, 0, time.UTC)
	limited("the eleventh, to sign in", a.askEmailCode(email, "10.0.0.3"), msgMailboxDay, midnight.Sub(clock.now))
	limited("the eleventh, to link", link(email, "10.0.0.3"), msgMailboxDay, midnight.Sub(clock.now))
	// That client has used up its own day only: the mailbox's owner still gets
	// codes, and the client still gets them for another mailbox.
	a.is(a.askEmailCode(a.newEmail(), "10.0.0.3"), http.StatusOK, "")
	// Thirty a day for the mailbox, whoever asks.
	for i := range 20 {
		a.is(a.askEmailCode(email, "10.0.1."+strconv.Itoa(1+i/10)), http.StatusOK, "")
		clock.add(61 * time.Second)
	}
	limited("the thirty-first, to sign in", a.askEmailCode(email, "10.0.0.4"), msgMailboxDay, midnight.Sub(clock.now))
	limited("the thirty-first, to link", link(email, "10.0.0.4"), msgMailboxDay, midnight.Sub(clock.now))
	if n := len(a.queued(signInCodeJob)); n != 31 {
		t.Errorf("%d jobs for 31 codes", n)
	}
	// The other kinds of code have limits of their own.
	a.is(a.do(call{path: resetCodePath, mobile: true, body: map[string]any{"email": email}}), http.StatusOK, "")
	clock.now = midnight.Add(time.Second)
	dbtest.SetClock(t, a.pool, clock.now)
	a.is(a.askEmailCode(email, "10.0.0.4"), http.StatusOK, "")

	// 20 an hour from one client address, the two together, whatever the
	// mailboxes.
	for i := range 20 {
		address := "many" + strconv.Itoa(i) + "@test.local"
		ask := link
		if i%2 == 0 {
			ask = a.askEmailCode
		}
		a.is(ask(address, "10.9.9.9"), http.StatusOK, "")
	}
	for what, got := range map[string]answer{"to sign in": a.askEmailCode("last@test.local", "10.9.9.9"), "to link": link("last@test.local", "10.9.9.9")} {
		a.is(got, http.StatusTooManyRequests, apierr.RateLimited)
		if got.body["error"] != apierr.RateLimited.Message().String() || got.header.Get("Retry-After") == "" {
			t.Errorf("the client's 21st %s: %s", what, got.raw)
		}
	}
	// A refused request counted nowhere: the mailbox is still free.
	a.is(a.askEmailCode("last@test.local", "10.9.9.8"), http.StatusOK, "")
}

func TestWithoutATrustedProxyTheSignInCodeLimitIsShared(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	ctx := context.Background()
	for range accounts.SignInCodeShared.Limit {
		if d, err := a.limiter.Take(ctx, accounts.SignInCodeShared.For("all")); err != nil || !d.Allowed {
			t.Fatalf("fill the shared bucket: %+v %v", d, err)
		}
	}
	a.is(a.askEmailCode(a.newEmail(), "10.0.0.9"), http.StatusTooManyRequests, apierr.RateLimited)
}

// Without a trusted proxy nobody's address is known: one mailbox has its
// thirty a day and no smaller share that everybody would use up together.
func TestWithoutATrustedProxyAMailboxHasThirtyCodesADay(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	clock := startClock(t, a, time.Date(2026, 12, 29, 17, 0, 0, 0, time.UTC))
	email := a.newEmail()
	for range 30 {
		a.is(a.askEmailCode(email, "10.0.0.9"), http.StatusOK, "")
		clock.add(61 * time.Second)
	}
	got := a.askEmailCode(email, "10.0.0.10")
	a.is(got, http.StatusTooManyRequests, apierr.RateLimited)
	if got.body["error"] != msgMailboxDay {
		t.Errorf("the thirty-first: %s", got.raw)
	}
}

// Wrong sign-in and link codes count in the bucket of the registration and
// reset codes; right, expired and missing ones do not.
func TestWrongSignInCodesShareTheWrongCodeLimit(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{trustProxy: true})
	const client = "10.5.5.5"
	m := a.mobileRegister(nil)
	verify := func(from, email, code string) answer {
		return a.do(call{path: emailVerifyPath, mobile: true, headers: map[string]string{"X-Forwarded-For": from}, body: map[string]any{"email": email, "code": code}})
	}
	confirm := func(from, email, code string) answer {
		return a.do(call{path: emailLinkVerifyPath, mobile: true, bearer: m.accessToken, headers: map[string]string{"X-Forwarded-For": from}, body: map[string]any{"email": email, "code": code}})
	}
	guess, target := a.newEmail(), a.newEmail()
	right := a.emailCode(guess)
	linkRight := a.emailLinkCode(m.accessToken, target)
	for range 3 {
		a.is(verify(client, guess, wrongCode(right)), http.StatusBadRequest, apierr.EmailCodeInvalid)
		a.is(confirm(client, target, wrongCode(linkRight)), http.StatusBadRequest, apierr.EmailCodeInvalid)
		a.is(verify(client, "nobody@test.local", "123456"), http.StatusBadRequest, apierr.EmailCodeExpired)
		a.is(confirm(client, "nobody@test.local", "123456"), http.StatusBadRequest, apierr.EmailCodeExpired)
	}
	hit := accounts.EmailVerifyPerAddress.For(ratelimit.AddressSubject(netip.MustParseAddr(client)))
	for range accounts.EmailVerifyPerAddress.Limit - 6 {
		if d, err := a.limiter.Take(context.Background(), hit); err != nil || !d.Allowed {
			t.Fatalf("fill the bucket: %+v %v", d, err)
		}
	}
	// Full: even the right codes are refused, before they are looked at.
	a.is(verify(client, guess, right), http.StatusTooManyRequests, apierr.RateLimited)
	a.is(confirm(client, target, linkRight), http.StatusTooManyRequests, apierr.RateLimited)
	a.is(verify("10.5.5.6", guess, right), http.StatusCreated, "")
	a.is(confirm("10.5.5.6", target, linkRight), http.StatusOK, "")
}

func TestABlockedAccountIsToldAfterTheRightEmailCode(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.emailSignIn(a.newEmail())
	id := a.userID(m.email)
	a.markBlocked(id)
	a.afterResend()
	sessions := query[int](a, `SELECT count(*)::int FROM "Session"`)
	code := a.emailCode(m.email)
	a.is(a.verifyEmail(m.email, wrongCode(code)), http.StatusBadRequest, apierr.EmailCodeInvalid)
	wantBlocked(t, "the right code", a.verifyEmail(m.email, code))
	a.is(a.verifyEmail(m.email, code), http.StatusBadRequest, apierr.EmailCodeExpired)
	if n := query[int](a, `SELECT count(*)::int FROM "Session"`); n != sessions {
		t.Error("a session was started")
	}
}

func TestEmailSignInNeedsMail(t *testing.T) {
	t.Parallel()
	told := func(a *api) any {
		f, _ := a.appAsks("android", "1.2.0", "/api/v1/app/version").body["features"].(map[string]any)
		return f["emailSignIn"]
	}
	a := newAPI(t, apiOptions{})
	if told(a) != true {
		t.Errorf("the app is told %v on a server that sends mail", told(a))
	}
	bare := newAPI(t, apiOptions{mailDisabled: true})
	if told(bare) != false {
		t.Errorf("the app is told %v without mail", told(bare))
	}
	m := bare.mobileRegister(nil)
	for path, body := range map[string]map[string]any{
		emailCodePath:       {"email": "a@test.local"},
		emailVerifyPath:     {"email": "a@test.local", "code": "123456"},
		emailLinkCodePath:   {"email": "a@test.local"},
		emailLinkVerifyPath: {"email": "a@test.local", "code": "123456"},
	} {
		got := bare.do(call{path: path, mobile: true, bearer: m.accessToken, body: body})
		if got.status != http.StatusServiceUnavailable || got.body["code"] != string(apierr.FeatureDisabled) {
			t.Errorf("%s: %d %s", path, got.status, got.raw)
		}
	}
	if n := query[int](bare, `SELECT count(*)::int FROM "EmailCode"`); n != 0 {
		t.Errorf("%d code rows", n)
	}
}

// A queue that fails: 500, no code row, and the request counted nowhere.
func TestASignInCodeRequestTheQueueRefusesCountsNothing(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{queue: brokenQueue{}, trustProxy: true})
	m := a.mobileRegister(nil)
	email := a.newEmail()
	for i := range accounts.SignInCodePerAddress.Limit + 1 {
		got := a.askEmailCode(email, "10.1.1.1")
		if i%2 == 0 {
			got = a.do(call{path: emailLinkCodePath, mobile: true, bearer: m.accessToken, headers: map[string]string{"X-Forwarded-For": "10.1.1.1"}, body: map[string]any{"email": email}})
		}
		if got.status != http.StatusInternalServerError || got.body["code"] != "INTERNAL" {
			t.Fatalf("request %d: %d %s", i+1, got.status, got.raw)
		}
	}
	if n := query[int](a, `SELECT count(*)::int FROM "EmailCode"`); n != 0 {
		t.Errorf("%d code rows", n)
	}
	if logs := a.logs(); strings.Contains(logs, email) {
		t.Errorf("the logs hold the address:\n%s", logs)
	}
}

func TestLinkingAnAddressFromTheProfile(t *testing.T) {
	t.Parallel()
	a, sms := phoneAPI(t, apiOptions{})
	// An account with a number only.
	signedIn := a.phoneSignIn(sms, testPhone)
	m := a.consented(mobileSession{accessToken: signedIn.text("accessToken")})
	id := userOf(signedIn)["id"].(string)
	email := a.newEmail()

	a.is(a.do(call{path: emailLinkCodePath, mobile: true, body: map[string]any{"email": email}}), http.StatusUnauthorized, apierr.Unauthorized)
	a.is(a.do(call{path: emailLinkVerifyPath, mobile: true, body: map[string]any{"email": email, "code": "123456"}}), http.StatusUnauthorized, apierr.Unauthorized)

	sent := a.askEmailLink(m.accessToken, strings.ToUpper(email))
	a.is(sent, http.StatusOK, "")
	if sent.body["email"] != email || sent.body["expiresInSeconds"] != 600.0 || sent.body["resendAfterSeconds"] != 60.0 {
		t.Errorf("the answer: %s", sent.raw)
	}
	if args := a.lastJob(signInCodeJob); len(args) != 2 || args["language"] != "uz" || strings.Contains(mustJSON(args), "@") {
		t.Errorf("the job: %v", args)
	}
	code := a.mailSignInCode(email, linkSubject)
	// A link code does not sign in, is no other address's, and no other
	// account's; the tries that are not its own cost it nothing.
	stranger := a.mobileRegister(nil)
	a.is(a.verifyEmail(email, code), http.StatusBadRequest, apierr.EmailCodeExpired)
	a.is(a.confirmEmail(m.accessToken, "boshqa@test.local", code), http.StatusBadRequest, apierr.EmailCodeExpired)
	a.is(a.confirmEmail(stranger.accessToken, email, code), http.StatusBadRequest, apierr.EmailCodeExpired)
	wrong := a.confirmEmail(m.accessToken, email, wrongCode(code))
	a.is(wrong, http.StatusBadRequest, apierr.EmailCodeInvalid)
	if wrong.body["error"] != msgWrongCode4 {
		t.Errorf("a wrong code: %s", wrong.raw)
	}
	linked := a.confirmEmail(m.accessToken, strings.ToUpper(email), code)
	a.is(linked, http.StatusOK, "")
	if linked.text("email") != email || len(linked.body) != 1 {
		t.Errorf("linked: %s", linked.raw)
	}
	a.is(a.confirmEmail(m.accessToken, email, code), http.StatusBadRequest, apierr.EmailCodeExpired)
	if me := a.me(call{bearer: m.accessToken}); userOf(me)["email"] != email || userOf(me)["phone"] != testPhone {
		t.Errorf("me: %s", me.raw)
	}
	if !a.emailConfirmed(id) || a.passwordHash(id) != "" {
		t.Error("the linked address is not confirmed, or a password appeared")
	}

	// The address signs in to this account, and so does the number.
	a.afterResend()
	byEmail := a.verifyEmail(email, a.emailCode(email))
	a.is(byEmail, http.StatusOK, "")
	if userOf(byEmail)["id"] != id || userOf(byEmail)["phone"] != testPhone {
		t.Errorf("by the address: %s", byEmail.raw)
	}
	if byPhone := a.phoneSignIn(sms, testPhone); userOf(byPhone)["id"] != id || userOf(byPhone)["email"] != email {
		t.Errorf("by the number: %s", byPhone.raw)
	}

	// Its own confirmed address again: refused on the field, no job.
	a.afterResend()
	jobs := len(a.queued(signInCodeJob))
	refusedOnly(t, a.askEmailLink(m.accessToken, email), "email", msgEmailYours)
	if len(a.queued(signInCodeJob)) != jobs {
		t.Error("a code was mailed to its own address")
	}

	// Another account: asking says nothing; the right code is refused
	// without naming the account, and is used up.
	free, taken := a.newEmail(), email
	freeAnswer := a.askEmailLink(stranger.accessToken, free)
	a.is(freeAnswer, http.StatusOK, "")
	takenAnswer := a.askEmailLink(stranger.accessToken, taken)
	if strings.ReplaceAll(string(freeAnswer.raw), free, "") != strings.ReplaceAll(string(takenAnswer.raw), taken, "") {
		t.Errorf("asking tells a taken address: %s / %s", freeAnswer.raw, takenAnswer.raw)
	}
	takenCode := a.mailSignInCode(taken, linkSubject)
	a.is(a.confirmEmail(stranger.accessToken, taken, wrongCode(takenCode)), http.StatusBadRequest, apierr.EmailCodeInvalid)
	refused := a.confirmEmail(stranger.accessToken, taken, takenCode)
	a.is(refused, http.StatusConflict, apierr.Conflict)
	if refused.body["error"] != msgEmailOfOther || strings.Contains(string(refused.raw), id) || strings.Contains(string(refused.raw), testPhone) {
		t.Errorf("a taken address: %s", refused.raw)
	}
	a.is(a.confirmEmail(stranger.accessToken, taken, takenCode), http.StatusBadRequest, apierr.EmailCodeExpired)
	if got := query[string](a, `SELECT email FROM "User" WHERE id = $1`, a.userID(stranger.email)); got != stranger.email {
		t.Errorf("the stranger's address became %q", got)
	}
	if logs := a.logs(); strings.Contains(logs, "@test.local") || strings.Contains(logs, code) {
		t.Errorf("the logs:\n%s", logs)
	}
}

func TestReplacingTheAddressOfAnAccount(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	other := a.mobileLoginAs(m.email)
	id := a.userID(m.email)
	link := a.resetToken(m.email)
	code := a.resetCode(m.email)
	replacement := a.newEmail()

	a.is(a.confirmEmail(m.accessToken, replacement, a.emailLinkCode(m.accessToken, replacement)), http.StatusOK, "")
	if got := query[string](a, `SELECT email FROM "User" WHERE id = $1`, id); got != replacement || !a.emailConfirmed(id) {
		t.Errorf("the address is %q", got)
	}
	// The sessions and the password stay; the password signs in with the
	// new address only.
	for _, s := range []mobileSession{m, other} {
		a.is(a.me(call{bearer: s.accessToken, mobile: true}), http.StatusOK, "")
	}
	if a.loginStatus(replacement, password) != http.StatusOK || a.loginStatus(m.email, password) != http.StatusUnauthorized {
		t.Error("the password sign-in did not follow the address")
	}
	// What was mailed to the earlier address no longer works.
	a.is(a.do(resetWith(link, newPassword)), http.StatusBadRequest, apierr.ResetTokenInvalid)
	a.is(a.resetByCode(m.email, code, nextPassword), http.StatusBadRequest, apierr.EmailCodeExpired)
	if n := query[int](a, `SELECT count(*)::int FROM "EmailCode" WHERE "userId" = $1`, id); n != 0 {
		t.Errorf("%d codes of the account left", n)
	}
	// The earlier address is free: it makes an account of its own.
	fresh := a.verifyEmail(m.email, a.emailCode(m.email))
	a.is(fresh, http.StatusCreated, "")
	if userOf(fresh)["id"] == id {
		t.Error("the earlier address still opens the account")
	}
}

// A reset link asked for before the address was replaced, whose job runs
// after it: its mail must not go to the earlier mailbox and work.
func TestAResetLinkInFlightDiesWithTheAddress(t *testing.T) {
	t.Parallel()
	h := &queryHook{}
	a := newAPI(t, apiOptions{tracer: h})
	m := a.mobileRegister(nil)
	replacement := a.newEmail()
	linkCode := a.emailLinkCode(m.accessToken, replacement)
	h.once("CreateResetToken", func() { a.is(a.confirmEmail(m.accessToken, replacement, linkCode), http.StatusOK, "") })
	box := &outbox{}
	if err := a.mailer(box).Send(context.Background(), a.userID(m.email), time.Now()); err != nil {
		t.Fatal(err)
	}
	h.ran(t)
	if n := query[int](a, `SELECT count(*)::int FROM "PasswordResetToken"`); n != 0 || len(box.messages) != 0 {
		t.Errorf("%d links, %d messages", n, len(box.messages))
	}
}

// Its own address, never confirmed (registered while addresses were not
// checked): the code confirms it, and nothing else changes.
func TestConfirmingTheOwnAddressFromTheProfile(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	id := a.userID(m.email)
	token := a.resetToken(m.email)
	a.is(a.confirmEmail(m.accessToken, m.email, a.emailLinkCode(m.accessToken, m.email)), http.StatusOK, "")
	if !a.emailConfirmed(id) || a.loginStatus(m.email, password) != http.StatusOK {
		t.Error("the address is not confirmed, or the password went")
	}
	a.is(a.do(resetWith(token, newPassword)), http.StatusOK, "")
	a.afterResend()
	again := a.mobileLoginWith(m.email, newPassword)
	refusedOnly(t, a.askEmailLink(again, m.email), "email", msgEmailYours)
}

// mobileLoginWith is the access token of a password sign-in.
func (a *api) mobileLoginWith(email, pw string) string {
	a.t.Helper()
	got := a.do(call{path: "/api/v1/auth/login", mobile: true, body: map[string]any{"email": email, "password": pw}})
	a.is(got, http.StatusOK, "")
	return got.text("accessToken")
}

// Asking for another address ends the code of the first, and the first
// one's job, still in the queue, does not put a code into the row that now
// asks for the second.
func TestALinkCodeIsForTheAddressAskedForLast(t *testing.T) {
	t.Parallel()
	h := &queryHook{}
	a := newAPI(t, apiOptions{tracer: h})
	m := a.mobileRegister(nil)
	first, second := a.newEmail(), a.newEmail()
	code := a.emailLinkCode(m.accessToken, first)
	a.is(a.askEmailLink(m.accessToken, second), http.StatusOK, "")
	a.is(a.confirmEmail(m.accessToken, first, code), http.StatusBadRequest, apierr.EmailCodeExpired)
	a.is(a.confirmEmail(m.accessToken, second, code), http.StatusBadRequest, apierr.EmailCodeExpired)
	if n := query[int](a, `SELECT count(*)::int FROM "EmailCode" WHERE "userId" = $1`, a.userID(m.email)); n != 1 {
		t.Errorf("%d link code rows", n)
	}

	third := a.newEmail()
	h.once("PutSignInEmailCode", func() { a.is(a.askEmailLink(m.accessToken, third), http.StatusOK, "") })
	box := &outbox{}
	if err := a.codeMailer(box).SendSignInCode(context.Background(), a.lastJob(signInCodeJob)["codeId"], i18n.Uzbek, time.Now()); err != nil {
		t.Fatal(err)
	}
	h.ran(t)
	if n := query[int](a, `SELECT count(*)::int FROM "EmailCode" WHERE "codeHash" IS NOT NULL`); n != 0 || len(box.messages) != 0 {
		t.Errorf("%d codes, %d messages for an address not asked for any more", n, len(box.messages))
	}
	a.is(a.confirmEmail(m.accessToken, third, a.mailSignInCode(third, linkSubject)), http.StatusOK, "")
}

// An account without a password: made by an e-mailed code.
func TestAnAccountWithoutAPasswordBehavesEverywhere(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.consented(a.emailSignIn(a.newEmail()))
	id := a.userID(m.email)
	withPassword := a.mobileRegister(nil)

	// Password sign-in: the answer and the work of a wrong password and of
	// an unknown address.
	try := func(email, pw string) (string, []int) {
		mark := a.hasher.comparisons()
		got := a.do(call{path: "/api/v1/auth/login", mobile: true, body: map[string]any{"email": email, "password": pw}})
		a.is(got, http.StatusUnauthorized, apierr.Unauthorized)
		return got.text("error"), a.hasher.costsSince(mark)
	}
	wantText, wantCosts := try(withPassword.email, "notogri-parol-1")
	for name, c := range map[string][2]string{"without a password": {m.email, password}, "with an empty hash's text": {m.email, "x"}, "unknown": {a.newEmail(), password}} {
		if text, costs := try(c[0], c[1]); text != wantText || text != msgBadLogin || !slices.Equal(costs, wantCosts) || len(costs) != 2 {
			t.Errorf("%s: %q after costs %v, want %q after %v", name, text, costs, wantText, wantCosts)
		}
	}
	// The password change is refused on its field, and costs no comparison.
	mark := a.hasher.comparisons()
	refusedOnly(t, a.do(call{path: passwordPath, mobile: true, bearer: m.accessToken, body: map[string]any{"currentPassword": password, "newPassword": nextPassword}}), "currentPassword", msgNoPassword)
	if a.hasher.comparisons() != mark {
		t.Error("a password was compared")
	}

	// The admin panel shows the account, and says nothing of a password.
	admin := a.signedInAdmin()
	card := a.adminCard(admin, id)
	a.is(card, http.StatusOK, "")
	if !strings.Contains(string(card.raw), m.email) || strings.Contains(strings.ToLower(string(card.raw)), "password") {
		t.Errorf("the card: %s", card.raw)
	}

	// The reset, by code and by link, sets a password: the mailbox proves
	// the owner, as it does for the sign-in.
	a.is(a.resetByCode(m.email, a.resetCode(m.email), nextPassword), http.StatusOK, "")
	if a.loginStatus(m.email, nextPassword) != http.StatusOK {
		t.Error("the password set by code does not sign in")
	}
	second := a.emailSignIn(a.newEmail())
	a.is(a.do(resetWith(a.resetToken(second.email), newPassword)), http.StatusOK, "")
	if a.loginStatus(second.email, newPassword) != http.StatusOK {
		t.Error("the password set by link does not sign in")
	}
	// An address confirmed stays confirmed, and the new password stays when
	// its owner next signs in with a code.
	a.afterResend()
	a.is(a.verifyEmail(m.email, a.emailCode(m.email)), http.StatusOK, "")
	if a.loginStatus(m.email, nextPassword) != http.StatusOK {
		t.Error("a sign-in by code took the password of a confirmed address")
	}

	// Deleting the account asks for no password and takes its codes along.
	third := a.emailSignIn(a.newEmail())
	thirdID := a.userID(third.email)
	a.emailLinkCode(a.consented(third).accessToken, a.newEmail())
	a.is(a.do(deleteAccount(third)), http.StatusOK, "")
	if a.userExists(thirdID) || a.ownedRows(thirdID) != 0 || query[int](a, `SELECT count(*)::int FROM "EmailCode" WHERE "userId" = $1`, thirdID) != 0 {
		t.Error("the account or its rows are left")
	}
	// The address can sign up again.
	a.afterResend()
	a.is(a.verifyEmail(third.email, a.emailCode(third.email)), http.StatusCreated, "")
}

// The profile tells whether the address is confirmed, so that the app can
// offer to confirm it (AU).
func TestTheProfileTellsWhetherTheAddressIsConfirmed(t *testing.T) {
	t.Parallel()
	a, sms := phoneAPI(t, apiOptions{})
	told := func(what string, got answer, want bool) {
		t.Helper()
		a.is(got, http.StatusOK, "")
		if v, sent := userOf(got)["emailVerified"]; !sent || v != want {
			t.Errorf("%s: emailVerified %v (sent %t), want %t", what, v, sent, want)
		}
	}
	read := func(bearer string) answer {
		return a.do(call{method: http.MethodGet, path: "/api/v1/profile", mobile: true, bearer: bearer})
	}

	registered := a.mobileRegister(nil)
	told("never confirmed", read(registered.accessToken), false)
	a.is(a.confirmEmail(registered.accessToken, registered.email, a.emailLinkCode(registered.accessToken, registered.email)), http.StatusOK, "")
	told("confirmed in the profile", read(registered.accessToken), true)
	// The answer to a change of the profile is the same object.
	told("after a change", a.do(call{method: http.MethodPatch, path: "/api/v1/profile", mobile: true, bearer: registered.accessToken, body: map[string]any{"name": "Ali"}}), true)

	told("made by an e-mailed code", read(a.consented(a.emailSignIn(a.newEmail())).accessToken), true)

	byPhone := a.consented(mobileSession{accessToken: a.phoneSignIn(sms, testPhone).text("accessToken")})
	told("without an address", read(byPhone.accessToken), false)
	address := a.newEmail()
	a.is(a.confirmEmail(byPhone.accessToken, address, a.emailLinkCode(byPhone.accessToken, address)), http.StatusOK, "")
	told("an address linked", read(byPhone.accessToken), true)
}
