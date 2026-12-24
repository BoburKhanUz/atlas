//go:build integration

package httpapi_test

import (
	"encoding/json"
	"net/http"
	"net/url"
	"os"
	"slices"
	"strings"
	"testing"
	"time"

	"lookly/internal/admin"
	"lookly/internal/config"
	"lookly/internal/contracttest"
)

// The AI centre (B8.4, docs/plan/B8.md: AI markazi): its figures against
// AI call records counted by hand, per period of Tashkent days.

// aiCall is one seeded AI call record.
type aiCall struct {
	at                       time.Time
	feature, provider, model string
	outcome, errorCode       string // errorCode "" for none
	latencyMs                int
	in, out                  int    // 0: not reported
	cost                     string // "" for none
}

func (a *api) seedAICalls(calls ...aiCall) {
	a.t.Helper()
	for _, c := range calls {
		var code, cost any
		var in, out any
		if c.errorCode != "" {
			code = c.errorCode
		}
		if c.cost != "" {
			cost = c.cost
		}
		if c.in != 0 {
			in, out = c.in, c.out
		}
		a.exec(`INSERT INTO "AiCall" ("at", "feature", "provider", "model", "outcome", "errorCode", "latencyMs", "inputTokens", "outputTokens", "costUsd")
			VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10::text::numeric)`,
			c.at.UTC(), c.feature, c.provider, c.model, c.outcome, code, c.latencyMs, in, out, cost)
	}
}

func (a *api) adminAI(token string, query url.Values) answer {
	a.t.Helper()
	path := "/api/admin/v1/ai"
	if len(query) > 0 {
		path += "?" + query.Encode()
	}
	return a.do(call{method: http.MethodGet, path: path, contract: "/api/admin/v1/ai", cookies: adminCookies(token), headers: a.adminHeaders()})
}

// jsonOf is v as compact JSON, for comparing an answer's part with a
// literal.
func jsonOf(t *testing.T, v any) string {
	t.Helper()
	b, err := json.Marshal(v)
	if err != nil {
		t.Fatal(err)
	}
	return string(b)
}

func TestTheAICentreCountsThePeriodsRecords(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	today := noon.Add(-12 * time.Hour) // the Tashkent day's start
	at := func(days, minute int) time.Time {
		return today.AddDate(0, 0, -days).Add(time.Hour + time.Duration(minute)*time.Minute)
	}
	a.seedAICalls(
		// Today.
		aiCall{at(0, 1), "stylist_chat", "openai", "gpt-5-mini", "ok", "", 1000, 1000, 200, "0.004"},
		aiCall{at(0, 2), "stylist_chat", "openai", "gpt-5-mini", "error", "rate_limited", 200, 0, 0, ""},
		aiCall{at(0, 3), "stylist_chat", "openai", "gpt-5-mini", "error", "cancelled", 5000, 0, 0, ""},
		aiCall{at(0, 4), "clothing_analysis", "openai", "gpt-5", "timeout", "timeout", 30000, 0, 0, ""},
		aiCall{at(0, 5), "color_analysis", "deterministic", "color-analysis-v2", "ok", "", 50, 0, 0, ""},
		aiCall{at(0, 6), "color_analysis", "deterministic", "color-analysis-v2", "error", "invalid_request", 40, 0, 0, ""},
		// Three days ago: in 7 kun, not today.
		aiCall{at(3, 0), "outfit_explanation", "openai", "gpt-5-mini", "ok", "", 2000, 500, 100, "0.001"},
		// Eight days ago: the 7 days before 7 kun, and in 30 kun.
		aiCall{at(8, 0), "stylist_chat", "openai", "gpt-5-mini", "ok", "", 1500, 800, 100, "0.002"},
		// 31 days ago: outside 30 kun, in the 30 days before.
		aiCall{at(31, 0), "stylist_chat", "openai", "gpt-5-mini", "error", "auth", 300, 0, 0, ""},
	)

	got := a.adminAI(token, url.Values{"period": {"today"}})
	a.is(got, http.StatusOK, "")
	period := got.body["period"].(map[string]any)
	if period["key"] != "today" || period["from"] != today.UTC().Format(time.RFC3339) || period["to"] != noon.UTC().Format(time.RFC3339) {
		t.Errorf("period %v, want today from %s to %s", period, today.UTC(), noon.UTC())
	}
	// 6 calls, 2 failed (rate_limited, timeout; not the cancelled one, not
	// the colour analysis's unusable selfie) of the 5 not cancelled; time
	// (1000+200+30000+50+40)/5 = 6258 ms.
	figures := func(calls, failures int, share, avg any, in, out int, cost any) string {
		return jsonOf(t, map[string]any{"calls": calls, "failures": failures, "failureShare": share, "avgLatencyMs": avg, "inputTokens": in, "outputTokens": out, "costUsd": cost})
	}
	if want := figures(6, 2, 0.4, 6258, 1000, 200, 0.004); jsonOf(t, got.body["totals"]) != want {
		t.Errorf("today's totals %s, want %s", jsonOf(t, got.body["totals"]), want)
	}
	if want := figures(0, 0, nil, nil, 0, 0, 0); jsonOf(t, got.body["previous"]) != want {
		t.Errorf("yesterday %s, want %s", jsonOf(t, got.body["previous"]), want)
	}
	wantParts := jsonOf(t, []any{
		map[string]any{"feature": "clothing_analysis", "figures": json.RawMessage(figures(1, 1, 1, 30000, 0, 0, 0))},
		map[string]any{"feature": "outfit_explanation", "figures": json.RawMessage(figures(0, 0, nil, nil, 0, 0, 0))},
		map[string]any{"feature": "stylist_chat", "figures": json.RawMessage(figures(3, 1, 0.5, 600, 1000, 200, 0.004))},
		map[string]any{"feature": "color_analysis", "figures": json.RawMessage(figures(2, 0, 0, 45, 0, 0, 0))},
		map[string]any{"feature": "purchase_check", "figures": json.RawMessage(figures(0, 0, nil, nil, 0, 0, 0))},
	})
	if jsonOf(t, got.body["parts"]) != wantParts {
		t.Errorf("today's parts:\n%s\nwant:\n%s", jsonOf(t, got.body["parts"]), wantParts)
	}

	// 7 kun: today and three days ago; before it, the call of eight days ago.
	week := a.adminAI(token, nil) // 7d is the default
	a.is(week, http.StatusOK, "")
	if week.body["period"].(map[string]any)["key"] != "7d" || week.body["period"].(map[string]any)["from"] != today.AddDate(0, 0, -6).UTC().Format(time.RFC3339) {
		t.Errorf("the week %v", week.body["period"])
	}
	// 7 calls, 2 failed of 6; (31290+2000)/6 = 5548.3 ms.
	if want := figures(7, 2, 2.0/6, 5548, 1500, 300, 0.005); jsonOf(t, week.body["totals"]) != want {
		t.Errorf("the week's totals %s, want %s", jsonOf(t, week.body["totals"]), want)
	}
	if want := figures(1, 0, 0, 1500, 800, 100, 0.002); jsonOf(t, week.body["previous"]) != want {
		t.Errorf("the week before %s, want %s", jsonOf(t, week.body["previous"]), want)
	}
	wantModels := jsonOf(t, []any{
		map[string]any{"provider": "openai", "model": "gpt-5-mini", "figures": json.RawMessage(figures(4, 1, 1.0/3, 1067, 1500, 300, 0.005))},
		map[string]any{"provider": "deterministic", "model": "color-analysis-v2", "figures": json.RawMessage(figures(2, 0, 0, 45, 0, 0, 0))},
		map[string]any{"provider": "openai", "model": "gpt-5", "figures": json.RawMessage(figures(1, 1, 1, 30000, 0, 0, 0))},
	})
	if jsonOf(t, week.body["models"]) != wantModels {
		t.Errorf("the week's models:\n%s\nwant:\n%s", jsonOf(t, week.body["models"]), wantModels)
	}

	// 30 kun: everything but the call of 31 days ago, which is the 30 days before.
	month := a.adminAI(token, url.Values{"period": {"30d"}})
	a.is(month, http.StatusOK, "")
	if want := figures(8, 2, 2.0/7, 4970, 2300, 400, 0.007); jsonOf(t, month.body["totals"]) != want {
		t.Errorf("30 days' totals %s, want %s", jsonOf(t, month.body["totals"]), want)
	}
	if want := figures(1, 1, 1, 300, 0, 0, 0); jsonOf(t, month.body["previous"]) != want {
		t.Errorf("the 30 days before %s, want %s", jsonOf(t, month.body["previous"]), want)
	}

	// The last failures, any time, newest first: no cancelled call, no
	// unusable selfie; no user and no text.
	wantFailures := jsonOf(t, []any{
		map[string]any{"at": at(0, 4).UTC().Format(time.RFC3339), "feature": "clothing_analysis", "provider": "openai", "model": "gpt-5", "outcome": "timeout", "errorCode": "timeout", "latencyMs": 30000},
		map[string]any{"at": at(0, 2).UTC().Format(time.RFC3339), "feature": "stylist_chat", "provider": "openai", "model": "gpt-5-mini", "outcome": "error", "errorCode": "rate_limited", "latencyMs": 200},
		map[string]any{"at": at(31, 0).UTC().Format(time.RFC3339), "feature": "stylist_chat", "provider": "openai", "model": "gpt-5-mini", "outcome": "error", "errorCode": "auth", "latencyMs": 300},
	})
	if jsonOf(t, got.body["recentFailures"]) != wantFailures {
		t.Errorf("the last failures:\n%s\nwant:\n%s", jsonOf(t, got.body["recentFailures"]), wantFailures)
	}

	// A successful call of a real provider without a cost (its prices are
	// not configured): that part's, that model's and the total cost are
	// unknown, never 0; the rest stay known.
	a.seedAICalls(aiCall{at(0, 7), "outfit_explanation", "openai", "gpt-5-nano", "ok", "", 900, 400, 50, ""})
	unknown := a.adminAI(token, url.Values{"period": {"today"}})
	a.is(unknown, http.StatusOK, "")
	if cost, ok := unknown.body["totals"].(map[string]any)["costUsd"]; !ok || cost != nil {
		t.Errorf("the total cost %v, want null", cost)
	}
	parts := unknown.body["parts"].([]any)
	if parts[1].(map[string]any)["figures"].(map[string]any)["costUsd"] != nil || parts[2].(map[string]any)["figures"].(map[string]any)["costUsd"] != 0.004 {
		t.Errorf("parts' costs %s", jsonOf(t, parts))
	}
}

func TestTheAICentreBudgetIsTheMonthsCostAgainstTheSetting(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	monthStart := time.Date(noon.Year(), noon.Month(), 1, 0, 0, 0, 0, tashkentZone)
	month := noon.Format("2006-01")

	// Not set, and nothing spent.
	none := a.adminAI(token, nil)
	a.is(none, http.StatusOK, "")
	if want := `{"budgetUsd":null,"costUsd":0,"month":"` + month + `","share":null}`; jsonOf(t, none.body["budget"]) != want {
		t.Errorf("no budget: %s, want %s", jsonOf(t, none.body["budget"]), want)
	}

	// This month's calls count; the last minute of the month before does not.
	a.seedAICalls(
		aiCall{monthStart.Add(time.Minute), "stylist_chat", "openai", "gpt-5-mini", "ok", "", 100, 10, 10, "7.25"},
		aiCall{monthStart.Add(2 * time.Minute), "clothing_analysis", "openai", "gpt-5", "ok", "", 100, 10, 10, "0.25"},
		aiCall{monthStart.Add(-time.Minute), "stylist_chat", "openai", "gpt-5-mini", "ok", "", 100, 10, 10, "100"},
	)
	a.exec(`INSERT INTO "AppSetting" (key, value) VALUES ('ai.monthlyBudgetUsd', '10')`)
	set := a.adminAI(token, nil)
	a.is(set, http.StatusOK, "")
	if want := `{"budgetUsd":10,"costUsd":7.5,"month":"` + month + `","share":0.75}`; jsonOf(t, set.body["budget"]) != want {
		t.Errorf("the budget: %s, want %s", jsonOf(t, set.body["budget"]), want)
	}

	// A month's cost that is not known gives no share.
	a.seedAICalls(aiCall{monthStart.Add(3 * time.Minute), "stylist_chat", "openai", "gpt-5-mini", "ok", "", 100, 10, 10, ""})
	unknown := a.adminAI(token, nil)
	if want := `{"budgetUsd":10,"costUsd":null,"month":"` + month + `","share":null}`; jsonOf(t, unknown.body["budget"]) != want {
		t.Errorf("an unknown cost: %s, want %s", jsonOf(t, unknown.body["budget"]), want)
	}

	// A stored budget that is not a whole number of 1 to 100 000 dollars is
	// served as not set, and logged by its key.
	for _, bad := range []string{"0", "100001", "12.5", "ten", ""} {
		a.exec(`UPDATE "AppSetting" SET value = $1 WHERE key = 'ai.monthlyBudgetUsd'`, bad)
		got := a.adminAI(token, nil)
		a.is(got, http.StatusOK, "")
		if b := got.body["budget"].(map[string]any); b["budgetUsd"] != nil || b["share"] != nil {
			t.Errorf("stored %q: %v, want no budget", bad, b)
		}
	}
	if !strings.Contains(a.logs(), `"key":"ai.monthlyBudgetUsd"`) {
		t.Errorf("the invalid budget was not logged: %s", a.logs())
	}
}

func TestTheAICentreShowsTheSettingsNeverAKey(t *testing.T) {
	t.Parallel()
	settings := testAI(t)
	settings.Stylist = config.AIRoute{Provider: config.AIOpenAI, Model: "gpt-stylist-test", APIKey: "fake-openai-key-never-shown", Timeout: 5 * time.Second, Source: "AI_STYLIST"}
	// Each approved provider says whether its key is set: OpenAI's is,
	// Gemini's is not.
	settings.Approved = []string{config.AIGemini, config.AIOpenAI}
	settings.KeySet = map[string]bool{config.AIGemini: false, config.AIOpenAI: true}
	a := newAPI(t, apiOptions{ai: &settings})
	token := a.signedInAdmin()
	// A user's private life is nowhere in the answer (the plan's privacy
	// check of every admin answer; the AI centre reads no user table).
	phone := a.mobileRegister(nil)
	a.seedPrivateLife(a.userID(phone.email))
	got := a.adminAI(token, nil)
	a.is(got, http.StatusOK, "")
	noPrivateData(t, "the AI centre", got, phone.email)
	want := jsonOf(t, map[string]any{
		"routes": []any{
			map[string]any{"feature": "clothing_analysis", "provider": "mock", "model": "mock"},
			map[string]any{"feature": "outfit_explanation", "provider": "mock", "model": "mock"},
			map[string]any{"feature": "stylist_chat", "provider": "openai", "model": "gpt-stylist-test"},
			map[string]any{"feature": "color_analysis", "provider": "deterministic", "model": "color-analysis-v2"},
			map[string]any{"feature": "purchase_check", "provider": "mock", "model": "mock"},
		},
		"keys":           []any{map[string]any{"provider": "gemini", "set": false}, map[string]any{"provider": "openai", "set": true}},
		"promptVersions": map[string]any{"stylist": "v2", "clothingAnalysis": "v2", "outfitRanking": "v2", "outfitEngine": "outfit-engine-v2", "colorAnalysis": "color-analysis-v2"},
		"dailyLimits": []any{
			map[string]any{"feature": "clothing_analysis", "limit": 30},
			map[string]any{"feature": "outfit_explanation", "limit": 10},
			map[string]any{"feature": "stylist_chat", "limit": 10},
			map[string]any{"feature": "color_analysis", "limit": 10},
			map[string]any{"feature": "purchase_check", "limit": 5},
		},
	})
	if jsonOf(t, got.body["settings"]) != want {
		t.Errorf("settings:\n%s\nwant:\n%s", jsonOf(t, got.body["settings"]), want)
	}
	if strings.Contains(string(got.raw), "fake-openai-key") {
		t.Error("the answer holds the key")
	}
}

func TestTheAICentreRefusesABadPeriodAndAnyoneSignedOut(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	for _, bad := range []string{"1y", "", "TODAY"} {
		got := a.adminAI(token, url.Values{"period": {bad}})
		if got.status != http.StatusBadRequest || got.body["code"] != "VALIDATION_ERROR" {
			t.Errorf("period %q: %d %s, want 400 VALIDATION_ERROR", bad, got.status, got.raw)
		}
	}
	// The gate's periods are the contract's: each answers (the answer's
	// period is checked against the contract's list) and none is missing.
	raw, err := os.ReadFile(contracttest.RepoPath("docs/api/openapi.json"))
	if err != nil {
		t.Fatal(err)
	}
	var doc struct {
		Components struct {
			Schemas map[string]json.RawMessage `json:"schemas"`
		} `json:"components"`
	}
	var period struct {
		Properties struct {
			Key struct {
				Enum []string `json:"enum"`
			} `json:"key"`
		} `json:"properties"`
	}
	if err := json.Unmarshal(raw, &doc); err != nil {
		t.Fatal(err)
	}
	if err := json.Unmarshal(doc.Components.Schemas["AdminAiPeriod"], &period); err != nil {
		t.Fatal(err)
	}
	if contract := period.Properties.Key.Enum; !slices.Equal(contract, admin.AIPeriodKeys()) {
		t.Errorf("the contract's periods %v, the gate's %v", contract, admin.AIPeriodKeys())
	}
	for _, key := range admin.AIPeriodKeys() {
		if got := a.adminAI(token, url.Values{"period": {key}}); got.status != http.StatusOK {
			t.Errorf("period %q: %d %s", key, got.status, got.raw)
		}
	}
	if got := a.adminAI("", nil); got.status != http.StatusUnauthorized {
		t.Errorf("signed out: %d %s", got.status, got.raw)
	}
	// A user's session is no admin session.
	m := a.mobileRegister(nil)
	if got := a.do(call{method: http.MethodGet, path: "/api/admin/v1/ai", mobile: true, bearer: m.accessToken}); got.status != http.StatusUnauthorized {
		t.Errorf("a user: %d %s", got.status, got.raw)
	}
}

// The periods are [from, to): a record at a period's first instant is in
// it, one a microsecond before is not. The period before starts as many
// days earlier and is as long as the period so far: today until noon is
// compared with yesterday until noon. An Admin (not only a Super Admin)
// reads it.
func TestTheAICentrePeriodsAreHalfOpenAndTheSameLength(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	a.newAdmin(adminEmail, adminPassword)
	a.newAdminWithRole("helper@lookly.uz")
	token, _ := a.adminFirstSignIn("helper@lookly.uz", adminPassword)
	today := noon.Add(-12 * time.Hour)
	weekFrom := today.AddDate(0, 0, -6)
	ok := func(at time.Time, latency int) aiCall {
		return aiCall{at, "stylist_chat", "openai", "gpt-5-mini", "ok", "", latency, 10, 10, "0.001"}
	}
	a.seedAICalls(
		ok(today, 100),                                     // today's first instant: today
		ok(today.Add(-time.Microsecond), 200),              // yesterday's last: yesterday, after noon
		ok(today.Add(-12*time.Hour), 300),                  // yesterday at noon: not before it
		ok(today.Add(-12*time.Hour-time.Microsecond), 400), // yesterday just before noon
		ok(today.Add(-24*time.Hour), 500),                  // yesterday's first instant
		ok(weekFrom, 600),                                  // the week's first instant
		ok(weekFrom.Add(-time.Microsecond), 700),           // after the week before's noon
		ok(weekFrom.AddDate(0, 0, -7), 800),                // the week before's first instant
	)

	day := a.adminAI(token, url.Values{"period": {"today"}})
	a.is(day, http.StatusOK, "")
	calls := func(got answer, part string) any { return got.body[part].(map[string]any)["calls"] }
	avg := func(got answer, part string) any { return got.body[part].(map[string]any)["avgLatencyMs"] }
	// Today: 100. Yesterday until noon: 400 and 500.
	if calls(day, "totals") != 1.0 || avg(day, "totals") != 100.0 || calls(day, "previous") != 2.0 || avg(day, "previous") != 450.0 {
		t.Errorf("today %v, yesterday until noon %v", day.body["totals"], day.body["previous"])
	}

	// The week (6.5 days so far): 100 to 600. The week before until the
	// same time: 800 (700 is after its noon).
	week := a.adminAI(token, nil)
	a.is(week, http.StatusOK, "")
	if calls(week, "totals") != 6.0 || calls(week, "previous") != 1.0 || avg(week, "previous") != 800.0 {
		t.Errorf("the week %v, the week before %v", week.body["totals"], week.body["previous"])
	}
}

// The last failures are the 20 newest, with the same failure rule as the
// figures: a colour analysis's unusable picture (invalid_request, error)
// and a cancelled call are not failures.
func TestTheAICentreListsTheLast20Failures(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	var calls []aiCall
	for i := range 21 { // i minutes before noon, latency i
		calls = append(calls, aiCall{noon.Add(-time.Duration(i+1) * time.Minute), "stylist_chat", "openai", "gpt-5-mini", "error", "server", i, 0, 0, ""})
	}
	calls = append(calls,
		aiCall{noon.Add(-10 * time.Second), "color_analysis", "deterministic", "color-analysis-v2", "error", "error", 5, 0, 0, ""},
		aiCall{noon.Add(-20 * time.Second), "color_analysis", "deterministic", "color-analysis-v2", "error", "invalid_request", 5, 0, 0, ""},
		aiCall{noon.Add(-30 * time.Second), "stylist_chat", "openai", "gpt-5-mini", "error", "cancelled", 5, 0, 0, ""},
	)
	a.seedAICalls(calls...)

	got := a.adminAI(token, url.Values{"period": {"today"}})
	a.is(got, http.StatusOK, "")
	failures := got.body["recentFailures"].([]any)
	if len(failures) != 20 {
		t.Fatalf("%d failures, want 20: %s", len(failures), got.raw)
	}
	for i, f := range failures {
		if m := f.(map[string]any); m["errorCode"] != "server" || m["latencyMs"] != float64(i) {
			t.Errorf("failure %d: %v, want the stylist's %d minutes before noon", i, m, i+1)
		}
	}
	// 24 calls, 21 failures of the 23 not cancelled.
	totals := got.body["totals"].(map[string]any)
	if totals["calls"] != 24.0 || totals["failures"] != 21.0 || totals["failureShare"] != 21.0/23 {
		t.Errorf("totals %v", totals)
	}
}
