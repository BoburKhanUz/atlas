//go:build integration

package httpapi_test

import (
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"maps"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
	"time"

	"lookly/internal/config"
	"lookly/internal/config/configtest"
	"lookly/internal/stores/storestest"
)

// MR5 (docs/plan/H1.md; task P0-F in docs/plan/H1-P0.md): every payment
// path is gated on the server. The matrix runs each path through the real
// router against PostgreSQL, for each column: the payments audience (off,
// the test accounts, everyone; ADR 0023) and whether the purchase's owner is
// a test account at the time of the call, and the server's environment
// (production or staging, which takes no real money). It asserts two cells
// per row from the database: the purchase's owner and another account, which
// is never a test account. The other account
// asks for the owner's website order, sends or restores the owner's store
// purchase first, or (trial, notifications) only must get nothing.
//
// What off does is B11's (docs/plan/B11.md, "No new payment while off" and
// owner decision 8), for each account it is off for: no order, Click prepare, Payme
// CheckPerformTransaction or CreateTransaction, store purchase, restore or
// trial is taken; a Click complete or Payme PerformTransaction of a payment
// started while on is honoured, a refund is applied, and the stores'
// notifications keep being applied, including one that names a user for a
// purchase the store made while off (the store took the money).
// A test purchase is taken from a test account only, on every server, and
// gives Premium only while the account is one.

// testAppleAppID is the app's Apple id a production server checks on the
// App Store's notifications.
const testAppleAppID = 6_700_000_001

// storeConfigFor is the stores' configuration config.Load reads for a
// server in env, with the fakes' service account and Apple root in files as
// the operator gives them: Production for the App Store in production,
// Sandbox on staging. Whether Google's real purchases are taken follows
// LOOKLY_ENV in config.Load; the App Store environment is set here
// per column, and config.Load refuses the other environment's.
func storeConfigFor(t *testing.T, env config.Env, google *storestest.Google, apple *storestest.AppleChain) *config.Payments {
	t.Helper()
	dir := t.TempDir()
	account, err := json.Marshal(map[string]string{
		"type": "service_account", "client_email": google.ClientEmail, "private_key": google.ServiceAccountKey,
		"token_uri": "https://oauth2.googleapis.com/token",
	})
	if err != nil {
		t.Fatal(err)
	}
	accountFile, rootFile := filepath.Join(dir, "play.json"), filepath.Join(dir, "AppleRootCA-G3.cer")
	if err := os.WriteFile(accountFile, account, 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(rootFile, apple.Root.Raw, 0o600); err != nil {
		t.Fatal(err)
	}
	sum := sha256.Sum256(apple.Root.Raw)
	appleEnv := config.AppleSandbox
	if env == config.Production {
		appleEnv = config.AppleProduction
	}
	c, err := config.Load(configtest.Getenv(map[string]string{
		"LOOKLY_ENV":                              string(env),
		"DATABASE_URL":                            "postgresql://lookly@db.internal:5432/lookly?sslmode=require",
		"AI_LLM_PROVIDER":                         "mock",
		"AI_VISION_PROVIDER":                      "mock",
		"AI_ALLOW_MOCK_IN_PRODUCTION":             "1",
		"LOOKLY_GOOGLE_PLAY_SERVICE_ACCOUNT_FILE": accountFile,
		"LOOKLY_GOOGLE_RTDN_AUDIENCE":             testRTDNAudience,
		"LOOKLY_GOOGLE_RTDN_SERVICE_ACCOUNT":      testRTDNPusher,
		"LOOKLY_APPLE_ROOT_CA_FILE":               rootFile,
		"LOOKLY_APPLE_ROOT_CA_SHA256":             hex.EncodeToString(sum[:]),
		"LOOKLY_APPLE_ENVIRONMENT":                appleEnv,
		"LOOKLY_APPLE_APP_ID":                     strconv.Itoa(testAppleAppID),
	}))
	if err != nil {
		t.Fatalf("the %s configuration: %v", env, err)
	}
	p := c.Payments
	if p.GooglePlayPackage != testBundleID || p.AppleBundleID != testBundleID || !p.GooglePlayConfigured() || !p.AppStoreConfigured() {
		t.Fatalf("the %s configuration: %s", env, p)
	}
	return &p
}

// in is the server as seen from the test t (its failures are t's).
func (a *api) in(t *testing.T) *api {
	c := *a
	c.t = t
	return &c
}

// gateColumn is one column of the matrix.
type gateColumn struct {
	audience string     // whom payments are on for, at the time of the call
	listed   bool       // the owner is a test account then
	env      config.Env // the server's environment
}

func (c gateColumn) name() string {
	account := "/unlisted-owner"
	if c.listed {
		account = "/listed-owner"
	}
	return string(c.env) + "/" + c.audience + account
}

// everyone: payments are on for every account. Never on staging, where a
// stored "everyone" counts as off.
func (c gateColumn) everyone() bool { return c.audience == "everyone" && c.production() }

// on: payments are on for the owner.
func (c gateColumn) on() bool { return c.everyone() || (c.audience == "listed" && c.listed) }

func (c gateColumn) production() bool { return c.env == config.Production }

// gateCase is one row on one server: its two accounts and what the setup
// made for them.
type gateCase struct {
	a      *api
	col    gateColumn
	google *storestest.Google
	apple  *storestest.AppleChain
	// key names the row's purchases on its server; n numbers its Click
	// and Apple ids.
	key string
	n   int

	owner, other     mobileSession
	ownerID, otherID string
	ownerToken       string // the owner's store account token
	web, otherWeb    webSession
	order, prepareID string
	start, end       time.Time
	tx               map[string]any // the App Store transaction
	// endsAt is the end the owner's store grant must have after the act
	// (zero: not checked).
	endsAt time.Time

	ownerGot, otherGot string
}

// gateWant is a row's two cells in a column: each account's answer ("" when
// that account makes no call) and its ledger in the database.
type gateWant struct {
	owner, ownerLedger string
	other, otherLedger string
}

// gateRow is a payment path: setup runs while payments are on (an order, a
// payment started, a purchase recorded), act in the column's switch state.
type gateRow struct {
	name string
	// realStore: the setup makes a real store purchase, which staging
	// never takes: production's columns only.
	realStore bool
	setup     func(c *gateCase)
	act       func(c *gateCase)
	want      func(col gateColumn) gateWant
}

// nothing is the ledger of an account the path gave nothing.
const nothing = "grants=- events=- orders=- tx=-"

// ledger is what the database holds for the user: the grants (source,
// environment when it is a test purchase, state, whether it runs now), the
// history's kinds (sorted), the website orders and their providers' transactions.
func ledger(t *testing.T, a *api, user string) string {
	t.Helper()
	return query[string](a, `SELECT
		'grants=' || coalesce((SELECT string_agg(source || CASE environment WHEN 'production' THEN '' ELSE ':' || environment END || ':' || state || ':' || (state = 'active' AND now() >= "startsAt" AND now() < "endsAt")::text, ',' ORDER BY "createdAt", id)
			FROM "Subscription" WHERE "userId" = $1), '-')
		|| ' events=' || coalesce((SELECT string_agg(kind, ',' ORDER BY kind) FROM "SubscriptionEvent" WHERE "userId" = $1), '-')
		|| ' orders=' || coalesce((SELECT string_agg(provider || ':' || state, ',' ORDER BY "createdAt", id) FROM "PaymentOrder" WHERE "userId" = $1), '-')
		|| ' tx=' || coalesce((SELECT string_agg(t.provider || ':' || t.state, ',' ORDER BY t.id)
			FROM "PaymentTransaction" t JOIN "PaymentOrder" o ON o.id = t."orderId" WHERE o."userId" = $1), '-')`, user)
}

// shortAnswer is an API answer in short: the status, and the error's code.
func shortAnswer(got answer) string {
	if code, _ := got.body["code"].(string); code != "" {
		return fmt.Sprintf("%d %s", got.status, code)
	}
	return strconv.Itoa(got.status)
}

func restoreStatus(got answer) string {
	if got.status != http.StatusOK {
		return shortAnswer(got)
	}
	return fmt.Sprintf("200 restored=%v skipped=%v", got.body["restored"], got.body["skipped"])
}

func clickStatus(got answer) string { return fmt.Sprintf("click %v", got.body["error"]) }

// as is v as a T, or the test stops: a wrong shape fails one cell instead of
// panicking the whole binary.
func as[T any](t *testing.T, v any, what string) T {
	t.Helper()
	out, ok := v.(T)
	if !ok {
		t.Fatalf("%s: got %T (%v), want %T", what, v, v, out)
	}
	return out
}

// paymeStatus is a JSON-RPC answer in short: the error code, or what the
// result says (allow for the checks, the transaction state for the rest).
func paymeStatus(got answer) string {
	if e, _ := got.body["error"].(map[string]any); e != nil {
		return fmt.Sprintf("payme %v", e["code"])
	}
	result, _ := got.body["result"].(map[string]any)
	switch {
	case result == nil:
		return "payme no result"
	case result["allow"] != nil:
		return fmt.Sprintf("payme allow=%v", result["allow"])
	case result["state"] != nil:
		return fmt.Sprintf("payme state=%v", result["state"])
	}
	return "payme result without allow or state"
}

func (c *gateCase) clickID() string { return strconv.Itoa(7000 + c.n) }

// webOrder makes the owner's website order, and signs the other account in
// on the website.
func (c *gateCase) webOrder(provider string) {
	c.web, c.otherWeb = c.a.webOf(c.owner), c.a.webOf(c.other)
	got := c.a.checkout(c.web, "monthly", provider)
	c.a.is(got, http.StatusCreated, "")
	c.order = as[string](c.a.t, as[map[string]any](c.a.t, got.body["order"], "order")["id"], "order id")
}

// otherReadsTheOrder is the other account asking for the owner's order.
func (c *gateCase) otherReadsTheOrder() {
	c.otherGot = shortAnswer(c.a.order(c.otherWeb, c.order))
}

func (c *gateCase) clickPrepare() answer {
	return c.a.click(clickPrepare, clickForm("0", c.clickID(), c.order, "", "49000.00", "0", testClickSecret))
}

func (c *gateCase) paymeCreate() answer {
	return c.a.payme(paymeAuth(testPaymeKey), "CreateTransaction", map[string]any{
		"id": "pm-" + c.key, "time": time.Now().UnixMilli(), "amount": monthlyTiyin, "account": map[string]any{"order_id": c.order},
	})
}

func (c *gateCase) googleToken() string { return "gp-" + c.key }

// googleSells makes Google know the row's purchase, bought for the owner;
// test marks it a licence tester's test purchase (Google's own testPurchase
// field, read by the server from Google, never from the app).
func (c *gateCase) googleSells(state string, end time.Time, test bool) {
	sub := storestest.Subscription(state, "monthly", c.ownerToken, c.start, end, state == "SUBSCRIPTION_STATE_ACTIVE")
	if test {
		sub["testPurchase"] = map[string]any{}
	}
	c.google.SetSubscription(testBundleID, c.googleToken(), sub)
}

func (c *gateCase) submitGoogle(m mobileSession) answer {
	return c.a.do(call{path: "/api/v1/subscription/google", mobile: true, bearer: m.accessToken, body: map[string]any{"productId": "premium", "purchaseToken": c.googleToken()}})
}

func (c *gateCase) restoreGoogle(m mobileSession) answer {
	return c.a.do(call{path: "/api/v1/subscription/restore", mobile: true, bearer: m.accessToken, body: map[string]any{
		"platform": "android", "purchases": []any{map[string]any{"productId": "premium", "purchaseToken": c.googleToken()}},
	}})
}

// appleSells signs the row's App Store transaction of env, bought for the
// owner.
func (c *gateCase) appleSells(env string) {
	c.tx = storestest.Transaction(testBundleID, env, "uz.lookly.premium.monthly", strconv.Itoa(3_000_000_000+c.n), c.ownerToken, c.start, c.end)
}

func (c *gateCase) submitApple(m mobileSession) answer {
	return c.a.do(call{path: "/api/v1/subscription/apple", mobile: true, bearer: m.accessToken, body: map[string]any{"signedTransaction": c.apple.Sign(c.a.t, c.tx)}})
}

func (c *gateCase) restoreApple(m mobileSession) answer {
	return c.a.do(call{path: "/api/v1/subscription/restore", mobile: true, bearer: m.accessToken, body: map[string]any{
		"platform": "ios", "purchases": []any{map[string]any{"signedTransaction": c.apple.Sign(c.a.t, c.tx)}},
	}})
}

// rtdn pushes a Google Play notification signed as Pub/Sub signs it.
func (c *gateCase) rtdn(notification map[string]any) string {
	w := c.a.rawPost(rtdnPath, storestest.Push(c.a.t, notification), map[string]string{
		"Authorization": "Bearer " + c.google.PushToken(c.a.t, testRTDNAudience, testRTDNPusher, nil), "Content-Type": "application/json",
	})
	return strconv.Itoa(w.Code)
}

// appleNotify sends an App Store Server Notification V2 of env carrying the
// transaction.
func (c *gateCase) appleNotify(kind, env string, tx map[string]any) string {
	signed := time.Now()
	data := map[string]any{"bundleId": testBundleID, "environment": env, "signedTransactionInfo": c.apple.Sign(c.a.t, tx)}
	if env == config.AppleProduction { // Apple names the app in production only
		data["appAppleId"] = testAppleAppID
	}
	n := map[string]any{
		"notificationType": kind, "notificationUUID": fmt.Sprintf("0f3b1f0e-%04d-4c4c-9e9e-0a0a0a0a0a0a", c.n), "signedDate": signed.UnixMilli(),
		"data": data,
	}
	body, err := json.Marshal(map[string]any{"signedPayload": c.apple.Sign(c.a.t, n)})
	if err != nil {
		c.a.t.Fatal(err)
	}
	return strconv.Itoa(c.a.rawPost(applePath, body, map[string]string{"Content-Type": "application/json"}).Code)
}

// The cells' wants shared by several rows.
var (
	offRefused   = "503 FEATURE_DISABLED"
	googleGrant  = "grants=google_play:active:true events=purchased orders=- tx=-"
	googleTest   = "grants=google_play:sandbox:active:true events=purchased orders=- tx=-"
	appleGrant   = "grants=app_store:active:true events=purchased orders=- tx=-"
	appleTest    = "grants=app_store:sandbox:active:true events=purchased orders=- tx=-"
	restoreGrant = func(source string) string { return "grants=" + source + ":active:true events=restored orders=- tx=-" }
)

// takes says whether the server takes the owner's purchase from the owner
// while payments are on for them: a real one in production, a test one from
// a test account.
func (c gateColumn) takes(test bool) bool {
	if test {
		return c.listed
	}
	return c.production()
}

// storeSubmit is the want of a purchase the app sends: refused from an
// account payments are off for; a test one refused from an account that is
// not a test account, whoever made it.
func storeSubmit(col gateColumn, test bool, grant string) gateWant {
	w := gateWant{owner: offRefused, ownerLedger: nothing, other: offRefused, otherLedger: nothing}
	if col.on() {
		w.owner = "422 PURCHASE_INVALID"
		if col.takes(test) {
			w.owner, w.ownerLedger = "200", grant
		}
	}
	if col.everyone() {
		// The other account sends it first: a real purchase names the owner.
		w.other = "409 PURCHASE_IN_USE"
		if test {
			w.other = "422 PURCHASE_INVALID"
		}
	}
	return w
}

// storeRestore is the want of a restore of the owner's purchase.
func storeRestore(col gateColumn, test bool, grant string) gateWant {
	w := gateWant{owner: offRefused, ownerLedger: nothing, other: offRefused, otherLedger: nothing}
	if col.on() {
		w.owner = "200 restored=0 skipped=1"
		if col.takes(test) {
			w.owner, w.ownerLedger = "200 restored=1 skipped=0", grant
		}
	}
	if col.everyone() {
		w.other = "200 restored=0 skipped=1"
	}
	return w
}

// notified is the want of a store notification: applied whomever payments
// are on for (B11), to the owner only.
func notified(ownerLedger string) gateWant {
	return gateWant{owner: "200", ownerLedger: ownerLedger, otherLedger: nothing}
}

var gateRows = []gateRow{
	{
		name:  "website/checkout",
		setup: func(c *gateCase) { c.web, c.otherWeb = c.a.webOf(c.owner), c.a.webOf(c.other) },
		act: func(c *gateCase) {
			got := c.a.checkout(c.web, "monthly", "click")
			c.ownerGot = shortAnswer(got)
			if order, ok := got.body["order"].(map[string]any); ok {
				c.order = as[string](c.a.t, order["id"], "order id")
				c.otherReadsTheOrder()
			}
		},
		want: func(col gateColumn) gateWant {
			if !col.on() {
				return gateWant{owner: offRefused, ownerLedger: nothing, otherLedger: nothing}
			}
			return gateWant{owner: "201", ownerLedger: "grants=- events=- orders=click:pending tx=-", other: "404 NOT_FOUND", otherLedger: nothing}
		},
	},
	{
		name:  "click/prepare",
		setup: func(c *gateCase) { c.webOrder("click") },
		act: func(c *gateCase) {
			c.ownerGot = clickStatus(c.clickPrepare())
			c.otherReadsTheOrder()
		},
		want: func(col gateColumn) gateWant {
			if !col.on() {
				return gateWant{owner: "click -9", ownerLedger: "grants=- events=- orders=click:pending tx=-", other: "404 NOT_FOUND", otherLedger: nothing}
			}
			return gateWant{owner: "click 0", ownerLedger: "grants=- events=- orders=click:pending tx=click:1", other: "404 NOT_FOUND", otherLedger: nothing}
		},
	},
	{
		name: "click/complete",
		setup: func(c *gateCase) {
			c.webOrder("click")
			prepared := c.clickPrepare()
			clickError(c.a.t, prepared, 0)
			c.prepareID = strconv.FormatFloat(as[float64](c.a.t, prepared.body["merchant_prepare_id"], "merchant_prepare_id"), 'f', 0, 64)
		},
		act: func(c *gateCase) {
			c.ownerGot = clickStatus(c.a.click(clickDone, clickForm("1", c.clickID(), c.order, c.prepareID, "49000.00", "0", testClickSecret)))
			c.otherReadsTheOrder()
		},
		// A payment started while on is honoured (B11).
		want: func(gateColumn) gateWant {
			return gateWant{owner: "click 0", ownerLedger: "grants=click:active:true events=purchased orders=click:paid tx=click:2", other: "404 NOT_FOUND", otherLedger: nothing}
		},
	},
	{
		name:  "payme/CheckPerformTransaction",
		setup: func(c *gateCase) { c.webOrder("payme") },
		act: func(c *gateCase) {
			c.ownerGot = paymeStatus(c.a.payme(paymeAuth(testPaymeKey), "CheckPerformTransaction", map[string]any{"amount": monthlyTiyin, "account": map[string]any{"order_id": c.order}}))
			c.otherReadsTheOrder()
		},
		want: func(col gateColumn) gateWant {
			if !col.on() {
				return gateWant{owner: "payme -31052", ownerLedger: "grants=- events=- orders=payme:pending tx=-", other: "404 NOT_FOUND", otherLedger: nothing}
			}
			return gateWant{owner: "payme allow=true", ownerLedger: "grants=- events=- orders=payme:pending tx=-", other: "404 NOT_FOUND", otherLedger: nothing}
		},
	},
	{
		name:  "payme/CreateTransaction",
		setup: func(c *gateCase) { c.webOrder("payme") },
		act: func(c *gateCase) {
			c.ownerGot = paymeStatus(c.paymeCreate())
			c.otherReadsTheOrder()
		},
		want: func(col gateColumn) gateWant {
			if !col.on() {
				return gateWant{owner: "payme -31052", ownerLedger: "grants=- events=- orders=payme:pending tx=-", other: "404 NOT_FOUND", otherLedger: nothing}
			}
			return gateWant{owner: "payme state=1", ownerLedger: "grants=- events=- orders=payme:pending tx=payme:1", other: "404 NOT_FOUND", otherLedger: nothing}
		},
	},
	{
		name: "payme/PerformTransaction",
		setup: func(c *gateCase) {
			c.webOrder("payme")
			paymeCode(c.a.t, c.paymeCreate(), 0)
		},
		act: func(c *gateCase) {
			c.ownerGot = paymeStatus(c.a.payme(paymeAuth(testPaymeKey), "PerformTransaction", map[string]any{"id": "pm-" + c.key}))
			c.otherReadsTheOrder()
		},
		// A transaction created while on is performed (B11).
		want: func(gateColumn) gateWant {
			return gateWant{owner: "payme state=2", ownerLedger: "grants=payme:active:true events=purchased orders=payme:paid tx=payme:2", other: "404 NOT_FOUND", otherLedger: nothing}
		},
	},
	{
		name: "payme/CancelTransaction-refund",
		setup: func(c *gateCase) {
			c.webOrder("payme")
			paymeCode(c.a.t, c.paymeCreate(), 0)
			paymeCode(c.a.t, c.a.payme(paymeAuth(testPaymeKey), "PerformTransaction", map[string]any{"id": "pm-" + c.key}), 0)
		},
		act: func(c *gateCase) {
			c.ownerGot = paymeStatus(c.a.payme(paymeAuth(testPaymeKey), "CancelTransaction", map[string]any{"id": "pm-" + c.key, "reason": 5}))
			c.otherReadsTheOrder()
		},
		// A refund is applied whatever the switch (B11).
		want: func(gateColumn) gateWant {
			return gateWant{owner: "payme state=-2", ownerLedger: "grants=payme:revoked:false events=purchased,refunded orders=payme:cancelled tx=payme:-2", other: "404 NOT_FOUND", otherLedger: nothing}
		},
	},
	{
		name: "trial/start",
		act:  func(c *gateCase) { c.ownerGot = shortAnswer(c.a.startTrial(c.owner)) },
		want: func(col gateColumn) gateWant {
			if !col.on() {
				return gateWant{owner: offRefused, ownerLedger: nothing, otherLedger: nothing}
			}
			return gateWant{owner: "201", ownerLedger: "grants=trial:active:true events=trial_started orders=- tx=-", otherLedger: nothing}
		},
	},
	{
		name:  "google/submit/purchase",
		setup: func(c *gateCase) { c.googleSells("SUBSCRIPTION_STATE_ACTIVE", c.end, false) },
		act: func(c *gateCase) {
			c.otherGot = shortAnswer(c.submitGoogle(c.other))
			c.ownerGot = shortAnswer(c.submitGoogle(c.owner))
		},
		want: func(col gateColumn) gateWant { return storeSubmit(col, false, googleGrant) },
	},
	{
		name:  "google/submit/test-purchase",
		setup: func(c *gateCase) { c.googleSells("SUBSCRIPTION_STATE_ACTIVE", c.end, true) },
		act: func(c *gateCase) {
			c.otherGot = shortAnswer(c.submitGoogle(c.other))
			c.ownerGot = shortAnswer(c.submitGoogle(c.owner))
		},
		want: func(col gateColumn) gateWant { return storeSubmit(col, true, googleTest) },
	},
	{
		name:  "apple/submit/production-transaction",
		setup: func(c *gateCase) { c.appleSells(config.AppleProduction) },
		act: func(c *gateCase) {
			c.otherGot = shortAnswer(c.submitApple(c.other))
			c.ownerGot = shortAnswer(c.submitApple(c.owner))
		},
		want: func(col gateColumn) gateWant { return storeSubmit(col, false, appleGrant) },
	},
	{
		name:  "apple/submit/sandbox-transaction",
		setup: func(c *gateCase) { c.appleSells(config.AppleSandbox) },
		act: func(c *gateCase) {
			c.otherGot = shortAnswer(c.submitApple(c.other))
			c.ownerGot = shortAnswer(c.submitApple(c.owner))
		},
		want: func(col gateColumn) gateWant { return storeSubmit(col, true, appleTest) },
	},
	{
		name:  "restore/google-purchase",
		setup: func(c *gateCase) { c.googleSells("SUBSCRIPTION_STATE_ACTIVE", c.end, false) },
		act: func(c *gateCase) {
			c.otherGot = restoreStatus(c.restoreGoogle(c.other))
			c.ownerGot = restoreStatus(c.restoreGoogle(c.owner))
		},
		want: func(col gateColumn) gateWant { return storeRestore(col, false, restoreGrant("google_play")) },
	},
	{
		name:  "restore/google-test-purchase",
		setup: func(c *gateCase) { c.googleSells("SUBSCRIPTION_STATE_ACTIVE", c.end, true) },
		act: func(c *gateCase) {
			c.otherGot = restoreStatus(c.restoreGoogle(c.other))
			c.ownerGot = restoreStatus(c.restoreGoogle(c.owner))
		},
		want: func(col gateColumn) gateWant {
			return storeRestore(col, true, restoreGrant("google_play:sandbox"))
		},
	},
	{
		name:  "restore/apple-production-transaction",
		setup: func(c *gateCase) { c.appleSells(config.AppleProduction) },
		act: func(c *gateCase) {
			c.otherGot = restoreStatus(c.restoreApple(c.other))
			c.ownerGot = restoreStatus(c.restoreApple(c.owner))
		},
		want: func(col gateColumn) gateWant { return storeRestore(col, false, restoreGrant("app_store")) },
	},
	{
		name:  "restore/apple-sandbox-transaction",
		setup: func(c *gateCase) { c.appleSells(config.AppleSandbox) },
		act: func(c *gateCase) {
			c.otherGot = restoreStatus(c.restoreApple(c.other))
			c.ownerGot = restoreStatus(c.restoreApple(c.owner))
		},
		want: func(col gateColumn) gateWant { return storeRestore(col, true, restoreGrant("app_store:sandbox")) },
	},
	{
		// A subscription bought while on renews by itself (B11: it keeps
		// extending that user's Premium while off).
		name:      "google/notification/renewal-of-a-real-purchase",
		realStore: true,
		setup: func(c *gateCase) {
			c.googleSells("SUBSCRIPTION_STATE_ACTIVE", c.end, false)
			c.a.is(c.submitGoogle(c.owner), http.StatusOK, "")
		},
		act: func(c *gateCase) {
			c.endsAt = c.end.AddDate(0, 1, 0)
			c.googleSells("SUBSCRIPTION_STATE_ACTIVE", c.endsAt, false)
			c.ownerGot = c.rtdn(rtdn(c.googleToken(), 2))
		},
		want: func(gateColumn) gateWant {
			return notified("grants=google_play:active:true events=purchased,renewed orders=- tx=-")
		},
	},
	{
		// A subscription bought while on renews by itself (B11: it keeps
		// extending that user's Premium while off).
		name: "google/notification/renewal-of-a-test-purchase",
		setup: func(c *gateCase) {
			c.googleSells("SUBSCRIPTION_STATE_ACTIVE", c.end, true)
			c.a.is(c.submitGoogle(c.owner), http.StatusOK, "")
		},
		act: func(c *gateCase) {
			c.endsAt = c.end.AddDate(0, 1, 0)
			c.googleSells("SUBSCRIPTION_STATE_ACTIVE", c.endsAt, true)
			c.ownerGot = c.rtdn(rtdn(c.googleToken(), 2))
		},
		want: func(gateColumn) gateWant {
			return notified("grants=google_play:sandbox:active:true events=purchased,renewed orders=- tx=-")
		},
	},
	{
		name:      "google/notification/refund-of-a-real-purchase",
		realStore: true,
		setup: func(c *gateCase) {
			c.googleSells("SUBSCRIPTION_STATE_ACTIVE", c.end, false)
			c.a.is(c.submitGoogle(c.owner), http.StatusOK, "")
		},
		act: func(c *gateCase) {
			c.googleSells("SUBSCRIPTION_STATE_CANCELED", c.end, false)
			c.ownerGot = c.rtdn(map[string]any{"version": "1.0", "packageName": testBundleID, "eventTimeMillis": strconv.FormatInt(time.Now().UnixMilli(), 10),
				"voidedPurchaseNotification": map[string]any{"purchaseToken": c.googleToken(), "orderId": "GPA." + c.key, "productType": 1, "refundType": 1}})
		},
		want: func(gateColumn) gateWant {
			return notified("grants=google_play:revoked:false events=purchased,refunded orders=- tx=-")
		},
	},
	{
		name: "google/notification/refund-of-a-test-purchase",
		setup: func(c *gateCase) {
			c.googleSells("SUBSCRIPTION_STATE_ACTIVE", c.end, true)
			c.a.is(c.submitGoogle(c.owner), http.StatusOK, "")
		},
		act: func(c *gateCase) {
			c.googleSells("SUBSCRIPTION_STATE_CANCELED", c.end, true)
			c.ownerGot = c.rtdn(map[string]any{"version": "1.0", "packageName": testBundleID, "eventTimeMillis": strconv.FormatInt(time.Now().UnixMilli(), 10),
				"voidedPurchaseNotification": map[string]any{"purchaseToken": c.googleToken(), "orderId": "GPA." + c.key, "productType": 1, "refundType": 1}})
		},
		want: func(gateColumn) gateWant {
			return notified("grants=google_play:sandbox:revoked:false events=purchased,refunded orders=- tx=-")
		},
	},
	{
		// B11, owner decision 8: a store purchase that names a user counts,
		// also while off (the store took the money). A real one on staging is
		// answered and gives nothing (owner decision, 2026-12-25).
		name:  "google/notification/new-purchase",
		setup: func(c *gateCase) { c.googleSells("SUBSCRIPTION_STATE_ACTIVE", c.end, false) },
		act:   func(c *gateCase) { c.ownerGot = c.rtdn(rtdn(c.googleToken(), 4)) },
		want: func(col gateColumn) gateWant {
			if col.production() {
				return notified(googleGrant)
			}
			return notified(nothing)
		},
	},
	{
		name:  "google/notification/new-test-purchase",
		setup: func(c *gateCase) { c.googleSells("SUBSCRIPTION_STATE_ACTIVE", c.end, true) },
		act:   func(c *gateCase) { c.ownerGot = c.rtdn(rtdn(c.googleToken(), 4)) },
		want: func(col gateColumn) gateWant {
			if col.on() && col.listed {
				return notified(googleTest)
			}
			return notified(nothing) // answered, so Google stops sending it; nothing kept
		},
	},
	{
		name:      "apple/notification/renewal-of-a-real-purchase",
		realStore: true,
		setup: func(c *gateCase) {
			c.appleSells(config.AppleProduction)
			c.a.is(c.submitApple(c.owner), http.StatusOK, "")
		},
		act: func(c *gateCase) {
			c.endsAt = c.end.AddDate(0, 1, 0)
			renewed := maps.Clone(c.tx)
			renewed["expiresDate"], renewed["signedDate"] = c.endsAt.UnixMilli(), time.Now().Add(time.Second).UnixMilli()
			c.ownerGot = c.appleNotify("DID_RENEW", config.AppleProduction, renewed)
		},
		want: func(gateColumn) gateWant {
			return notified("grants=app_store:active:true events=purchased,renewed orders=- tx=-")
		},
	},
	{
		name: "apple/notification/renewal-of-a-test-purchase",
		setup: func(c *gateCase) {
			c.appleSells(config.AppleSandbox)
			c.a.is(c.submitApple(c.owner), http.StatusOK, "")
		},
		act: func(c *gateCase) {
			c.endsAt = c.end.AddDate(0, 1, 0)
			renewed := maps.Clone(c.tx)
			renewed["expiresDate"], renewed["signedDate"] = c.endsAt.UnixMilli(), time.Now().Add(time.Second).UnixMilli()
			c.ownerGot = c.appleNotify("DID_RENEW", config.AppleSandbox, renewed)
		},
		want: func(gateColumn) gateWant {
			return notified("grants=app_store:sandbox:active:true events=purchased,renewed orders=- tx=-")
		},
	},
	{
		name:      "apple/notification/refund-of-a-real-purchase",
		realStore: true,
		setup: func(c *gateCase) {
			c.appleSells(config.AppleProduction)
			c.a.is(c.submitApple(c.owner), http.StatusOK, "")
		},
		act: func(c *gateCase) {
			refunded := maps.Clone(c.tx)
			refunded["revocationDate"], refunded["revocationReason"] = time.Now().UnixMilli(), 0
			refunded["signedDate"] = time.Now().Add(time.Second).UnixMilli()
			c.ownerGot = c.appleNotify("REFUND", config.AppleProduction, refunded)
		},
		want: func(gateColumn) gateWant {
			return notified("grants=app_store:revoked:false events=purchased,refunded orders=- tx=-")
		},
	},
	{
		name: "apple/notification/refund-of-a-test-purchase",
		setup: func(c *gateCase) {
			c.appleSells(config.AppleSandbox)
			c.a.is(c.submitApple(c.owner), http.StatusOK, "")
		},
		act: func(c *gateCase) {
			refunded := maps.Clone(c.tx)
			refunded["revocationDate"], refunded["revocationReason"] = time.Now().UnixMilli(), 0
			refunded["signedDate"] = time.Now().Add(time.Second).UnixMilli()
			c.ownerGot = c.appleNotify("REFUND", config.AppleSandbox, refunded)
		},
		want: func(gateColumn) gateWant {
			return notified("grants=app_store:sandbox:revoked:false events=purchased,refunded orders=- tx=-")
		},
	},
	{
		name:  "apple/notification/new-production-purchase",
		setup: func(c *gateCase) { c.appleSells(config.AppleProduction) },
		act:   func(c *gateCase) { c.ownerGot = c.appleNotify("SUBSCRIBED", config.AppleProduction, c.tx) },
		want: func(col gateColumn) gateWant {
			if col.production() {
				return notified(appleGrant)
			}
			return notified(nothing) // another environment's: answered, nothing kept
		},
	},
	{
		name:  "apple/notification/new-sandbox-purchase",
		setup: func(c *gateCase) { c.appleSells(config.AppleSandbox) },
		act:   func(c *gateCase) { c.ownerGot = c.appleNotify("SUBSCRIBED", config.AppleSandbox, c.tx) },
		want: func(col gateColumn) gateWant {
			if col.on() && col.listed {
				return notified(appleTest)
			}
			return notified(nothing)
		},
	},
}

// store saves the column's audience and list for the owner. "everyone" is
// refused on staging, so there it is put in the database as a restored
// backup of production would bring it, and the next save reads it.
func (c gateColumn) store(a *api, admin, owner string) {
	a.t.Helper()
	if c.audience == "everyone" && !c.production() {
		a.exec(`UPDATE "AppSetting" SET value = 'everyone' WHERE key = 'payments.audience'`)
	} else {
		a.audience(admin, c.audience)
	}
	if c.listed {
		a.testAccounts(admin, owner)
	} else {
		a.testAccounts(admin)
	}
}

// Every payment path × the payments audience × the owner being a test
// account × the server's environment × the account (the purchase's owner,
// another account), each cell asserted from PostgreSQL through the real
// router, with the Premium the owner has after it.
func TestEveryPaymentPathIsGatedOnTheServer(t *testing.T) {
	t.Parallel()
	for _, env := range []config.Env{config.Production, config.Staging} {
		for _, audience := range []string{"off", "listed", "everyone"} {
			for _, listed := range []bool{true, false} {
				col := gateColumn{audience: audience, listed: listed, env: env}
				t.Run(col.name(), func(t *testing.T) {
					t.Parallel()
					testGateColumn(t, col)
				})
			}
		}
	}
}

func testGateColumn(t *testing.T, col gateColumn) {
	google, apple := storestest.NewGoogle(t), storestest.NewAppleChain(t, storestest.Options{})
	a := newAPI(t, apiOptions{env: col.env, google: google, apple: apple, storeConfig: storeConfigFor(t, col.env, google, apple)})
	admin := a.premiumAdmin()
	a.paymentsListed(admin)
	for i, row := range gateRows {
		if row.realStore && !col.production() {
			continue
		}
		t.Run(row.name, func(t *testing.T) {
			// Two accounts and four saves a row: past the limits of one
			// address and one admin, which this matrix does not test.
			a.exec(`DELETE FROM "RateLimitBucket"`)
			owner, other := a.mobileRegister(nil), a.mobileRegister(nil)
			a := a.in(t)
			start := time.Now().Add(-time.Minute)
			c := &gateCase{
				a: a, col: col, google: google, apple: apple, key: fmt.Sprintf("r%02d", i), n: i,
				owner: owner, other: other, ownerID: a.userID(owner.email), otherID: a.userID(other.email),
				start: start, end: start.AddDate(0, 1, 0),
			}
			// The setup runs while payments are on for the owner, a test
			// account; both store account tokens are made then.
			a.audience(admin, "listed")
			a.testAccounts(admin, c.ownerID, c.otherID)
			c.ownerToken = as[string](t, a.entitlement(owner)["storeAccountToken"], "owner store account token")
			if a.entitlement(other)["storeAccountToken"] == nil {
				t.Fatal("no store account token for the other account")
			}
			a.testAccounts(admin, c.ownerID)
			if row.setup != nil {
				row.setup(c)
			}
			col.store(a, admin, c.ownerID)
			if got := a.entitlement(owner)["paymentsEnabled"]; got != col.on() {
				t.Fatalf("payments are on for the owner: %v, want %v", got, col.on())
			}
			if got := a.entitlement(other)["paymentsEnabled"]; got != col.everyone() {
				t.Fatalf("payments are on for the other account: %v, want %v", got, col.everyone())
			}
			row.act(c)
			want := row.want(col)
			t.Run("owner", func(t *testing.T) {
				if c.ownerGot != want.owner {
					t.Errorf("answer %q, want %q", c.ownerGot, want.owner)
				}
				got := ledger(t, a.in(t), c.ownerID)
				if got != want.ownerLedger {
					t.Errorf("ledger %q\n                  want %q", got, want.ownerLedger)
				}
				// A test purchase's grant gives Premium to a test account only.
				premium := strings.Contains(got, ":active:true") && (col.listed || !strings.Contains(got, ":sandbox:"))
				if tier := a.in(t).entitlement(owner)["tier"]; (tier == "premium") != premium {
					t.Errorf("the owner's tier is %v with %q", tier, got)
				}
				if !c.endsAt.IsZero() {
					ends := query[time.Time](a.in(t), `SELECT max("endsAt") FROM "Subscription" WHERE "userId" = $1`, c.ownerID)
					if ends.Sub(c.endsAt).Abs() > time.Second {
						t.Errorf("the grant ends %s, want %s", ends.UTC(), c.endsAt.UTC())
					}
				}
			})
			t.Run("other", func(t *testing.T) {
				if c.otherGot != want.other {
					t.Errorf("answer %q, want %q", c.otherGot, want.other)
				}
				if got := ledger(t, a.in(t), c.otherID); got != want.otherLedger {
					t.Errorf("ledger %q\n                  want %q", got, want.otherLedger)
				}
				if tier := a.in(t).entitlement(other)["tier"]; tier != "free" {
					t.Errorf("the other account's tier is %v", tier)
				}
			})
		})
	}
}

// A test purchase is decided from what the server trusts: Google's own
// answer (its testPurchase field, read from the Play Developer API) and the
// environment in the App Store's signed transaction, against the test
// accounts: here production, on for everyone, whose accounts are none, and
// staging, on for its test accounts. Nothing the app sends can claim one: a flag in the body is
// dropped by the request's rule (only the contract's members are read), a
// flag in a header or the query is never read, and a signed transaction
// edited to say Production no longer verifies. The same calls answer the
// same with and without the flags.
func TestATestPurchaseIsDecidedByTheServerNotTheApp(t *testing.T) {
	t.Parallel()
	for _, env := range []config.Env{config.Production, config.Staging} {
		t.Run(string(env), func(t *testing.T) {
			t.Parallel()
			production := env == config.Production
			google, apple := storestest.NewGoogle(t), storestest.NewAppleChain(t, storestest.Options{})
			a := newAPI(t, apiOptions{env: env, google: google, apple: apple, storeConfig: storeConfigFor(t, env, google, apple)})
			m, other := a.mobileRegister(nil), a.mobileRegister(nil)
			user, otherID := a.userID(m.email), a.userID(other.email)
			if admin := a.premiumAdmin(); production {
				a.paymentsOn(admin)
			} else {
				a.paymentsListed(admin, user, otherID)
			}
			token := as[string](t, a.entitlement(m)["storeAccountToken"], "store account token")
			start := time.Now().Add(-time.Minute)
			tester := storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", token, start, start.AddDate(0, 1, 0), true)
			tester["testPurchase"] = map[string]any{}
			google.SetSubscription(testBundleID, "gp-tester", tester)
			claims := map[string]string{"X-Test-Purchase": "true", "X-Lookly-Environment": "staging", "X-Sandbox": "1"}
			// A licence tester's purchase: refused in production, whose
			// accounts are not listed, taken on staging, whose are,
			// whatever the app claims.
			want, wantLedger := "422 PURCHASE_INVALID", nothing
			if !production {
				want, wantLedger = "200", googleTest
			}
			googleCall := func(body map[string]any, query string, headers map[string]string) string {
				t.Helper()
				return shortAnswer(a.do(call{path: "/api/v1/subscription/google" + query, contract: "/api/v1/subscription/google", mobile: true, bearer: m.accessToken, body: body, headers: headers}))
			}
			for _, flag := range []map[string]any{nil, {"testPurchase": true}, {"isTest": true}, {"is_test": true}, {"environment": "staging"}, {"sandbox": true}} {
				body := map[string]any{"productId": "premium", "purchaseToken": "gp-tester"}
				maps.Copy(body, flag)
				if got := googleCall(body, "", nil); got != want {
					t.Errorf("the body %v: %s, want %s", body, got, want)
				}
			}
			if got := googleCall(map[string]any{"productId": "premium", "purchaseToken": "gp-tester"}, "?isTest=true&testPurchase=1&environment=staging", claims); got != want {
				t.Errorf("flags in the headers and the query: %s, want %s", got, want)
			}
			wantRestore := "200 restored=0 skipped=1"
			if !production {
				wantRestore = "200 restored=1 skipped=0"
			}
			if got := restoreStatus(a.do(call{path: "/api/v1/subscription/restore", mobile: true, bearer: m.accessToken, headers: claims, body: map[string]any{
				"platform": "android", "isTest": true, "purchases": []any{map[string]any{"productId": "premium", "purchaseToken": "gp-tester", "isTest": true}},
			}})); got != wantRestore {
				t.Errorf("a restore with flags: %s, want %s", got, wantRestore)
			}
			if got := ledger(t, a, user); got != wantLedger {
				t.Errorf("the licence tester's purchase on %s: %s, want %s", env, got, wantLedger)
			}
			// A real purchase with the same claims is an ordinary purchase:
			// taken in production, refused on staging, which takes no real
			// money (owner decision, 2026-12-25). The ledger holds one grant
			// either way: the environment's own kind.
			google.SetSubscription(testBundleID, "gp-real", storestest.Subscription("SUBSCRIPTION_STATE_ACTIVE", "monthly", token, start, start.AddDate(0, 1, 0), true))
			want = "200"
			if !production {
				want = "422 PURCHASE_INVALID"
			}
			if got := googleCall(map[string]any{"productId": "premium", "purchaseToken": "gp-real", "isTest": true}, "?isTest=true", claims); got != want {
				t.Errorf("a real purchase with flags: %s, want %s", got, want)
			}
			// On staging the ledger is still the licence tester's restore of
			// the same purchase (one grant, no second event).
			wantLedger = googleTest
			if production {
				wantLedger = googleGrant
			}
			if got := ledger(t, a, user); got != wantLedger {
				t.Errorf("after the real purchase on %s: %s", env, got)
			}

			// The App Store: the environment is the signed transaction's.
			otherToken := as[string](t, a.entitlement(other)["storeAccountToken"], "other store account token")
			sandbox := storestest.Transaction(testBundleID, config.AppleSandbox, "uz.lookly.premium.monthly", "4000000001", otherToken, start, start.AddDate(0, 1, 0))
			appleCall := func(body map[string]any) string {
				t.Helper()
				return shortAnswer(a.do(call{path: "/api/v1/subscription/apple", mobile: true, bearer: other.accessToken, body: body, headers: claims}))
			}
			// The Sandbox transaction's payload edited to say Production,
			// its signature kept: no longer Apple's.
			parts := strings.Split(apple.Sign(t, sandbox), ".")
			edited := maps.Clone(sandbox)
			edited["environment"] = config.AppleProduction
			raw, err := json.Marshal(edited)
			if err != nil {
				t.Fatal(err)
			}
			if got := appleCall(map[string]any{"signedTransaction": parts[0] + "." + base64.RawURLEncoding.EncodeToString(raw) + "." + parts[2]}); got != "422 PURCHASE_INVALID" {
				t.Errorf("an edited transaction: %s", got)
			}
			if got := ledger(t, a, otherID); got != nothing {
				t.Errorf("after the edited transaction: %s", got)
			}
			want, wantLedger = "422 PURCHASE_INVALID", nothing
			if !production {
				want, wantLedger = "200", appleTest
			}
			for _, body := range []map[string]any{
				{"signedTransaction": apple.Sign(t, sandbox), "environment": config.AppleProduction},
				{"signedTransaction": apple.Sign(t, sandbox)},
			} {
				if got := appleCall(body); got != want {
					t.Errorf("a Sandbox transaction (body members %d): %s, want %s", len(body), got, want)
				}
			}
			if got := ledger(t, a, otherID); got != wantLedger {
				t.Errorf("the Sandbox transaction on %s: %s, want %s", env, got, wantLedger)
			}
		})
	}
}
