//go:build integration

package httpapi_test

import (
	"bytes"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"slices"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"lookly/internal/accounts"
	"lookly/internal/admin"
	"lookly/internal/config"
	"lookly/internal/sealing"
	"lookly/internal/sms"
)

// The SMS gateway connected in the admin panel (docs/plan/SP-sms-panel.md),
// against a stand-in for it.

const (
	adminSmsPath  = "/api/admin/v1/sms"
	smsPanelKey   = "sk_first_secret_key_of_the_test_gateway"
	smsPanelKey2  = "sk_second_secret_key_of_the_test_gateway"
	smsTestNumber = "+998901112233"
)

// fakeGateway is a stand-in for sms.onlinegroup.uz: it takes two keys and
// keeps what was sent with which.
type fakeGateway struct {
	*httptest.Server
	mu     sync.Mutex
	status int // the answer instead of 201
	sent   []map[string]any
}

func newFakeGateway(t *testing.T) *fakeGateway {
	f := &fakeGateway{}
	f.Server = httptest.NewServer(f)
	t.Cleanup(f.Close)
	return f
}

func (f *fakeGateway) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	f.mu.Lock()
	defer f.mu.Unlock()
	key := r.Header.Get("X-API-Key")
	switch {
	case key != smsPanelKey && key != smsPanelKey2:
		w.WriteHeader(http.StatusUnauthorized)
		return
	case f.status != 0:
		w.WriteHeader(f.status)
		return
	}
	var message map[string]any
	json.NewDecoder(r.Body).Decode(&message)
	message["key"] = key
	f.sent = append(f.sent, message)
	w.WriteHeader(http.StatusCreated)
	io.WriteString(w, `{"id":"m1"}`)
}

func (f *fakeGateway) answering(status int) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.status = status
}

func (f *fakeGateway) messages() []map[string]any {
	f.mu.Lock()
	defer f.mu.Unlock()
	return slices.Clone(f.sent)
}

// smsPanel is a server with a signed-in Super Admin and the stand-in.
type smsPanel struct {
	*api
	gateway    *fakeGateway
	token, key string
}

func newSMSPanel(t *testing.T, server ...config.SMS) *smsPanel {
	t.Helper()
	gateway := newFakeGateway(t)
	o := apiOptions{smsGatewayAt: gateway.URL}
	if len(server) > 0 {
		o.smsServer = server[0]
	}
	p := &smsPanel{api: newAPI(t, o), gateway: gateway}
	p.newAdmin(adminEmail, adminPassword)
	p.token, p.key = p.adminFirstSignIn(adminEmail, adminPassword)
	return p
}

func (p *smsPanel) code() string {
	p.t.Helper()
	p.adminLater(31 * time.Second)
	return authenticatorCode(p.t, p.key, p.adminNow())
}

func (p *smsPanel) ask(method, path string, body any) answer {
	p.t.Helper()
	return p.do(call{method: method, path: adminSmsPath + path, body: body, cookies: adminCookies(p.token), headers: p.adminHeaders()})
}

func (p *smsPanel) connected(key string, perDay int) {
	p.t.Helper()
	p.is(p.ask(http.MethodPut, "", map[string]any{"key": key, "perDay": perDay, "code": p.code()}), http.StatusOK, "")
}

func (p *smsPanel) test(phone string) answer {
	p.t.Helper()
	return p.ask(http.MethodPost, "/test-message", map[string]any{"phone": phone})
}

func (p *smsPanel) offered() bool {
	p.t.Helper()
	got := p.do(call{method: http.MethodGet, path: "/api/v1/app/version"})
	features, _ := got.body["features"].(map[string]any)
	return features["smsSignIn"] == true
}

// noSecrets: nothing the server logged, audited or keeps in the clear holds
// a key.
func (p *smsPanel) noSecrets() {
	p.t.Helper()
	places := map[string]string{"the logs": p.logs(), "the database": query[string](p.api, `SELECT coalesce(string_agg(g::text, ' '), '') FROM "SmsGateway" g`)}
	for _, r := range p.adminAudit() {
		places["the audit log"] += r.target + r.details
	}
	for place, text := range places {
		if strings.Contains(text, "secret_key_of_the_test_gateway") {
			p.t.Errorf("%s hold the gateway's key", place)
		}
	}
}

// The whole way: connected in the panel, switched on, a user signs in with
// the code the gateway got, and disconnected again.
func TestSigningInThroughTheGatewayConnectedInThePanel(t *testing.T) {
	t.Parallel()
	p := newSMSPanel(t)
	got := p.ask(http.MethodGet, "", nil)
	p.is(got, http.StatusOK, "")
	if s := string(bytes.TrimSpace(got.raw)); s != `{"connectedAt":null,"perDay":null,"ready":false,"source":"none"}` {
		t.Fatalf("before: %s", s)
	}
	p.switchSMS(true)
	if p.offered() {
		t.Error("offered while nothing sends SMS")
	}
	wantError(t, p.askCode(smsTestNumber), http.StatusServiceUnavailable, "FEATURE_DISABLED", "")

	p.switchSMS(false)
	got = p.ask(http.MethodPut, "", map[string]any{"key": " " + smsPanelKey + " ", "perDay": 50, "code": p.code()})
	p.is(got, http.StatusOK, "")
	if got.body["source"] != "panel" || got.body["ready"] != true || got.body["perDay"] != float64(50) || got.body["connectedAt"] == nil {
		t.Errorf("connected: %s", got.raw)
	}
	if again := p.ask(http.MethodGet, "", nil); !bytes.Equal(again.raw, got.raw) {
		t.Errorf("the state after: %s, want %s", again.raw, got.raw)
	}
	rows := p.adminAudit()
	if r := rows[len(rows)-1]; r.action != admin.ActionSMSConnected || r.target != "sms.onlinegroup.uz" || r.adminEmail != adminEmail || r.details != `{"perDay": 50}` {
		t.Errorf("the audit entry: %+v", r)
	}
	// The log is served with it (the answer is checked against the contract).
	p.is(p.adminAuditPage(p.token, url.Values{"action": {admin.ActionSMSConnected}}), http.StatusOK, "")

	// Connecting alone lets nobody in: the switch is the owner's.
	if p.offered() {
		t.Error("offered while the switch is off")
	}
	p.switchSMS(true)
	if !p.offered() {
		t.Error("not offered though connected and switched on")
	}
	p.is(p.askCode(smsTestNumber), http.StatusOK, "")
	sent := p.gateway.messages()
	if len(sent) != 1 || sent[0]["phone"] != smsTestNumber || sent[0]["key"] != smsPanelKey {
		t.Fatalf("the gateway got %v", sent)
	}
	code := sixDigits.FindString(sent[0]["text"].(string))
	p.is(p.verifyCode(smsTestNumber, code, true), http.StatusCreated, "")

	// A new key is used from the next message on.
	p.connected(smsPanelKey2, 50)
	p.is(p.askCode("+998901112234"), http.StatusOK, "")
	if sent = p.gateway.messages(); len(sent) != 2 || sent[1]["key"] != smsPanelKey2 {
		t.Errorf("with the new key: %v", sent)
	}

	got = p.ask(http.MethodPost, "/disconnect", map[string]any{"code": p.code()})
	p.is(got, http.StatusOK, "")
	if got.body["source"] != "none" || query[int](p.api, `SELECT count(*)::int FROM "SmsGateway"`) != 0 || p.offered() {
		t.Errorf("disconnected: %s, offered %v", got.raw, p.offered())
	}
	wantError(t, p.askCode("+998901112235"), http.StatusServiceUnavailable, "FEATURE_DISABLED", "")
	wantError(t, p.ask(http.MethodPost, "/disconnect", map[string]any{"code": p.code()}), http.StatusConflict, "CONFLICT", admin.MsgSMSNotConnected.String())
	p.noSecrets()
}

func TestTheGatewayIsNotChangedWhenAnythingIsWrong(t *testing.T) {
	t.Parallel()
	p := newSMSPanel(t)
	code := p.code()
	before := len(p.adminAudit())
	for name, c := range map[string]struct {
		body map[string]any
		path string
	}{
		"an empty key":           {map[string]any{"key": " ", "perDay": 50, "code": code}, "key"},
		"another service's key":  {map[string]any{"key": "pk_secret_key_of_the_test_gateway", "perDay": 50, "code": code}, "key"},
		"a key with a gap":       {map[string]any{"key": "sk_secret key", "perDay": 50, "code": code}, "key"},
		"a key that is a number": {map[string]any{"key": 5, "perDay": 50, "code": code}, "key"},
		"no limit":               {map[string]any{"key": smsPanelKey, "code": code}, "perDay"},
		"a limit of 0":           {map[string]any{"key": smsPanelKey, "perDay": 0, "code": code}, "perDay"},
		"a limit too large":      {map[string]any{"key": smsPanelKey, "perDay": 1_000_001, "code": code}, "perDay"},
		"half an SMS":            {map[string]any{"key": smsPanelKey, "perDay": 1.5, "code": code}, "perDay"},
		"no code":                {map[string]any{"key": smsPanelKey, "perDay": 50}, "code"},
		"a wrong code":           {map[string]any{"key": smsPanelKey, "perDay": 50, "code": otherCode(code)}, "code"},
	} {
		got := p.ask(http.MethodPut, "", c.body)
		if got.status != http.StatusBadRequest || got.body["code"] != "VALIDATION_ERROR" || !slices.Equal(detailPaths(got), []string{c.path}) {
			t.Errorf("%s: %d %s", name, got.status, got.raw)
		}
	}
	// The limit alone, with no gateway to change it of.
	wantError(t, p.ask(http.MethodPut, "", map[string]any{"perDay": 50, "code": code}), http.StatusConflict, "CONFLICT", admin.MsgSMSNotConnected.String())
	if query[int](p.api, `SELECT count(*)::int FROM "SmsGateway"`) != 0 || len(p.adminAudit()) != before {
		t.Fatalf("after refusals: %v", p.actions())
	}
	// None of it used the code; it works once.
	p.is(p.ask(http.MethodPut, "", map[string]any{"key": smsPanelKey, "perDay": 50, "code": code}), http.StatusOK, "")
	wantError(t, p.ask(http.MethodPost, "/disconnect", map[string]any{"code": code}), http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgWrongCode.String())
	p.noSecrets()
}

func TestTheDailyLimitIsThePanels(t *testing.T) {
	t.Parallel()
	p := newSMSPanel(t)
	p.connected(smsPanelKey, 1)
	p.switchSMS(true)
	p.is(p.askCode("+998901112241"), http.StatusOK, "")
	wantError(t, p.askCode("+998901112242"), http.StatusTooManyRequests, "RATE_LIMITED", "")
	// Raised without the key: the key there stays.
	got := p.ask(http.MethodPut, "", map[string]any{"perDay": 2, "code": p.code()})
	p.is(got, http.StatusOK, "")
	if got.body["perDay"] != float64(2) || got.body["ready"] != true {
		t.Errorf("the new limit: %s", got.raw)
	}
	rows := p.adminAudit()
	if r := rows[len(rows)-1]; r.action != admin.ActionSMSLimitChanged || r.details != `{"perDay": 2, "oldPerDay": 1}` {
		t.Errorf("the audit entry: %+v", r)
	}
	// A test message counts as a code does.
	p.is(p.test("+998 90 111-22-42"), http.StatusOK, "")
	wantError(t, p.askCode("+998901112243"), http.StatusTooManyRequests, "RATE_LIMITED", "")
	if n := len(p.gateway.messages()); n != 2 {
		t.Errorf("%d messages sent, want 2", n)
	}
}

func TestATestMessage(t *testing.T) {
	t.Parallel()
	p := newSMSPanel(t)
	wantError(t, p.test(smsTestNumber), http.StatusServiceUnavailable, "FEATURE_DISABLED", "")
	wantError(t, p.test("+7 900 111 22 33"), http.StatusBadRequest, "VALIDATION_ERROR", "")

	// A key the gateway does not take is told as that, and a message it
	// refused does not count: the same number is asked again at once.
	p.connected("sk_unknown_secret_key_of_the_test_gateway", 50)
	wantError(t, p.test(smsTestNumber), http.StatusConflict, "CONFLICT", accounts.MsgSMSKeyRefused.String())
	p.connected(smsPanelKey, 50)
	p.gateway.answering(http.StatusUnprocessableEntity)
	wantError(t, p.test(smsTestNumber), http.StatusConflict, "CONFLICT", accounts.MsgSMSNumberRefused.String())
	p.gateway.answering(0)
	p.is(p.test(smsTestNumber), http.StatusOK, "") // the switch is off all along
	if sent := p.gateway.messages(); len(sent) != 1 || sent[0]["phone"] != smsTestNumber || sent[0]["text"] != sms.TestText {
		t.Errorf("sent: %v", sent)
	}
	rows := p.adminAudit()
	if r := rows[len(rows)-1]; r.action != admin.ActionSMSTestSent || strings.Contains(r.details, "1112233") {
		t.Errorf("the audit entry: %+v", r)
	}
	wantError(t, p.test(smsTestNumber), http.StatusTooManyRequests, "RATE_LIMITED", "")

	// An answer that leaves the outcome open is said as that, and stays in
	// the log and in the counts: the message may still arrive.
	p.gateway.answering(http.StatusBadGateway)
	wantError(t, p.test("+998901112234"), http.StatusServiceUnavailable, "SMS_UNAVAILABLE", "")
	rows = p.adminAudit()
	if r := rows[len(rows)-1]; r.action != admin.ActionSMSTestSent || !strings.Contains(r.details, `"outcome": "unknown"`) {
		t.Errorf("the audit entry: %+v", r)
	}
	p.gateway.answering(0)
	wantError(t, p.test("+998901112234"), http.StatusTooManyRequests, "RATE_LIMITED", "")

	// Five an hour; those that were not sent took none of them.
	for i := range admin.SMSTestsPerAdmin.Limit - 2 {
		p.is(p.test("+99890111224"+strconv.Itoa(i)), http.StatusOK, "")
	}
	wantError(t, p.test("+998901112299"), http.StatusTooManyRequests, "RATE_LIMITED", "")
	if n := len(p.gateway.messages()); n != admin.SMSTestsPerAdmin.Limit-1 {
		t.Errorf("%d messages sent, want %d", n, admin.SMSTestsPerAdmin.Limit-1)
	}
	p.noSecrets()
}

func TestTheChangesOfTheGatewayAreLimited(t *testing.T) {
	t.Parallel()
	p := newSMSPanel(t)
	code := p.code()
	for i := range admin.SMSPerAdmin.Limit {
		if got := p.ask(http.MethodPost, "/disconnect", map[string]any{"code": otherCode(code)}); got.status != http.StatusBadRequest {
			t.Fatalf("attempt %d: %d %s", i+1, got.status, got.raw)
		}
	}
	wantError(t, p.ask(http.MethodPut, "", map[string]any{"key": smsPanelKey, "perDay": 50, "code": code}), http.StatusTooManyRequests, "RATE_LIMITED", "")
	wantError(t, p.test(smsTestNumber), http.StatusTooManyRequests, "RATE_LIMITED", "")
}

// The provider of the server's settings sends while none is connected in the
// panel, under its own limit; what the panel's sent counts in the same day.
func TestThePanelsGatewayComesBeforeTheServersProvider(t *testing.T) {
	t.Parallel()
	p := newSMSPanel(t, config.SMS{Provider: config.SMSFake, OutboxDir: t.TempDir(), PerDay: 2})
	p.switchSMS(true)
	state := func(got answer, want string, perDay int) {
		t.Helper()
		p.is(got, http.StatusOK, "")
		if got.body["source"] != want || got.body["ready"] != true || got.body["perDay"] != float64(perDay) {
			t.Errorf("%s, want %s with %d a day", got.raw, want, perDay)
		}
	}
	state(p.ask(http.MethodGet, "", nil), "server", 2)
	p.is(p.test("+998901112251"), http.StatusOK, "")
	if r := p.adminAudit(); r[len(r)-1].target != "server" {
		t.Errorf("the audit entry: %+v", r[len(r)-1])
	}
	state(p.ask(http.MethodPut, "", map[string]any{"key": smsPanelKey, "perDay": 50, "code": p.code()}), "panel", 50)
	p.is(p.askCode("+998901112252"), http.StatusOK, "")
	if n := len(p.gateway.messages()); n != 1 {
		t.Errorf("the gateway got %d messages, want 1", n)
	}
	state(p.ask(http.MethodPost, "/disconnect", map[string]any{"code": p.code()}), "server", 2)
	wantError(t, p.askCode("+998901112253"), http.StatusTooManyRequests, "RATE_LIMITED", "")
}

func TestAnAdminOnlySeesTheGateway(t *testing.T) {
	t.Parallel()
	p := newSMSPanel(t)
	p.connected(smsPanelKey, 50)
	code := p.code()
	p.newAdminWithRole("helper@lookly.uz")
	p.token, _ = p.adminFirstSignIn("helper@lookly.uz", adminPassword)
	if got := p.ask(http.MethodGet, "", nil); got.status != http.StatusOK || bytes.Contains(got.raw, []byte("sk_")) {
		t.Errorf("an Admin reads %d %s", got.status, got.raw)
	}
	for name, got := range map[string]answer{
		"connect":    p.ask(http.MethodPut, "", map[string]any{"key": smsPanelKey2, "perDay": 50, "code": code}),
		"disconnect": p.ask(http.MethodPost, "/disconnect", map[string]any{"code": code}),
		"test":       p.test(smsTestNumber),
	} {
		if got.status != http.StatusForbidden {
			t.Errorf("%s by an Admin: %d %s", name, got.status, got.raw)
		}
	}
	p.token = ""
	if got := p.ask(http.MethodGet, "", nil); got.status != http.StatusUnauthorized {
		t.Errorf("nobody reads %d", got.status)
	}
}

// A key sealed with a session key the server no longer has sends nothing,
// and the panel says it must be entered again.
func TestAKeyTheServerCannotOpen(t *testing.T) {
	t.Parallel()
	p := newSMSPanel(t)
	p.connected(smsPanelKey, 50)
	lost := sms.NewKeys(sealing.Keys{Active: bytes.Repeat([]byte{9}, 32)}).Seal(smsPanelKey)
	p.exec(`UPDATE "SmsGateway" SET key = $1, "perDay" = 40`, lost)
	p.is(p.ask(http.MethodPut, "", map[string]any{"perDay": 41, "code": p.code()}), http.StatusOK, "") // read again
	if got := p.ask(http.MethodGet, "", nil); got.body["source"] != "panel" || got.body["ready"] != false {
		t.Errorf("the state: %s", got.raw)
	}
	p.switchSMS(true)
	if p.offered() {
		t.Error("offered though nothing can be sent")
	}
	wantError(t, p.askCode(smsTestNumber), http.StatusServiceUnavailable, "FEATURE_DISABLED", "")
}
