//go:build integration

package httpapi_test

import (
	"context"
	"crypto/md5" //nolint:gosec // Click's SHOP API signs with MD5; the test signs as Click does.
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"maps"
	"net/http"
	"net/http/httptest"
	"net/url"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/ai"
	"lookly/internal/contracttest"
	"lookly/internal/golden"
	"lookly/internal/httpapi"
	"lookly/internal/idempotency"
	"lookly/internal/payments"
	"lookly/internal/quota"
	"lookly/internal/stores/storestest"
	"lookly/internal/subscriptions"
	"lookly/internal/wardrobe"
)

// Premium (B11, docs/plan/B11.md): the payments audience, the trial, the
// Premium-only features and limits, the website's checkout with Click and
// Payme, the stores' purchases and notifications, and the admin panel's
// page. Every request goes through the real router and gate, and every
// answer is checked against the contract.

const (
	monthlyTiyin = 4_900_000  // 49 000 so‘m
	yearlyTiyin  = 49_000_000 // 490 000 so‘m
	clickPrepare = "/api/v1/payments/click/prepare"
	clickDone    = "/api/v1/payments/click/complete"
	paymePath    = "/api/v1/payments/payme"
	rtdnPath     = "/api/v1/payments/google/rtdn"
	applePath    = "/api/v1/payments/apple/notifications"
)

// paymentKeysNone: no website provider configured.
var paymentKeysNone = payments.Keys{ClickCheckoutURL: "https://my.click.uz/services/pay", PaymeCheckoutURL: "https://checkout.test.paycom.uz", PublicBaseURL: testSiteOrigin}

// premiumAdmin signs a Super Admin in.
func (a *api) premiumAdmin() string {
	a.t.Helper()
	return a.signedInAdmin()
}

func (a *api) putPayments(token, part string, body any) answer {
	a.t.Helper()
	return a.do(call{method: http.MethodPut, path: "/api/admin/v1/payments/" + part, body: body, cookies: adminCookies(token), headers: a.adminHeaders()})
}

func (a *api) adminPayments(token string) answer {
	a.t.Helper()
	return a.do(call{method: http.MethodGet, path: "/api/admin/v1/payments", cookies: adminCookies(token), headers: a.adminHeaders()})
}

// paymentsOn saves both prices and turns payments on.
func (a *api) paymentsOn(token string) {
	a.t.Helper()
	a.is(a.putPayments(token, "prices", map[string]any{"monthlyTiyin": monthlyTiyin, "yearlyTiyin": yearlyTiyin}), http.StatusOK, "")
	a.audience(token, "everyone")
}

// audience chooses whom payments are on for.
func (a *api) audience(token, audience string) {
	a.t.Helper()
	a.is(a.putPayments(token, "audience", map[string]any{"audience": audience}), http.StatusOK, "")
}

// testAccounts saves the whole list of the test accounts.
func (a *api) testAccounts(token string, users ...string) {
	a.t.Helper()
	a.is(a.putPayments(token, "test-accounts", map[string]any{"userIds": append([]string{}, users...)}), http.StatusOK, "")
}

// paymentsListed saves both prices and turns payments on for the test
// accounts only.
func (a *api) paymentsListed(token string, users ...string) {
	a.t.Helper()
	a.is(a.putPayments(token, "prices", map[string]any{"monthlyTiyin": monthlyTiyin, "yearlyTiyin": yearlyTiyin}), http.StatusOK, "")
	a.testAccounts(token, users...)
	a.audience(token, "listed")
}

func (a *api) features(token string, colorProfile, insights, unlimited, calendar bool) {
	a.t.Helper()
	a.is(a.putPayments(token, "features", map[string]any{
		"colorProfile": colorProfile, "wardrobeInsights": insights, "unlimitedWardrobe": unlimited, "calendar": calendar, "buyingAdvisor": true,
	}), http.StatusOK, "")
}

// tierLimits are a tier's limits; the purchase check's (BA2) is the colour
// analysis's.
func tierLimits(chat, outfit, clothing, colour int) map[string]any {
	return map[string]any{"stylistChat": chat, "outfitExplanation": outfit, "clothingAnalysis": clothing, "colorAnalysis": colour, "purchaseCheck": colour}
}

func (a *api) entitlement(m mobileSession) map[string]any {
	a.t.Helper()
	got := a.do(call{method: http.MethodGet, path: "/api/v1/subscription", mobile: true, bearer: m.accessToken})
	a.is(got, http.StatusOK, "")
	return got.body["subscription"].(map[string]any)
}

func (a *api) startTrial(m mobileSession) answer {
	a.t.Helper()
	return a.do(call{path: "/api/v1/subscription/trial", mobile: true, bearer: m.accessToken})
}

// webOf signs the mobile user in on the website too.
func (a *api) webOf(m mobileSession) webSession {
	a.t.Helper()
	return a.webLoginAs(m.email)
}

func webCookies(w webSession) map[string]string {
	return map[string]string{httpapi.AccessCookie: w.at}
}

func (a *api) checkout(w webSession, plan, provider string) answer {
	a.t.Helper()
	return a.do(call{path: "/api/v1/billing/checkout", cookies: webCookies(w), body: map[string]any{"plan": plan, "provider": provider}})
}

func (a *api) order(w webSession, id string) answer {
	a.t.Helper()
	return a.do(call{method: http.MethodGet, path: "/api/v1/billing/orders/" + id, contract: "/api/v1/billing/orders/{id}", cookies: webCookies(w)})
}

// fill puts n plain items in the user's wardrobe.
func (a *api) fill(user string, n int) {
	a.t.Helper()
	a.exec(`INSERT INTO "WardrobeItem" ("id","userId","category","updatedAt")
		SELECT 'cfill-' || $1 || '-' || n, $1, 'shirt', now() FROM generate_series(1, $2::int) n`, user, n)
}

func strs(v any) []string {
	out := []string{}
	for _, s := range v.([]any) {
		out = append(out, s.(string))
	}
	return out
}

func sameStrings(t *testing.T, what string, got any, want ...string) {
	t.Helper()
	g := strs(got)
	if strings.Join(g, ",") != strings.Join(want, ",") {
		t.Errorf("%s %v, want %v", what, g, want)
	}
}

// endsNear checks a time the server wrote is within a minute of want.
func endsNear(t *testing.T, what string, got any, want time.Time) {
	t.Helper()
	s, _ := got.(string)
	at, err := time.Parse(time.RFC3339Nano, s)
	if err != nil || at.Sub(want).Abs() > time.Minute {
		t.Errorf("%s %v, want about %s", what, got, want.Format(time.RFC3339))
	}
}

// --- payments off ---

// While payments are off nothing changes for anyone: no feature is locked,
// the limits are the server's own, no trial or order can start, and the
// website shows nothing to buy.
func TestWhilePaymentsAreOffNothingChanges(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{colorProfile: true})
	m := a.mobileRegister(nil)
	user := a.userID(m.email)

	e := a.entitlement(m)
	if e["paymentsEnabled"] != false || e["tier"] != "free" || e["state"] != "none" || e["trialAvailable"] != false || e["premiumLimits"] != nil {
		t.Errorf("entitlement while off: %v", e)
	}
	sameStrings(t, "locked features", e["lockedFeatures"])
	sameStrings(t, "premium features", e["premiumFeatures"])
	limits := e["limits"].(map[string]any)
	for kind, feature := range map[string]ai.Feature{"stylistChat": ai.StylistChat, "clothingAnalysis": ai.ClothingAnalysis, "colorAnalysis": ai.ColorAnalysis, "outfitExplanation": ai.OutfitExplanation} {
		want, _ := quota.Limit(feature)
		if limits[kind] != float64(want) {
			t.Errorf("%s limit %v, want the server's own %d", kind, limits[kind], want)
		}
	}
	if limits["wardrobeItems"] != nil {
		t.Errorf("a wardrobe limit while off: %v", limits["wardrobeItems"])
	}
	products := e["storeProducts"].(map[string]any)
	if products["googlePlaySubscriptionId"] != "premium" || products["appStoreProductIds"].(map[string]any)["monthly"] != "uz.lookly.premium.monthly" {
		t.Errorf("store products %v", products)
	}
	// No store account token while there is nothing to buy: none is made.
	if e["storeAccountToken"] != nil || query[int](a, `SELECT count(*)::int FROM "SubscriptionAccount"`) != 0 {
		t.Errorf("a store account token while payments are off: %v", e["storeAccountToken"])
	}

	// The Premium-only features stay open.
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/color-profile", mobile: true, bearer: m.accessToken}), http.StatusOK, "")
	a.is(a.do(calendarRead(m, "2026-12-01", "2026-12-31")), http.StatusOK, "")
	for i, row := range closet() {
		row.ID = fmt.Sprintf("off-%d", i)
		a.insertItem(user, row)
	}
	stats := a.do(statsCall(m))
	a.is(stats, http.StatusOK, "")
	if s := stats.body["stats"].(map[string]any); s["balance"] == nil || s["balanceLocked"] != false {
		t.Errorf("stats while off: %s", stats.raw)
	}
	// A wardrobe far above the free limit still takes items.
	a.fill(user, 150)
	a.is(a.do(uploadCall(t, m, "", filePart("shirt.png", "image/png", picture(t, whiteShirt)))), http.StatusAccepted, "")

	// No trial, no order, nothing to buy.
	a.is(a.startTrial(m), http.StatusServiceUnavailable, "FEATURE_DISABLED")
	plans := a.publicJSON("/api/v1/billing/plans")
	if plans != `{"enabled":false,"monthlyTiyin":null,"premiumFeatures":[],"premiumLimits":null,"providers":[],"trialDays":7,"yearlyTiyin":null}` {
		t.Errorf("plans while off: %s", plans)
	}
	a.is(a.checkout(a.webOf(m), "monthly", "click"), http.StatusServiceUnavailable, "FEATURE_DISABLED")
	if n := query[int](a, `SELECT count(*)::int FROM "Subscription"`) + query[int](a, `SELECT count(*)::int FROM "PaymentOrder"`); n != 0 {
		t.Errorf("%d rows written while off", n)
	}
}

// Payments switched off while users hold Premium (owner decision,
// 2026-12-23): a paid Premium, and a trial still running, are kept until
// their end, with Premium's limits; everyone else has the server's own
// limits and nothing locked. No new payment, trial or store purchase is
// taken; a payment the provider was already taking when the switch went off
// is still recorded.
func TestSwitchingPaymentsOffKeepsPaidPremiumToItsEnd(t *testing.T) {
	t.Parallel()
	google := storestest.NewGoogle(t)
	a := newAPI(t, apiOptions{colorProfile: true, google: google})
	token := a.premiumAdmin()
	a.is(a.putPayments(token, "limits", map[string]any{"free": tierLimits(10, 10, 10, 2), "premium": tierLimits(50, 30, 20, 12), "freeWardrobeItems": 100}), http.StatusOK, "")
	a.paymentsOn(token)
	paidUser, trialUser, freeUser, payingUser := a.mobileRegister(nil), a.mobileRegister(nil), a.mobileRegister(nil), a.mobileRegister(nil)

	// Bought on the website with Click.
	order := a.checkout(a.webOf(paidUser), "monthly", "click").body["order"].(map[string]any)["id"].(string)
	prepared := a.click(clickPrepare, clickForm("0", "3001", order, "", "49000.00", "0", testClickSecret))
	clickError(t, a.click(clickDone, clickForm("1", "3001", order, strconv.FormatFloat(prepared.body["merchant_prepare_id"].(float64), 'f', 0, 64), "49000.00", "0", testClickSecret)), 0)
	a.is(a.startTrial(trialUser), http.StatusCreated, "")
	// Being paid at Click when the switch goes off.
	paying := a.checkout(a.webOf(payingUser), "monthly", "click").body["order"].(map[string]any)["id"].(string)
	payingPrepared := a.click(clickPrepare, clickForm("0", "3002", paying, "", "49000.00", "0", testClickSecret))
	clickError(t, payingPrepared, 0)
	// Orders made but not yet paid.
	notStarted := a.checkout(a.webOf(freeUser), "monthly", "click").body["order"].(map[string]any)["id"].(string)
	paymeOrder := a.checkout(a.webOf(freeUser), "monthly", "payme").body["order"].(map[string]any)["id"].(string)

	a.audience(token, "off")

	for who, m := range map[string]mobileSession{"the paid user": paidUser, "the trial user": trialUser} {
		e := a.entitlement(m)
		if e["paymentsEnabled"] != false || e["tier"] != "premium" || e["limits"].(map[string]any)["wardrobeItems"] != nil {
			t.Errorf("%s after the switch went off: %v", who, e)
		}
		// Premium's limits, but never below the server's own (which hold
		// for everyone else now): clothing analysis is the server's 30.
		if got := compactJSON(t, e["limits"]); got != `{"clothingAnalysis":30,"colorAnalysis":12,"outfitExplanation":30,"purchaseCheck":12,"stylistChat":50,"wardrobeItems":null}` {
			t.Errorf("%s's limits after the switch went off: %s", who, got)
		}
		sameStrings(t, who+"'s locked features", e["lockedFeatures"])
		a.is(a.do(call{method: http.MethodGet, path: "/api/v1/color-profile", mobile: true, bearer: m.accessToken}), http.StatusOK, "")
	}
	colorLimit := func(user string) any {
		t.Helper()
		for _, u := range a.adminCard(token, user).body["aiUse"].([]any) {
			if use := u.(map[string]any); use["feature"] == "color_analysis" {
				return use["dailyLimit"]
			}
		}
		return nil
	}
	if got := colorLimit(a.userID(paidUser.email)); got != 12.0 {
		t.Errorf("the paid user's colour limit after the switch went off: %v, want Premium's 12", got)
	}
	ownColour, _ := quota.Limit(ai.ColorAnalysis)
	e := a.entitlement(freeUser)
	if e["tier"] != "free" || e["trialAvailable"] != false || e["limits"].(map[string]any)["colorAnalysis"] != float64(ownColour) || e["limits"].(map[string]any)["wardrobeItems"] != nil {
		t.Errorf("a free user after the switch went off: %v", e)
	}
	sameStrings(t, "a free user's locked features", e["lockedFeatures"])
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/color-profile", mobile: true, bearer: freeUser.accessToken}), http.StatusOK, "")
	if got := colorLimit(a.userID(freeUser.email)); got != float64(ownColour) {
		t.Errorf("a free user's colour limit after the switch went off: %v, want the server's %d", got, ownColour)
	}

	// Nothing new is taken.
	a.is(a.startTrial(freeUser), http.StatusServiceUnavailable, "FEATURE_DISABLED")
	a.is(a.checkout(a.webOf(freeUser), "monthly", "click"), http.StatusServiceUnavailable, "FEATURE_DISABLED")
	clickError(t, a.click(clickPrepare, clickForm("0", "3003", notStarted, "", "49000.00", "0", testClickSecret)), -9)
	paymeCode(t, a.payme(paymeAuth(testPaymeKey), "CheckPerformTransaction", map[string]any{"amount": 4900000, "account": map[string]any{"order_id": paymeOrder}}), -31052)
	paymeCode(t, a.payme(paymeAuth(testPaymeKey), "CreateTransaction", map[string]any{"id": "pm-off", "time": time.Now().UnixMilli(), "amount": 4900000, "account": map[string]any{"order_id": paymeOrder}}), -31052)
	google.SetSubscription(testBundleID, "gp-off", storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", "00000000-0000-4000-8000-000000000001", time.Now().Add(-time.Minute), time.Now().AddDate(0, 1, 0), true))
	a.is(a.do(call{path: "/api/v1/subscription/google", mobile: true, bearer: freeUser.accessToken, body: map[string]any{"productId": "premium", "purchaseToken": "gp-off"}}), http.StatusServiceUnavailable, "FEATURE_DISABLED")
	a.is(a.do(call{path: "/api/v1/subscription/restore", mobile: true, bearer: freeUser.accessToken, body: map[string]any{
		"platform": "android", "purchases": []any{map[string]any{"productId": "premium", "purchaseToken": "gp-off"}},
	}}), http.StatusServiceUnavailable, "FEATURE_DISABLED")
	if e := a.entitlement(freeUser); e["tier"] != "free" {
		t.Errorf("a free user got Premium while the switch is off: %v", e)
	}
	// The payment Click was already taking is recorded.
	clickError(t, a.click(clickDone, clickForm("1", "3002", paying, strconv.FormatFloat(payingPrepared.body["merchant_prepare_id"].(float64), 'f', 0, 64), "49000.00", "0", testClickSecret)), 0)
	if e := a.entitlement(payingUser); e["tier"] != "premium" {
		t.Errorf("a payment taken as the switch went off: %v", e)
	}

	// At the paid period's end the user is free, with the server's limits.
	a.exec(`UPDATE "Subscription" SET "startsAt" = now() - interval '40 days', "endsAt" = now() - interval '1 day' WHERE "userId" = $1`, a.userID(paidUser.email))
	if e := a.entitlement(paidUser); e["tier"] != "free" || e["limits"].(map[string]any)["colorAnalysis"] != float64(ownColour) {
		t.Errorf("the paid user after the period ended: %v", e)
	}
}

// websitePayments finds what names the website's payments.
var websitePayments = regexp.MustCompile(`(?i)tiyin|paymentUrl|\bclick\b|\bpayme\b`)

// The app is never told of the website's payments (store rules): no answer
// the app can get names a price in tiyin, a payment page or the website's
// payment ways, also for a user who paid on the website; and the website's
// plans are refused to the app and to a bearer token.
func TestTheAppIsNeverToldOfWebsitePayments(t *testing.T) {
	t.Parallel()
	google, chain := storestest.NewGoogle(t), storestest.NewAppleChain(t, storestest.Options{})
	a := newAPI(t, apiOptions{google: google, apple: chain})
	a.paymentsOn(a.premiumAdmin())
	m := a.mobileRegister(nil)
	// Paid on the website with Click.
	order := a.checkout(a.webOf(m), "monthly", "click").body["order"].(map[string]any)["id"].(string)
	prepared := a.click(clickPrepare, clickForm("0", "4001", order, "", "49000.00", "0", testClickSecret))
	clickError(t, a.click(clickDone, clickForm("1", "4001", order, strconv.FormatFloat(prepared.body["merchant_prepare_id"].(float64), 'f', 0, 64), "49000.00", "0", testClickSecret)), 0)
	fresh := a.mobileRegister(nil)

	answers := map[string]answer{
		"the paid user's subscription": a.do(call{method: http.MethodGet, path: "/api/v1/subscription", mobile: true, bearer: m.accessToken}),
		"a new user's subscription":    a.do(call{method: http.MethodGet, path: "/api/v1/subscription", mobile: true, bearer: fresh.accessToken}),
		"a trial":                      a.startTrial(fresh),
		"a trial refused":              a.startTrial(m),
		"a google purchase":            a.do(call{path: "/api/v1/subscription/google", mobile: true, bearer: fresh.accessToken, body: map[string]any{"productId": "premium", "purchaseToken": "gp-none"}}),
		"an apple purchase":            a.do(call{path: "/api/v1/subscription/apple", mobile: true, bearer: fresh.accessToken, body: map[string]any{"signedTransaction": "not.a.jws"}}),
		"a restore": a.do(call{path: "/api/v1/subscription/restore", mobile: true, bearer: m.accessToken, body: map[string]any{
			"platform": "android", "purchases": []any{map[string]any{"productId": "premium", "purchaseToken": "gp-none"}},
		}}),
		"the plans, asked by the app":     a.do(call{method: http.MethodGet, path: "/api/v1/billing/plans", mobile: true}),
		"the plans, with the app's token": a.do(call{method: http.MethodGet, path: "/api/v1/billing/plans", mobile: true, bearer: m.accessToken}),
		"the plans, with a bearer token":  a.do(call{method: http.MethodGet, path: "/api/v1/billing/plans", bearer: m.accessToken}),
	}
	for what, got := range answers {
		if got.status == http.StatusInternalServerError {
			t.Errorf("%s: %d %s", what, got.status, got.raw)
		}
		// "payme" as a word: paymentsEnabled is the app's.
		if word := websitePayments.FindString(string(got.raw)); word != "" {
			t.Errorf("%s names %q: %s", what, word, got.raw)
		}
	}
	for _, what := range []string{"the plans, asked by the app", "the plans, with the app's token", "the plans, with a bearer token"} {
		a.is(answers[what], http.StatusForbidden, "FORBIDDEN")
	}
	if e := answers["the paid user's subscription"].body["subscription"].(map[string]any); e["tier"] != "premium" || e["source"] != "website" {
		t.Errorf("the paid user's subscription: %v", e)
	}
	// The website, signed in or not, is served.
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/billing/plans"}), http.StatusOK, "")
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/billing/plans", cookies: webCookies(a.webOf(m))}), http.StatusOK, "")
}

// --- the admin panel ---

// The admin panel's page: the settings as saved, the payment ways the
// server has keys for, the counts; payments are turned on only with both
// prices saved; every change is audited.
func TestTheAdminSeesAndChangesThePayments(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.premiumAdmin()

	got := a.adminPayments(token)
	a.is(got, http.StatusOK, "")
	want := `{"audience":"off","audienceStored":"off","counts":{"premiumUsers":0,"refunded":0,"trialUsers":0},"freeWardrobeItems":10,` +
		`"keys":{"click":{"connectable":true,"connectedAt":null,"ready":true,"source":"server","test":false},` +
		`"payme":{"connectable":true,"connectedAt":null,"ready":true,"source":"server","test":true},` +
		`"payx":{"connectable":true,"connectedAt":null,"ready":false,"source":"none","test":false}},` +
		`"limits":{"free":{"clothingAnalysis":30,"colorAnalysis":10,"outfitExplanation":10,"purchaseCheck":3,"stylistChat":10},"premium":{"clothingAnalysis":50,"colorAnalysis":10,"outfitExplanation":30,"purchaseCheck":20,"stylistChat":50}},` +
		`"monthlyTiyin":null,"policy":"ok","premiumOnly":{"buyingAdvisor":true,"calendar":false,"colorProfile":true,"unlimitedWardrobe":true,"wardrobeInsights":true},` +
		`"providers":{"appStore":false,"click":true,"googlePlay":false,"payme":true,"payx":false},"testAccounts":[],"trialDays":7,"yearlyTiyin":null}`
	if section(t, got, "payments") != want {
		t.Errorf("payments\n got %s\nwant %s", section(t, got, "payments"), want)
	}

	// Not on without prices.
	for _, audience := range []string{"listed", "everyone"} {
		a.refused(a.putPayments(token, "audience", map[string]any{"audience": audience}), "audience", "To‘lovlarni yoqishdan oldin oylik va yillik narxlarni saqlang.")
	}
	a.is(a.putPayments(token, "audience", map[string]any{"audience": "all"}), http.StatusBadRequest, "VALIDATION_ERROR")
	a.is(a.putPayments(token, "audience", map[string]any{}), http.StatusBadRequest, "VALIDATION_ERROR")
	a.audience(token, "off")
	// Whole so‘m in range.
	a.is(a.putPayments(token, "prices", map[string]any{"monthlyTiyin": 4_900_050, "yearlyTiyin": yearlyTiyin}), http.StatusBadRequest, "VALIDATION_ERROR")
	a.is(a.putPayments(token, "prices", map[string]any{"monthlyTiyin": 50_000, "yearlyTiyin": yearlyTiyin}), http.StatusBadRequest, "VALIDATION_ERROR")
	a.is(a.putPayments(token, "limits", map[string]any{"free": tierLimits(0, 1, 1, 1), "premium": tierLimits(1, 1, 1, 1), "freeWardrobeItems": 100}), http.StatusBadRequest, "VALIDATION_ERROR")
	a.is(a.putPayments(token, "limits", map[string]any{"free": tierLimits(1, 1, 1, 1), "premium": tierLimits(1, 1, 1, 1), "freeWardrobeItems": 5}), http.StatusBadRequest, "VALIDATION_ERROR")
	// Premium never gives less than the free tier: the member is named.
	a.refused(a.putPayments(token, "limits", map[string]any{"free": tierLimits(10, 20, 8, 3), "premium": tierLimits(9, 40, 70, 12), "freeWardrobeItems": 100}),
		"premium.stylistChat", "Premium chegarasi bepul chegaradan kam bo‘lmasin (kamida 10).")

	a.paymentsOn(token)
	a.is(a.putPayments(token, "limits", map[string]any{"free": tierLimits(5, 20, 8, 3), "premium": tierLimits(60, 40, 70, 12), "freeWardrobeItems": 120}), http.StatusOK, "")
	saved := a.putPayments(token, "features", map[string]any{"colorProfile": false, "wardrobeInsights": true, "unlimitedWardrobe": true, "calendar": true, "buyingAdvisor": true})
	a.is(saved, http.StatusOK, "")
	p := saved.body["payments"].(map[string]any)
	if p["audience"] != "everyone" || p["audienceStored"] != "everyone" || p["monthlyTiyin"] != float64(monthlyTiyin) || p["freeWardrobeItems"] != 120.0 ||
		p["limits"].(map[string]any)["premium"].(map[string]any)["stylistChat"] != 60.0 || p["premiumOnly"].(map[string]any)["calendar"] != true {
		t.Errorf("after the saves: %s", saved.raw)
	}
	// The website sells at once.
	plans := a.publicJSON("/api/v1/billing/plans")
	if !strings.Contains(plans, `"enabled":true,"monthlyTiyin":4900000`) || !strings.Contains(plans, `"providers":["click","payme"]`) ||
		!strings.Contains(plans, `"premiumFeatures":["wardrobeInsights","unlimitedWardrobe","calendar"]`) { // the buying advisor is switched off
		t.Errorf("plans: %s", plans)
	}

	audits := a.settingAudits()
	seen := map[string]bool{}
	for _, row := range audits {
		seen[row[0].(string)] = true
	}
	for _, key := range []string{"payments.price.monthly", "payments.price.yearly", "payments.audience", "tier.free.stylist_chat", "tier.premium.color_analysis", "tier.free.wardrobeItems", "premium.only.calendar"} {
		if !seen[key] {
			t.Errorf("%s is not in the audit log: %v", key, audits)
		}
	}

	// Off again: nothing is sold, the prices stay.
	a.audience(token, "off")
	if got := a.adminPayments(token).body["payments"].(map[string]any); got["audience"] != "off" || got["monthlyTiyin"] != float64(monthlyTiyin) {
		t.Errorf("after off: %v", got)
	}
}

// The subscriptions list and the user card's section.
func TestTheAdminSeesTheSubscriptions(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.premiumAdmin()
	a.paymentsOn(token)
	first, second := a.mobileRegister(nil), a.mobileRegister(nil)
	a.is(a.startTrial(first), http.StatusCreated, "")
	a.is(a.startTrial(second), http.StatusCreated, "")
	// The second's trial has ended.
	a.exec(`UPDATE "Subscription" SET "startsAt" = now() - interval '10 days', "endsAt" = now() - interval '3 days' WHERE "userId" = $1`, a.userID(second.email))

	list := a.do(call{method: http.MethodGet, path: "/api/admin/v1/subscriptions", cookies: adminCookies(token)})
	a.is(list, http.StatusOK, "")
	if list.body["total"] != 2.0 || list.body["pageSize"] != 25.0 {
		t.Errorf("list %s", list.raw)
	}
	trials := a.do(call{method: http.MethodGet, path: "/api/admin/v1/subscriptions?state=trial", contract: "/api/admin/v1/subscriptions", cookies: adminCookies(token)})
	rows := trials.body["subscriptions"].([]any)
	if len(rows) != 1 || rows[0].(map[string]any)["email"] != first.email || rows[0].(map[string]any)["source"] != "trial" {
		t.Errorf("trials %s", trials.raw)
	}
	expired := a.do(call{method: http.MethodGet, path: "/api/admin/v1/subscriptions?state=expired", contract: "/api/admin/v1/subscriptions", cookies: adminCookies(token)})
	if rows := expired.body["subscriptions"].([]any); len(rows) != 1 || rows[0].(map[string]any)["email"] != second.email {
		t.Errorf("expired %s", expired.raw)
	}
	a.is(a.do(call{method: http.MethodGet, path: "/api/admin/v1/subscriptions?state=gone", contract: "/api/admin/v1/subscriptions", cookies: adminCookies(token)}), http.StatusBadRequest, "VALIDATION_ERROR")

	counts := a.adminPayments(token).body["payments"].(map[string]any)["counts"].(map[string]any)
	if counts["trialUsers"] != 1.0 || counts["premiumUsers"] != 1.0 {
		t.Errorf("counts %v", counts)
	}

	card := a.do(call{method: http.MethodGet, path: "/api/admin/v1/users/" + a.userID(first.email) + "/subscription", contract: "/api/admin/v1/users/{id}/subscription", cookies: adminCookies(token)})
	a.is(card, http.StatusOK, "")
	s := card.body["subscription"].(map[string]any)
	events := s["events"].([]any)
	if s["premium"] != true || s["state"] != "trial" || s["trialUsed"] != true || len(events) != 1 || events[0].(map[string]any)["kind"] != "trial_started" {
		t.Errorf("card %s", card.raw)
	}
	a.is(a.do(call{method: http.MethodGet, path: "/api/admin/v1/users/cnobody000000000000000000/subscription", contract: "/api/admin/v1/users/{id}/subscription", cookies: adminCookies(token)}), http.StatusNotFound, "NOT_FOUND")

	// Each read names who pays: audited, as opening the card.
	var viewed, listed []auditRow
	for _, r := range a.adminAudit() {
		switch r.action {
		case "user.subscription_viewed":
			viewed = append(viewed, r)
		case "subscriptions.listed":
			listed = append(listed, r)
		}
	}
	if len(viewed) != 1 || viewed[0].target != first.email || viewed[0].adminEmail == "" {
		t.Errorf("the card reads audited: %+v", viewed)
	}
	if len(listed) != 3 || !strings.Contains(listed[1].details, `"state": "trial"`) {
		t.Errorf("the list reads audited: %+v", listed)
	}
}

// A Super Admin ends a user's website-paid Premium at once (a Click or
// Payme refund made outside the system), with a reason, audited; an Admin
// cannot; a store subscription is the store's to refund.
func TestASuperAdminEndsAWebsitePremium(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.premiumAdmin()
	a.paymentsOn(token)
	m := a.mobileRegister(nil)
	user := a.userID(m.email)
	pay := func(transID string) {
		t.Helper()
		order := a.checkout(a.webOf(m), "monthly", "click").body["order"].(map[string]any)["id"].(string)
		prepared := a.click(clickPrepare, clickForm("0", transID, order, "", "49000.00", "0", testClickSecret))
		clickError(t, a.click(clickDone, clickForm("1", transID, order, strconv.FormatFloat(prepared.body["merchant_prepare_id"].(float64), 'f', 0, 64), "49000.00", "0", testClickSecret)), 0)
	}
	pay("5001")
	pay("5002") // a second month, queued after the first
	end := func(session, id string, body any) answer {
		return a.do(call{path: "/api/admin/v1/users/" + id + "/subscription/end", contract: "/api/admin/v1/users/{id}/subscription/end", cookies: adminCookies(session), headers: a.adminHeaders(), body: body})
	}

	a.newAdminWithRole("helper@lookly.uz")
	helper, _ := a.adminFirstSignIn("helper@lookly.uz", adminPassword)
	a.is(end(helper, user, map[string]any{"reason": "Click orqali qaytarildi"}), http.StatusForbidden, "FORBIDDEN")
	a.is(end(token, user, map[string]any{"reason": "   "}), http.StatusBadRequest, "VALIDATION_ERROR")
	a.is(end(token, user, map[string]any{}), http.StatusBadRequest, "VALIDATION_ERROR")
	a.is(end(token, "cnobody000000000000000000", map[string]any{"reason": "x"}), http.StatusNotFound, "NOT_FOUND")
	if e := a.entitlement(m); e["tier"] != "premium" {
		t.Fatalf("Premium ended by a refused request: %v", e)
	}

	got := end(token, user, map[string]any{"reason": " Click orqali qaytarildi "})
	a.is(got, http.StatusOK, "")
	s := got.body["subscription"].(map[string]any)
	if s["premium"] != false || s["events"].([]any)[0].(map[string]any)["kind"] != "revoked" {
		t.Errorf("the Obuna section after the end: %s", got.raw)
	}
	if e := a.entitlement(m); e["tier"] != "free" {
		t.Errorf("the user after the end: %v", e)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "Subscription" WHERE "userId" = $1 AND state = 'revoked'`, user); n != 2 {
		t.Errorf("%d grants taken back, want both months", n)
	}
	a.is(end(token, user, map[string]any{"reason": "yana"}), http.StatusConflict, "CONFLICT")

	var ended []auditRow
	for _, r := range a.adminAudit() {
		if r.action == "user.premium_ended" {
			ended = append(ended, r)
		}
	}
	if len(ended) != 1 || ended[0].target != m.email || !strings.Contains(ended[0].details, `"reason": "Click orqali qaytarildi"`) || !strings.Contains(ended[0].details, `"grants": 2`) {
		t.Errorf("the audit of the end: %+v", ended)
	}

	// A store subscription is not the admin's to end.
	google := a.mobileRegister(nil)
	a.exec(`INSERT INTO "Subscription" (id, "userId", source, plan, state, "startsAt", "endsAt", "autoRenew", "externalId", "createdAt", "updatedAt")
		VALUES ('cstoregrant00000000000000', $1, 'google_play', 'monthly', 'active', now() - interval '1 day', now() + interval '29 days', true, 'gp-x', now(), now())`, a.userID(google.email))
	a.is(end(token, a.userID(google.email), map[string]any{"reason": "x"}), http.StatusConflict, "CONFLICT")
	if e := a.entitlement(google); e["tier"] != "premium" {
		t.Errorf("a store subscription was ended: %v", e)
	}
}

// --- the trial and the features ---

// The trial: seven days, once per account, only while payments are on.
func TestTheTrialIsOncePerAccount(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.paymentsOn(a.premiumAdmin())
	m := a.mobileRegister(nil)
	if e := a.entitlement(m); e["trialAvailable"] != true || e["tier"] != "free" {
		t.Fatalf("before the trial: %v", e)
	}
	started := a.startTrial(m)
	a.is(started, http.StatusCreated, "")
	e := started.body["subscription"].(map[string]any)
	if e["tier"] != "premium" || e["state"] != "trial" || e["source"] != "trial" || e["trialAvailable"] != false || e["autoRenew"] != false {
		t.Errorf("the trial: %s", started.raw)
	}
	endsNear(t, "the trial's end", e["endsAt"], time.Now().Add(7*24*time.Hour))
	sameStrings(t, "locked during the trial", e["lockedFeatures"])

	a.is(a.startTrial(m), http.StatusConflict, "SUBSCRIPTION_ACTIVE")
	// Over: Premium is gone and the trial does not come back.
	a.exec(`UPDATE "Subscription" SET "startsAt" = now() - interval '8 days', "endsAt" = now() - interval '1 day' WHERE "userId" = $1`, a.userID(m.email))
	after := a.entitlement(m)
	if after["tier"] != "free" || after["state"] != "expired" || after["trialAvailable"] != false {
		t.Errorf("after the trial: %v", after)
	}
	again := a.startTrial(m)
	a.is(again, http.StatusConflict, "TRIAL_ALREADY_USED")
	if again.text("error") != "Bepul sinov muddatidan avval foydalangansiz." {
		t.Errorf("message %q", again.text("error"))
	}
	if n := query[int](a, `SELECT count(*)::int FROM "SubscriptionEvent" WHERE kind = 'trial_started'`); n != 1 {
		t.Errorf("%d trial events", n)
	}
}

// The store account token is made once, at the first read while payments
// are on, and kept; the trial counts as used however many grants came
// after it.
func TestTheStoreTokenIsKeptAndATrialIsNeverForgotten(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.paymentsOn(a.premiumAdmin())
	m := a.mobileRegister(nil)
	user := a.userID(m.email)
	token, _ := a.entitlement(m)["storeAccountToken"].(string)
	if len(token) != 36 || a.entitlement(m)["storeAccountToken"] != token {
		t.Errorf("the store account token %q is not kept", token)
	}
	a.is(a.startTrial(m), http.StatusCreated, "")
	// The trial long ago, then more than 200 short website grants.
	a.exec(`UPDATE "Subscription" SET "startsAt" = now() - interval '900 days', "endsAt" = now() - interval '893 days' WHERE "userId" = $1`, user)
	a.exec(`INSERT INTO "Subscription" (id, "userId", source, plan, state, "startsAt", "endsAt", "autoRenew", "externalId", "createdAt", "updatedAt")
		SELECT 'cgrant' || n, $1, 'click', 'monthly', 'active', now() - interval '800 days' + n * interval '1 day', now() - interval '799 days' + n * interval '1 day', false, 'order-' || n, now(), now()
		  FROM generate_series(1, 210) n`, user)
	if e := a.entitlement(m); e["trialAvailable"] != false || e["tier"] != "free" {
		t.Errorf("the trial after 210 later grants: %v", e)
	}
	a.is(a.startTrial(m), http.StatusConflict, "TRIAL_ALREADY_USED")
}

// The Premium-only features are refused to a free user with
// PREMIUM_REQUIRED and open with Premium; the switches are the admin's.
func TestPremiumOnlyFeaturesAreLockedForFreeUsers(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{colorProfile: true})
	token := a.premiumAdmin()
	a.paymentsOn(token)
	m := a.mobileRegister(nil)
	user := a.userID(m.email)
	for i, row := range closet() {
		row.ID = fmt.Sprintf("lock-%d", i)
		a.insertItem(user, row)
	}

	// The buying advisor ships switched off: Premium does not promise it.
	e := a.entitlement(m)
	sameStrings(t, "locked", e["lockedFeatures"], "colorProfile", "wardrobeInsights", "unlimitedWardrobe")
	sameStrings(t, "premium", e["premiumFeatures"], "colorProfile", "wardrobeInsights", "unlimitedWardrobe")
	if plans := a.publicJSON("/api/v1/billing/plans"); !strings.Contains(plans, `"premiumFeatures":["colorProfile","wardrobeInsights","unlimitedWardrobe"]`) {
		t.Errorf("plans with the buying advisor off: %s", plans)
	}
	switches := featureSwitches(true, true, true, true)
	switches["buyingAdvisor"] = true
	a.is(a.putSettings(token, "features", switches), http.StatusOK, "")
	e = a.entitlement(m)
	sameStrings(t, "locked", e["lockedFeatures"], "colorProfile", "wardrobeInsights", "unlimitedWardrobe", "buyingAdvisor")
	sameStrings(t, "premium", e["premiumFeatures"], "colorProfile", "wardrobeInsights", "unlimitedWardrobe", "buyingAdvisor")
	if plans := a.publicJSON("/api/v1/billing/plans"); !strings.Contains(plans, `"premiumFeatures":["colorProfile","wardrobeInsights","unlimitedWardrobe","buyingAdvisor"]`) {
		t.Errorf("plans with the buying advisor on: %s", plans)
	}
	if e["limits"].(map[string]any)["wardrobeItems"] != 10.0 || e["premiumLimits"].(map[string]any)["wardrobeItems"] != nil {
		t.Errorf("limits %v / %v", e["limits"], e["premiumLimits"])
	}

	colour := a.do(call{method: http.MethodGet, path: "/api/v1/color-profile", mobile: true, bearer: m.accessToken})
	a.is(colour, http.StatusForbidden, "PREMIUM_REQUIRED")
	if colour.text("error") != "Bu imkoniyat Premium obunada mavjud." {
		t.Errorf("message %q", colour.text("error"))
	}
	a.is(a.do(analyzeCall(t, m, filePart("selfie.png", "image/png", picture(t, whiteShirt)))), http.StatusForbidden, "PREMIUM_REQUIRED")
	// The profile can always be deleted.
	a.is(a.do(call{method: http.MethodDelete, path: "/api/v1/color-profile", mobile: true, bearer: m.accessToken}), http.StatusOK, "")
	stats := a.do(statsCall(m))
	a.is(stats, http.StatusOK, "")
	if s := stats.body["stats"].(map[string]any); s["balance"] != nil || s["balanceLocked"] != true || s["itemCount"] != float64(len(closet())) {
		t.Errorf("a free user's stats: %s", stats.raw)
	}
	// The calendar is free until the admin says otherwise.
	a.is(a.do(calendarRead(m, "2026-12-01", "2026-12-31")), http.StatusOK, "")
	a.features(token, true, true, true, true)
	a.is(a.do(calendarRead(m, "2026-12-01", "2026-12-31")), http.StatusForbidden, "PREMIUM_REQUIRED")
	a.is(a.do(calendarPut(m, "2026-12-05", dayBody("cnooutfit0000000000000000", false))), http.StatusForbidden, "PREMIUM_REQUIRED")

	// Premium opens everything.
	a.is(a.startTrial(m), http.StatusCreated, "")
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/color-profile", mobile: true, bearer: m.accessToken}), http.StatusOK, "")
	a.is(a.do(calendarRead(m, "2026-12-01", "2026-12-31")), http.StatusOK, "")
	if s := a.do(statsCall(m)).body["stats"].(map[string]any); s["balance"] == nil || s["balanceLocked"] != false {
		t.Errorf("Premium's stats: %v", s)
	}
	// A switch off opens a feature for everyone.
	other := a.mobileRegister(nil)
	a.features(token, false, true, true, false)
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/color-profile", mobile: true, bearer: other.accessToken}), http.StatusOK, "")
}

// The free wardrobe's limit: adding is refused with
// WARDROBE_LIMIT_REACHED; what is there stays; Premium lifts it.
func TestTheFreeWardrobeIsLimited(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.premiumAdmin()
	a.paymentsOn(token)
	a.is(a.putPayments(token, "limits", map[string]any{"free": tierLimits(10, 30, 10, 10), "premium": tierLimits(50, 30, 50, 10), "freeWardrobeItems": 10}), http.StatusOK, "")
	m := a.mobileRegister(nil)
	user := a.userID(m.email)
	a.fill(user, 9)
	shirt := picture(t, whiteShirt)
	a.is(a.do(uploadCall(t, m, "", filePart("shirt.png", "image/png", shirt))), http.StatusAccepted, "") // the tenth

	full := a.do(uploadCall(t, m, "", filePart("shirt.png", "image/png", shirt)))
	a.is(full, http.StatusForbidden, "WARDROBE_LIMIT_REACHED")
	if full.text("error") != "Bepul garderobga 10 tagacha kiyim qo‘shish mumkin. Ko‘proq kiyim qo‘shish uchun Premium’ga o‘ting yoki keraksizlarini o‘chiring." {
		t.Errorf("message %q", full.text("error"))
	}
	// The limit as a number, for a client that writes its own text (B11).
	if details, _ := full.body["details"].([]any); len(details) != 1 || details[0].(map[string]any)["path"] != "limit" || details[0].(map[string]any)["message"] != "10" {
		t.Errorf("details %s", full.raw)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "WardrobeUpload" WHERE "userId" = $1`, user); n != 1 {
		t.Errorf("%d uploads kept", n)
	}

	a.is(a.startTrial(m), http.StatusCreated, "")
	a.is(a.do(uploadCall(t, m, "", filePart("shirt.png", "image/png", shirt))), http.StatusAccepted, "")
	// Premium over: the wardrobe keeps its eleven; adding is refused again.
	a.exec(`UPDATE "Subscription" SET "startsAt" = now() - interval '8 days', "endsAt" = now() - interval '1 day' WHERE "userId" = $1`, user)
	a.is(a.do(uploadCall(t, m, "", filePart("shirt.png", "image/png", shirt))), http.StatusForbidden, "WARDROBE_LIMIT_REACHED")
	if n := query[int](a, `SELECT count(*)::int FROM "WardrobeItem" WHERE "userId" = $1`, user) + query[int](a, `SELECT count(*)::int FROM "WardrobeUpload" WHERE "userId" = $1`, user); n != 11 {
		t.Errorf("the wardrobe holds %d", n)
	}
}

// Uploads at the same time into a free wardrobe's last place: one gets it,
// the others are refused with the tier's limit (taken under the same lock as
// the wardrobe's own maximum).
func TestConcurrentUploadsDoNotOverfillAFreeWardrobe(t *testing.T) {
	t.Parallel()
	w := newUploadWorld(t, apiOptions{})
	token := w.premiumAdmin()
	w.paymentsOn(token)
	w.is(w.putPayments(token, "limits", map[string]any{"free": tierLimits(10, 30, 10, 10), "premium": tierLimits(50, 30, 50, 10), "freeWardrobeItems": 10}), http.StatusOK, "")
	w.fill(w.user, 8)
	good := picture(t, whiteShirt)
	// A pool of exactly as many connections as uploads at once: the tier's
	// limit must not need a second connection while the upload holds its
	// transaction (it would wait for a connection that never comes).
	uploadsOn := func(conns int32) *wardrobe.Uploads {
		cfg := w.pool.Config().Copy()
		cfg.MaxConns, cfg.MinConns = conns, 0
		pool, err := pgxpool.NewWithConfig(context.Background(), cfg)
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(pool.Close)
		return wardrobe.NewUploads(wardrobe.UploadsConfig{
			Pool: pool, Images: w.images, Processor: w.processor, Analyzer: w.analyzer, Limiter: w.limiter, Keys: idempotency.New(pool), Queue: w.analysisQueue, Log: slog.New(slog.DiscardHandler),
			Tiers: subscriptions.Tiers{S: subscriptions.New(pool, w.policy, slog.New(slog.DiscardHandler))},
		})
	}
	upload := wardrobe.Upload{UserID: w.user, File: good, FileName: "shirt.png", HintName: "shirt.png", Fields: map[string]string{}}
	// One upload on one connection: the ninth item. A deadline: an upload
	// that waits for a second connection fails here at once instead of
	// hanging until go test's own timeout.
	single, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	if _, err := uploadsOn(1).Create(single, upload); err != nil {
		t.Fatalf("an upload on a pool of one connection: %v", err)
	}
	// More at a time than the API lets one user send: the use case itself.
	// A deadline of their own: they wait for one another, and on a busy
	// machine the first upload has used up part of its own.
	together, cancelTogether := context.WithTimeout(context.Background(), 2*time.Minute)
	defer cancelTogether()
	const n = 5
	uploads := uploadsOn(n)
	var wg sync.WaitGroup
	outcomes := make([]string, n)
	for i := range n {
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, err := uploads.Create(together, upload)
			var limit *wardrobe.TierLimitError
			switch {
			case err == nil:
				outcomes[i] = "created"
			case errors.As(err, &limit) && limit.Limit == 10:
				outcomes[i] = "limit"
			default:
				outcomes[i] = err.Error()
			}
		}()
	}
	wg.Wait()
	slices.Sort(outcomes)
	if !slices.Equal(outcomes, []string{"created", "limit", "limit", "limit", "limit"}) {
		t.Errorf("outcomes %v", outcomes)
	}
	if n := query[int](w.api, `SELECT count(*)::int FROM "WardrobeItem" WHERE "userId" = $1`, w.user) + query[int](w.api, `SELECT count(*)::int FROM "WardrobeUpload" WHERE "userId" = $1`, w.user); n != 10 {
		t.Errorf("the wardrobe holds %d, want 10", n)
	}
}

// The day's AI limits follow the tier while payments are on, and are the
// server's own while they are off.
func TestTheDaysLimitsFollowTheTier(t *testing.T) {
	t.Parallel()
	g := golden.LoadColor(t)
	a := newAPI(t, apiOptions{colorProfile: true})
	token := a.premiumAdmin()
	a.is(a.putPayments(token, "limits", map[string]any{"free": tierLimits(10, 30, 10, 2), "premium": tierLimits(50, 30, 50, 4), "freeWardrobeItems": 100}), http.StatusOK, "")
	a.features(token, false, true, true, false)
	m := a.mobileRegister(nil)
	user := a.userID(m.email)
	// Two of the day's colour analyses are done.
	a.exec(`INSERT INTO "AiUsage" ("id","userId","feature","day","count","updatedAt") VALUES ('t1', $1, 'color_analysis', (atlas_now() + interval '5 hours')::date, 2, now())`, user)
	selfie := func() answer {
		return a.do(analyzeCall(t, m, filePart("selfie.png", "image/png", selfiePNG(t, g, "largest"))))
	}
	// Off: the saved free limit (2) does not hold; the server's (10) does,
	// and the admin's card of the user says so.
	a.is(selfie(), http.StatusOK, "")
	colorLimit := func() any {
		a.t.Helper()
		card := a.adminCard(token, user)
		a.is(card, http.StatusOK, "")
		for _, u := range card.body["aiUse"].([]any) {
			if use := u.(map[string]any); use["feature"] == "color_analysis" {
				return use["dailyLimit"]
			}
		}
		return nil
	}
	if got := colorLimit(); got != 10.0 {
		t.Errorf("the card's colour limit while payments are off: %v, want 10", got)
	}
	// The AI centre shows the server's limits while off, both tiers' while on.
	centreLimit := func() map[string]any {
		t.Helper()
		centre := a.do(call{method: http.MethodGet, path: "/api/admin/v1/ai?period=today", contract: "/api/admin/v1/ai", cookies: adminCookies(token), headers: a.adminHeaders()})
		a.is(centre, http.StatusOK, "")
		for _, l := range centre.body["settings"].(map[string]any)["dailyLimits"].([]any) {
			if l := l.(map[string]any); l["feature"] == "color_analysis" {
				return l
			}
		}
		return nil
	}
	if l := centreLimit(); l["limit"] != 10.0 || l["premiumLimit"] != nil {
		t.Errorf("the AI centre's colour limit while payments are off: %v", l)
	}

	// On for the test accounts alone (ADR 0023): the AI centre's limits are
	// the server's, and so is the limit of an account off the list; the
	// tier's holds for one on it.
	a.paymentsListed(token, a.userID(a.mobileRegister(nil).email))
	if l := centreLimit(); l["limit"] != 10.0 || l["premiumLimit"] != nil {
		t.Errorf("the AI centre's colour limit while payments are on for the test accounts: %v", l)
	}
	if got := colorLimit(); got != 10.0 {
		t.Errorf("the card's colour limit of an account off the list: %v, want 10", got)
	}
	a.testAccounts(token, user)
	if got := colorLimit(); got != 2.0 {
		t.Errorf("the card's colour limit of a test account: %v, want 2", got)
	}
	a.is(selfie(), http.StatusTooManyRequests, "AI_QUOTA_EXCEEDED")

	a.paymentsOn(token)
	if l := centreLimit(); l["limit"] != 2.0 || l["premiumLimit"] != 4.0 {
		t.Errorf("the AI centre's colour limits while payments are on: %v", l)
	}
	if e := a.entitlement(m); e["limits"].(map[string]any)["colorAnalysis"] != 2.0 || e["premiumLimits"].(map[string]any)["colorAnalysis"] != 4.0 {
		t.Errorf("limits %v / %v", e["limits"], e["premiumLimits"])
	}
	a.is(selfie(), http.StatusTooManyRequests, "AI_QUOTA_EXCEEDED")
	if got := colorLimit(); got != 2.0 {
		t.Errorf("the card's colour limit of a free user: %v, want 2", got)
	}
	a.is(a.startTrial(m), http.StatusCreated, "")
	a.is(selfie(), http.StatusOK, "") // the fourth of Premium's four
	a.is(selfie(), http.StatusTooManyRequests, "AI_QUOTA_EXCEEDED")
	if got := colorLimit(); got != 4.0 {
		t.Errorf("the card's colour limit of a Premium user: %v, want 4", got)
	}
}

// --- the website's checkout ---

// Orders are made on the website only (the cookie session), never by the
// app; an order is its owner's.
func TestTheCheckoutIsTheWebsites(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.paymentsOn(a.premiumAdmin())
	m := a.mobileRegister(nil)
	web := a.webOf(m)

	// The app is refused, with its bearer token or the website's cookie.
	a.is(a.do(call{path: "/api/v1/billing/checkout", mobile: true, bearer: m.accessToken, body: map[string]any{"plan": "monthly", "provider": "click"}}), http.StatusForbidden, "FORBIDDEN")
	a.is(a.do(call{path: "/api/v1/billing/checkout", bearer: m.accessToken, body: map[string]any{"plan": "monthly", "provider": "click"}}), http.StatusForbidden, "FORBIDDEN")
	a.is(a.do(call{path: "/api/v1/billing/checkout", mobile: true, cookies: webCookies(web), body: map[string]any{"plan": "monthly", "provider": "click"}}), http.StatusForbidden, "FORBIDDEN")
	a.is(a.checkout(web, "weekly", "click"), http.StatusBadRequest, "VALIDATION_ERROR")
	a.is(a.do(call{path: "/api/v1/billing/checkout", body: map[string]any{"plan": "monthly", "provider": "click"}}), http.StatusUnauthorized, "UNAUTHORIZED")

	click := a.checkout(web, "monthly", "click")
	a.is(click, http.StatusCreated, "")
	order := click.body["order"].(map[string]any)
	id := order["id"].(string)
	if order["state"] != "pending" || order["amountTiyin"] != float64(monthlyTiyin) || order["provider"] != "click" {
		t.Errorf("order %s", click.raw)
	}
	link, err := url.Parse(click.text("paymentUrl"))
	if err != nil || link.Host != "my.click.uz" || link.Query().Get("service_id") != testClickServiceID || link.Query().Get("merchant_id") != testClickMerchant ||
		link.Query().Get("amount") != "49000.00" || link.Query().Get("transaction_param") != id || link.Query().Get("return_url") != testSiteOrigin+"/premium/return?order="+id {
		t.Errorf("Click link %q", click.text("paymentUrl"))
	}

	payme := a.checkout(web, "yearly", "payme")
	a.is(payme, http.StatusCreated, "")
	paymeID := payme.body["order"].(map[string]any)["id"].(string)
	encoded, ok := strings.CutPrefix(payme.text("paymentUrl"), "https://checkout.test.paycom.uz/")
	params, decodeErr := base64.StdEncoding.DecodeString(encoded)
	if !ok || decodeErr != nil || string(params) != fmt.Sprintf("m=%s;ac.order_id=%s;a=%d;l=uz;c=%s/premium/return?order=%s", testPaymeMerchant, paymeID, yearlyTiyin, testSiteOrigin, paymeID) {
		t.Errorf("Payme link %q (%s)", payme.text("paymentUrl"), params)
	}

	a.is(a.order(web, id), http.StatusOK, "")
	// Ten orders an hour.
	for range 8 {
		a.is(a.checkout(web, "monthly", "click"), http.StatusCreated, "")
	}
	limited := a.checkout(web, "monthly", "click")
	a.is(limited, http.StatusTooManyRequests, "RATE_LIMITED")
	if limited.header.Get("Retry-After") == "" {
		t.Errorf("no Retry-After: %v", limited.header)
	}
	stranger := a.webLogin()
	a.is(a.order(stranger, id), http.StatusNotFound, "NOT_FOUND")
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/billing/orders/" + id, contract: "/api/v1/billing/orders/{id}", mobile: true, bearer: m.accessToken}), http.StatusForbidden, "FORBIDDEN")
}

// clickForm is Click's callback, signed as Click signs it.
func clickForm(action, transID, orderID, prepareID, amount, clickError, secret string) string {
	signTime := "2026-12-23 10:00:00"
	signed := transID + testClickServiceID + secret + orderID
	if action == "1" {
		signed += prepareID
	}
	signed += amount + action + signTime
	sum := md5.Sum([]byte(signed)) //nolint:gosec // Click's protocol
	form := url.Values{
		"click_trans_id": {transID}, "service_id": {testClickServiceID}, "click_paydoc_id": {"9" + transID}, "merchant_trans_id": {orderID},
		"amount": {amount}, "action": {action}, "error": {clickError}, "error_note": {"Success"}, "sign_time": {signTime}, "sign_string": {hex.EncodeToString(sum[:])},
	}
	if action == "1" {
		form.Set("merchant_prepare_id", prepareID)
	}
	return form.Encode()
}

func (a *api) click(path, form string) answer {
	a.t.Helper()
	got := a.do(call{path: path, body: form, headers: map[string]string{"Content-Type": "application/x-www-form-urlencoded"}})
	if got.status != http.StatusOK {
		a.t.Fatalf("%s: %d %s", path, got.status, got.raw)
	}
	return got
}

func clickError(t *testing.T, got answer, want int) {
	t.Helper()
	if got.body["error"] != float64(want) {
		t.Errorf("Click error %v, want %d: %s", got.body["error"], want, got.raw)
	}
}

// Click pays an order once: the signature, the amount and the order are
// checked; repeated callbacks get the same answer; a failed payment gives
// nothing.
func TestClickPaysAnOrderOnce(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.paymentsOn(a.premiumAdmin())
	m := a.mobileRegister(nil)
	web := a.webOf(m)
	id := a.checkout(web, "monthly", "click").body["order"].(map[string]any)["id"].(string)

	clickError(t, a.click(clickPrepare, clickForm("0", "1001", id, "", "49000.00", "0", "wrong-secret")), -1)
	clickError(t, a.click(clickPrepare, clickForm("1", "1001", id, "5", "49000.00", "0", testClickSecret)), -3)
	clickError(t, a.click(clickPrepare, clickForm("0", "1001", id, "", "48000.00", "0", testClickSecret)), -2)
	clickError(t, a.click(clickPrepare, clickForm("0", "1001", "cnoorder00000000000000000", "", "49000.00", "0", testClickSecret)), -5)
	clickError(t, a.click(clickPrepare, "click_trans_id=1"), -8)

	prepared := a.click(clickPrepare, clickForm("0", "1001", id, "", "49000.00", "0", testClickSecret))
	clickError(t, prepared, 0)
	prepareID := strconv.FormatFloat(prepared.body["merchant_prepare_id"].(float64), 'f', 0, 64)
	if again := a.click(clickPrepare, clickForm("0", "1001", id, "", "49000.00", "0", testClickSecret)); again.body["merchant_prepare_id"] != prepared.body["merchant_prepare_id"] {
		t.Errorf("a repeated prepare: %s", again.raw)
	}
	if e := a.entitlement(m); e["tier"] != "free" {
		t.Errorf("Premium before the payment: %v", e)
	}

	clickError(t, a.click(clickDone, clickForm("1", "1001", id, prepareID, "49000.00", "0", "wrong-secret")), -1)
	clickError(t, a.click(clickDone, clickForm("1", "1001", id, "999999", "49000.00", "0", testClickSecret)), -6)
	done := a.click(clickDone, clickForm("1", "1001", id, prepareID, "49000.00", "0", testClickSecret))
	clickError(t, done, 0)
	if done.body["merchant_confirm_id"] == nil {
		t.Errorf("no confirm id: %s", done.raw)
	}
	e := a.entitlement(m)
	if e["tier"] != "premium" || e["state"] != "active" || e["source"] != "website" || e["plan"] != "monthly" {
		t.Errorf("after the payment: %v", e)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "SubscriptionEvent" WHERE paid AND kind = 'purchased'`); n != 1 {
		t.Errorf("%d events say that a payment arrived, want 1", n)
	}
	endsNear(t, "Premium's end", e["endsAt"], time.Now().UTC().AddDate(0, 1, 0))
	// Repeated: the same answer, nothing given twice.
	if again := a.click(clickDone, clickForm("1", "1001", id, prepareID, "49000.00", "0", testClickSecret)); again.body["error"] != 0.0 || again.body["merchant_confirm_id"] != done.body["merchant_confirm_id"] {
		t.Errorf("a repeated complete: %s", again.raw)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "Subscription" WHERE "userId" = $1`, a.userID(m.email)); n != 1 {
		t.Errorf("%d grants", n)
	}
	paid := a.order(web, id)
	if o := paid.body["order"].(map[string]any); o["state"] != "paid" || o["paidAt"] == nil || o["premiumEndsAt"] == nil {
		t.Errorf("the paid order: %s", paid.raw)
	}
	// Another Click payment of the paid order is refused.
	clickError(t, a.click(clickPrepare, clickForm("0", "1002", id, "", "49000.00", "0", testClickSecret)), -4)

	// A second order whose payment Click could not take gives nothing.
	second := a.checkout(web, "yearly", "click").body["order"].(map[string]any)["id"].(string)
	p2 := a.click(clickPrepare, clickForm("0", "2001", second, "", "490000", "0", testClickSecret))
	clickError(t, p2, 0)
	id2 := strconv.FormatFloat(p2.body["merchant_prepare_id"].(float64), 'f', 0, 64)
	clickError(t, a.click(clickDone, clickForm("1", "2001", second, id2, "490000", "-5017", testClickSecret)), -9)
	if o := a.order(web, second).body["order"].(map[string]any); o["state"] != "pending" {
		t.Errorf("the failed order: %v", o)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "Subscription" WHERE "userId" = $1`, a.userID(m.email)); n != 1 {
		t.Errorf("%d grants after a failed payment", n)
	}
}

func paymeAuth(key string) string {
	return "Basic " + base64.StdEncoding.EncodeToString([]byte("Paycom:"+key))
}

func (a *api) payme(auth, method string, params map[string]any) answer {
	a.t.Helper()
	got := a.do(call{path: paymePath, body: map[string]any{"jsonrpc": "2.0", "id": 77, "method": method, "params": params}, headers: map[string]string{"Authorization": auth}})
	if got.status != http.StatusOK || got.body["id"] != 77.0 {
		a.t.Fatalf("Payme %s: %d %s", method, got.status, got.raw)
	}
	return got
}

func paymeCode(t *testing.T, got answer, want int) {
	t.Helper()
	e, _ := got.body["error"].(map[string]any)
	if want == 0 {
		if e != nil {
			t.Errorf("Payme error %s", got.raw)
		}
		return
	}
	if e == nil || e["code"] != float64(want) {
		t.Errorf("Payme code %v, want %d: %s", e, want, got.raw)
	}
}

func result(got answer) map[string]any {
	r, _ := got.body["result"].(map[string]any)
	return r
}

// Payme's Merchant API: every method, the key, the amount, the timeout,
// a refund after the payment.
func TestPaymeMerchantAPI(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.paymentsOn(a.premiumAdmin())
	m := a.mobileRegister(nil)
	web := a.webOf(m)
	user := a.userID(m.email)
	id := a.checkout(web, "monthly", "payme").body["order"].(map[string]any)["id"].(string)
	key := paymeAuth(testPaymeKey)
	account := map[string]any{"order_id": id}
	now := time.Now().UnixMilli()

	paymeCode(t, a.payme(paymeAuth("wrong"), "CheckPerformTransaction", map[string]any{"amount": monthlyTiyin, "account": account}), -32504)
	paymeCode(t, a.payme("", "CheckPerformTransaction", map[string]any{"amount": monthlyTiyin, "account": account}), -32504)
	paymeCode(t, a.payme(key, "ChangePassword", map[string]any{"password": "new"}), -32601)
	paymeCode(t, a.payme(key, "CheckPerformTransaction", map[string]any{"amount": monthlyTiyin - 100, "account": account}), -31001)
	paymeCode(t, a.payme(key, "CheckPerformTransaction", map[string]any{"amount": monthlyTiyin, "account": map[string]any{"order_id": "cnoorder00000000000000000"}}), -31050)
	allowed := a.payme(key, "CheckPerformTransaction", map[string]any{"amount": monthlyTiyin, "account": account})
	paymeCode(t, allowed, 0)
	if result(allowed)["allow"] != true {
		t.Errorf("allow: %s", allowed.raw)
	}

	created := a.payme(key, "CreateTransaction", map[string]any{"id": "pm-1", "time": now, "amount": monthlyTiyin, "account": account})
	paymeCode(t, created, 0)
	if result(created)["state"] != 1.0 {
		t.Errorf("created: %s", created.raw)
	}
	if again := a.payme(key, "CreateTransaction", map[string]any{"id": "pm-1", "time": now, "amount": monthlyTiyin, "account": account}); result(again)["transaction"] != result(created)["transaction"] {
		t.Errorf("a repeated create: %s", again.raw)
	}
	paymeCode(t, a.payme(key, "CreateTransaction", map[string]any{"id": "pm-2", "time": now, "amount": monthlyTiyin, "account": account}), -31051)
	paymeCode(t, a.payme(key, "PerformTransaction", map[string]any{"id": "pm-unknown"}), -31003)

	performed := a.payme(key, "PerformTransaction", map[string]any{"id": "pm-1"})
	paymeCode(t, performed, 0)
	if result(performed)["state"] != 2.0 {
		t.Errorf("performed: %s", performed.raw)
	}
	if e := a.entitlement(m); e["tier"] != "premium" || e["source"] != "website" {
		t.Errorf("after Payme: %v", e)
	}
	if again := a.payme(key, "PerformTransaction", map[string]any{"id": "pm-1"}); result(again)["perform_time"] != result(performed)["perform_time"] {
		t.Errorf("a repeated perform: %s", again.raw)
	}
	checked := a.payme(key, "CheckTransaction", map[string]any{"id": "pm-1"})
	if r := result(checked); r["state"] != 2.0 || r["perform_time"] != result(performed)["perform_time"] || r["cancel_time"] != 0.0 || r["reason"] != nil {
		t.Errorf("check: %s", checked.raw)
	}
	statement := a.payme(key, "GetStatement", map[string]any{"from": now - 60_000, "to": now + 3_600_000})
	if list := result(statement)["transactions"].([]any); len(list) != 1 || list[0].(map[string]any)["id"] != "pm-1" || list[0].(map[string]any)["account"].(map[string]any)["order_id"] != id {
		t.Errorf("statement: %s", statement.raw)
	}

	// A refund after the payment takes the Premium back.
	cancelled := a.payme(key, "CancelTransaction", map[string]any{"id": "pm-1", "reason": 5})
	paymeCode(t, cancelled, 0)
	if result(cancelled)["state"] != -2.0 {
		t.Errorf("cancelled: %s", cancelled.raw)
	}
	if e := a.entitlement(m); e["tier"] != "free" || e["state"] != "refunded" {
		t.Errorf("after the refund: %v", e)
	}
	if again := a.payme(key, "CancelTransaction", map[string]any{"id": "pm-1", "reason": 5}); result(again)["cancel_time"] != result(cancelled)["cancel_time"] {
		t.Errorf("a repeated cancel: %s", again.raw)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "SubscriptionEvent" WHERE "userId" = $1 AND kind = 'refunded'`, user); n != 1 {
		t.Errorf("%d refund events", n)
	}

	// A transaction Payme does not perform within twelve hours is cancelled.
	late := a.checkout(web, "yearly", "payme").body["order"].(map[string]any)["id"].(string)
	paymeCode(t, a.payme(key, "CreateTransaction", map[string]any{"id": "pm-3", "time": now, "amount": yearlyTiyin, "account": map[string]any{"order_id": late}}), 0)
	a.exec(`UPDATE "PaymentTransaction" SET "createTime" = "createTime" - 13*3600*1000 WHERE "externalId" = 'pm-3'`)
	paymeCode(t, a.payme(key, "PerformTransaction", map[string]any{"id": "pm-3"}), -31008)
	if r := result(a.payme(key, "CheckTransaction", map[string]any{"id": "pm-3"})); r["state"] != -1.0 || r["reason"] != 4.0 {
		t.Errorf("the timed-out transaction: %v", r)
	}

	// Payme's own time of a new transaction older than the timeout: refused.
	stale := a.checkout(web, "monthly", "payme").body["order"].(map[string]any)["id"].(string)
	paymeCode(t, a.payme(key, "CreateTransaction", map[string]any{"id": "pm-4", "time": now - 13*3600*1000, "amount": monthlyTiyin, "account": map[string]any{"order_id": stale}}), -31008)
	if n := query[int](a, `SELECT count(*)::int FROM "PaymentTransaction" WHERE "externalId" = 'pm-4'`); n != 0 {
		t.Errorf("a stale transaction was recorded")
	}

	// Cancelled before it was performed: the order is cancelled too, and can
	// no longer be paid.
	paymeCode(t, a.payme(key, "CreateTransaction", map[string]any{"id": "pm-5", "time": now, "amount": monthlyTiyin, "account": map[string]any{"order_id": stale}}), 0)
	cancelledEarly := a.payme(key, "CancelTransaction", map[string]any{"id": "pm-5", "reason": 3})
	paymeCode(t, cancelledEarly, 0)
	if result(cancelledEarly)["state"] != -1.0 {
		t.Errorf("cancelled before the payment: %s", cancelledEarly.raw)
	}
	if o := a.order(web, stale).body["order"].(map[string]any); o["state"] != "cancelled" {
		t.Errorf("the order of a transaction cancelled before the payment: %v", o)
	}
	paymeCode(t, a.payme(key, "CheckPerformTransaction", map[string]any{"amount": monthlyTiyin, "account": map[string]any{"order_id": stale}}), -31052)

	// A transaction cancelled before it was performed never touches an
	// order that is paid (here marked paid behind Payme's back).
	paid := a.checkout(web, "monthly", "payme").body["order"].(map[string]any)["id"].(string)
	paymeCode(t, a.payme(key, "CreateTransaction", map[string]any{"id": "pm-6", "time": now, "amount": monthlyTiyin, "account": map[string]any{"order_id": paid}}), 0)
	a.exec(`UPDATE "PaymentOrder" SET state = 'paid', "paidAt" = now() WHERE id = $1`, paid)
	paymeCode(t, a.payme(key, "CancelTransaction", map[string]any{"id": "pm-6", "reason": 3}), 0)
	if o := a.order(web, paid).body["order"].(map[string]any); o["state"] != "paid" {
		t.Errorf("a paid order after an early cancel of its transaction: %v", o)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "PaymentOrder" WHERE id = $1 AND state = 'paid' AND "cancelledAt" IS NULL`, paid); n != 1 {
		t.Errorf("the paid order was changed")
	}
}

// --- the stores ---

// rawPost is a request to a store's callback, its answer checked against
// the contract.
func (a *api) rawPost(path string, body []byte, headers map[string]string) *httptest.ResponseRecorder {
	a.t.Helper()
	r := httptest.NewRequest(http.MethodPost, "http://app.example.uz"+path, strings.NewReader(string(body)))
	for k, v := range headers {
		r.Header.Set(k, v)
	}
	w := httptest.NewRecorder()
	a.handler.ServeHTTP(w, r)
	contracttest.Response(a.t, http.MethodPost, path, w.Code, w.Header(), w.Body.Bytes())
	if cc := w.Header().Get("Cache-Control"); cc != "no-store" {
		a.t.Errorf("%s: Cache-Control %q", path, cc)
	}
	return w
}

func rtdn(token string, kind int) map[string]any {
	return map[string]any{
		"version": "1.0", "packageName": testBundleID, "eventTimeMillis": strconv.FormatInt(time.Now().UnixMilli(), 10),
		"subscriptionNotification": map[string]any{"version": "1.0", "notificationType": kind, "purchaseToken": token, "subscriptionId": "premium"},
	}
}

// Google Play: the server verifies the purchase with Google, ties it to
// the account it was bought for, acknowledges it, and follows Google's
// notifications.
func TestGooglePlayPurchases(t *testing.T) {
	t.Parallel()
	google := storestest.NewGoogle(t)
	a := newAPI(t, apiOptions{google: google})
	token := a.premiumAdmin()
	a.paymentsOn(token)
	if p := a.adminPayments(token).body["payments"].(map[string]any)["providers"].(map[string]any); p["googlePlay"] != true || p["appStore"] != false {
		t.Errorf("providers %v", p)
	}
	m := a.mobileRegister(nil)
	account := a.entitlement(m)["storeAccountToken"].(string)
	start := time.Now().Add(-time.Minute)
	google.SetSubscription(testBundleID, "gp-token-1", storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", account, start, start.AddDate(0, 1, 0), true))
	submit := func(s mobileSession, token string) answer {
		return a.do(call{path: "/api/v1/subscription/google", mobile: true, bearer: s.accessToken, body: map[string]any{"productId": "premium", "purchaseToken": token}})
	}

	a.is(a.do(call{path: "/api/v1/subscription/google", mobile: true, bearer: m.accessToken, body: map[string]any{"productId": "other", "purchaseToken": "gp-token-1"}}), http.StatusUnprocessableEntity, "PURCHASE_INVALID")
	a.is(submit(m, "gp-unknown"), http.StatusUnprocessableEntity, "PURCHASE_INVALID")
	google.SetDown(true)
	a.is(submit(m, "gp-token-1"), http.StatusServiceUnavailable, "PAYMENT_UNAVAILABLE")
	google.SetDown(false)

	got := submit(m, "gp-token-1")
	a.is(got, http.StatusOK, "")
	e := got.body["subscription"].(map[string]any)
	if e["tier"] != "premium" || e["source"] != "google_play" || e["plan"] != "monthly" || e["autoRenew"] != true {
		t.Errorf("after the purchase: %s", got.raw)
	}
	if google.Acknowledged("gp-token-1") != 1 {
		t.Errorf("acknowledged %d times", google.Acknowledged("gp-token-1"))
	}
	// The purchase is this account's: another account cannot claim it.
	other := a.mobileRegister(nil)
	a.is(submit(other, "gp-token-1"), http.StatusConflict, "PURCHASE_IN_USE")
	// Restored on a new phone: the same grant, nothing doubled.
	restored := a.do(call{path: "/api/v1/subscription/restore", mobile: true, bearer: m.accessToken, body: map[string]any{
		"platform": "android", "purchases": []any{map[string]any{"productId": "premium", "purchaseToken": "gp-token-1"}},
	}})
	a.is(restored, http.StatusOK, "")
	if restored.body["restored"] != 1.0 || query[int](a, `SELECT count(*)::int FROM "Subscription"`) != 1 {
		t.Errorf("restore: %s", restored.raw)
	}

	// The notifications: only Pub/Sub's signed pushes are read.
	push := storestest.Push(t, rtdn("gp-token-1", 12))
	bearer := func(tok string) map[string]string {
		return map[string]string{"Authorization": "Bearer " + tok, "Content-Type": "application/json"}
	}
	if w := a.rawPost(rtdnPath, push, nil); w.Code != http.StatusUnauthorized {
		t.Errorf("an unsigned push: %d %s", w.Code, w.Body)
	}
	if w := a.rawPost(rtdnPath, push, bearer(google.PushToken(t, "https://elsewhere.test", testRTDNPusher, nil))); w.Code != http.StatusUnauthorized {
		t.Errorf("another audience: %d", w.Code)
	}
	if w := a.rawPost(rtdnPath, push, bearer(google.PushToken(t, testRTDNAudience, "someone@else.test", nil))); w.Code != http.StatusUnauthorized {
		t.Errorf("another sender: %d", w.Code)
	}
	if e := a.entitlement(m); e["tier"] != "premium" {
		t.Fatalf("a refused push changed the grant: %v", e)
	}
	// Revoked (refunded) by Google: Premium is taken away.
	google.SetSubscription(testBundleID, "gp-token-1", storestest.Subscription("SUBSCRIPTION_STATE_EXPIRED", "monthly", account, start, start.AddDate(0, 1, 0), false))
	if w := a.rawPost(rtdnPath, push, bearer(google.PushToken(t, testRTDNAudience, testRTDNPusher, nil))); w.Code != http.StatusOK {
		t.Fatalf("the revocation: %d %s", w.Code, w.Body)
	}
	if e := a.entitlement(m); e["tier"] != "free" || e["state"] != "refunded" {
		t.Errorf("after the revocation: %v", e)
	}
	// A notification of a purchase Google does not know is taken (Google
	// stops sending it) and changes nothing.
	if w := a.rawPost(rtdnPath, storestest.Push(t, rtdn("gp-never", 4)), bearer(google.PushToken(t, testRTDNAudience, testRTDNPusher, nil))); w.Code != http.StatusOK {
		t.Errorf("an unknown purchase: %d", w.Code)
	}
}

// A restore applies each purchase on its own: one that is not valid or is
// another account's is skipped and counted, the rest are applied; each
// purchase is one store call against the user's 30 an hour.
func TestARestoreAppliesEachPurchaseOnItsOwn(t *testing.T) {
	t.Parallel()
	google := storestest.NewGoogle(t)
	a := newAPI(t, apiOptions{google: google})
	a.paymentsOn(a.premiumAdmin())
	m, other := a.mobileRegister(nil), a.mobileRegister(nil)
	start := time.Now().Add(-time.Minute)
	google.SetSubscription(testBundleID, "gp-mine", storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", a.entitlement(m)["storeAccountToken"].(string), start, start.AddDate(0, 1, 0), true))
	google.SetSubscription(testBundleID, "gp-theirs", storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", a.entitlement(other)["storeAccountToken"].(string), start, start.AddDate(0, 1, 0), true))
	restore := func(tokens ...string) answer {
		purchases := []any{}
		for _, tok := range tokens {
			purchases = append(purchases, map[string]any{"productId": "premium", "purchaseToken": tok})
		}
		return a.do(call{path: "/api/v1/subscription/restore", mobile: true, bearer: m.accessToken, body: map[string]any{"platform": "android", "purchases": purchases}})
	}
	unknown := func(n int, prefix string) []string {
		out := []string{}
		for i := range n {
			out = append(out, fmt.Sprintf("%s-%d", prefix, i))
		}
		return out
	}
	first := restore(append([]string{"gp-unknown", "gp-theirs", "gp-mine"}, unknown(7, "a")...)...)
	a.is(first, http.StatusOK, "")
	if first.body["restored"] != 1.0 || first.body["skipped"] != 9.0 || first.body["subscription"].(map[string]any)["tier"] != "premium" {
		t.Errorf("the first restore: %s", first.raw)
	}
	// Twenty more store calls reach the hour's 30.
	for _, prefix := range []string{"b", "c"} {
		got := restore(unknown(10, prefix)...)
		a.is(got, http.StatusOK, "")
		if got.body["restored"] != 0.0 || got.body["skipped"] != 10.0 {
			t.Errorf("restore %s: %s", prefix, got.raw)
		}
	}
	a.is(restore("gp-mine"), http.StatusTooManyRequests, "RATE_LIMITED")
	a.is(a.do(call{path: "/api/v1/subscription/google", mobile: true, bearer: m.accessToken, body: map[string]any{"productId": "premium", "purchaseToken": "gp-mine"}}), http.StatusTooManyRequests, "RATE_LIMITED")
}

// Google's acknowledgement fails: the app's purchase is still recorded and
// answered (the next notification acknowledges it), while a notification
// is answered with an error so that Google sends it again.
func TestAFailedGoogleAcknowledgementIsRetried(t *testing.T) {
	t.Parallel()
	google := storestest.NewGoogle(t)
	a := newAPI(t, apiOptions{google: google})
	a.paymentsOn(a.premiumAdmin())
	m := a.mobileRegister(nil)
	start := time.Now().Add(-time.Minute)
	google.SetSubscription(testBundleID, "gp-ack", storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", a.entitlement(m)["storeAccountToken"].(string), start, start.AddDate(0, 1, 0), true))
	google.SetAcknowledgeDown(true)
	got := a.do(call{path: "/api/v1/subscription/google", mobile: true, bearer: m.accessToken, body: map[string]any{"productId": "premium", "purchaseToken": "gp-ack"}})
	a.is(got, http.StatusOK, "")
	if got.body["subscription"].(map[string]any)["tier"] != "premium" || google.Acknowledged("gp-ack") != 0 {
		t.Errorf("the purchase with Google's acknowledgement down: %s (acknowledged %d)", got.raw, google.Acknowledged("gp-ack"))
	}
	push := func() int {
		t.Helper()
		return a.rawPost(rtdnPath, storestest.Push(t, rtdn("gp-ack", 4)), map[string]string{"Authorization": "Bearer " + google.PushToken(t, testRTDNAudience, testRTDNPusher, nil), "Content-Type": "application/json"}).Code
	}
	if code := push(); code/100 != 5 {
		t.Errorf("a notification whose acknowledgement failed: %d, want a 5xx so that Google retries", code)
	}
	google.SetAcknowledgeDown(false)
	if code := push(); code != http.StatusOK || google.Acknowledged("gp-ack") != 1 {
		t.Errorf("the retried notification: %d, acknowledged %d", code, google.Acknowledged("gp-ack"))
	}
}

// A Google refund holds: the words Google sends after it about the same
// period (a cancellation still naming the paid period's end, the purchase
// sent again by the app) do not give Premium back; only a new period, past
// the refunded one, does.
func TestAGoogleRefundHolds(t *testing.T) {
	t.Parallel()
	google := storestest.NewGoogle(t)
	a := newAPI(t, apiOptions{google: google})
	a.paymentsOn(a.premiumAdmin())
	m := a.mobileRegister(nil)
	account := a.entitlement(m)["storeAccountToken"].(string)
	start := time.Now().Add(-time.Minute)
	end := start.AddDate(0, 1, 0)
	google.SetSubscription(testBundleID, "gp-refund", storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", account, start, end, true))
	a.is(a.do(call{path: "/api/v1/subscription/google", mobile: true, bearer: m.accessToken, body: map[string]any{"productId": "premium", "purchaseToken": "gp-refund"}}), http.StatusOK, "")
	pushed := func(n map[string]any) {
		t.Helper()
		w := a.rawPost(rtdnPath, storestest.Push(t, n), map[string]string{"Authorization": "Bearer " + google.PushToken(t, testRTDNAudience, testRTDNPusher, nil), "Content-Type": "application/json"})
		if w.Code != http.StatusOK {
			t.Fatalf("push: %d %s", w.Code, w.Body)
		}
	}
	tier := func(when string, want string) {
		t.Helper()
		if e := a.entitlement(m); e["tier"] != want {
			t.Errorf("%s: %v, want %s", when, e, want)
		}
	}

	// Voided (refunded): Google keeps the period's end in the future.
	google.SetSubscription(testBundleID, "gp-refund", storestest.Subscription("SUBSCRIPTION_STATE_CANCELED", "monthly", account, start, end, false))
	pushed(map[string]any{"version": "1.0", "packageName": testBundleID, "eventTimeMillis": strconv.FormatInt(time.Now().UnixMilli(), 10),
		"voidedPurchaseNotification": map[string]any{"purchaseToken": "gp-refund", "orderId": "GPA.1", "productType": 1, "refundType": 1}})
	tier("after the refund", "free")
	// SUBSCRIPTION_CANCELED (3) with the same, future, expiry: still refunded.
	pushed(rtdn("gp-refund", 3))
	tier("after a cancellation naming the refunded period", "free")
	// The app restores the purchase: still refunded.
	restored := a.do(call{path: "/api/v1/subscription/restore", mobile: true, bearer: m.accessToken, body: map[string]any{
		"platform": "android", "purchases": []any{map[string]any{"productId": "premium", "purchaseToken": "gp-refund"}},
	}})
	a.is(restored, http.StatusOK, "")
	// Recorded, but it gives no Premium: counted as skipped, not restored.
	if restored.body["restored"] != 0.0 || restored.body["skipped"] != 1.0 {
		t.Errorf("restore of a refunded purchase: %s", restored.raw)
	}
	tier("after the restore", "free")
	if e := a.entitlement(m); e["state"] != "refunded" {
		t.Errorf("the state after the restore: %v", e)
	}
	// Renewed by Google for a new period past the refunded one: Premium again.
	google.SetSubscription(testBundleID, "gp-refund", storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", account, start, end.AddDate(0, 1, 0), true))
	pushed(rtdn("gp-refund", 2))
	tier("after a renewal past the refunded period", "premium")
}

// The App Store: the signed transaction is verified against the
// configured root; the account token ties it to the user; a refund
// notification takes Premium away.
func TestAppStorePurchases(t *testing.T) {
	t.Parallel()
	chain := storestest.NewAppleChain(t, storestest.Options{})
	a := newAPI(t, apiOptions{apple: chain})
	a.paymentsOn(a.premiumAdmin())
	m := a.mobileRegister(nil)
	account := a.entitlement(m)["storeAccountToken"].(string)
	start := time.Now().Add(-time.Minute)
	tx := storestest.Transaction(testBundleID, "Production", "uz.lookly.premium.yearly", "2000000111", account, start, start.AddDate(1, 0, 0))
	submit := func(s mobileSession, jws string) answer {
		return a.do(call{path: "/api/v1/subscription/apple", mobile: true, bearer: s.accessToken, body: map[string]any{"signedTransaction": jws}})
	}

	// Signed under another root: refused.
	stranger := storestest.NewAppleChain(t, storestest.Options{})
	a.is(submit(m, stranger.Sign(t, tx)), http.StatusUnprocessableEntity, "PURCHASE_INVALID")
	a.is(submit(m, "not.a.jws"), http.StatusUnprocessableEntity, "PURCHASE_INVALID")
	// Bought for another account: refused.
	foreign := storestest.Transaction(testBundleID, "Production", "uz.lookly.premium.yearly", "2000000222", "6f1c1c5e-9b7a-4f4e-8d22-3b1f0a9c7e11", start, start.AddDate(1, 0, 0))
	a.is(submit(m, chain.Sign(t, foreign)), http.StatusUnprocessableEntity, "PURCHASE_INVALID")

	got := submit(m, chain.Sign(t, tx))
	a.is(got, http.StatusOK, "")
	if e := got.body["subscription"].(map[string]any); e["tier"] != "premium" || e["source"] != "app_store" || e["plan"] != "yearly" {
		t.Errorf("after the purchase: %s", got.raw)
	}
	a.is(submit(a.mobileRegister(nil), chain.Sign(t, tx)), http.StatusConflict, "PURCHASE_IN_USE")

	// The refund, as App Store Server Notifications V2 send it.
	refunded := tx
	refunded["revocationDate"] = time.Now().UnixMilli()
	refunded["revocationReason"] = 0
	refunded["signedDate"] = time.Now().Add(time.Second).UnixMilli()
	notification := map[string]any{
		"notificationType": "REFUND", "notificationUUID": "0f3b1f0e-1111-4c4c-9e9e-0a0a0a0a0a0a", "signedDate": time.Now().UnixMilli(),
		"data": map[string]any{"bundleId": testBundleID, "environment": "Production", "signedTransactionInfo": chain.Sign(t, refunded)},
	}
	body, err := json.Marshal(map[string]any{"signedPayload": chain.Sign(t, notification)})
	if err != nil {
		t.Fatal(err)
	}
	// Unsigned or signed by another chain: refused, nothing changes.
	forged, _ := json.Marshal(map[string]any{"signedPayload": stranger.Sign(t, notification)})
	if w := a.rawPost(applePath, forged, map[string]string{"Content-Type": "application/json"}); w.Code != http.StatusBadRequest {
		t.Errorf("a forged notification: %d %s", w.Code, w.Body)
	}
	if e := a.entitlement(m); e["tier"] != "premium" {
		t.Fatalf("a forged notification changed the grant: %v", e)
	}
	if w := a.rawPost(applePath, body, map[string]string{"Content-Type": "application/json"}); w.Code != http.StatusOK {
		t.Fatalf("the refund: %d %s", w.Code, w.Body)
	}
	if e := a.entitlement(m); e["tier"] != "free" || e["state"] != "refunded" {
		t.Errorf("after the refund: %v", e)
	}
	// The purchase sent again as it was before the refund (an older word
	// from the store): nothing changes.
	again := submit(m, chain.Sign(t, tx))
	a.is(again, http.StatusOK, "")
	if e := a.entitlement(m); e["tier"] != "free" || e["state"] != "refunded" {
		t.Errorf("a replayed purchase undid the refund: %v (%s)", e, again.raw)
	}
}

// Apple reverses a refund (REFUND_REVERSED: the transaction without its
// revocation, signed later, the same expiry): Premium comes back. Google's
// "a refund holds" rule is Google's alone.
func TestAnAppleRefundReversedGivesPremiumBack(t *testing.T) {
	t.Parallel()
	chain := storestest.NewAppleChain(t, storestest.Options{})
	a := newAPI(t, apiOptions{apple: chain})
	a.paymentsOn(a.premiumAdmin())
	m := a.mobileRegister(nil)
	user := a.userID(m.email)
	account := a.entitlement(m)["storeAccountToken"].(string)
	start := time.Now().Add(-time.Minute)
	tx := storestest.Transaction(testBundleID, "Production", "uz.lookly.premium.monthly", "2000000333", account, start, start.AddDate(0, 1, 0))
	a.is(a.do(call{path: "/api/v1/subscription/apple", mobile: true, bearer: m.accessToken, body: map[string]any{"signedTransaction": chain.Sign(t, tx)}}), http.StatusOK, "")
	notify := func(kind string, transaction map[string]any, signed time.Time) {
		t.Helper()
		transaction["signedDate"] = signed.UnixMilli()
		n := map[string]any{
			"notificationType": kind, "notificationUUID": platformUUID(kind), "signedDate": signed.UnixMilli(),
			"data": map[string]any{"bundleId": testBundleID, "environment": "Production", "signedTransactionInfo": chain.Sign(t, transaction)},
		}
		body, err := json.Marshal(map[string]any{"signedPayload": chain.Sign(t, n)})
		if err != nil {
			t.Fatal(err)
		}
		if w := a.rawPost(applePath, body, map[string]string{"Content-Type": "application/json"}); w.Code != http.StatusOK {
			t.Fatalf("%s: %d %s", kind, w.Code, w.Body)
		}
	}
	refunded := maps.Clone(tx)
	refunded["revocationDate"] = time.Now().UnixMilli()
	refunded["revocationReason"] = 0
	notify("REFUND", refunded, time.Now().Add(time.Second))
	if e := a.entitlement(m); e["tier"] != "free" || e["state"] != "refunded" {
		t.Fatalf("after the refund: %v", e)
	}
	notify("REFUND_REVERSED", maps.Clone(tx), time.Now().Add(2*time.Second))
	if e := a.entitlement(m); e["tier"] != "premium" || e["state"] != "active" || e["source"] != "app_store" {
		t.Errorf("after the refund was reversed: %v", e)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "SubscriptionEvent" WHERE "userId" = $1 AND kind = 'restored'`, user); n != 1 {
		t.Errorf("%d restored events after the reversal, want 1", n)
	}
}

// platformUUID is a fixed notification id per kind (Apple's are UUIDs).
func platformUUID(kind string) string {
	if kind == "REFUND" {
		return "0f3b1f0e-2222-4c4c-9e9e-0a0a0a0a0a0a"
	}
	return "0f3b1f0e-3333-4c4c-9e9e-0a0a0a0a0a0a"
}

// A store that is not configured refuses its purchases plainly and its
// notifications so that the store retries.
func TestAStoreWithoutKeysIsUnavailable(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.paymentsOn(a.premiumAdmin()) // while off, a purchase is FEATURE_DISABLED first
	m := a.mobileRegister(nil)
	a.is(a.do(call{path: "/api/v1/subscription/google", mobile: true, bearer: m.accessToken, body: map[string]any{"productId": "premium", "purchaseToken": "t"}}), http.StatusServiceUnavailable, "PAYMENT_UNAVAILABLE")
	a.is(a.do(call{path: "/api/v1/subscription/apple", mobile: true, bearer: m.accessToken, body: map[string]any{"signedTransaction": "a.b.c"}}), http.StatusServiceUnavailable, "PAYMENT_UNAVAILABLE")
	a.is(a.do(call{path: "/api/v1/subscription/restore", mobile: true, bearer: m.accessToken, body: map[string]any{"platform": "ios", "purchases": []any{map[string]any{"signedTransaction": "a.b.c"}}}}), http.StatusServiceUnavailable, "PAYMENT_UNAVAILABLE")
	if w := a.rawPost(rtdnPath, []byte(`{}`), nil); w.Code != http.StatusServiceUnavailable {
		t.Errorf("RTDN without keys: %d", w.Code)
	}
	if w := a.rawPost(applePath, []byte(`{"signedPayload":"a.b.c"}`), nil); w.Code != http.StatusServiceUnavailable {
		t.Errorf("ASN without a root: %d", w.Code)
	}
	// The website providers without keys: no provider is offered and an
	// order is refused.
	b := newAPI(t, apiOptions{paymentKeys: &paymentKeysNone})
	b.paymentsOn(b.premiumAdmin())
	if plans := b.publicJSON("/api/v1/billing/plans"); !strings.Contains(plans, `"providers":[]`) {
		t.Errorf("plans without keys: %s", plans)
	}
	u := b.mobileRegister(nil)
	b.is(b.checkout(b.webOf(u), "monthly", "payme"), http.StatusServiceUnavailable, "PAYMENT_UNAVAILABLE")
	clickError(t, b.click(clickPrepare, clickForm("0", "1", "x", "", "1000", "0", "")), -8)
	paymeCode(t, b.payme(paymeAuth(""), "CheckTransaction", map[string]any{"id": "x"}), -32504)
}
