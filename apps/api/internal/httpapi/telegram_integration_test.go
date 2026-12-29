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
	"strings"
	"sync"
	"testing"
	"time"

	"lookly/internal/admin"
	"lookly/internal/sealing"
	"lookly/internal/store"
	"lookly/internal/telegram"
)

// The Telegram bot (docs/plan/TG-telegram-bot.md, TG1): connected and
// managed in the admin panel, its updates taken by the webhook; against a
// stand-in for Telegram.

const (
	telegramWebhookAt = "https://lookly.example/api/v1/telegram/webhook"
	adminTelegramPath = "/api/admin/v1/telegram"

	botToken      = "111111111:AAfirst_secret_token_of_the_test_bot"
	botNewToken   = "111111111:AAsecond_secret_token_of_the_test_bot"
	otherBotToken = "222222222:AAsecret_token_of_the_other_test_bot"
)

// fakeTelegram is a stand-in for the Bot API: it knows two bots, keeps each
// one's webhook and what was sent, and can be told to fail a method.
type fakeTelegram struct {
	*httptest.Server
	mu       sync.Mutex
	bots     map[string]map[string]any // token → getMe's result
	webhooks map[string]map[string]any // token → setWebhook's parameters
	calls    []string                  // token's bot id + method
	sent     []map[string]any
	fail     map[string]string // method → the answer instead
	lose     string            // the method that is done but whose answer is lost
	info     map[string]any    // more of getWebhookInfo
}

func newFakeTelegram(t *testing.T) *fakeTelegram {
	f := &fakeTelegram{webhooks: map[string]map[string]any{}, fail: map[string]string{}, info: map[string]any{}}
	first := map[string]any{"id": 111111111, "is_bot": true, "first_name": "Lookly sinov", "username": "Lookly_Test_bot"}
	f.bots = map[string]map[string]any{botToken: first, botNewToken: first,
		otherBotToken: {"id": 222222222, "is_bot": true, "first_name": "Boshqa", "username": "Other_Test_bot"}}
	f.Server = httptest.NewServer(f)
	t.Cleanup(f.Close)
	return f
}

func (f *fakeTelegram) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	token, method, _ := strings.Cut(strings.TrimPrefix(r.URL.Path, "/bot"), "/")
	var params map[string]any
	json.NewDecoder(r.Body).Decode(&params)
	f.mu.Lock()
	defer f.mu.Unlock()
	id, _, _ := strings.Cut(token, ":")
	f.calls = append(f.calls, id+" "+method)
	bot, known := f.bots[token]
	if !known {
		w.WriteHeader(http.StatusUnauthorized)
		io.WriteString(w, `{"ok":false,"error_code":401,"description":"Unauthorized"}`)
		return
	}
	if answer, ok := f.fail[method]; ok {
		io.WriteString(w, answer)
		return
	}
	var result any = true
	switch method {
	case "getMe":
		result = bot
	case "setWebhook":
		f.webhooks[id] = params
	case "deleteWebhook":
		delete(f.webhooks, id)
	case "getWebhookInfo":
		info := map[string]any{"url": "", "pending_update_count": 0}
		if hook := f.webhooks[id]; hook != nil {
			info["url"] = hook["url"]
		}
		for k, v := range f.info {
			info[k] = v
		}
		result = info
	case "sendMessage":
		f.sent = append(f.sent, params)
		result = map[string]any{"message_id": len(f.sent)}
	}
	if method == f.lose {
		w.WriteHeader(http.StatusBadGateway)
		return
	}
	json.NewEncoder(w).Encode(map[string]any{"ok": true, "result": result})
}

func (f *fakeTelegram) set(change func()) {
	f.mu.Lock()
	defer f.mu.Unlock()
	change()
}

func (f *fakeTelegram) called() []string {
	f.mu.Lock()
	defer f.mu.Unlock()
	return slices.Clone(f.calls)
}

// secret is the webhook's secret Telegram was given for the bot.
func (f *fakeTelegram) secret(bot string) string {
	f.mu.Lock()
	defer f.mu.Unlock()
	s, _ := f.webhooks[bot]["secret_token"].(string)
	return s
}

// telegramPanel is a server with a signed-in Super Admin and the stand-in.
type telegramPanel struct {
	*api
	fake       *fakeTelegram
	token, key string
}

func newTelegramPanel(t *testing.T, o apiOptions) *telegramPanel {
	t.Helper()
	fake := newFakeTelegram(t)
	o.telegramAt = fake.URL
	p := &telegramPanel{api: newAPI(t, o), fake: fake}
	p.newAdmin(adminEmail, adminPassword)
	p.token, p.key = p.adminFirstSignIn(adminEmail, adminPassword)
	return p
}

// code is a new code of the Super Admin's authenticator.
func (p *telegramPanel) code() string {
	p.t.Helper()
	p.adminLater(31 * time.Second)
	return authenticatorCode(p.t, p.key, p.adminNow())
}

func (p *telegramPanel) bot(method, path string, body any) answer {
	p.t.Helper()
	return p.botAs(p.token, method, path, body)
}

func (p *telegramPanel) botAs(token, method, path string, body any) answer {
	p.t.Helper()
	return p.do(call{method: method, path: adminTelegramPath + path, body: body, cookies: adminCookies(token), headers: p.adminHeaders()})
}

func (p *telegramPanel) connect(username, token, code string) answer {
	p.t.Helper()
	return p.bot(http.MethodPut, "", map[string]any{"username": username, "token": token, "code": code})
}

func (p *telegramPanel) connected() {
	p.t.Helper()
	p.is(p.connect("Lookly_Test_bot", botToken, p.code()), http.StatusOK, "")
}

// update sends an update to the webhook, as Telegram does.
func (p *telegramPanel) update(secret string, body any) answer {
	p.t.Helper()
	return p.do(call{path: "/api/v1/telegram/webhook", body: body, headers: map[string]string{telegram.SecretHeader: secret}})
}

func (p *telegramPanel) rows() int {
	p.t.Helper()
	return query[int](p.api, `SELECT count(*)::int FROM "TelegramBot"`)
}

// noSecrets: nothing the server logged, audited or keeps in the clear holds
// a token or the webhook's secret.
func (p *telegramPanel) noSecrets() {
	p.t.Helper()
	places := map[string]string{"the logs": p.logs(), "the database": query[string](p.api, `SELECT coalesce(string_agg(b::text, ' '), '') FROM "TelegramBot" b`)}
	for _, r := range p.adminAudit() {
		places["the audit log"] += r.target + r.details
	}
	secrets := []string{botToken, botNewToken, otherBotToken}
	for _, s := range slices.Clone(secrets) {
		_, half, _ := strings.Cut(s, ":")
		secrets = append(secrets, half)
	}
	for _, bot := range []string{"111111111", "222222222"} {
		if s := p.fake.secret(bot); s != "" {
			secrets = append(secrets, s)
		}
	}
	for place, text := range places {
		for _, s := range secrets {
			if strings.Contains(text, s) {
				p.t.Errorf("%s hold a secret of the bot", place)
			}
		}
	}
}

func privateMessage(id, chat int, text, language string) map[string]any {
	return map[string]any{"update_id": id, "message": map[string]any{
		"message_id": id, "text": text, "chat": map[string]any{"id": chat, "type": "private"},
		"from": map[string]any{"id": chat, "is_bot": false, "first_name": "Bobur", "username": "bobur_x", "language_code": language},
	}}
}

func TestASuperAdminConnectsTheTelegramBot(t *testing.T) {
	t.Parallel()
	p := newTelegramPanel(t, apiOptions{})
	got := p.bot(http.MethodGet, "", nil)
	p.is(got, http.StatusOK, "")
	if s := string(bytes.TrimSpace(got.raw)); s != `{"available":true,"bot":null,"notifications":{"blockedAccounts":0,"enabled":false,"kinds":{"garmentAnalysis":false,"morningOutfit":false,"newSignIn":false,"premium":false}},"signIn":{"enabled":false,"ios":false,"linkedAccounts":0,"working":false}}` {
		t.Fatalf("before: %s", s)
	}

	// The @ and the case of the name do not matter, nor spaces around the
	// token; the name shown is Telegram's.
	got = p.connect(" @lookly_test_BOT ", " "+botToken+" ", p.code())
	p.is(got, http.StatusOK, "")
	bot, _ := got.body["bot"].(map[string]any)
	if bot["username"] != "Lookly_Test_bot" || bot["name"] != "Lookly sinov" || bot["lastUpdateAt"] != nil || bot["testChat"] != nil || bot["connectedAt"] == nil {
		t.Errorf("connected: %s", got.raw)
	}
	if again := p.bot(http.MethodGet, "", nil); !bytes.Equal(again.raw, got.raw) {
		t.Errorf("the state after: %s, want %s", again.raw, got.raw)
	}
	hook := p.fake.webhooks["111111111"]
	if hook["url"] != telegramWebhookAt || len(p.fake.secret("111111111")) != 43 || jsonOf(t, hook["allowed_updates"]) != `["message","my_chat_member"]` {
		t.Errorf("the webhook: %v", hook)
	}
	// The menu and the description in the default, English and Russian; the
	// webhook last.
	calls := p.fake.called()
	want := []string{"111111111 getMe"}
	for range 3 {
		want = append(want, "111111111 setMyCommands", "111111111 setMyDescription")
	}
	if want = append(want, "111111111 setWebhook"); !slices.Equal(calls, want) {
		t.Errorf("the calls: %v, want %v", calls, want)
	}
	rows := p.adminAudit()
	if r := rows[len(rows)-1]; r.action != admin.ActionTelegramConnected || r.target != "@Lookly_Test_bot" || r.adminEmail != adminEmail || r.details != "{}" {
		t.Errorf("the audit entry: %+v", r)
	}
	p.noSecrets()

	// The log is served with the bot as the entry's target (the answer is
	// checked against the contract).
	log := p.adminAuditPage(p.token, url.Values{"action": {admin.ActionTelegramConnected}})
	p.is(log, http.StatusOK, "")
	entries, _ := log.body["entries"].([]any)
	if len(entries) != 1 || jsonOf(t, entries[0].(map[string]any)["target"]) != `{"id":"111111111","label":"@Lookly_Test_bot","type":"telegram_bot"}` {
		t.Errorf("the log: %s", log.raw)
	}
}

func TestABotIsNotConnectedWhenAnythingIsWrong(t *testing.T) {
	t.Parallel()
	p := newTelegramPanel(t, apiOptions{})
	code := p.code()
	before := len(p.adminAudit())
	unknown := "333333333:AAnobody_has_this_token_of_the_test_bot"
	for name, c := range map[string]struct {
		body  map[string]any
		path  string
		error string
	}{
		"no username":         {map[string]any{"token": botToken, "code": code}, "username", admin.MsgTelegramUsername.String()},
		"a username of four":  {map[string]any{"username": "abcd", "token": botToken, "code": code}, "username", admin.MsgTelegramUsername.String()},
		"a link as username":  {map[string]any{"username": "t.me/lookly_bot", "token": botToken, "code": code}, "username", admin.MsgTelegramUsername.String()},
		"no token":            {map[string]any{"username": "Lookly_Test_bot", "code": code}, "token", admin.MsgTelegramToken.String()},
		"an empty token":      {map[string]any{"username": "Lookly_Test_bot", "token": " ", "code": code}, "token", admin.MsgTelegramToken.String()},
		"half a token":        {map[string]any{"username": "Lookly_Test_bot", "token": "111111111", "code": code}, "token", admin.MsgTelegramToken.String()},
		"a token unknown":     {map[string]any{"username": "Lookly_Test_bot", "token": unknown, "code": code}, "token", admin.MsgTelegramToken.String()},
		"another bot's token": {map[string]any{"username": "Lookly_Test_bot", "token": otherBotToken, "code": code}, "username", admin.MsgTelegramOtherBot.Format("Other_Test_bot").String()},
		"no code":             {map[string]any{"username": "Lookly_Test_bot", "token": botToken}, "code", ""},
		"a wrong code":        {map[string]any{"username": "Lookly_Test_bot", "token": botToken, "code": otherCode(code)}, "code", admin.MsgWrongCode.String()},
	} {
		got := p.bot(http.MethodPut, "", c.body)
		if got.status != http.StatusBadRequest || got.body["code"] != "VALIDATION_ERROR" || (c.path != "" && !slices.Equal(detailPaths(got), []string{c.path})) ||
			(c.error != "" && got.body["error"] != c.error) {
			t.Errorf("%s: %d %s", name, got.status, got.raw)
		}
		if bytes.Contains(got.raw, []byte("AA")) {
			t.Errorf("%s: the answer gives the token: %s", name, got.raw)
		}
	}
	// Telegram fails: at each step, nothing is saved and the code is unused.
	for _, method := range []string{"getMe", "setMyCommands", "setMyDescription", "setWebhook"} {
		p.fake.set(func() { p.fake.fail[method] = `{"ok":false,"error_code":500,"description":"Internal"}` })
		wantError(t, p.connect("Lookly_Test_bot", botToken, code), http.StatusServiceUnavailable, "TELEGRAM_UNAVAILABLE", "")
		p.fake.set(func() { delete(p.fake.fail, method) })
	}
	if p.rows() != 0 || len(p.adminAudit()) != before {
		t.Fatalf("after refusals: %d bots, audit %v", p.rows(), p.actions())
	}
	p.is(p.connect("Lookly_Test_bot", botToken, code), http.StatusOK, "")
	// And the code works once.
	wantError(t, p.connect("Lookly_Test_bot", botToken, code), http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgWrongCode.String())
	p.noSecrets()
}

// Without a public https address Telegram could not reach the server.
func TestABotIsNotConnectedToAServerWithoutAnAddress(t *testing.T) {
	t.Parallel()
	p := newTelegramPanel(t, apiOptions{noWebhook: true})
	if got := p.bot(http.MethodGet, "", nil); got.body["available"] != false {
		t.Errorf("the state: %s", got.raw)
	}
	wantError(t, p.connect("Lookly_Test_bot", botToken, p.code()), http.StatusConflict, "CONFLICT", admin.MsgTelegramNoAddress.String())
	if calls := p.fake.called(); len(calls) != 0 {
		t.Errorf("Telegram was asked: %v", calls)
	}
}

func TestATokenIsReplaced(t *testing.T) {
	t.Parallel()
	p := newTelegramPanel(t, apiOptions{})
	p.connected()
	p.linkTestChat(1, 77)
	old := p.fake.secret("111111111")

	// The same bot's new token: the test chat and the webhook's secret stay.
	got := p.connect("Lookly_Test_bot", botNewToken, p.code())
	p.is(got, http.StatusOK, "")
	if bot := got.body["bot"].(map[string]any); bot["testChat"] != "Bobur @bobur_x" || bot["lastUpdateAt"] == nil {
		t.Errorf("the same bot with a new token: %s", got.raw)
	}
	if p.fake.secret("111111111") != old {
		t.Error("the same bot got another secret")
	}
	p.is(p.update(old, privateMessage(2, 77, "salom", "uz")), http.StatusOK, "")
	p.fake.set(func() { delete(p.fake.bots, botToken) }) // revoked
	p.is(p.bot(http.MethodPost, "/test-message", nil), http.StatusOK, "")

	// Another bot: nothing of the first one is kept, and its updates stop.
	got = p.connect("Other_Test_bot", otherBotToken, p.code())
	p.is(got, http.StatusOK, "")
	if bot := got.body["bot"].(map[string]any); bot["username"] != "Other_Test_bot" || bot["testChat"] != nil || bot["lastUpdateAt"] != nil {
		t.Errorf("another bot: %s", got.raw)
	}
	if p.fake.secret("111111111") != "" || p.fake.secret("222222222") == "" || p.rows() != 1 {
		t.Errorf("the webhooks: %v, %d rows", p.fake.webhooks, p.rows())
	}
	rows := p.adminAudit()
	if r := rows[len(rows)-1]; r.action != admin.ActionTelegramConnected || r.details != `{"replaced": "@Lookly_Test_bot"}` {
		t.Errorf("the audit entry: %+v", r)
	}

	// A failure while replacing leaves the bot that is there working.
	p.fake.set(func() { p.fake.fail["setWebhook"] = `{"ok":false,"error_code":400,"description":"Bad webhook"}` })
	wantError(t, p.connect("Lookly_Test_bot", botNewToken, p.code()), http.StatusServiceUnavailable, "TELEGRAM_UNAVAILABLE", "")
	if got := p.update(p.fake.secret("222222222"), privateMessage(3, 77, "salom", "uz")); got.status != http.StatusOK {
		t.Errorf("the bot that is there: %d %s", got.status, got.raw)
	}
	p.noSecrets()
}

// Telegram did what was asked and its answer was lost: the bot that was
// there goes on working, and the panel says it.
func TestALostAnswerLeavesTheBotWorking(t *testing.T) {
	t.Parallel()
	p := newTelegramPanel(t, apiOptions{})
	p.connected()
	p.fake.set(func() { p.fake.lose = "setWebhook" })
	wantError(t, p.connect("Lookly_Test_bot", botNewToken, p.code()), http.StatusServiceUnavailable, "TELEGRAM_UNAVAILABLE", "")
	p.is(p.update(p.fake.secret("111111111"), privateMessage(1, 77, "salom", "uz")), http.StatusOK, "")
	p.fake.set(func() { p.fake.lose = "" })
	if got := p.bot(http.MethodGet, "/webhook", nil); got.body["ours"] != true || got.body["tokenValid"] != true {
		t.Errorf("the webhook: %s", got.raw)
	}

	// Disconnected and connected again, the bot has a new secret.
	old := p.fake.secret("111111111")
	p.is(p.bot(http.MethodPost, "/disconnect", map[string]any{"code": p.code()}), http.StatusOK, "")
	p.connected()
	if s := p.fake.secret("111111111"); s == "" || s == old {
		t.Error("the secret is the one from before")
	}
	p.noSecrets()
}

// The same bot was connected to another server since: leaving it here does
// not stop it there.
func TestABotOfAnotherServerIsNotSilenced(t *testing.T) {
	t.Parallel()
	const elsewhere = "https://other.example/api/v1/telegram/webhook"
	for name, leave := range map[string]func(*telegramPanel) answer{
		"disconnected": func(p *telegramPanel) answer {
			return p.bot(http.MethodPost, "/disconnect", map[string]any{"code": p.code()})
		},
		"replaced": func(p *telegramPanel) answer { return p.connect("Other_Test_bot", otherBotToken, p.code()) },
	} {
		t.Run(name, func(t *testing.T) {
			p := newTelegramPanel(t, apiOptions{})
			p.connected()
			p.fake.set(func() { p.fake.webhooks["111111111"]["url"] = elsewhere })
			p.is(leave(p), http.StatusOK, "")
			if hook := p.fake.webhooks["111111111"]; hook == nil || hook["url"] != elsewhere {
				t.Errorf("the other server's webhook: %v", hook)
			}
		})
	}
}

func TestABotIsDisconnected(t *testing.T) {
	t.Parallel()
	p := newTelegramPanel(t, apiOptions{})
	wantError(t, p.bot(http.MethodPost, "/disconnect", map[string]any{"code": p.code()}), http.StatusConflict, "CONFLICT", admin.MsgTelegramNotConnected.String())
	p.connected()
	secret, code := p.fake.secret("111111111"), p.code()
	wantError(t, p.bot(http.MethodPost, "/disconnect", map[string]any{"code": otherCode(code)}), http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgWrongCode.String())
	if p.rows() != 1 {
		t.Fatal("a wrong code disconnected the bot")
	}
	got := p.bot(http.MethodPost, "/disconnect", map[string]any{"code": code})
	p.is(got, http.StatusOK, "")
	if got.body["bot"] != nil || p.rows() != 0 || p.fake.secret("111111111") != "" {
		t.Errorf("after: %s, %d rows, webhooks %v", got.raw, p.rows(), p.fake.webhooks)
	}
	if a := p.actions(); a[len(a)-1] != admin.ActionTelegramDisconnected {
		t.Errorf("the audit: %v", a)
	}
	if got := p.update(secret, privateMessage(1, 77, "salom", "uz")); got.status != http.StatusUnauthorized {
		t.Errorf("an update after: %d", got.status)
	}
	for path, method := range map[string]string{"/webhook": http.MethodGet, "/test-link": http.MethodPost, "/test-message": http.MethodPost} {
		wantError(t, p.bot(method, path, nil), http.StatusConflict, "CONFLICT", admin.MsgTelegramNotConnected.String())
	}

	// Telegram does not answer: the bot goes from here all the same.
	p.connected()
	p.fake.set(func() { p.fake.fail["deleteWebhook"] = `{"ok":false,"error_code":500,"description":"Internal"}` })
	p.is(p.bot(http.MethodPost, "/disconnect", map[string]any{"code": p.code()}), http.StatusOK, "")
	if p.rows() != 0 {
		t.Error("the bot is still there")
	}
	p.noSecrets()
}

// Only a Super Admin changes the bot; an Admin sees it; nobody else anything.
func TestWhoMayManageTheBot(t *testing.T) {
	t.Parallel()
	p := newTelegramPanel(t, apiOptions{})
	p.connected()
	p.newAdminWithRole("helper@lookly.uz")
	helper, key := p.adminFirstSignIn("helper@lookly.uz", adminPassword)
	p.adminLater(31 * time.Second)
	code := authenticatorCode(t, key, p.adminNow())
	before := len(p.adminAudit())
	p.is(p.botAs(helper, http.MethodGet, "", nil), http.StatusOK, "")
	p.is(p.botAs(helper, http.MethodGet, "/webhook", nil), http.StatusOK, "")
	routes := []struct {
		method, path string
		body         any
	}{
		{http.MethodPut, "", map[string]any{"username": "Other_Test_bot", "token": otherBotToken, "code": code}},
		{http.MethodPost, "/disconnect", map[string]any{"code": code}},
		{http.MethodPost, "/test-link", nil},
		{http.MethodPost, "/test-message", nil},
		{http.MethodPut, "/sign-in", map[string]any{"enabled": true, "ios": true}},
		{http.MethodPut, "/notifications", map[string]any{"enabled": false, "kinds": map[string]any{
			"newSignIn": false, "premium": false, "morningOutfit": false, "garmentAnalysis": false}}},
	}
	for _, r := range routes {
		wantError(t, p.botAs(helper, r.method, r.path, r.body), http.StatusForbidden, "FORBIDDEN", "")
		if got := p.do(call{method: r.method, path: adminTelegramPath + r.path, body: r.body}); got.status != http.StatusUnauthorized {
			t.Errorf("%s %s without a session: %d", r.method, r.path, got.status)
		}
	}
	for _, path := range []string{"", "/webhook"} {
		if got := p.do(call{method: http.MethodGet, path: adminTelegramPath + path}); got.status != http.StatusUnauthorized {
			t.Errorf("GET %s without a session: %d", path, got.status)
		}
	}
	if p.rows() != 1 || len(p.adminAudit()) != before {
		t.Errorf("an Admin changed something: %v", p.actions())
	}
}

// Guessing the authenticator's code is limited; the limit is the admin's
// own over every change of the bot.
func TestTheChangesOfTheBotAreLimited(t *testing.T) {
	t.Parallel()
	p := newTelegramPanel(t, apiOptions{})
	code := p.code()
	for i := range admin.TelegramPerAdmin.Limit {
		if got := p.bot(http.MethodPost, "/disconnect", map[string]any{"code": otherCode(code)}); got.status != http.StatusBadRequest {
			t.Fatalf("attempt %d: %d %s", i+1, got.status, got.raw)
		}
	}
	got := p.connect("Lookly_Test_bot", botToken, code)
	wantError(t, got, http.StatusTooManyRequests, "RATE_LIMITED", "")
	if got.header.Get("Retry-After") == "" || p.rows() != 0 {
		t.Errorf("Retry-After %q, %d rows", got.header.Get("Retry-After"), p.rows())
	}
}

func TestTheQuestionsAboutTheWebhookAreLimited(t *testing.T) {
	t.Parallel()
	p := newTelegramPanel(t, apiOptions{})
	p.connected()
	for i := range admin.TelegramChecksPerAdmin.Limit {
		if got := p.bot(http.MethodGet, "/webhook", nil); got.status != http.StatusOK {
			t.Fatalf("question %d: %d %s", i+1, got.status, got.raw)
		}
	}
	wantError(t, p.bot(http.MethodGet, "/webhook", nil), http.StatusTooManyRequests, "RATE_LIMITED", "")
	p.is(p.bot(http.MethodGet, "", nil), http.StatusOK, "") // the bot itself is still shown
}

func TestTheWebhooksStateInThePanel(t *testing.T) {
	t.Parallel()
	p := newTelegramPanel(t, apiOptions{})
	p.connected()
	state := func(want string) {
		t.Helper()
		got := p.bot(http.MethodGet, "/webhook", nil)
		p.is(got, http.StatusOK, "")
		if s := string(bytes.TrimSpace(got.raw)); s != want {
			t.Errorf("the webhook: %s, want %s", s, want)
		}
	}
	state(`{"lastErrorAt":null,"lastErrorMessage":null,"ours":true,"pendingUpdates":0,"tokenValid":true}`)
	p.fake.set(func() {
		p.fake.info = map[string]any{"pending_update_count": 4, "last_error_date": 1798506000, "last_error_message": "Connection timed out"}
	})
	state(`{"lastErrorAt":"2026-12-29T01:00:00Z","lastErrorMessage":"Connection timed out","ours":true,"pendingUpdates":4,"tokenValid":true}`)
	// The same bot was connected to another server.
	p.fake.set(func() { p.fake.info = map[string]any{"url": "https://staging.lookly.example/api/v1/telegram/webhook"} })
	state(`{"lastErrorAt":null,"lastErrorMessage":null,"ours":false,"pendingUpdates":0,"tokenValid":true}`)
	// The token was revoked in BotFather.
	p.fake.set(func() { delete(p.fake.bots, botToken) })
	state(`{"lastErrorAt":null,"lastErrorMessage":null,"ours":false,"pendingUpdates":0,"tokenValid":false}`)
	p.fake.Close()
	wantError(t, p.bot(http.MethodGet, "/webhook", nil), http.StatusServiceUnavailable, "TELEGRAM_UNAVAILABLE", "")
	p.noSecrets()
}

// linkTestChat makes a test link and opens it in a chat.
func (p *telegramPanel) linkTestChat(update, chat int) (start string) {
	p.t.Helper()
	got := p.bot(http.MethodPost, "/test-link", nil)
	p.is(got, http.StatusOK, "")
	link, _ := got.body["url"].(string)
	code, ok := strings.CutPrefix(link, "https://t.me/Lookly_Test_bot?start=")
	if !ok || len(code) > 64 {
		p.t.Fatalf("the test link: %s", link)
	}
	start = "/start " + code
	reply := p.update(p.fake.secret("111111111"), privateMessage(update, chat, start, "ru"))
	p.is(reply, http.StatusOK, "")
	if reply.body["method"] != "sendMessage" || reply.body["chat_id"] != float64(chat) || !strings.HasPrefix(reply.body["text"].(string), "Готово!") {
		p.t.Fatalf("the answer to the test link: %s", reply.raw)
	}
	return start
}

func TestATestMessageReachesTheChatThatOpenedTheLink(t *testing.T) {
	t.Parallel()
	p := newTelegramPanel(t, apiOptions{})
	p.connected()
	wantError(t, p.bot(http.MethodPost, "/test-message", nil), http.StatusConflict, "CONFLICT", admin.MsgTelegramNoTestChat.String())
	start := p.linkTestChat(1, 77)
	if got := p.bot(http.MethodGet, "", nil); got.body["bot"].(map[string]any)["testChat"] != "Bobur @bobur_x" {
		t.Errorf("the state: %s", got.raw)
	}
	p.is(p.bot(http.MethodPost, "/test-message", nil), http.StatusOK, "")
	if len(p.fake.sent) != 1 || p.fake.sent[0]["chat_id"] != float64(77) || p.fake.sent[0]["text"] != "Sinov xabari: Lookly boti ishlayapti." {
		t.Errorf("sent: %v", p.fake.sent)
	}
	a := p.actions()
	if !slices.Equal(a[len(a)-2:], []string{admin.ActionTelegramTestLink, admin.ActionTelegramTestSent}) {
		t.Errorf("the audit: %v", a)
	}
	secret := p.fake.secret("111111111")
	expired := "Bu havola eskirgan yoki ishlatilgan. Admin panelda yangi havola oling."
	reply := func(update, chat int, text string) string {
		t.Helper()
		got := p.update(secret, privateMessage(update, chat, text, "uz"))
		p.is(got, http.StatusOK, "")
		s, _ := got.body["text"].(string)
		return s
	}
	// The link works once: another chat cannot take the test chat over.
	if got := reply(2, 88, start); got != expired {
		t.Errorf("a used link: %q", got)
	}
	// Nor with a made-up code, nor after ten minutes, nor with the link
	// before the last one.
	if got := reply(3, 88, "/start test_"+strings.Repeat("A", 43)); got != expired {
		t.Errorf("a made-up link: %q", got)
	}
	link := func() string {
		t.Helper()
		got := p.bot(http.MethodPost, "/test-link", nil)
		p.is(got, http.StatusOK, "")
		_, code, _ := strings.Cut(got.body["url"].(string), "?start=")
		return "/start " + code
	}
	first, second := link(), link()
	if got := reply(4, 88, first); got != expired {
		t.Errorf("the link before the last: %q", got)
	}
	p.exec(`UPDATE "TelegramBot" SET "testCodeExpiresAt" = atlas_now()`)
	if got := reply(5, 88, second); got != expired {
		t.Errorf("a link of ten minutes ago: %q", got)
	}
	if chat := query[int64](p.api, `SELECT "testChatId" FROM "TelegramBot"`); chat != 77 {
		t.Errorf("the test chat is %d", chat)
	}

	// The chat blocked the bot: Telegram refuses, and the chat is unlinked.
	p.fake.set(func() {
		p.fake.fail["sendMessage"] = `{"ok":false,"error_code":403,"description":"Forbidden: bot was blocked by the user"}`
	})
	wantError(t, p.bot(http.MethodPost, "/test-message", nil), http.StatusConflict, "CONFLICT", admin.MsgTelegramChatGone.String())
	wantError(t, p.bot(http.MethodPost, "/test-message", nil), http.StatusConflict, "CONFLICT", admin.MsgTelegramNoTestChat.String())
	p.noSecrets()
}

func TestTheWebhookTakesTelegramsUpdatesOnly(t *testing.T) {
	t.Parallel()
	p := newTelegramPanel(t, apiOptions{})
	hello := privateMessage(1, 77, "/start", "uz")
	if got := p.update(strings.Repeat("A", 43), hello); got.status != http.StatusUnauthorized {
		t.Errorf("no bot connected: %d", got.status)
	}
	p.connected()
	secret := p.fake.secret("111111111")
	for name, wrong := range map[string]string{"no secret": "", "a wrong secret": strings.Repeat("A", 43), "a longer one": secret + "A", "a shorter one": secret[:42]} {
		// The body is not looked at.
		for _, body := range []any{hello, "not json"} {
			if got := p.update(wrong, body); got.status != http.StatusUnauthorized || string(bytes.TrimSpace(got.raw)) != `{"error":"unauthorized"}` {
				t.Errorf("%s: %d %s", name, got.status, got.raw)
			}
		}
	}
	if n := query[int](p.api, `SELECT count(*)::int FROM "TelegramUpdate"`); n != 0 {
		t.Fatalf("%d updates were recorded", n)
	}

	got := p.update(secret, hello)
	p.is(got, http.StatusOK, "")
	want := "Assalomu alaykum! Bu Lookly ilovasining rasmiy boti. Lookly — shaxsiy AI stilistingiz.\n\nIlova haqida: https://lookly.example\nSavollar uchun: support@lookly.uz"
	if got.body["method"] != "sendMessage" || got.body["chat_id"] != float64(77) || got.body["text"] != want ||
		jsonOf(t, got.body["link_preview_options"]) != `{"is_disabled":true}` {
		t.Errorf("the answer: %s", got.raw)
	}
	if s := p.bot(http.MethodGet, "", nil); s.body["bot"].(map[string]any)["lastUpdateAt"] == nil {
		t.Errorf("the last update is not shown: %s", s.raw)
	}
	// The same update again: taken, and not answered twice.
	silent := func(name string, body any) {
		t.Helper()
		got := p.update(secret, body)
		if got.status != http.StatusOK || string(bytes.TrimSpace(got.raw)) != "{}" {
			t.Errorf("%s: %d %s, want {}", name, got.status, got.raw)
		}
	}
	silent("the same update", hello)
	// In the user's language, and the support's Telegram once there is one.
	p.exec(`INSERT INTO "AppSetting" (key, value) VALUES ('support.telegram', 'lookly_help')`)
	if got := p.update(secret, privateMessage(2, 77, "nima gap?", "en-GB")); !strings.HasSuffix(got.body["text"].(string), "About the app: https://lookly.example\nQuestions: @lookly_help") {
		t.Errorf("in English: %s", got.raw)
	}

	group := privateMessage(3, 77, "/start", "uz")
	group["message"].(map[string]any)["chat"] = map[string]any{"id": -100, "type": "supergroup"}
	silent("a message in a group", group)
	bot := privateMessage(4, 77, "/start", "uz")
	bot["message"].(map[string]any)["from"].(map[string]any)["is_bot"] = true
	silent("a message of a bot", bot)
	silent("an update of another kind", map[string]any{"update_id": 5, "poll": map[string]any{"id": "x"}})
	silent("not JSON", "salom")
	silent("JSON of another kind", "[1,2]")
	silent("no number", map[string]any{"message": hello["message"]})
	long := privateMessage(6, 77, strings.Repeat("a", 300<<10), "uz")
	silent("an update too large", long)
}

// Whoever writes without end is answered a few times, then read in silence;
// another chat is still answered.
func TestTheBotAnswersAChatAFewTimes(t *testing.T) {
	t.Parallel()
	p := newTelegramPanel(t, apiOptions{})
	p.connected()
	secret := p.fake.secret("111111111")
	for i := range telegram.AnswersPerChat.Limit {
		if got := p.update(secret, privateMessage(i+1, 77, "salom", "uz")); got.body["text"] == nil {
			t.Fatalf("message %d: %s", i+1, got.raw)
		}
	}
	if got := p.update(secret, privateMessage(1001, 77, "salom", "uz")); got.status != http.StatusOK || got.body["text"] != nil {
		t.Errorf("one too many: %d %s", got.status, got.raw)
	}
	if got := p.update(secret, privateMessage(1002, 88, "salom", "uz")); got.body["text"] == nil {
		t.Errorf("another chat: %s", got.raw)
	}
}

func TestBlockingTheBotUnlinksTheTestChat(t *testing.T) {
	t.Parallel()
	p := newTelegramPanel(t, apiOptions{})
	p.connected()
	p.linkTestChat(1, 77)
	member := func(update, chat int, status string) map[string]any {
		return map[string]any{"update_id": update, "my_chat_member": map[string]any{
			"chat": map[string]any{"id": chat, "type": "private"}, "new_chat_member": map[string]any{"status": status},
		}}
	}
	chats := func() int {
		t.Helper()
		return query[int](p.api, `SELECT count("testChatId")::int FROM "TelegramBot"`)
	}
	secret := p.fake.secret("111111111")
	p.is(p.update(secret, member(2, 88, "kicked")), http.StatusOK, "")
	p.is(p.update(secret, member(3, 77, "member")), http.StatusOK, "")
	if chats() != 1 {
		t.Fatal("the test chat was unlinked for another chat, or for an unblock")
	}
	p.is(p.update(secret, member(4, 77, "kicked")), http.StatusOK, "")
	if chats() != 0 {
		t.Error("the test chat that blocked the bot is still linked")
	}
}

// The database fails: Telegram is told to send the update again, and then
// it is handled.
func TestAnUpdateThatCouldNotBeHandledIsTakenAgain(t *testing.T) {
	t.Parallel()
	p := newTelegramPanel(t, apiOptions{})
	p.connected()
	secret := p.fake.secret("111111111")
	p.exec(`ALTER TABLE "TelegramUpdate" RENAME TO "Gone"`)
	if got := p.update(secret, privateMessage(1, 77, "salom", "uz")); got.status != http.StatusServiceUnavailable || string(bytes.TrimSpace(got.raw)) != `{"error":"unavailable"}` {
		t.Errorf("while it fails: %d %s", got.status, got.raw)
	}
	p.exec(`ALTER TABLE "Gone" RENAME TO "TelegramUpdate"`)
	if got := p.update(secret, privateMessage(1, 77, "salom", "uz")); got.status != http.StatusOK || got.body["text"] == nil {
		t.Errorf("sent again: %d %s", got.status, got.raw)
	}
}

// The session keys are rotated: the token opens with the retired key and is
// sealed again with the new one; when no key opens it, the panel says that
// the bot must be connected again.
func TestTheTokenSurvivesAKeyRotation(t *testing.T) {
	t.Parallel()
	next := bytes.Repeat([]byte{9}, 32)
	p := newTelegramPanel(t, apiOptions{telegramKeys: &sealing.Keys{Active: next, DecryptOnly: [][]byte{harnessSessionKey}}})
	p.connected()
	retired := telegram.NewTokens(sealing.Keys{Active: harnessSessionKey})
	old, secret := retired.Seal(botToken), p.fake.secret("111111111")
	p.exec(`UPDATE "TelegramBot" SET token = $1, "webhookSecret" = $2`, old, retired.SealSecret(secret))
	if got := p.bot(http.MethodGet, "/webhook", nil); got.body["tokenValid"] != true {
		t.Fatalf("under the retired key: %s", got.raw)
	}
	stored := query[string](p.api, `SELECT token FROM "TelegramBot"`)
	if stored == old || strings.Split(stored, ".")[1] == strings.Split(old, ".")[1] {
		t.Error("the token was not sealed again with the active key")
	}
	if s, ok := telegram.NewTokens(sealing.Keys{Active: next}).OpenSecret(query[string](p.api, `SELECT "webhookSecret" FROM "TelegramBot"`)); !ok || s != secret {
		t.Error("the webhook's secret was not sealed again with the active key")
	}

	lost := telegram.NewTokens(sealing.Keys{Active: bytes.Repeat([]byte{5}, 32)}).Seal(botToken)
	p.exec(`UPDATE "TelegramBot" SET token = $1, "testChatId" = 77, "testChatName" = 'x'`, lost)
	if got := p.bot(http.MethodGet, "/webhook", nil); got.status != http.StatusOK || got.body["tokenValid"] != false {
		t.Errorf("under a lost key: %d %s", got.status, got.raw)
	}
	wantError(t, p.bot(http.MethodPost, "/test-message", nil), http.StatusConflict, "CONFLICT", admin.MsgTelegramReconnect.String())
	p.connected()
	p.is(p.bot(http.MethodPost, "/test-message", nil), http.StatusOK, "")
}

// Two Super Admins connect at once: one after the other, and the webhook's
// secret Telegram holds is the one the server knows.
// The same bot is connected again before the first disconnecting got to its
// webhook: the webhook that is there now is the new connection's.
func TestABotConnectedAgainMeanwhileIsNotSilenced(t *testing.T) {
	t.Parallel()
	p := newTelegramPanel(t, apiOptions{})
	p.connected()
	p.newAdmin("second@lookly.uz", adminPassword)
	other, key := p.adminFirstSignIn("second@lookly.uz", adminPassword)
	first := p.code()
	second := authenticatorCode(t, key, p.adminNow())
	ctx := t.Context()
	hold, err := p.pool.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer hold.Rollback(ctx)
	if err := store.New(hold).LockTelegramChange(ctx); err != nil {
		t.Fatal(err)
	}
	waiting := func(n int) {
		t.Helper()
		for range 500 {
			if query[int](p.api, `SELECT count(*)::int FROM pg_locks WHERE locktype = 'advisory' AND NOT granted AND database = (SELECT oid FROM pg_database WHERE datname = current_database())`) == n {
				return
			}
			time.Sleep(10 * time.Millisecond)
		}
		t.Fatalf("%d changes never waited", n)
	}
	// The lock is given in the order it was asked for.
	var wg sync.WaitGroup
	wg.Go(func() {
		if got := p.bot(http.MethodPost, "/disconnect", map[string]any{"code": first}); got.status != http.StatusOK {
			t.Errorf("disconnect: %d %s", got.status, got.raw)
		}
	})
	waiting(1)
	wg.Go(func() {
		if got := p.botAs(other, http.MethodPut, "", map[string]any{"username": "Lookly_Test_bot", "token": botToken, "code": second}); got.status != http.StatusOK {
			t.Errorf("connect: %d %s", got.status, got.raw)
		}
	})
	waiting(2)
	if err := hold.Commit(ctx); err != nil {
		t.Fatal(err)
	}
	wg.Wait()
	if p.rows() != 1 || p.fake.secret("111111111") == "" {
		t.Errorf("%d rows, the webhooks: %v", p.rows(), p.fake.webhooks)
	}
}

func TestTwoChangesOfTheBotAtOnceAreOneAfterTheOther(t *testing.T) {
	t.Parallel()
	p := newTelegramPanel(t, apiOptions{})
	p.newAdmin("second@lookly.uz", adminPassword)
	second, key := p.adminFirstSignIn("second@lookly.uz", adminPassword)
	p.adminLater(31 * time.Second)
	bodies := map[string]map[string]any{
		p.token: {"username": "Lookly_Test_bot", "token": botToken, "code": authenticatorCode(t, p.key, p.adminNow())},
		second:  {"username": "Lookly_Test_bot", "token": botNewToken, "code": authenticatorCode(t, key, p.adminNow())},
	}
	var wg sync.WaitGroup
	for token, body := range bodies {
		wg.Go(func() {
			if got := p.botAs(token, http.MethodPut, "", body); got.status != http.StatusOK {
				t.Errorf("connect: %d %s", got.status, got.raw)
			}
		})
	}
	wg.Wait()
	if got := p.update(p.fake.secret("111111111"), privateMessage(1, 77, "salom", "uz")); got.status != http.StatusOK || got.body["text"] == nil {
		t.Errorf("an update after both: %d %s", got.status, got.raw)
	}
}
