//go:build integration

// The admin panel's system status (B8.7c, docs/plan/B8.md "Tizim holati"):
// every card from what the database, River, the storage check and the
// OpenAI call records say, and the thresholds between the states.

package httpapi_test

import (
	"context"
	"errors"
	"net/http"
	"net/url"
	"os"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"lookly/internal/contracttest"
	"lookly/internal/storage"
)

// statusClock is the clock that times the ping and the storage check; the
// fakes below move it on by what they "take".
type statusClock struct {
	mu  sync.Mutex
	now time.Time
}

func newStatusClock() *statusClock {
	return &statusClock{now: time.Date(2026, 12, 5, 7, 0, 0, 0, time.UTC)}
}

func (c *statusClock) Now() time.Time {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.now
}

func (c *statusClock) advance(d time.Duration) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.now = c.now.Add(d)
}

// fakeCheck is a ping or a storage check that takes a set time, or fails.
type fakeCheck struct {
	clock *statusClock
	mu    sync.Mutex
	takes time.Duration
	err   error
	calls int
}

func (f *fakeCheck) set(takes time.Duration, err error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.takes, f.err = takes, err
}

func (f *fakeCheck) count() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.calls
}

func (f *fakeCheck) Ping(ctx context.Context) error { return f.Check(ctx) }

func (f *fakeCheck) Check(context.Context) error {
	f.mu.Lock()
	f.calls++
	takes, err := f.takes, f.err
	f.mu.Unlock()
	f.clock.advance(takes)
	return err
}

// adminStatus asks for the system status.
func (a *api) adminStatus(token string) answer {
	a.t.Helper()
	got := a.do(call{method: http.MethodGet, path: "/api/admin/v1/status", cookies: adminCookies(token), headers: a.adminHeaders()})
	if got.status != http.StatusOK {
		a.t.Fatalf("status: %d %s", got.status, got.raw)
	}
	return got
}

// riverJob writes a job row; finalized is its end (nil: none).
func (a *api) riverJob(kind, state string, finalized *time.Time) {
	a.t.Helper()
	var end any
	if finalized != nil {
		end = finalized.UTC()
	}
	a.exec(`INSERT INTO river.river_job (state, max_attempts, finalized_at, args, kind) VALUES ($1::river.river_job_state, 1, $2, '{}', $3)`, state, end, kind)
}

// riverLeader makes River's leader one elected at elected whose lease ends
// at expires.
func (a *api) riverLeader(elected, expires time.Time) {
	a.t.Helper()
	a.exec(`DELETE FROM river.river_leader`)
	a.exec(`INSERT INTO river.river_leader (elected_at, expires_at, leader_id, name) VALUES ($1, $2, 'test-leader', 'default')`, elected.UTC(), expires.UTC())
}

// openAICall writes an AI call record.
func (a *api) openAICall(at time.Time, provider, feature, outcome, errorCode string, latencyMs int) {
	a.t.Helper()
	var code any
	if errorCode != "" {
		code = errorCode
	}
	a.exec(`INSERT INTO "AiCall" (at, feature, provider, model, outcome, "errorCode", "latencyMs") VALUES ($1, $2, $3, 'm', $4, $5, $6)`,
		at.UTC(), feature, provider, outcome, code, latencyMs)
}

func at(t time.Time) *time.Time { return &t }

// lastMigration is the number of the newest migration file.
func lastMigration(t *testing.T) int {
	t.Helper()
	files, err := os.ReadDir(contracttest.RepoPath("apps/api/migrations"))
	if err != nil {
		t.Fatal(err)
	}
	number := regexp.MustCompile(`^(\d+)_.*\.sql$`)
	last := 0
	for _, f := range files {
		if m := number.FindStringSubmatch(f.Name()); m != nil {
			n, _ := strconv.Atoi(m[1])
			last = max(last, n)
		}
	}
	return last
}

func TestTheSystemStatusShowsEveryCard(t *testing.T) {
	t.Parallel()
	clock := newStatusClock()
	ping := &fakeCheck{clock: clock, takes: 150 * time.Millisecond}
	check := &fakeCheck{clock: clock, takes: 300 * time.Millisecond}
	a := newAPI(t, apiOptions{statusPing: ping, statusStorage: check.Check, statusClock: clock.Now, minAppVersion: "1.2.0"})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()

	// The worker: elected 10 minutes ago, its lease running, its last
	// heartbeat 25 seconds ago.
	a.riverLeader(noon.Add(-10*time.Minute), noon.Add(10*time.Second))
	a.exec(`INSERT INTO "WorkerHeartbeat" ("beatAt", version) VALUES ($1, 'test')`, noon.Add(-25*time.Second).UTC())
	// The cleanup succeeded 30 minutes ago (and before); the sweep has no
	// success yet, the worker having started 10 minutes ago; the budget
	// check succeeded 30 minutes ago, twice its interval; the end of
	// abandoned answers 2 minutes ago, within its 5.
	a.riverJob("stylist_end_abandoned_answers", "completed", at(noon.Add(-2*time.Minute)))
	a.riverJob("telegram_webhook_check", "completed", at(noon.Add(-3*time.Minute)))
	a.riverJob("telegram_notices", "completed", at(noon.Add(-time.Minute)))
	a.riverJob("payx_check", "completed", at(noon.Add(-time.Minute)))
	a.riverJob("maintenance_cleanup", "completed", at(noon.Add(-90*time.Minute)))
	a.riverJob("maintenance_cleanup", "completed", at(noon.Add(-30*time.Minute)))
	a.riverJob("storage_sweep", "discarded", at(noon.Add(-5*time.Minute)))
	a.riverJob("ai_budget_check", "completed", at(noon.Add(-30*time.Minute)))
	// The queue: two waiting, one retrying, failed ones 23 and 25 hours ago
	// (and the sweep's 5 minutes ago).
	a.riverJob("password_reset_mail", "available", nil)
	a.riverJob("password_reset_mail", "available", nil)
	a.riverJob("account_purge_images", "retryable", nil)
	a.riverJob("password_reset_mail", "discarded", at(noon.Add(-23*time.Hour)))
	a.riverJob("password_reset_mail", "discarded", at(noon.Add(-25*time.Hour)))
	// OpenAI in the last 15 minutes: 5 calls (a cancelled one, another
	// provider's and an older one not counted), one failed (a picture the
	// colour analysis could not use is no failure), median 2 s.
	a.openAICall(noon.Add(-1*time.Minute), "openai", "stylist_chat", "ok", "", 1000)
	a.openAICall(noon.Add(-2*time.Minute), "openai", "outfit_explanation", "ok", "", 3000)
	a.openAICall(noon.Add(-3*time.Minute), "openai", "clothing_analysis", "error", "timeout", 9000)
	a.openAICall(noon.Add(-4*time.Minute), "openai", "color_analysis", "error", "invalid_request", 500)
	a.openAICall(noon.Add(-15*time.Minute), "openai", "stylist_chat", "ok", "", 2000)
	a.openAICall(noon.Add(-5*time.Minute), "openai", "stylist_chat", "error", "cancelled", 40000)
	a.openAICall(noon.Add(-6*time.Minute), "gemini", "stylist_chat", "error", "error", 40000)
	a.openAICall(noon.Add(-15*time.Minute-time.Second), "openai", "stylist_chat", "error", "error", 40000)

	got := a.adminStatus(token)
	checked := clock.Now().Add(-300 * time.Millisecond)
	want := map[string]string{
		"checkedAt": `"` + noon.UTC().Format(time.RFC3339) + `"`,
		"api":       `{"startedAt":"2026-12-01T07:30:00Z","state":"ok","version":"test"}`,
		"database":  `{"pingMs":150,"state":"ok"}`,
		"worker":    `{"beatAt":"` + noon.Add(-25*time.Second).UTC().Format(time.RFC3339) + `","leaderUntil":"` + noon.Add(10*time.Second).UTC().Format(time.RFC3339) + `","state":"ok"}`,
		"storage":   `{"checkMs":300,"checkedAt":"` + checked.Format(time.RFC3339Nano) + `","state":"ok"}`,
		"openai":    `{"calls":5,"failed":1,"medianMs":2000,"state":"ok"}`,
		"jobs": `[{"intervalMinutes":60,"kind":"maintenance_cleanup","lastSuccessAt":"` + noon.Add(-30*time.Minute).UTC().Format(time.RFC3339) + `","state":"ok"},` +
			`{"intervalMinutes":60,"kind":"storage_sweep","lastSuccessAt":null,"state":"unknown"},` +
			`{"intervalMinutes":15,"kind":"ai_budget_check","lastSuccessAt":"` + noon.Add(-30*time.Minute).UTC().Format(time.RFC3339) + `","state":"ok"},` +
			`{"intervalMinutes":60,"kind":"wardrobe_remove_rejected_uploads","lastSuccessAt":null,"state":"unknown"},` +
			`{"intervalMinutes":5,"kind":"stylist_end_abandoned_answers","lastSuccessAt":"` + noon.Add(-2*time.Minute).UTC().Format(time.RFC3339) + `","state":"ok"},` +
			`{"intervalMinutes":5,"kind":"telegram_webhook_check","lastSuccessAt":"` + noon.Add(-3*time.Minute).UTC().Format(time.RFC3339) + `","state":"ok"},` +
			`{"intervalMinutes":1,"kind":"telegram_notices","lastSuccessAt":"` + noon.Add(-time.Minute).UTC().Format(time.RFC3339) + `","state":"ok"},` +
			`{"intervalMinutes":1,"kind":"payx_check","lastSuccessAt":"` + noon.Add(-time.Minute).UTC().Format(time.RFC3339) + `","state":"ok"}]`,
		"queue": `{"failed24h":2,"retrying":1,"waiting":2}`,
		// No platform policy is set: the per-platform minimums are none;
		// the server setting applies only to requests that name no
		// platform (docs/plan/P0-app-policy.md).
		"versions":  `{"android":null,"ios":null,"minAppVersion":"1.2.0","schema":` + strconv.Itoa(lastMigration(t)) + `,"server":"test"}`,
		"appPolicy": `{"invalidKeys":[],"policy":"ok","since":"2026-12-01T07:30:00Z","state":"ok"}`,
	}
	for key, w := range want {
		if g := jsonText(t, got.body[key]); g != w {
			t.Errorf("%s: %s, want %s", key, g, w)
		}
	}

	// An Admin reads it too. The storage was checked once: its result is
	// kept 60 seconds, then checked again.
	a.newAdminWithRole("helper@lookly.uz")
	helper, _ := a.adminFirstSignIn("helper@lookly.uz", adminPassword)
	clock.advance(59 * time.Second)
	a.adminStatus(helper)
	if n := check.count(); n != 1 {
		t.Errorf("the storage was checked %d times in 60 seconds", n)
	}
	clock.advance(time.Second)
	a.adminStatus(helper)
	if n := check.count(); n != 2 {
		t.Errorf("after 60 seconds the storage was checked %d times in all, want 2", n)
	}
}

func TestTheSystemStatusThresholds(t *testing.T) {
	t.Parallel()
	clock := newStatusClock()
	ping := &fakeCheck{clock: clock}
	check := &fakeCheck{clock: clock}
	a := newAPI(t, apiOptions{statusPing: ping, statusStorage: check.Check, statusClock: clock.Now})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	card := func(key string) string {
		t.Helper()
		return jsonText(t, a.adminStatus(token).body[key])
	}

	// The database: 200 ms is ok, over it slow, failing down.
	for _, c := range []struct {
		takes time.Duration
		err   error
		want  string
	}{
		{200 * time.Millisecond, nil, `{"pingMs":200,"state":"ok"}`},
		{201 * time.Millisecond, nil, `{"pingMs":201,"state":"slow"}`},
		{0, errors.New("no answer"), `{"pingMs":null,"state":"down"}`},
	} {
		ping.set(c.takes, c.err)
		if got := card("database"); got != c.want {
			t.Errorf("a ping of %v (%v): %s, want %s", c.takes, c.err, got, c.want)
		}
	}
	if !strings.Contains(a.logs(), `"msg":"system status: the database ping failed","err":"no answer"`) {
		t.Errorf("the failed ping is not logged with its cause: %s", a.logs())
	}
	ping.set(0, nil)

	// The storage: 2 s is ok, over it slow, over 10 s or failing down; each
	// result is kept 60 seconds.
	for _, c := range []struct {
		takes time.Duration
		err   error
		state string
		ms    any
	}{
		{2 * time.Second, nil, "ok", 2000.0},
		{2*time.Second + time.Millisecond, nil, "slow", 2001.0},
		{10 * time.Second, nil, "slow", 10000.0},
		{10*time.Second + time.Millisecond, nil, "down", nil},
		{time.Second, errors.New("refused"), "down", nil},
	} {
		clock.advance(time.Minute)
		check.set(c.takes, c.err)
		got := a.adminStatus(token).body["storage"].(map[string]any)
		if got["state"] != c.state || got["checkMs"] != c.ms {
			t.Errorf("a check of %v (%v): %v, want %s and %v ms", c.takes, c.err, got, c.state, c.ms)
		}
	}
	check.set(0, nil)
	clock.advance(30 * time.Second)
	if got := a.adminStatus(token).body["storage"].(map[string]any)["state"]; got != "down" {
		t.Errorf("within 60 seconds the last check's result: %v, want down", got)
	}

	// The worker and its jobs. Every job succeeded just now first.
	worker := func() string {
		t.Helper()
		return a.adminStatus(token).body["worker"].(map[string]any)["state"].(string)
	}
	jobs := func() []string {
		t.Helper()
		var out []string
		for _, j := range a.adminStatus(token).body["jobs"].([]any) {
			out = append(out, j.(map[string]any)["state"].(string))
		}
		return out
	}
	for _, kind := range []string{"maintenance_cleanup", "storage_sweep", "ai_budget_check", "wardrobe_remove_rejected_uploads", "stylist_end_abandoned_answers", "telegram_webhook_check", "telegram_notices", "payx_check"} {
		a.riverJob(kind, "completed", at(noon.Add(-time.Minute)))
	}
	if got := worker(); got != "down" {
		t.Errorf("no leader: the worker is %s, want down", got)
	}
	if got := card("worker"); got != `{"beatAt":null,"leaderUntil":null,"state":"down"}` {
		t.Errorf("no leader, no heartbeat: %s", got)
	}
	a.riverLeader(noon.Add(-time.Hour), noon.Add(-2*time.Minute+time.Second))
	if got := worker(); got != "ok" {
		t.Errorf("a lease that ended 1:59 ago: the worker is %s, want ok", got)
	}
	// The heartbeat is shown, and does not change the state: an old one
	// leaves an ok worker ok.
	a.exec(`INSERT INTO "WorkerHeartbeat" ("beatAt", version) VALUES ($1, 'test')`, noon.Add(-time.Hour).UTC())
	if got, w := card("worker"), `{"beatAt":"`+noon.Add(-time.Hour).UTC().Format(time.RFC3339)+`","leaderUntil":"`+noon.Add(-2*time.Minute+time.Second).UTC().Format(time.RFC3339)+`","state":"ok"}`; got != w {
		t.Errorf("an hour-old heartbeat: %s, want %s", got, w)
	}
	a.riverLeader(noon.Add(-time.Hour), noon.Add(-2*time.Minute))
	if got := worker(); got != "down" {
		t.Errorf("a lease that ended 2 minutes ago: the worker is %s, want down", got)
	}
	a.riverLeader(noon.Add(-3*time.Hour), noon.Add(10*time.Second))
	a.exec(`DELETE FROM river.river_job WHERE kind = 'ai_budget_check'`)
	a.riverJob("ai_budget_check", "completed", at(noon.Add(-30*time.Minute-time.Second)))
	if got, w := jobs(), "ok ok down ok ok ok ok ok"; strings.Join(got, " ") != w {
		t.Errorf("a budget check late by over twice its interval: %v, want %s", got, w)
	}
	if got := worker(); got != "down" {
		t.Errorf("a job down: the worker is %s, want down", got)
	}
	// The notifications run each minute and are not tried again: one run that
	// failed is not down, five minutes without a success are.
	a.exec(`DELETE FROM river.river_job WHERE kind IN ('ai_budget_check', 'telegram_notices')`)
	a.riverJob("ai_budget_check", "completed", at(noon))
	a.riverJob("telegram_notices", "completed", at(noon.Add(-5*time.Minute)))
	if got, w := jobs(), "ok ok ok ok ok ok ok ok"; strings.Join(got, " ") != w || worker() != "ok" {
		t.Errorf("notifications 5 minutes ago: %v, want %s", got, w)
	}
	a.exec(`DELETE FROM river.river_job WHERE kind = 'telegram_notices'`)
	a.riverJob("telegram_notices", "completed", at(noon.Add(-5*time.Minute-time.Second)))
	if got, w := jobs(), "ok ok ok ok ok ok down ok"; strings.Join(got, " ") != w || worker() != "down" {
		t.Errorf("notifications over 5 minutes ago: %v, want %s", got, w)
	}
	a.exec(`DELETE FROM river.river_job WHERE kind = 'telegram_notices'`)
	a.riverJob("telegram_notices", "completed", at(noon))
	// No success recorded: unknown while the leader was elected less than
	// twice the interval ago, down after.
	a.exec(`DELETE FROM river.river_job WHERE kind = 'storage_sweep'`)
	a.exec(`DELETE FROM river.river_job WHERE kind = 'ai_budget_check'`)
	a.riverJob("ai_budget_check", "completed", at(noon))
	a.riverLeader(noon.Add(-2*time.Hour+time.Second), noon.Add(10*time.Second))
	if got, w := jobs(), "ok unknown ok ok ok ok ok ok"; strings.Join(got, " ") != w {
		t.Errorf("a sweep not yet run, the worker up 1:59:59: %v, want %s", got, w)
	}
	if got := worker(); got != "ok" {
		t.Errorf("a job not yet run: the worker is %s, want ok", got)
	}
	a.riverLeader(noon.Add(-2*time.Hour), noon.Add(10*time.Second))
	if got, w := jobs(), "ok down ok ok ok ok ok ok"; strings.Join(got, " ") != w {
		t.Errorf("a sweep not run in the worker's 2 hours: %v, want %s", got, w)
	}
	a.exec(`DELETE FROM river.river_leader`)
	if got, w := jobs(), "ok down ok ok ok ok ok ok"; strings.Join(got, " ") != w {
		t.Errorf("a sweep not run and no leader: %v, want %s", got, w)
	}

	// OpenAI.
	for _, c := range []struct {
		name  string
		calls [][2]any // outcome, latency
		want  string
	}{
		{"no call", nil, `{"calls":0,"failed":0,"medianMs":null,"state":"unknown"}`},
		{"all of 3 failed", [][2]any{{"error", 100}, {"error", 100}, {"error", 100}}, `{"calls":3,"failed":3,"medianMs":100,"state":"down"}`},
		{"all of 2 failed", [][2]any{{"error", 100}, {"error", 100}}, `{"calls":2,"failed":2,"medianMs":100,"state":"slow"}`},
		{"1 of 4 failed", [][2]any{{"error", 100}, {"ok", 100}, {"ok", 100}, {"ok", 100}}, `{"calls":4,"failed":1,"medianMs":100,"state":"slow"}`},
		{"1 of 5 failed", [][2]any{{"error", 100}, {"ok", 100}, {"ok", 100}, {"ok", 100}, {"ok", 100}}, `{"calls":5,"failed":1,"medianMs":100,"state":"ok"}`},
		{"a median of 15 s", [][2]any{{"ok", 15000}}, `{"calls":1,"failed":0,"medianMs":15000,"state":"ok"}`},
		{"a median over 15 s", [][2]any{{"ok", 15001}}, `{"calls":1,"failed":0,"medianMs":15001,"state":"slow"}`},
		{"a median of two", [][2]any{{"ok", 1000}, {"ok", 2001}}, `{"calls":2,"failed":0,"medianMs":1501,"state":"ok"}`},
	} {
		a.exec(`DELETE FROM "AiCall"`)
		for _, call := range c.calls {
			code := ""
			if call[0] == "error" {
				code = "error"
			}
			a.openAICall(noon.Add(-time.Minute), "openai", "stylist_chat", call[0].(string), code, call[1].(int))
		}
		if got := card("openai"); got != c.want {
			t.Errorf("%s: %s, want %s", c.name, got, c.want)
		}
	}
}

// A store with no check (neither the local directory nor R2) is unknown;
// the real local check passes.
func TestTheStorageCardWithoutAndWithTheRealCheck(t *testing.T) {
	t.Parallel()
	local, err := storage.NewLocal(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	a := newAPI(t, apiOptions{images: struct{ storage.Store }{local}})
	if got := a.adminStatus(a.signedInAdmin()).body["storage"].(map[string]any); got["state"] != "unknown" || got["checkMs"] != nil {
		t.Errorf("a store with no check: %v", got)
	}
	b := newAPI(t, apiOptions{})
	if got := b.adminStatus(b.signedInAdmin()).body["storage"].(map[string]any); got["state"] != "ok" || got["checkMs"] == nil {
		t.Errorf("the local directory: %v", got)
	}
}

// OpenAI's card counts a failure as the AI centre's "Xatolar" does (the
// rule is written in both queries): every outcome and error code, in a
// colour analysis and in another part, gives the same count.
func TestTheStatusCountsAFailureAsTheAICentreDoes(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	for _, feature := range []string{"color_analysis", "stylist_chat"} {
		for _, outcome := range []string{"ok", "error", "timeout"} {
			for _, code := range []string{"", "cancelled", "invalid_request", "error", "rate_limited", "timeout"} {
				a.openAICall(noon.Add(-time.Minute), "openai", feature, outcome, code, 100)
			}
		}
	}
	centre := a.adminAI(token, url.Values{"period": {"today"}})
	a.is(centre, http.StatusOK, "")
	want := centre.body["totals"].(map[string]any)["failures"]
	got := a.adminStatus(token).body["openai"].(map[string]any)["failed"]
	if got != want || want == 0.0 {
		t.Errorf("the status counts %v failures, the AI centre %v", got, want)
	}
}

// Without River's tables (the API runs before River's migrations) the
// status cannot be read: the request fails, and the cause is logged.
func TestTheStatusFailsWithoutTheWorkersTables(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{queue: brokenQueue{}})
	got := a.do(call{method: http.MethodGet, path: "/api/admin/v1/status", cookies: adminCookies(a.signedInAdmin()), headers: a.adminHeaders()})
	a.is(got, http.StatusInternalServerError, "INTERNAL")
	if !strings.Contains(a.logs(), "read the worker's leader") {
		t.Errorf("the cause is not logged: %s", a.logs())
	}
}
