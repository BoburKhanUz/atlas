//go:build integration

// The store reviewers' sign-in to a demo account (RV,
// docs/plan/RV-store-reviewers.md): it opens demo accounts and nothing else,
// nothing else opens them, and they can neither buy nor be taken over.

package httpapi_test

import (
	"net/http"
	"net/url"
	"strings"
	"testing"
	"time"

	"lookly/internal/apierr"
	"lookly/internal/auth"
	"lookly/internal/platform"
)

const (
	demoLoginPath = "/api/v1/auth/demo/login"
	demoEmail     = "reviewer@demo.test.local"
	demoPassword  = "store-reviewer-pass-1"
	msgDemo       = "Demo hisobda bu amal yopiq."
)

// demoAccount makes a demo account as lookly demo-seed does (its own tests
// run the command itself): the marked user, past the consent step.
func (a *api) demoAccount(email, password string) string {
	a.t.Helper()
	hash, err := auth.HashPassword(password)
	if err != nil {
		a.t.Fatal(err)
	}
	id := platform.NewID()
	a.exec(`INSERT INTO "User" (id, email, "birthDate", "updatedAt") VALUES ($1, $2, '1995-01-01', now())`, id, email)
	a.exec(`INSERT INTO "DemoAccount" ("userId", "passwordHash") VALUES ($1, $2)`, id, hash)
	a.exec(`INSERT INTO "UserProfile" (id, "userId", "updatedAt") VALUES ($1, $2, now())`, platform.NewID(), id)
	a.exec(`INSERT INTO "LegalConsent" (id, "userId", version, "ageConfirmed") VALUES ($1, $2, $3, true)`, platform.NewID(), id, currentConsent["acceptedLegalVersion"])
	return id
}

func (a *api) demoSwitch(token string, on bool) {
	a.t.Helper()
	switches := featureSwitches(true, false, true, true)
	switches["demoSignIn"] = on
	a.is(a.putSettings(token, "features", switches), http.StatusOK, "")
}

func (a *api) demoLogin(email, password string) answer {
	a.t.Helper()
	return a.do(call{path: demoLoginPath, mobile: true, body: map[string]any{"email": email, "password": password, "deviceName": "Reviewer"}})
}

func (a *api) reviewer() mobileSession {
	a.t.Helper()
	got := a.demoLogin(demoEmail, demoPassword)
	a.is(got, http.StatusOK, "")
	return mobileSession{email: demoEmail, accessToken: got.text("accessToken"), refreshToken: got.text("refreshToken"), answer: got}
}

func (a *api) sessionsOf(id string) int {
	a.t.Helper()
	return query[int](a, `SELECT count(*)::int FROM "SessionFamily" WHERE "userId" = $1 AND "revokedAt" IS NULL`, id)
}

func TestAReviewerSignsInToTheDemoAccountWhileTheSwitchIsOn(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	id := a.demoAccount(demoEmail, demoPassword)
	token := a.signedInAdmin()

	// Off until the owner turns it on, and the app is told so.
	a.is(a.demoLogin(demoEmail, demoPassword), http.StatusServiceUnavailable, apierr.FeatureDisabled)
	app := func() any {
		return a.appAsks("ios", "1.2.0", "/api/v1/app/version").body["features"].(map[string]any)["demoSignIn"]
	}
	if app() != false {
		t.Error("the app is offered a sign-in that is off")
	}
	a.demoSwitch(token, true)
	if app() != true {
		t.Error("the app is not told that the sign-in is on")
	}

	// An older panel, which does not know the switch, leaves it as it is.
	a.is(a.putSettings(token, "features", featureSwitches(true, false, true, true)), http.StatusOK, "")
	a.is(a.demoLogin(strings.ToUpper(demoEmail), demoPassword), http.StatusOK, "")
	m := a.reviewer()
	if len(m.answer.cookies) != 0 {
		t.Errorf("cookies %v", m.answer.cookies)
	}
	me := a.do(call{method: http.MethodGet, path: "/api/v1/auth/me", mobile: true, bearer: m.accessToken})
	a.is(me, http.StatusOK, "")
	if !strings.Contains(string(me.raw), id) {
		t.Errorf("signed in to another account: %s", me.raw)
	}
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/wardrobe/items", mobile: true, bearer: m.accessToken}), http.StatusOK, "")
	a.is(a.refreshMobile(m.refreshToken), http.StatusOK, "")

	a.demoSwitch(token, false)
	a.is(a.demoLogin(demoEmail, demoPassword), http.StatusServiceUnavailable, apierr.FeatureDisabled)
	if strings.Contains(a.logs(), demoPassword) || strings.Contains(a.logs(), demoEmail) {
		t.Error("the log holds the reviewers' credentials")
	}
}

// The app only: no cookie session, so no way to the website's checkout.
func TestTheDemoSignInIsTheAppsOnly(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	id := a.demoAccount(demoEmail, demoPassword)
	a.demoSwitch(a.signedInAdmin(), true)
	got := a.do(call{path: demoLoginPath, body: map[string]any{"email": demoEmail, "password": demoPassword}})
	a.is(got, http.StatusForbidden, apierr.Forbidden)
	if n := a.sessionsOf(id); n != 0 || len(got.cookies) != 0 {
		t.Errorf("%d sessions, cookies %v", n, got.cookies)
	}
}

// Real accounts are out of its reach: whatever their own password is, they
// are answered exactly as an address nobody has.
func TestTheDemoSignInOpensNoOrdinaryAccount(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.demoAccount(demoEmail, demoPassword)
	a.demoSwitch(a.signedInAdmin(), true)
	real := a.mobileRegister(nil)
	id := a.userID(real.email)
	before := a.sessionsOf(id)
	bare := func(got answer) string {
		a.is(got, http.StatusUnauthorized, apierr.Unauthorized)
		return got.body["error"].(string)
	}
	for name, got := range map[string]answer{
		"a real account, its own password":  a.demoLogin(real.email, password),
		"a real account, the demo password": a.demoLogin(real.email, demoPassword),
		"an address nobody has":             a.demoLogin("nobody@test.local", demoPassword),
		"the demo account, a wrong one":     a.demoLogin(demoEmail, password),
	} {
		if msg := bare(got); msg != msgBadLogin {
			t.Errorf("%s: %q", name, msg)
		}
	}
	if n := a.sessionsOf(id); n != before {
		t.Errorf("the real account has %d sessions, had %d", n, before)
	}
	// And its own sign-in works as before.
	a.is(a.do(call{path: "/api/v1/auth/login", mobile: true, body: map[string]any{"email": real.email, "password": password}}), http.StatusOK, "")
}

// The ordinary ways to sign in never open a demo account: not the password
// sign-in of older apps, even with a password on the user's own row, not a code
// sent to its address, and its address cannot be registered.
func TestNoOtherSignInOpensADemoAccount(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	id := a.demoAccount(demoEmail, demoPassword)
	a.demoSwitch(a.signedInAdmin(), true)
	login := func(pw string) answer {
		return a.do(call{path: "/api/v1/auth/login", mobile: true, body: map[string]any{"email": demoEmail, "password": pw}})
	}
	a.is(login(demoPassword), http.StatusUnauthorized, apierr.Unauthorized)

	code := a.verifyEmail(demoEmail, a.emailCode(demoEmail))
	a.is(code, http.StatusForbidden, apierr.Forbidden)
	if code.body["error"] != msgDemo {
		t.Errorf("the code's answer %q", code.body["error"])
	}
	if a.emailConfirmed(id) {
		t.Error("the refused sign-in confirmed the address")
	}

	hash, err := auth.HashPassword("another-pass-99")
	if err != nil {
		t.Fatal(err)
	}
	a.exec(`UPDATE "User" SET "passwordHash" = $2 WHERE id = $1`, id, hash)
	a.is(login("another-pass-99"), http.StatusForbidden, apierr.Forbidden)
	a.is(a.demoLogin(demoEmail, "another-pass-99"), http.StatusUnauthorized, apierr.Unauthorized)

	a.is(a.do(call{path: "/api/v1/auth/register", mobile: true, body: registration(demoEmail)}), http.StatusConflict, apierr.Conflict)
	if n := a.sessionsOf(id); n != 0 {
		t.Errorf("%d sessions", n)
	}
	a.reviewer() // still opens for the reviewer
}

// "Forgot the password" for a demo account's address is answered as for an
// address without an account, and changes nothing of it.
func TestAResetNeverTouchesADemoAccount(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	id := a.demoAccount(demoEmail, demoPassword)
	a.demoSwitch(a.signedInAdmin(), true)
	m := a.reviewer()
	a.is(a.do(forgot(demoEmail)), http.StatusOK, "")
	a.is(a.do(call{path: resetCodePath, mobile: true, body: map[string]any{"email": demoEmail}}), http.StatusOK, "")
	for _, kind := range []string{"password_reset_mail", "password_reset_code_mail"} {
		if got := a.lastJob(kind)["userId"]; got != "" {
			t.Errorf("%s is for %q", kind, got)
		}
	}
	// Nor with a code that is there all the same.
	box := &outbox{}
	if err := a.codeMailer(box).SendResetCode(t.Context(), id, time.Now()); err != nil {
		t.Fatal(err)
	}
	code := codeOf(t, box, demoEmail, "Lookly: parolni tiklash kodi")
	a.is(a.resetByCode(demoEmail, code, newPassword), http.StatusBadRequest, apierr.EmailCodeExpired)
	if query[int](a, `SELECT count(*)::int FROM "User" WHERE id = $1 AND "passwordHash" IS NULL AND "birthDate" IS NOT NULL`, id) != 1 || a.emailConfirmed(id) {
		t.Error("the reset changed the demo account")
	}
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/wardrobe/items", mobile: true, bearer: m.accessToken}), http.StatusOK, "")
}

func TestFailedDemoSignInsAreLimited(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{trustProxy: true})
	a.demoAccount(demoEmail, demoPassword)
	a.demoSwitch(a.signedInAdmin(), true)
	from := func(address, email, pw string) answer {
		return a.do(call{path: demoLoginPath, mobile: true, body: map[string]any{"email": email, "password": pw}, headers: map[string]string{"X-Forwarded-For": address}})
	}
	// A right password is not counted.
	for range 12 {
		a.is(from("10.1.1.1", demoEmail, demoPassword), http.StatusOK, "")
	}
	for range 10 {
		a.is(from("10.1.2.1", demoEmail, "wrong-password-1"), http.StatusUnauthorized, apierr.Unauthorized)
	}
	limited := from("10.1.2.1", demoEmail, demoPassword)
	a.is(limited, http.StatusTooManyRequests, apierr.RateLimited)
	if limited.header.Get("Retry-After") == "" {
		t.Error("no Retry-After")
	}
	// Only there: nobody locks the reviewers out from elsewhere.
	a.is(from("10.1.3.1", demoEmail, demoPassword), http.StatusOK, "")
	// One address, many e-mails.
	for i := range 20 {
		a.is(from("10.1.4.1", "x"+string(rune('a'+i))+"@test.local", demoPassword), http.StatusUnauthorized, apierr.Unauthorized)
	}
	a.is(from("10.1.4.1", "other@test.local", demoPassword), http.StatusTooManyRequests, apierr.RateLimited)
}

func TestABlockedDemoAccountIsClosedAtOnce(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	id := a.demoAccount(demoEmail, demoPassword)
	token := a.signedInAdmin()
	a.demoSwitch(token, true)
	m := a.reviewer()
	a.is(a.adminBlock(token, id, map[string]any{"reason": "other", "note": "Tekshiruv tugadi"}), http.StatusOK, "")
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/wardrobe/items", mobile: true, bearer: m.accessToken}), http.StatusForbidden, apierr.AccountBlocked)
	a.is(a.demoLogin(demoEmail, demoPassword), http.StatusForbidden, apierr.AccountBlocked)
	// A wrong password does not learn of the block.
	a.is(a.demoLogin(demoEmail, "wrong-password-1"), http.StatusUnauthorized, apierr.Unauthorized)
}

// Payments on for everyone: still nothing for a demo account, on any way to
// Premium, and the app does not offer it.
func TestADemoAccountCannotBuyOrStartPremium(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	id := a.demoAccount(demoEmail, demoPassword)
	token := a.premiumAdmin()
	a.paymentsOn(token)
	a.demoSwitch(token, true)
	m := a.reviewer()

	for path, body := range map[string]any{
		"/api/v1/subscription/trial":   nil,
		"/api/v1/subscription/google":  map[string]any{"productId": "premium", "purchaseToken": "token-1234567890"},
		"/api/v1/subscription/apple":   map[string]any{"transactionId": "2000000000000001"},
		"/api/v1/subscription/restore": map[string]any{},
		"/api/v1/billing/checkout":     map[string]any{"plan": "monthly", "provider": "click"},
	} {
		got := a.do(call{path: path, mobile: true, bearer: m.accessToken, body: body})
		a.is(got, http.StatusForbidden, apierr.Forbidden)
		if got.body["error"] != msgDemo {
			t.Errorf("%s: %q", path, got.body["error"])
		}
	}
	// The service refuses by itself too, should a route forget to.
	if on, err := a.subs.PaymentsEnabled(t.Context(), id); err != nil || on {
		t.Errorf("payments for the demo account: %v %v", on, err)
	}
	if _, err := a.subs.StartTrial(t.Context(), id); err == nil {
		t.Error("the trial started")
	}
	e := a.entitlement(m)
	if e["paymentsEnabled"] != false || e["trialAvailable"] != false || e["storeToken"] != nil || len(e["lockedFeatures"].([]any)) != 0 {
		t.Errorf("entitlement %v", e)
	}
	for _, table := range []string{"Subscription", "SubscriptionAccount", "SubscriptionEvent", "PaymentOrder"} {
		if n := query[int](a, `SELECT count(*)::int FROM "`+table+`"`); n != 0 {
			t.Errorf("%d rows in %s", n, table)
		}
	}
	// It is no test account either, and one put on the list has no payments.
	a.refused(a.putPayments(token, "test-accounts", map[string]any{"userIds": []string{id}}), "userIds.0", "Bu do‘kon tekshiruvchilarining demo hisobi: unda to‘lovlar yoqilmaydi.")
	// An ordinary account beside it buys as before.
	a.is(a.startTrial(a.mobileRegister(nil)), http.StatusCreated, "")
}

// Whoever has the reviewers' password cannot make the account theirs.
func TestADemoAccountKeepsItsWaysToSignIn(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	id := a.demoAccount(demoEmail, demoPassword)
	a.demoSwitch(a.signedInAdmin(), true)
	m := a.reviewer()
	for path, body := range map[string]any{
		"/api/v1/profile/phone/code":           map[string]any{"phone": "+998901234567"},
		"/api/v1/profile/phone/verify":         map[string]any{"phone": "+998901234567", "code": "123456"},
		"/api/v1/profile/email/code":           map[string]any{"email": "mine@test.local"},
		"/api/v1/profile/email/verify":         map[string]any{"email": "mine@test.local", "code": "123456"},
		"/api/v1/profile/password":             map[string]any{"currentPassword": demoPassword, "newPassword": "taken-over-pass-1"},
		"/api/v1/profile/method-proof/code":    map[string]any{"channel": "email"},
		"/api/v1/profile/method-proof/verify":  map[string]any{"channel": "email", "code": "123456"},
		"/api/v1/profile/telegram/link":        nil,
		"/api/v1/profile/telegram/link/verify": map[string]any{"code": "123456"},
	} {
		got := a.do(call{path: path, mobile: true, bearer: m.accessToken, body: body})
		a.is(got, http.StatusForbidden, apierr.Forbidden)
		if got.body["error"] != msgDemo {
			t.Errorf("%s: %q", path, got.body["error"])
		}
	}
	if got := query[string](a, `SELECT email || coalesce(phone, '') || coalesce("passwordHash", '') FROM "User" WHERE id = $1`, id); got != demoEmail {
		t.Errorf("the account's ways to sign in: %s", got)
	}
}

// A reviewer must be able to try the deletion: it works, and takes the
// demo sign-in with it.
func TestADemoAccountCanBeDeletedInTheApp(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	id := a.demoAccount(demoEmail, demoPassword)
	a.demoSwitch(a.signedInAdmin(), true)
	m := a.reviewer()
	a.is(a.do(call{method: http.MethodDelete, path: "/api/v1/account", mobile: true, bearer: m.accessToken}), http.StatusOK, "")
	if a.userExists(id) || query[int](a, `SELECT count(*)::int FROM "DemoAccount"`) != 0 {
		t.Error("something of the account is left")
	}
	a.is(a.demoLogin(demoEmail, demoPassword), http.StatusUnauthorized, apierr.Unauthorized)
}

// Demo accounts are apart from the users: what they hold is their own, and
// the panel's figures do not count them; the users' list marks them.
func TestDemoAccountsAreApartFromTheUsers(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	real := a.mobileRegister(nil)
	realID := a.userID(real.email)
	now := a.databaseAtNoon().Add(-24 * time.Hour)
	// In this period and in the one before it, which the panel compares with.
	fillAt := func(id string, now time.Time) {
		a.insertStatisticsItem(id, "shirt", `["white"]`, now, true, true)
		a.insertOccasionGeneration(id, now, "work", 3)
		a.insertFeedback(id, a.insertStatisticsOutfit(id, now, now), "liked", now)
		a.insertMessage(id, "user", now)
		a.insertActiveDay(id, now)
		a.insertSession(id, "mobile", now)
		a.insertPurchaseCheck(id, now, "ready", true)
		a.exec(`UPDATE "User" SET "createdAt" = $2 WHERE id = $1`, id, now.UTC())
	}
	before := now.Add(-9 * 24 * time.Hour)
	fill := func(id string) { fillAt(id, before); fillAt(id, now) }
	fill(realID)
	figures := func() map[string]string {
		out := map[string]string{}
		week := url.Values{"period": {"7d"}}
		for name, got := range map[string]answer{
			"dashboard": a.adminDashboard(token, week), "wardrobe": a.adminStatistics(token, "wardrobe", week),
			"outfits": a.adminStatistics(token, "outfits", week), "analytics": a.adminInsight(token, "analytics", nil),
		} {
			a.is(got, http.StatusOK, "")
			out[name] = string(got.raw)
		}
		return out
	}
	without := figures()
	same := func() {
		for name, got := range figures() {
			if got != without[name] {
				t.Errorf("%s counts the demo account:\n%s\nwas\n%s", name, got, without[name])
			}
		}
	}
	id := a.demoAccount(demoEmail, demoPassword)
	fill(id)
	same()
	a.exec(`UPDATE "User" SET "createdAt" = $2 WHERE id = $1`, id, before.UTC()) // new in the period before
	same()

	list := a.adminUsers(token, nil)
	a.is(list, http.StatusOK, "")
	marks := map[string]any{}
	for _, u := range list.body["users"].([]any) {
		row := u.(map[string]any)
		marks[row["id"].(string)] = row["demo"]
	}
	if marks[id] != true || marks[realID] != false {
		t.Errorf("marks %v", marks)
	}
}

func TestADemoAccountAndAUserSeeNothingOfEachOther(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	real := a.mobileRegister(nil)
	realID, id := a.userID(real.email), a.demoAccount(demoEmail, demoPassword)
	a.demoSwitch(a.signedInAdmin(), true)
	m := a.reviewer()
	for _, owner := range []string{realID, id} {
		a.insertStatisticsItem(owner, "shirt", `["white"]`, time.Now(), true, false)
	}
	item := func(owner string) string {
		return query[string](a, `SELECT id FROM "WardrobeItem" WHERE "userId" = $1`, owner)
	}
	read := func(s mobileSession, itemID string) answer {
		return a.do(call{method: http.MethodGet, path: "/api/v1/wardrobe/items/" + itemID, contract: "/api/v1/wardrobe/items/{id}", mobile: true, bearer: s.accessToken})
	}
	a.is(read(m, item(realID)), http.StatusNotFound, apierr.NotFound)
	a.is(read(real, item(id)), http.StatusNotFound, apierr.NotFound)
	a.is(read(m, item(id)), http.StatusOK, "")
}
