//go:build integration

package httpapi_test

import (
	"encoding/json"
	"fmt"
	"maps"
	"net/http"
	"strconv"
	"strings"
	"testing"
	"time"

	"lookly/internal/apierr"
	"lookly/internal/config"
	"lookly/internal/httpapi"
	"lookly/internal/stores/storestest"
)

// The payments' audience and the test accounts (P1-D, docs/plan/H1-P1.md;
// ADR 0023). Which payment each account can make is the matrix's
// (payment_gate_matrix_integration_test.go); here are the admin panel's
// rules, what the panel shows, and what a test purchase never touches.

const (
	msgNoPublicSales = "Bu sinov serveri: bu yerda to‘lovlarni hamma uchun yoqib bo‘lmaydi. “Sinov hisoblari”ni tanlang."
	msgNoSuchAccount = "Bunday foydalanuvchi topilmadi. ID’ni tekshiring."
	msgWrongID       = "Foydalanuvchi ID’si noto‘g‘ri."
	msgTwice         = "Bu hisob ro‘yxatda bor."
	msgTooMany       = "Sinov hisoblari 20 tadan oshmasin."
)

func (a *api) paymentsBody(token string) map[string]any {
	a.t.Helper()
	got := a.adminPayments(token)
	a.is(got, http.StatusOK, "")
	return got.body["payments"].(map[string]any)
}

// The list of the test accounts: saved whole, only of accounts that exist,
// shown with a masked contact, audited; an account deleted since is shown
// without one and must go before the next save.
func TestTheAdminKeepsTheTestAccounts(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.premiumAdmin()
	first, second := a.mobileRegister(nil), a.mobileRegister(nil)
	firstID, secondID := a.userID(first.email), a.userID(second.email)
	save := func(ids ...any) answer {
		return a.putPayments(token, "test-accounts", map[string]any{"userIds": append([]any{}, ids...)})
	}

	many := make([]any, 21)
	for i := range many {
		many[i] = fmt.Sprintf("cuser%d", i)
	}
	a.refused(save(many...), "userIds", msgTooMany)
	a.refused(save(firstID, "cnobody00000000000000000"), "userIds.1", msgNoSuchAccount)
	a.refused(save(firstID, first.email), "userIds.1", msgWrongID)
	a.refused(save(firstID, "a,b"), "userIds.1", msgWrongID)
	a.refused(save(firstID, ""), "userIds.1", msgWrongID)
	a.refused(save(firstID, 5), "userIds.1", msgWrongID)
	a.refused(save(firstID, secondID, firstID), "userIds.2", msgTwice)
	a.is(a.putPayments(token, "test-accounts", map[string]any{}), http.StatusBadRequest, "VALIDATION_ERROR")
	if got := a.paymentsBody(token)["testAccounts"].([]any); len(got) != 0 {
		t.Fatalf("a refused save stored %v", got)
	}

	a.is(save(secondID, firstID), http.StatusOK, "")
	// The contact is masked: the panel's reader needs to recognise it, not
	// to have it.
	masked := func(email string) string { return email[:1] + "***@test.local" }
	want := fmt.Sprintf(`[{"contact":%q,"id":%q},{"contact":%q,"id":%q}]`, masked(second.email), secondID, masked(first.email), firstID)
	shown := func() string {
		raw, err := json.Marshal(a.paymentsBody(token)["testAccounts"])
		if err != nil {
			t.Fatal(err)
		}
		return string(raw)
	}
	if got := shown(); got != want {
		t.Errorf("the accounts\n got %s\nwant %s", got, want)
	}

	a.exec(`DELETE FROM "User" WHERE id = $1`, secondID)
	want = fmt.Sprintf(`[{"contact":null,"id":%q},{"contact":%q,"id":%q}]`, secondID, masked(first.email), firstID)
	if got := shown(); got != want {
		t.Errorf("after an account was deleted\n got %s\nwant %s", got, want)
	}
	// Accounts deleted since never keep another from being added or taken
	// off (the panel sends the whole list each time); a deleted one that is
	// not on the list is refused like any unknown id.
	third, fourth := a.mobileRegister(nil), a.mobileRegister(nil)
	thirdID, fourthID := a.userID(third.email), a.userID(fourth.email)
	a.is(save(secondID, firstID, thirdID), http.StatusOK, "")
	a.exec(`DELETE FROM "User" WHERE id = ANY($1)`, []string{thirdID, fourthID})
	a.is(save(secondID, thirdID), http.StatusOK, "")
	a.refused(save(secondID, thirdID, fourthID), "userIds.2", msgNoSuchAccount)
	a.is(save(thirdID), http.StatusOK, "")
	a.refused(save(thirdID, secondID), "userIds.1", msgNoSuchAccount)
	a.is(save(), http.StatusOK, "")
	if got := shown(); got != "[]" {
		t.Errorf("after the list was cleared: %s", got)
	}

	sameAudits(t, a.settingAudits(), [][3]any{
		{"payments.testAccounts", nil, secondID + "," + firstID},
		{"payments.testAccounts", secondID + "," + firstID, secondID + "," + firstID + "," + thirdID},
		{"payments.testAccounts", secondID + "," + firstID + "," + thirdID, secondID + "," + thirdID},
		{"payments.testAccounts", secondID + "," + thirdID, thirdID},
		{"payments.testAccounts", thirdID, nil},
	})
}

// Whom payments are on for is a Super Admin's to choose.
func TestAnAdminChoosesNeitherTheAudienceNorTheTestAccounts(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.premiumAdmin()
	id := a.userID(a.mobileRegister(nil).email)
	a.newAdminWithRole("helper@lookly.uz")
	helper, _ := a.adminFirstSignIn("helper@lookly.uz", adminPassword)
	a.is(a.putPayments(helper, "audience", map[string]any{"audience": "listed"}), http.StatusForbidden, "FORBIDDEN")
	a.is(a.putPayments(helper, "test-accounts", map[string]any{"userIds": []string{id}}), http.StatusForbidden, "FORBIDDEN")
	if p := a.paymentsBody(token); p["audienceStored"] != "off" || len(p["testAccounts"].([]any)) != 0 {
		t.Errorf("an Admin's save was kept: %v, %v", p["audienceStored"], p["testAccounts"])
	}
}

// The locks and limits themselves, not only what the entitlement says of
// them: while payments are on for the test accounts, nobody else is locked
// or limited; a test purchase opens them for a test account, and off the
// list opens nothing, nor does it use up the account's trial.
func TestTheLocksAndLimitsFollowTheAudience(t *testing.T) {
	t.Parallel()
	google := storestest.NewGoogle(t)
	a := newAPI(t, apiOptions{env: config.Production, google: google, colorProfile: true})
	token := a.premiumAdmin()
	tester, other := a.mobileRegister(nil), a.mobileRegister(nil)
	testerID, otherID := a.userID(tester.email), a.userID(other.email)
	a.is(a.putPayments(token, "limits", map[string]any{"free": tierLimits(10, 30, 10, 10), "premium": tierLimits(50, 30, 50, 10), "freeWardrobeItems": 10}), http.StatusOK, "")
	a.paymentsListed(token, testerID)
	a.fill(testerID, 10)
	a.fill(otherID, 10)
	shirt := picture(t, whiteShirt)
	is := func(when string, m mobileSession, open bool) {
		t.Helper()
		colour, upload := http.StatusOK, http.StatusAccepted
		var colourCode, uploadCode apierr.Code
		if !open {
			colour, colourCode, upload, uploadCode = http.StatusForbidden, "PREMIUM_REQUIRED", http.StatusForbidden, "WARDROBE_LIMIT_REACHED"
		}
		t.Log(when)
		a.is(a.do(call{method: http.MethodGet, path: "/api/v1/color-profile", mobile: true, bearer: m.accessToken}), colour, colourCode)
		a.is(a.do(uploadCall(t, m, "", filePart("shirt.png", "image/png", shirt))), upload, uploadCode)
	}
	is("a free test account", tester, false)
	is("another account", other, true)

	start, end := period(1)
	account := a.entitlement(tester)["storeAccountToken"].(string)
	google.SetSubscription(testBundleID, "gp-test", testPurchase(storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", account, start, end, true)))
	a.is(a.googleSubmit(tester, "gp-test"), http.StatusOK, "")
	is("a test account with a test purchase", tester, true)

	a.testAccounts(token)
	a.audience(token, "everyone")
	is("off the list, payments on for everyone", tester, false)

	// Its trial is still its own, and counts as one: the test purchase
	// beside it is no payment.
	a.is(a.startTrial(tester), http.StatusCreated, "")
	if c := a.paymentsBody(token)["counts"].(map[string]any); c["premiumUsers"] != 1.0 || c["trialUsers"] != 1.0 {
		t.Errorf("counts %v, want one user, in a trial", c)
	}
}

// A period paid on the website starts at once: it never waits for a test
// purchase to end.
func TestAWebsitePaymentDoesNotWaitForATestPurchase(t *testing.T) {
	t.Parallel()
	google := storestest.NewGoogle(t)
	a := newAPI(t, apiOptions{env: config.Production, google: google})
	token := a.premiumAdmin()
	a.paymentsOn(token)
	m, user, account := a.storeUser()
	a.testAccounts(token, user)
	start, end := period(6)
	google.SetSubscription(testBundleID, "gp-test", testPurchase(storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", account, start, end, true)))
	a.is(a.googleSubmit(m, "gp-test"), http.StatusOK, "")

	order := a.checkout(a.webOf(m), "monthly", "click").body["order"].(map[string]any)["id"].(string)
	prepared := a.click(clickPrepare, clickForm("0", "7001", order, "", "49000.00", "0", testClickSecret))
	clickError(t, prepared, 0)
	prepareID := strconv.FormatFloat(prepared.body["merchant_prepare_id"].(float64), 'f', 0, 64)
	clickError(t, a.click(clickDone, clickForm("1", "7001", order, prepareID, "49000.00", "0", testClickSecret)), 0)
	if !query[bool](a, `SELECT "startsAt" <= now() AT TIME ZONE 'UTC' AND "endsAt" < now() AT TIME ZONE 'UTC' + interval '2 months'
		FROM "Subscription" WHERE "userId" = $1 AND source = 'click'`, user) {
		t.Error("the month paid for waits for the test purchase to end")
	}
}

// A staging server never sells to everyone: the save is refused, and a
// stored "everyone" (a restored copy of production's database) counts as
// off, shown as such to the admin.
func TestStagingSellsToTheTestAccountsAtMost(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{env: config.Staging})
	token := a.premiumAdmin()
	m := a.mobileRegister(nil)
	a.paymentsListed(token, a.userID(m.email))
	a.refused(a.putPayments(token, "audience", map[string]any{"audience": "everyone"}), "audience", msgNoPublicSales)
	if p := a.paymentsBody(token); p["audience"] != "listed" {
		t.Errorf("after the refusal: %v", p["audience"])
	}
	if !a.entitlement(m)["paymentsEnabled"].(bool) {
		t.Error("payments are off for the test account")
	}
	a.exec(`UPDATE "AppSetting" SET value = 'everyone' WHERE key = 'payments.audience'`)
	a.testAccounts(token, a.userID(m.email)) // the save reads the settings again
	if p := a.paymentsBody(token); p["audience"] != "off" || p["audienceStored"] != "everyone" {
		t.Errorf("a stored everyone on staging: in force %v, stored %v", p["audience"], p["audienceStored"])
	}
	if a.entitlement(m)["paymentsEnabled"].(bool) {
		t.Error("a stored everyone turned payments on, on staging")
	}
}

// While payments are on for the test accounts, the website sells to them
// alone: a signed-in one sees the prices and can order, everybody else sees
// nothing on sale and is refused.
func TestTheWebsiteSellsToTheTestAccounts(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.premiumAdmin()
	listed, other := a.mobileRegister(nil), a.mobileRegister(nil)
	a.paymentsListed(token, a.userID(listed.email))
	listedWeb, otherWeb := a.webOf(listed), a.webOf(other)

	plans := func(cookies map[string]string) map[string]any {
		t.Helper()
		got := a.do(call{method: http.MethodGet, path: "/api/v1/billing/plans", cookies: cookies})
		a.is(got, http.StatusOK, "")
		if cc := got.header.Get("Cache-Control"); cc != "no-store" {
			t.Errorf("the plans differ per caller but are Cache-Control %q", cc)
		}
		return got.body
	}
	if p := plans(webCookies(listedWeb)); p["enabled"] != true || p["monthlyTiyin"] != float64(monthlyTiyin) || len(p["providers"].([]any)) != 2 {
		t.Errorf("a test account's plans: %v", p)
	}
	for name, cookies := range map[string]map[string]string{
		"another account": webCookies(otherWeb), "nobody": nil, "a broken session": {httpapi.AccessCookie: "not.a.session"},
	} {
		if p := plans(cookies); p["enabled"] != false || p["monthlyTiyin"] != nil || len(p["providers"].([]any)) != 0 {
			t.Errorf("%s's plans: %v", name, p)
		}
	}
	a.is(a.checkout(listedWeb, "monthly", "click"), http.StatusCreated, "")
	a.is(a.checkout(otherWeb, "monthly", "click"), http.StatusServiceUnavailable, "FEATURE_DISABLED")

	// The free tier's locks are the same: only the test account has them.
	if e := a.entitlement(other); e["paymentsEnabled"] != false || e["limits"].(map[string]any)["wardrobeItems"] != nil {
		t.Errorf("another account's limits: %v", e)
	}
	if e := a.entitlement(listed); e["paymentsEnabled"] != true || e["limits"].(map[string]any)["wardrobeItems"] == nil {
		t.Errorf("the test account's limits: %v", e)
	}
}

// Off the list, a test purchase gives no Premium and a paid one stays; it
// is in no count at any time, and the admin sees it marked.
func TestATestPurchaseCountsOnlyForATestAccount(t *testing.T) {
	t.Parallel()
	google, chain := storestest.NewGoogle(t), storestest.NewAppleChain(t, storestest.Options{})
	a := newAPI(t, apiOptions{env: config.Production, google: google, apple: chain})
	token := a.premiumAdmin()
	a.paymentsOn(token)
	tester, testerID, testerAccount := a.storeUser()
	payer, payerID, payerAccount := a.storeUser()
	a.testAccounts(token, testerID, payerID)
	start, end := period(1)
	_, later := period(2)

	google.SetSubscription(testBundleID, "gp-test", testPurchase(storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", testerAccount, start, end, true)))
	a.is(a.googleSubmit(tester, "gp-test"), http.StatusOK, "")
	google.SetSubscription(testBundleID, "gp-paid", storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", payerAccount, start, end, true))
	a.is(a.googleSubmit(payer, "gp-paid"), http.StatusOK, "")
	a.is(a.appleSubmit(payer, chain.Sign(t, storestest.Transaction(testBundleID, "Sandbox", "uz.lookly.premium.monthly", "7000000001", payerAccount, start, later))), http.StatusOK, "")

	ends := func(m mobileSession) (any, string) {
		e := a.entitlement(m)
		at, _ := e["endsAt"].(string)
		return e["tier"], at
	}
	is := func(when string, m mobileSession, tier string, at time.Time) {
		t.Helper()
		gotTier, gotAt := ends(m)
		parsed, err := time.Parse(time.RFC3339, gotAt)
		if gotTier != tier || (tier == "premium" && (err != nil || !parsed.Equal(at))) {
			t.Errorf("%s: %v until %q, want %s until %s", when, gotTier, gotAt, tier, at)
		}
	}
	is("a test account with a test purchase", tester, "premium", end)
	is("a test account with a paid and a test purchase", payer, "premium", later)

	counts := func(when string) {
		t.Helper()
		if c := a.paymentsBody(token)["counts"].(map[string]any); c["premiumUsers"] != 1.0 || c["trialUsers"] != 0.0 || c["refunded"] != 0.0 {
			t.Errorf("%s: counts %v, want the paid one alone", when, c)
		}
	}
	counts("on the list")
	marks := map[string]bool{} // "account source" → test
	list := a.do(call{method: http.MethodGet, path: "/api/admin/v1/subscriptions", cookies: adminCookies(token)})
	a.is(list, http.StatusOK, "")
	for _, r := range list.body["subscriptions"].([]any) {
		row := r.(map[string]any)
		marks[row["userId"].(string)+" "+row["source"].(string)] = row["test"].(bool)
	}
	if want := map[string]bool{testerID + " google_play": true, payerID + " google_play": false, payerID + " app_store": true}; !maps.Equal(marks, want) {
		t.Errorf("the list's test marks %v, want %v", marks, want)
	}
	card := func(id string) map[string]any {
		t.Helper()
		got := a.do(call{method: http.MethodGet, path: "/api/admin/v1/users/" + id + "/subscription", contract: "/api/admin/v1/users/{id}/subscription", cookies: adminCookies(token)})
		a.is(got, http.StatusOK, "")
		return got.body["subscription"].(map[string]any)
	}
	if c := card(testerID); c["premium"] != true || c["test"] != true || c["events"].([]any)[0].(map[string]any)["test"] != true {
		t.Errorf("the tester's card: %v", c)
	}

	a.testAccounts(token)
	is("off the list, a test purchase", tester, "free", time.Time{})
	is("off the list, the paid purchase", payer, "premium", end)
	counts("off the list")
	if c := card(testerID); c["premium"] != false || c["state"] != "none" || len(c["events"].([]any)) != 1 {
		t.Errorf("the tester's card off the list: %v", c)
	}
	if c := card(payerID); c["premium"] != true || c["test"] != false || c["source"] != "google_play" {
		t.Errorf("the payer's card off the list: %v", c)
	}

	// Back on the list, the same purchase counts again.
	a.testAccounts(token, testerID)
	is("back on the list", tester, "premium", end)
}

// A test purchase with a real purchase's id is another purchase: neither
// its submission nor its refund changes the real one, and the real one is
// not "in use" because of it.
func TestATestPurchaseNeverTouchesARealOne(t *testing.T) {
	t.Parallel()
	chain := storestest.NewAppleChain(t, storestest.Options{})
	a := newAPI(t, apiOptions{env: config.Production, apple: chain})
	token := a.premiumAdmin()
	a.paymentsOn(token)
	buyer, buyerID, buyerAccount := a.storeUser()
	tester, testerID, testerAccount := a.storeUser()
	a.testAccounts(token, testerID)
	start, end := period(1)
	const id = "8000000001"

	test := storestest.Transaction(testBundleID, "Sandbox", "uz.lookly.premium.monthly", id, testerAccount, start, end)
	a.is(a.appleSubmit(tester, chain.Sign(t, test)), http.StatusOK, "")
	real := storestest.Transaction(testBundleID, "Production", "uz.lookly.premium.monthly", id, buyerAccount, start, end)
	a.is(a.appleSubmit(buyer, chain.Sign(t, real)), http.StatusOK, "")

	refunded := maps.Clone(test)
	refunded["revocationDate"] = time.Now().UnixMilli()
	refunded["signedDate"] = time.Now().Add(time.Second).UnixMilli()
	if code := a.appleNotify(appleNotice(t, chain, "REFUND", "Sandbox", 0, refunded)); code != http.StatusOK {
		t.Fatalf("the test purchase's refund: %d", code)
	}
	if !a.premiumNow(buyerID) || tierOfUser(a, buyer) != "premium" {
		t.Error("a test purchase's refund took a real Premium")
	}
	if a.premiumNow(testerID) || tierOfUser(a, tester) != "free" {
		t.Error("the refunded test purchase still gives Premium")
	}
}

func tierOfUser(a *api, m mobileSession) any {
	a.t.Helper()
	return a.entitlement(m)["tier"]
}

// A notification that says one environment and carries a transaction of the
// other is not Apple's: nothing is recorded.
func TestAppleNotificationsOfMixedEnvironmentsAreRefused(t *testing.T) {
	t.Parallel()
	chain := storestest.NewAppleChain(t, storestest.Options{})
	a := newAPI(t, apiOptions{env: config.Production, apple: chain})
	token := a.premiumAdmin()
	a.paymentsOn(token)
	_, id, account := a.storeUser()
	a.testAccounts(token, id)
	start, end := period(1)
	for i, c := range [][2]string{{"Production", "Sandbox"}, {"Sandbox", "Production"}} {
		tx := storestest.Transaction(testBundleID, c[1], "uz.lookly.premium.monthly", fmt.Sprintf("810000000%d", i), account, start, end)
		if code := a.appleNotify(appleNotice(t, chain, "SUBSCRIBED", c[0], 0, tx)); code < 400 {
			t.Errorf("a %s notification of a %s transaction: %d, want a refusal", c[0], c[1], code)
		}
	}
	if n := query[int](a, `SELECT count(*)::int FROM "Subscription"`); n != 0 {
		t.Errorf("%d grants recorded", n)
	}
}

// The audit log of a saved list names the accounts by id only.
func TestTheAuditLogHoldsNoContactOfATestAccount(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.premiumAdmin()
	m := a.mobileRegister(nil)
	a.testAccounts(token, a.userID(m.email))
	for _, r := range a.adminAudit() {
		if strings.Contains(r.details, m.email) {
			t.Errorf("%s: %s", r.action, r.details)
		}
	}
}
