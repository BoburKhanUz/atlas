//go:build integration

package httpapi_test

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"net/url"
	"slices"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"lookly/internal/admin"
	"lookly/internal/config"
	"lookly/internal/payments"
	"lookly/internal/sealing"
)

// The payment ways connected in the admin panel, and PayX
// (docs/plan/PX-payment-keys.md), against a stand-in for PayX's API.

const (
	keysPath       = "/api/admin/v1/payments/keys/"
	payxPath       = "/api/v1/payments/payx"
	payxTestToken  = "payx-secret-sandbox-token"
	payxLiveToken  = "payx-secret-live-token"
	payxHookSecret = "payx-secret-of-the-webhook"
)

// fakePayX is a stand-in for backend.payx.uz: a sandbox project and a live
// one, their invoices, and what was asked.
type fakePayX struct {
	*httptest.Server
	mu       sync.Mutex
	status   int            // the answer instead of the right one
	noKind   bool           // invoices do not say whether they are tests
	payURL   string         // the page instead of the invoice's own
	invoices map[string]obj // by uuid
	order    []string       // the uuids, oldest first
	asked    []string       // the uuids asked about
}

type obj = map[string]any

func newFakePayX(t *testing.T) *fakePayX {
	f := &fakePayX{invoices: map[string]obj{}}
	f.Server = httptest.NewServer(f)
	t.Cleanup(f.Close)
	return f
}

func (f *fakePayX) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	f.mu.Lock()
	defer f.mu.Unlock()
	token := strings.TrimPrefix(r.Header.Get("Authorization"), "Bearer ")
	uuid, one := strings.CutPrefix(r.URL.Path, "/api/v1/invoice/")
	if one && r.Method == http.MethodGet && f.invoices[uuid]["payer_reference"] != "lookly-key-check" {
		f.asked = append(f.asked, uuid)
	}
	answer := func(status int, body any) {
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(status)
		json.NewEncoder(w).Encode(body)
	}
	switch {
	case f.status != 0:
		answer(f.status, obj{"message": "no"})
	case token != payxTestToken && token != payxLiveToken:
		answer(http.StatusUnauthorized, obj{"message": "Unauthenticated."})
	case r.Method == http.MethodPost && r.URL.Path == "/api/v1/invoice":
		var in obj
		json.NewDecoder(r.Body).Decode(&in)
		uuid := fmt.Sprintf("1f2e3d4c-0000-1111-2222-%012d", len(f.order)+1)
		f.invoices[uuid] = obj{
			"id": 1, "uuid": uuid, "amount": in["amount"], "status": "pending", "is_sandbox": token == payxTestToken,
			"payer_reference": in["payer_reference"], "description": in["description"], "paid_at": nil, "token": token, "sent": in,
		}
		if f.noKind {
			f.invoices[uuid]["is_sandbox"] = nil
		}
		f.order = append(f.order, uuid)
		out := obj{"uuid": uuid, "pay_url": "https://payx.uz/pay/" + uuid}
		if f.payURL != "" {
			out["pay_url"] = f.payURL
		}
		if token == payxTestToken {
			out["sandbox"] = true
		}
		answer(http.StatusCreated, out)
	case one && r.Method == http.MethodGet && f.invoices[uuid] != nil && f.invoices[uuid]["token"] == token:
		answer(http.StatusOK, obj{"data": f.invoices[uuid]})
	default:
		answer(http.StatusNotFound, obj{"message": "Not found"})
	}
}

// set changes what PayX says of an invoice.
func (f *fakePayX) set(uuid string, values obj) {
	f.mu.Lock()
	defer f.mu.Unlock()
	for k, v := range values {
		f.invoices[uuid][k] = v
	}
}

func (f *fakePayX) answering(status int) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.status = status
}

func (f *fakePayX) last() (uuid string, invoice obj) {
	f.mu.Lock()
	defer f.mu.Unlock()
	uuid = f.order[len(f.order)-1]
	return uuid, f.invoices[uuid]
}

func (f *fakePayX) count() (made, asked int) {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.order), len(f.asked)
}

// keysPanel is a server with no payment keys of its own, a signed-in Super
// Admin and the stand-in.
type keysPanel struct {
	*api
	payx       *fakePayX
	token, key string
}

func newKeysPanel(t *testing.T, o apiOptions) *keysPanel {
	t.Helper()
	p := &keysPanel{payx: newFakePayX(t)}
	o.payxAt = p.payx.URL
	if o.paymentKeys == nil {
		o.paymentKeys = &paymentKeysNone
	}
	p.api = newAPI(t, o)
	p.newAdmin(adminEmail, adminPassword)
	p.token, p.key = p.adminFirstSignIn(adminEmail, adminPassword)
	return p
}

func (p *keysPanel) code() string {
	p.t.Helper()
	p.adminLater(31 * time.Second)
	return authenticatorCode(p.t, p.key, p.adminNow())
}

func (p *keysPanel) put(provider string, body obj) answer {
	p.t.Helper()
	return p.do(call{method: http.MethodPut, path: keysPath + provider, body: body, cookies: adminCookies(p.token), headers: p.adminHeaders()})
}

func (p *keysPanel) disconnect(provider, code string) answer {
	p.t.Helper()
	return p.do(call{path: keysPath + "disconnect", body: obj{"provider": provider, "code": code}, cookies: adminCookies(p.token), headers: p.adminHeaders()})
}

func (p *keysPanel) connectPayX(token, secret string) {
	p.t.Helper()
	body := obj{"token": token, "code": p.code()}
	if secret != "" {
		body["webhookSecret"] = secret
	}
	p.is(p.put("payx", body), http.StatusOK, "")
}

func way(got answer, provider string) obj {
	return got.body["payments"].(map[string]any)["keys"].(map[string]any)[provider].(map[string]any)
}

// noSecrets: nothing the server logged, audited or keeps in the clear holds
// a key.
func (p *keysPanel) noSecrets() {
	p.t.Helper()
	places := map[string]string{"the logs": p.logs(), "the database": query[string](p.api, `SELECT coalesce(string_agg(k::text, ' '), '') FROM "PaymentKeys" k`)}
	for _, r := range p.adminAudit() {
		places["the audit log"] += r.target + r.details
	}
	for place, text := range places {
		for _, secret := range []string{"payx-secret", testClickSecret, testPaymeKey} {
			if strings.Contains(text, secret) {
				p.t.Errorf("%s hold a key", place)
			}
		}
	}
}

// payxSigned is PayX's call about an invoice, signed with secret at at.
func payxSigned(secret, body string, at time.Time) map[string]string {
	stamp := strconv.FormatInt(at.Unix(), 10)
	mac := hmac.New(sha256.New, []byte(secret))
	mac.Write([]byte(stamp + "." + body))
	return map[string]string{"X-PayX-Timestamp": stamp, "X-PayX-Signature": "sha256=" + hex.EncodeToString(mac.Sum(nil)), "Content-Type": "application/json"}
}

func payxEvent(uuid string) string {
	return `{"event":"payment.completed","invoice_uuid":"` + uuid + `","status":"paid","amount":49000,"payer_reference":"whatever"}`
}

func (p *keysPanel) hook(secret, uuid string) int {
	p.t.Helper()
	body := payxEvent(uuid)
	return p.rawPost(payxPath, []byte(body), payxSigned(secret, body, time.Now())).Code
}

// buy starts an order of a new user by PayX.
func (p *keysPanel) buy() (m mobileSession, web webSession, order, uuid string) {
	p.t.Helper()
	m = p.mobileRegister(nil)
	web = p.webOf(m)
	got := p.checkout(web, "monthly", "payx")
	p.is(got, http.StatusCreated, "")
	uuid, _ = p.payx.last()
	return m, web, got.body["order"].(map[string]any)["id"].(string), uuid
}

func (p *keysPanel) tier(m mobileSession, want string) {
	p.t.Helper()
	if e := p.entitlement(m); e["tier"] != want {
		p.t.Errorf("the tier is %v, want %s", e["tier"], want)
	}
}

// grants is how many Premium periods PayX gave.
func (p *keysPanel) grants() int {
	return query[int](p.api, `SELECT count(*)::int FROM "Subscription" WHERE source = 'payx' AND state = 'active'`)
}

// The keys connected in the panel are the ones used, at once, and until they
// are disconnected.
func TestThePaymentWaysAreConnectedInThePanel(t *testing.T) {
	t.Parallel()
	p := newKeysPanel(t, apiOptions{})
	p.paymentsOn(p.token)
	providers := func(want ...string) {
		t.Helper()
		got := p.do(call{method: http.MethodGet, path: "/api/v1/billing/plans"})
		sameStrings(t, "the ways", got.body["providers"], want...)
	}
	providers()
	web := p.webOf(p.mobileRegister(nil))
	p.is(p.checkout(web, "monthly", "click"), http.StatusServiceUnavailable, "PAYMENT_UNAVAILABLE")

	got := p.put("click", obj{"serviceId": " 11111 ", "merchantId": "22222", "secretKey": testClickSecret, "code": p.code()})
	p.is(got, http.StatusOK, "")
	if w := way(got, "click"); w["source"] != "panel" || w["ready"] != true || w["test"] != false || w["connectedAt"] == nil {
		t.Errorf("Click connected: %v", w)
	}
	if w := way(got, "payme"); w["source"] != "none" || w["ready"] != false {
		t.Errorf("Payme not connected: %v", w)
	}
	providers("click")
	click := p.checkout(web, "monthly", "click")
	p.is(click, http.StatusCreated, "")
	if link := click.text("paymentUrl"); !strings.Contains(link, "service_id=11111") || !strings.Contains(link, "merchant_id=22222") {
		t.Errorf("Click's link %s", link)
	}
	order := click.body["order"].(map[string]any)["id"].(string)
	clickError(t, p.click(clickPrepare, clickForm("0", "7001", order, "", "49000.00", "0", "another-secret")), -1)
	clickError(t, p.click(clickPrepare, clickForm("0", "7001", order, "", "49000.00", "0", testClickSecret)), 0)

	got = p.put("payme", obj{"merchantId": testPaymeMerchant, "key": testPaymeKey, "code": p.code()})
	p.is(got, http.StatusOK, "")
	if w := way(got, "payme"); w["source"] != "panel" || w["ready"] != true || w["test"] != true {
		t.Errorf("Payme connected with the test checkout: %v", w)
	}
	providers("click", "payme")
	paymeCode(t, p.payme(paymeAuth("another-key"), "CheckTransaction", map[string]any{"id": "x"}), -32504)
	paymeCode(t, p.payme(paymeAuth(testPaymeKey), "CheckTransaction", map[string]any{"id": "x"}), -31003)

	p.connectPayX(payxTestToken, "")
	providers("click", "payme", "payx")
	if w := way(p.adminPayments(p.token), "payx"); w["source"] != "panel" || w["ready"] != true || w["test"] != true {
		t.Errorf("PayX connected: %v", w)
	}
	rows := p.adminAudit()
	if r := rows[len(rows)-1]; r.action != admin.ActionPaymentWayConnected || r.target != "PayX" || r.details != `{"test": true}` {
		t.Errorf("the audit entry: %+v", r)
	}

	// The panel's own list shows it, in the contract's words.
	p.is(p.adminAuditPage(p.token, url.Values{"action": {admin.ActionPaymentWayConnected}}), http.StatusOK, "")

	got = p.disconnect("click", p.code())
	p.is(got, http.StatusOK, "")
	if w := way(got, "click"); w["source"] != "none" || w["connectedAt"] != nil {
		t.Errorf("Click disconnected: %v", w)
	}
	providers("payme", "payx")
	clickError(t, p.click(clickPrepare, clickForm("0", "7002", order, "", "49000.00", "0", testClickSecret)), -8)
	wantError(t, p.disconnect("click", p.code()), http.StatusConflict, "CONFLICT", admin.MsgWayNotConnected.String())
	p.noSecrets()
}

// The panel's keys stand in front of the server's own, which come back when
// they are disconnected; keys that cannot be opened never fall back.
func TestThePanelsKeysStandInFrontOfTheServers(t *testing.T) {
	t.Parallel()
	keys := defaultPaymentKeys()
	p := newKeysPanel(t, apiOptions{paymentKeys: &keys})
	p.paymentsOn(p.token)
	p.is(p.put("click", obj{"serviceId": "33333", "merchantId": "44444", "secretKey": "payx-secret-other", "code": p.code()}), http.StatusOK, "")
	link := func() string {
		got := p.checkout(p.webOf(p.mobileRegister(nil)), "monthly", "click")
		return got.text("paymentUrl")
	}
	if got := link(); !strings.Contains(got, "service_id=33333") {
		t.Errorf("with the panel's keys: %s", got)
	}
	// Another way's sealed keys do not open as Click's.
	p.is(p.put("payme", obj{"merchantId": testPaymeMerchant, "key": testPaymeKey, "code": p.code()}), http.StatusOK, "")
	p.exec(`UPDATE "PaymentKeys" SET keys = (SELECT keys FROM "PaymentKeys" WHERE provider = 'payme') WHERE provider = 'click'`)
	if w := way(p.adminPayments(p.token), "click"); w["source"] != "panel" || w["ready"] != false {
		t.Errorf("keys that cannot be opened: %v", w)
	}
	p.is(p.checkout(p.webOf(p.mobileRegister(nil)), "monthly", "click"), http.StatusServiceUnavailable, "PAYMENT_UNAVAILABLE")
	p.is(p.disconnect("click", p.code()), http.StatusOK, "")
	if got := link(); !strings.Contains(got, "service_id="+testClickServiceID) {
		t.Errorf("the server's own again: %s", got)
	}
}

func TestThePaymentKeysAreNotChangedWhenAnythingIsWrong(t *testing.T) {
	t.Parallel()
	p := newKeysPanel(t, apiOptions{})
	code := p.code()
	before := len(p.adminAudit())
	click := func(change obj) obj {
		out := obj{"serviceId": "11111", "merchantId": "22222", "secretKey": testClickSecret, "code": code}
		for k, v := range change {
			out[k] = v
		}
		return out
	}
	for name, c := range map[string]struct {
		provider string
		body     obj
		path     string
	}{
		"a Click id with letters":    {"click", click(obj{"serviceId": "11a"}), "serviceId"},
		"no Click merchant":          {"click", click(obj{"merchantId": nil}), "merchantId"},
		"a secret with a gap":        {"click", click(obj{"secretKey": "two words"}), "secretKey"},
		"an empty secret":            {"click", click(obj{"secretKey": "  "}), "secretKey"},
		"a secret cut short":         {"click", click(obj{"secretKey": "1234567"}), "secretKey"},
		"a secret far too long":      {"click", click(obj{"secretKey": strings.Repeat("k", 513)}), "secretKey"},
		"a wrong code":               {"click", click(obj{"code": otherCode(code)}), "code"},
		"a Payme id that is not one": {"payme", obj{"merchantId": "m;a=1", "key": testPaymeKey, "code": code}, "merchantId"},
		"no Payme key":               {"payme", obj{"merchantId": testPaymeMerchant, "code": code}, "key"},
		"no PayX token":              {"payx", obj{"code": code}, "token"},
		"a wrong PayX token":         {"payx", obj{"token": "payx-secret-unknown", "code": code}, "token"},
		"a webhook secret, a number": {"payx", obj{"token": payxTestToken, "webhookSecret": 5, "code": code}, "webhookSecret"},
		"no code":                    {"payx", obj{"token": payxTestToken}, "code"},
	} {
		got := p.put(c.provider, c.body)
		if got.status != http.StatusBadRequest || got.body["code"] != "VALIDATION_ERROR" || !slices.Equal(detailPaths(got), []string{c.path}) {
			t.Errorf("%s: %d %s", name, got.status, got.raw)
		}
	}
	p.is(p.disconnect("uzcard", code), http.StatusBadRequest, "VALIDATION_ERROR")
	p.payx.answering(http.StatusBadGateway)
	wantError(t, p.put("payx", obj{"token": payxTestToken, "code": code}), http.StatusServiceUnavailable, "PAYMENT_UNAVAILABLE", admin.MsgPayXSilent.String())
	p.payx.answering(http.StatusUnprocessableEntity)
	wantError(t, p.put("payx", obj{"token": payxTestToken, "code": code}), http.StatusServiceUnavailable, "PAYMENT_UNAVAILABLE", admin.MsgPayXTerms.String())
	// With a wrong code PayX is not called at all.
	p.payx.answering(0)
	wantError(t, p.put("payx", obj{"token": payxTestToken, "code": otherCode(code)}), http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgWrongCode.String())
	if made, _ := p.payx.count(); made != 0 {
		t.Errorf("PayX made %d invoices", made)
	}
	if query[int](p.api, `SELECT count(*)::int FROM "PaymentKeys"`) != 0 || len(p.adminAudit()) != before {
		t.Fatal("something was changed")
	}
	// None of it used the code; it works once.
	p.is(p.put("click", click(nil)), http.StatusOK, "")
	wantError(t, p.disconnect("click", code), http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgWrongCode.String())
	p.noSecrets()
}

func TestOnlyASuperAdminChangesThePaymentKeysAndNotWithoutLimit(t *testing.T) {
	t.Parallel()
	p := newKeysPanel(t, apiOptions{})
	p.newAdminWithRole("helper@lookly.uz")
	super := p.token
	p.token, _ = p.adminFirstSignIn("helper@lookly.uz", adminPassword)
	p.is(p.put("click", obj{"serviceId": "1", "merchantId": "2", "secretKey": "s", "code": "123456"}), http.StatusForbidden, "FORBIDDEN")
	p.is(p.put("payme", obj{"merchantId": testPaymeMerchant, "key": "s", "code": "123456"}), http.StatusForbidden, "FORBIDDEN")
	p.is(p.put("payx", obj{"token": "s", "code": "123456"}), http.StatusForbidden, "FORBIDDEN")
	p.is(p.disconnect("click", "123456"), http.StatusForbidden, "FORBIDDEN")
	p.is(p.adminPayments(p.token), http.StatusOK, "") // every admin sees how they stand

	p.token = super
	code := p.code()
	for i := range admin.PaymentKeysPerAdmin.Limit {
		if got := p.disconnect("click", otherCode(code)); got.status != http.StatusBadRequest {
			t.Fatalf("attempt %d: %d %s", i+1, got.status, got.raw)
		}
	}
	p.is(p.put("payx", obj{"token": payxTestToken, "code": code}), http.StatusTooManyRequests, "RATE_LIMITED")
	if made, _ := p.payx.count(); made != 0 {
		t.Errorf("PayX was asked %d times past the limit", made)
	}
}

// A test server takes test payments only, production real ones only.
func TestAServerTakesOnlyItsOwnKindOfPayments(t *testing.T) {
	t.Parallel()
	staging := newKeysPanel(t, apiOptions{env: config.Staging})
	if w := way(staging.adminPayments(staging.token), "click"); w["connectable"] != false {
		t.Errorf("Click on a test server: %v", w)
	}
	wantError(t, staging.put("click", obj{"serviceId": "11111", "merchantId": "22222", "secretKey": testClickSecret, "code": staging.code()}), http.StatusConflict, "CONFLICT", admin.MsgClickStaging.String())
	wantError(t, staging.put("payx", obj{"token": payxLiveToken, "code": staging.code()}), http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgPayXLive.String())
	staging.connectPayX(payxTestToken, "")

	production := newKeysPanel(t, apiOptions{env: config.Production})
	wantError(t, production.put("payx", obj{"token": payxTestToken, "code": production.code()}), http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgPayXTest.String())
	production.payx.noKind = true // neither kind is guessed
	wantError(t, production.put("payx", obj{"token": payxLiveToken, "code": production.code()}), http.StatusServiceUnavailable, "PAYMENT_UNAVAILABLE", admin.MsgPayXSilent.String())
	if !strings.Contains(production.logs(), "does not say whether the invoice is a test") {
		t.Error("why the key was not taken is not in the log")
	}
	production.payx.noKind = false
	production.connectPayX(payxLiveToken, "")
	if w := way(production.adminPayments(production.token), "payx"); w["ready"] != true || w["test"] != false {
		t.Errorf("PayX in production: %v", w)
	}

	// Keys that came with a copy of another server's database are not used.
	moved := payments.New(payments.Config{
		Pool: production.pool, Server: paymentKeysNone, Seals: production.paymentSeals, Money: payments.MoneyOf(config.Staging),
		PayXOrigin: production.payx.URL, Billing: production.subs, Log: slog.New(slog.DiscardHandler),
	})
	if ways, err := moved.Ways(context.Background()); err != nil || ways[payments.PayX].Ready || ways[payments.PayX].From != payments.FromPanel {
		t.Errorf("production's PayX keys on a test server: %+v, %v", ways[payments.PayX], err)
	}
}

// The whole way: an invoice for the order, PayX's signed call, Premium once.
func TestPayXPaysAnOrderOnce(t *testing.T) {
	t.Parallel()
	p := newKeysPanel(t, apiOptions{})
	p.paymentsOn(p.token)
	p.connectPayX(payxTestToken, payxHookSecret)
	m, web, order, uuid := p.buy()
	_, invoice := p.payx.last()
	if sent := compactJSON(t, invoice["sent"]); sent != `{"amount":49000,"description":"Lookly Premium: 1 oy","payer_reference":"`+order+`"}` {
		t.Errorf("the invoice asked for: %s", sent)
	}
	if got := p.order(web, order).body["order"].(map[string]any); got["state"] != "pending" || got["provider"] != "payx" {
		t.Errorf("before the payment: %v", got)
	}

	// A call before the money: nothing is given, and PayX calls again.
	if status := p.hook(payxHookSecret, uuid); status != http.StatusServiceUnavailable {
		t.Errorf("a call about an unpaid invoice: %d", status)
	}
	p.tier(m, "free")

	p.payx.set(uuid, obj{"status": "paid"})
	var calls sync.WaitGroup
	for range 4 {
		calls.Go(func() {
			if status := p.hook(payxHookSecret, uuid); status != http.StatusOK {
				t.Errorf("the paid call: %d", status)
			}
		})
	}
	calls.Wait()
	if status := p.hook(payxHookSecret, uuid); status != http.StatusOK || p.grants() != 1 {
		t.Errorf("a repeated call: %d, %d grants", status, p.grants())
	}
	p.tier(m, "premium")
	got := p.order(web, order).body["order"].(map[string]any)
	if got["state"] != "paid" {
		t.Errorf("after the payment: %v", got)
	}
	endsNear(t, "Premium ends", got["premiumEndsAt"], time.Now().AddDate(0, 1, 0))
	// The app is told of a website payment, never of its way.
	if e := p.entitlement(m); e["source"] != "website" {
		t.Errorf("the app is told %v", e["source"])
	}
	// The admin sees it, and can take it back.
	list := p.do(call{method: http.MethodGet, path: "/api/admin/v1/subscriptions?source=payx", contract: "/api/admin/v1/subscriptions", cookies: adminCookies(p.token), headers: p.adminHeaders()})
	p.is(list, http.StatusOK, "")
	if !strings.Contains(string(list.raw), `"source":"payx"`) {
		t.Errorf("the admin's list: %s", list.raw)
	}
	p.is(p.do(call{path: "/api/admin/v1/users/" + p.userID(m.email) + "/subscription/end", contract: "/api/admin/v1/users/{id}/subscription/end", cookies: adminCookies(p.token), headers: p.adminHeaders(), body: obj{"reason": "PayX qaytardi"}}), http.StatusOK, "")
	p.tier(m, "free")
	p.noSecrets()
}

func TestAPayXCallIsRefusedUnlessPayXSignedIt(t *testing.T) {
	t.Parallel()
	p := newKeysPanel(t, apiOptions{})
	p.paymentsOn(p.token)
	now, body := time.Now(), payxEvent("1f2e3d4c-0000-1111-2222-000000000001")
	post := func(body string, headers map[string]string) int {
		t.Helper()
		return p.rawPost(payxPath, []byte(body), headers).Code
	}
	// Not connected: an empty secret signs nothing.
	if got := post(body, payxSigned("", body, now)); got != http.StatusUnauthorized {
		t.Errorf("not connected: %d", got)
	}
	p.connectPayX(payxTestToken, payxHookSecret)
	m, _, _, uuid := p.buy()
	p.payx.set(uuid, obj{"status": "paid"})
	body = payxEvent(uuid)
	good := payxSigned(payxHookSecret, body, now)
	for name, c := range map[string]struct {
		body    string
		headers map[string]string
		want    int
	}{
		"no signature":           {body, map[string]string{}, http.StatusUnauthorized},
		"another secret":         {body, payxSigned("another", body, now), http.StatusUnauthorized},
		"the token, not secret":  {body, payxSigned(payxTestToken, body, now), http.StatusUnauthorized},
		"another body":           {body + " ", good, http.StatusUnauthorized},
		"too old":                {body, payxSigned(payxHookSecret, body, now.Add(-6*time.Minute)), http.StatusUnauthorized},
		"from the future":        {body, payxSigned(payxHookSecret, body, now.Add(6*time.Minute)), http.StatusUnauthorized},
		"no sha256= in front":    {body, map[string]string{"X-PayX-Timestamp": good["X-PayX-Timestamp"], "X-PayX-Signature": good["X-PayX-Signature"][7:]}, http.StatusUnauthorized},
		"signed, not JSON":       {"x", payxSigned(payxHookSecret, "x", now), http.StatusBadRequest},
		"signed, a path as uuid": {payxEvent("../user"), payxSigned(payxHookSecret, payxEvent("../user"), now), http.StatusBadRequest},
		"another event":          {strings.Replace(body, "payment.completed", "payment.other", 1), payxSigned(payxHookSecret, strings.Replace(body, "payment.completed", "payment.other", 1), now), http.StatusOK},
		"an invoice not ours":    {payxEvent("1f2e3d4c-0000-1111-2222-999999999999"), payxSigned(payxHookSecret, payxEvent("1f2e3d4c-0000-1111-2222-999999999999"), now), http.StatusOK},
	} {
		if got := post(c.body, c.headers); got != c.want {
			t.Errorf("%s: %d, want %d", name, got, c.want)
		}
	}
	if !strings.Contains(p.logs(), "1f2e3d4c-0000-1111-2222-999999999999") {
		t.Error("money for an unknown invoice left no trace")
	}
	p.tier(m, "free")
	if _, asked := p.payx.count(); asked != 0 {
		t.Errorf("PayX was asked %d times about refused calls", asked)
	}
	if got := post(body, good); got != http.StatusOK {
		t.Errorf("the right call: %d", got)
	}
	p.tier(m, "premium")

	// Without a webhook secret the token signs.
	p.connectPayX(payxTestToken, "")
	other, _, _, uuid := p.buy()
	p.payx.set(uuid, obj{"status": "paid"})
	if got := p.hook(payxTestToken, uuid); got != http.StatusOK {
		t.Errorf("signed with the token: %d", got)
	}
	p.tier(other, "premium")
}

// Only what PayX itself says of the invoice pays the order, and only when it
// is the order's own sum, reference and kind of money.
func TestAPayXInvoicePaidOtherwiseGivesNothing(t *testing.T) {
	t.Parallel()
	p := newKeysPanel(t, apiOptions{env: config.Staging})
	p.paymentsListed(p.token)
	p.connectPayX(payxTestToken, payxHookSecret)
	for name, says := range map[string]obj{
		"less money":         {"status": "paid", "amount": 1000},
		"a part of a so‘m":   {"status": "paid", "amount": 48999.999},
		"another order":      {"status": "paid", "payer_reference": "corder"},
		"another invoice":    {"status": "paid", "uuid": "1f2e3d4c-0000-1111-2222-888888888888"},
		"real money":         {"status": "paid", "is_sandbox": false},
		"cancelled":          {"status": "cancelled"},
		"a word of its own":  {"status": "PAID"},
		"nothing of a state": {"status": nil},
		"nothing of a kind":  {"status": "paid", "is_sandbox": nil},
	} {
		m := p.mobileRegister(nil)
		p.testAccounts(p.token, p.userID(m.email))
		p.is(p.checkout(p.webOf(m), "monthly", "payx"), http.StatusCreated, "")
		uuid, _ := p.payx.last()
		p.payx.set(uuid, says)
		if status := p.hook(payxHookSecret, uuid); status != http.StatusServiceUnavailable {
			t.Errorf("%s: %d", name, status)
		}
	}
	if n := p.grants(); n != 0 {
		t.Errorf("%d grants", n)
	}
}

// A call that never comes loses no payment: the buyer's page asks, at most
// once in ten seconds, and so does the worker.
func TestAPayXPaymentIsFoundWithoutItsCall(t *testing.T) {
	t.Parallel()
	p := newKeysPanel(t, apiOptions{})
	p.paymentsOn(p.token)
	p.connectPayX(payxTestToken, payxHookSecret)

	m, web, order, uuid := p.buy()
	for range 3 {
		p.is(p.order(web, order), http.StatusOK, "")
	}
	if _, asked := p.payx.count(); asked != 1 {
		t.Errorf("PayX was asked %d times in ten seconds, want once", asked)
	}
	earlier := func(uuid string, seconds int) {
		t.Helper()
		p.exec(`UPDATE "PaymentTransaction" SET "createTime" = "createTime" - $2::bigint, "checkTime" = "checkTime" - $2::bigint WHERE "externalId" = $1`, uuid, seconds*1000)
	}
	earlier(uuid, 11)
	// PayX does not answer: the page is served as it stands.
	p.payx.answering(http.StatusBadGateway)
	p.is(p.order(web, order), http.StatusOK, "")
	p.payx.answering(0)
	p.payx.set(uuid, obj{"status": "paid"})
	earlier(uuid, 11)
	if got := p.order(web, order).body["order"].(map[string]any); got["state"] != "paid" {
		t.Errorf("the page after the payment: %v", got)
	}
	p.tier(m, "premium")

	// The worker: an unknown invoice in front does not stop it, and it does
	// not ask before it is time.
	_, _, _, gone := p.buy()
	p.payx.set(gone, obj{"token": "another project's"})
	late, _, _, uuid := p.buy()
	p.payx.set(uuid, obj{"status": "paid"})
	run := func() {
		t.Helper()
		if err := p.payments.CheckPayX(context.Background()); err != nil {
			t.Fatal(err)
		}
	}
	run()
	p.tier(late, "free")
	earlier(gone, 70)
	earlier(uuid, 61)
	// Paid although payments were turned off, and the order ran out.
	p.audience(p.token, "off")
	p.exec(`UPDATE "PaymentOrder" SET "expiresAt" = now() - interval '1 hour' WHERE state = 'pending'`)
	run()
	p.tier(late, "premium")
	_, before := p.payx.count()
	run()
	if _, asked := p.payx.count(); asked != before {
		t.Error("the worker asked again at once")
	}
	// PayX silent: the run gives up after three, and is no failure of the worker.
	p.audience(p.token, "everyone")
	for range 4 {
		_, _, _, uuid := p.buy()
		earlier(uuid, 61)
	}
	p.payx.answering(http.StatusBadGateway)
	_, before = p.payx.count()
	run()
	if _, asked := p.payx.count(); asked != before+3 || !strings.Contains(p.logs(), "no answer about an invoice") {
		t.Errorf("PayX silent: asked %d times", asked-before)
	}
	// A key PayX refuses stays refused: the run fails at once, which the system status shows.
	p.payx.answering(0)
	_, _, _, refused := p.buy()
	earlier(refused, 61)
	p.payx.answering(http.StatusUnauthorized)
	_, before = p.payx.count()
	if err := p.payments.CheckPayX(context.Background()); !errors.Is(err, payments.ErrPayXKey) {
		t.Errorf("a refused key: %v", err)
	}
	if _, asked := p.payx.count(); asked != before+1 {
		t.Errorf("a refused key was tried %d times", asked-before)
	}
	p.payx.answering(0)
	run()
	// After three days nobody asks any more.
	earlier(gone, 3*86400)
	_, before = p.payx.count()
	run()
	if _, asked := p.payx.count(); asked != before {
		t.Error("the worker asked about an invoice of four days ago")
	}
	// The buyer's page still does: one paid late is found by it.
	late, web, order, uuid = p.buy()
	earlier(uuid, 4*86400)
	p.payx.set(uuid, obj{"status": "paid"})
	if got := p.order(web, order).body["order"].(map[string]any); got["state"] != "paid" {
		t.Errorf("paid on the fourth day: %v", got)
	}
	p.tier(late, "premium")
}

// When the session encryption key is changed in stages, the keys are sealed
// again with the new one, and the old one can go.
func TestThePaymentKeysOutliveTheSessionKey(t *testing.T) {
	t.Parallel()
	p := newKeysPanel(t, apiOptions{})
	old, next := sealing.Keys{Active: bytes.Repeat([]byte{1}, 32)}, sealing.Keys{Active: bytes.Repeat([]byte{2}, 32)}
	staged := sealing.Keys{Active: next.Active, DecryptOnly: [][]byte{old.Active}}
	for provider, keys := range map[string]any{
		payments.Click: payments.ClickKeys{ServiceID: "1", MerchantID: "2", SecretKey: testClickSecret},
		payments.Payme: payments.PaymeKeys{MerchantID: testPaymeMerchant, Key: testPaymeKey},
		payments.PayX:  payments.PayXKeys{Token: payxTestToken, Test: true},
	} {
		sealed, err := payments.NewSeals(old).Seal(provider, keys)
		if err != nil {
			t.Fatal(err)
		}
		p.exec(`INSERT INTO "PaymentKeys" (provider, keys) VALUES ($1, $2)`, provider, sealed)
	}
	ready := func(keys sealing.Keys) []string {
		t.Helper()
		got, err := payments.New(payments.Config{
			Pool: p.pool, Server: paymentKeysNone, Seals: payments.NewSeals(keys), Money: payments.Money{Real: true, Test: true},
			PayXOrigin: p.payx.URL, Billing: p.subs, Log: slog.New(slog.DiscardHandler),
		}).Providers(context.Background())
		if err != nil {
			t.Fatal(err)
		}
		return got
	}
	if got := ready(next); len(got) != 0 {
		t.Fatalf("opened without the key they are sealed with: %v", got)
	}
	if got := ready(staged); !slices.Equal(got, payments.All) {
		t.Fatalf("while both keys are there: %v", got)
	}
	if got := ready(next); !slices.Equal(got, payments.All) {
		t.Errorf("once the old key is gone: %v", got)
	}
}

func TestAnOrderWithoutAPayXInvoiceIsNotStarted(t *testing.T) {
	t.Parallel()
	p := newKeysPanel(t, apiOptions{})
	p.paymentsOn(p.token)
	p.connectPayX(payxTestToken, "")
	web := p.webOf(p.mobileRegister(nil))
	p.payx.answering(http.StatusTooManyRequests)
	p.is(p.checkout(web, "monthly", "payx"), http.StatusServiceUnavailable, "PAYMENT_UNAVAILABLE")
	p.payx.answering(0)
	for _, page := range []string{"https://payx.uz.example.com/pay/1", "http://payx.uz/pay/1", "https://a@payx.uz/pay/1", "javascript:alert(1)"} {
		p.payx.payURL = page
		p.is(p.checkout(web, "monthly", "payx"), http.StatusServiceUnavailable, "PAYMENT_UNAVAILABLE")
	}
	if n := query[int](p.api, `SELECT count(*)::int FROM "PaymentTransaction"`); n != 0 {
		t.Errorf("%d invoices recorded", n)
	}
}
