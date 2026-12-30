//go:build integration

package stylist_test

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/ai"
	"lookly/internal/config"
	"lookly/internal/dbtest"
	"lookly/internal/idempotency"
	"lookly/internal/jobs"
	"lookly/internal/quota"
	"lookly/internal/stylist"
	"lookly/migrations"
)

// The stylist's answer prepared by the worker (docs/plan/B12-2.md), against
// PostgreSQL, the day's quota and River's tables, with the model faked: the
// message is stored answering with its job, the job's answer ends it.

// fakeText answers each request with the next of its answers; as the real
// client, it sends nothing without the request's permit.
type fakeText struct {
	provider string
	mu       sync.Mutex
	answers  []func() (ai.TextResult, error)
	asked    [][]ai.Message
}

func (f *fakeText) TextProviderOf(ai.Feature) (string, string) { return f.provider, "model-test" }

func (f *fakeText) GenerateText(ctx context.Context, _ ai.Feature, r ai.TextRequest) (ai.TextResult, error) {
	if err := r.Permit.Check(ctx); err != nil {
		return ai.TextResult{}, err
	}
	f.mu.Lock()
	defer f.mu.Unlock()
	f.asked = append(f.asked, r.Messages)
	if len(f.answers) == 0 {
		return ai.TextResult{}, errors.New("not expected")
	}
	answer := f.answers[0]
	f.answers = f.answers[1:]
	return answer()
}

func (f *fakeText) calls() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return len(f.asked)
}

// says answers with the model's JSON.
func says(v map[string]any) func() (ai.TextResult, error) {
	return func() (ai.TextResult, error) {
		b, err := json.Marshal(v)
		return ai.TextResult{Text: string(b)}, err
	}
}

func grounded() func() (ai.TextResult, error) {
	return says(map[string]any{"answer": "Bugun [W1] kiying.", "referencedItems": []string{"W1"}, "needsMoreInfo": false})
}

func malformed() func() (ai.TextResult, error) {
	return func() (ai.TextResult, error) { return ai.TextResult{Text: "not json"}, nil }
}

func providerDown() func() (ai.TextResult, error) {
	return func() (ai.TextResult, error) {
		return ai.TextResult{}, &ai.Error{Kind: ai.Unavailable, Provider: "openai", Status: 503}
	}
}

// events records the monitoring.
type events struct {
	mu       sync.Mutex
	quota    []string
	requests []string
}

func (e *events) RecordQuota(_ context.Context, _ ai.Feature, _, action, reason string) {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.quota = append(e.quota, action+"/"+reason)
}
func (e *events) RecordCall(context.Context, ai.CallRecord) {}
func (e *events) RecordRequest(_ context.Context, r ai.RequestRecord) {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.requests = append(e.requests, r.Outcome+"/"+r.Reason)
}

func (e *events) refunds() []string {
	e.mu.Lock()
	defer e.mu.Unlock()
	var out []string
	for _, q := range e.quota {
		if strings.HasPrefix(q, "refunded/") {
			out = append(out, q)
		}
	}
	return out
}

type world struct {
	t      *testing.T
	pool   *pgxpool.Pool
	text   *fakeText
	events *events
	on     bool
	// consented is what the consent check answers.
	consented func(user string) (bool, error)
	stylist   *stylist.Service
}

type options struct {
	mock    bool
	rollout *config.AIRollout
}

func newWorld(t *testing.T, o options, answers ...func() (ai.TextResult, error)) *world {
	t.Helper()
	ctx := context.Background()
	pool := dbtest.Empty(t)
	if err := migrations.Apply(ctx, pool); err != nil {
		t.Fatal(err)
	}
	if _, err := jobs.Migrate(ctx, pool); err != nil {
		t.Fatal(err)
	}
	log := slog.New(slog.DiscardHandler)
	queue, err := jobs.NewQueue(pool, log)
	if err != nil {
		t.Fatal(err)
	}
	w := &world{t: t, pool: pool, text: &fakeText{provider: config.AIOpenAI, answers: answers}, events: &events{}, on: true}
	w.consented = func(string) (bool, error) { return true, nil }
	if o.mock {
		w.text.provider = config.AIMock
	}
	rollout := config.AIRollout{Stylist: true, Percent: 100}
	if o.rollout != nil {
		rollout = *o.rollout
	}
	w.stylist = stylist.New(stylist.Config{
		Pool: pool, Keys: idempotency.New(pool), Client: w.text, Quotas: quota.New(pool, w.events, log), Monitor: w.events,
		Route: config.AIRoute{Timeout: 5 * time.Second}, Rollout: rollout, Log: log, Queue: queue,
		Allowed: func(context.Context) bool { return w.on }, Consented: func(_ context.Context, user string) (bool, error) { return w.consented(user) }, Events: w.events,
	})
	w.exec(`INSERT INTO "User" ("id","email","passwordHash","updatedAt") VALUES ('u1', 'u1@test.local', 'x', now()), ('u2', 'u2@test.local', 'x', now())`)
	w.exec(`INSERT INTO "WardrobeItem" ("id","userId","category","subcategory","colors","season","style","formality","confidences","correctionLog","updatedAt")
		VALUES ('c-tee','u1','shirt','tshirt','["white"]','["spring","summer"]','casual','casual','{}','[]', now()),
		       ('c-jeans','u1','pants','jeans','["navy"]','["spring","summer","autumn","winter"]','casual','casual','{}','[]', now())`)
	return w
}

func (w *world) exec(sql string, args ...any) {
	w.t.Helper()
	if _, err := w.pool.Exec(context.Background(), sql, args...); err != nil {
		w.t.Fatalf("%s: %v", sql, err)
	}
}

func (w *world) number(sql string, args ...any) int {
	w.t.Helper()
	var n int
	if err := w.pool.QueryRow(context.Background(), sql, args...).Scan(&n); err != nil {
		w.t.Fatalf("%s: %v", sql, err)
	}
	return n
}

func (w *world) text1(sql string, args ...any) *string {
	w.t.Helper()
	var s *string
	if err := w.pool.QueryRow(context.Background(), sql, args...).Scan(&s); err != nil {
		w.t.Fatalf("%s: %v", sql, err)
	}
	return s
}

// units is the user's stylist units counted today.
func (w *world) units(user string) int {
	return w.number(`SELECT coalesce(sum("count"), 0)::int FROM "AiUsage" WHERE "userId" = $1 AND "feature" = 'stylist_chat'`, user)
}

func (w *world) state(id string) (state string, reason *string, charged bool) {
	w.t.Helper()
	if err := w.pool.QueryRow(context.Background(), `SELECT "replyState", "replyReason", "chargedDay" IS NOT NULL FROM "AiMessage" WHERE "id" = $1`, id).
		Scan(&state, &reason, &charged); err != nil {
		w.t.Fatal(err)
	}
	return state, reason, charged
}

func (w *world) jobs(id string) int {
	return w.number(`SELECT count(*)::int FROM river.river_job WHERE kind = 'stylist_answer' AND args->>'messageId' = $1`, id)
}

func (w *world) accept(user, message string, conversation *string) stylist.Accepted {
	w.t.Helper()
	a, err := w.stylist.Accept(context.Background(), user, stylist.Request{Message: message, ConversationID: conversation}, "")
	if err != nil {
		w.t.Fatalf("accept %q: %v", message, err)
	}
	return a
}

// roles are the conversation's messages, oldest first, as role:content.
func (w *world) transcript(conversation string) []string {
	w.t.Helper()
	rows, err := w.pool.Query(context.Background(), `SELECT role || ':' || content FROM "AiMessage" WHERE "conversationId" = $1 ORDER BY "createdAt", "id"`, conversation)
	if err != nil {
		w.t.Fatal(err)
	}
	defer rows.Close()
	var out []string
	for rows.Next() {
		var s string
		if err := rows.Scan(&s); err != nil {
			w.t.Fatal(err)
		}
		out = append(out, s)
	}
	return out
}

func TestAMessageIsStoredAtOnceAndItsJobAnswersIt(t *testing.T) {
	t.Parallel()
	w := newWorld(t, options{}, grounded())
	a := w.accept("u1", "Bugun nima kiyay?", nil)
	m := a.Message
	if m.ReplyState != stylist.ReplyAnswering || !m.Last || m.Content != "Bugun nima kiyay?" || m.ConversationID == "" || a.Replayed {
		t.Fatalf("accepted %+v", a)
	}
	if state, _, charged := w.state(m.ID); state != "answering" || !charged {
		t.Fatalf("stored %s, charged %v", state, charged)
	}
	if w.units("u1") != 1 || w.jobs(m.ID) != 1 || w.text.calls() != 0 {
		t.Fatalf("units %d, jobs %d, calls %d", w.units("u1"), w.jobs(m.ID), w.text.calls())
	}

	if err := w.stylist.Answer(context.Background(), m.ID, false); err != nil {
		t.Fatal(err)
	}
	if state, reason, charged := w.state(m.ID); state != "answered" || reason != nil || charged {
		t.Fatalf("after the job: %s %v charged %v", state, reason, charged)
	}
	got := w.transcript(m.ConversationID)
	if len(got) != 2 || got[0] != "user:Bugun nima kiyay?" || !strings.HasPrefix(got[1], "assistant:Bugun ") || strings.Contains(got[1], "[W") {
		t.Fatalf("transcript %q", got)
	}
	if w.units("u1") != 1 || len(w.events.refunds()) != 0 {
		t.Errorf("units %d, refunds %v", w.units("u1"), w.events.refunds())
	}
	// The answer is the conversation's, as the old route stored it.
	meta := w.text1(`SELECT "metadataJson" FROM "AiMessage" WHERE "conversationId" = $1 AND role = 'assistant'`, m.ConversationID)
	var stored map[string]any
	if err := json.Unmarshal([]byte(*meta), &stored); err != nil {
		t.Fatal(err)
	}
	if stored["promptVersion"] != stylist.PromptVersion || stored["provider"] != "openai" || stored["wardrobeItemCount"] != float64(2) {
		t.Errorf("answer metadata %s", *meta)
	}
	// Repeating the job is harmless: the message is answered.
	if err := w.stylist.Answer(context.Background(), m.ID, true); err != nil || w.text.calls() != 1 || len(w.transcript(m.ConversationID)) != 2 {
		t.Fatalf("again: %v, %d calls", err, w.text.calls())
	}
}

func TestAProviderThatKeepsFailingEndsTheMessageFailedWithItsUnitBack(t *testing.T) {
	t.Parallel()
	w := newWorld(t, options{}, providerDown(), providerDown())
	m := w.accept("u1", "Salom", nil).Message
	if err := w.stylist.Answer(context.Background(), m.ID, false); err == nil {
		t.Fatal("a failure worth trying again was not returned")
	}
	if state, _, charged := w.state(m.ID); state != "answering" || !charged || w.units("u1") != 1 {
		t.Fatalf("after a first failure: %s charged %v units %d", state, charged, w.units("u1"))
	}
	if err := w.stylist.Answer(context.Background(), m.ID, true); err != nil {
		t.Fatalf("last attempt: %v", err)
	}
	state, reason, charged := w.state(m.ID)
	if state != "failed" || reason == nil || *reason != stylist.ReasonAIUnavailable || charged {
		t.Fatalf("after the last attempt: %s %v charged %v", state, reason, charged)
	}
	if w.units("u1") != 0 || strings.Join(w.events.refunds(), ",") != "refunded/provider_unavailable" {
		t.Errorf("units %d, refunds %v", w.units("u1"), w.events.refunds())
	}
	if got := w.transcript(m.ConversationID); len(got) != 1 {
		t.Errorf("transcript %q", got)
	}
}

func TestAnAnswerThatBreaksTheContractEndsTheMessageAtOnce(t *testing.T) {
	t.Parallel()
	w := newWorld(t, options{}, malformed())
	m := w.accept("u1", "Salom", nil).Message
	if err := w.stylist.Answer(context.Background(), m.ID, false); err != nil {
		t.Fatalf("not the last attempt: %v", err)
	}
	if state, reason, _ := w.state(m.ID); state != "failed" || *reason != stylist.ReasonAIUnavailable {
		t.Fatalf("%s %v", state, reason)
	}
	if w.text.calls() != 1 || w.units("u1") != 0 || strings.Join(w.events.refunds(), ",") != "refunded/malformed_output" {
		t.Errorf("calls %d, units %d, refunds %v", w.text.calls(), w.units("u1"), w.events.refunds())
	}
}

func TestTheStylistSwitchedOffEndsTheMessageWithoutACall(t *testing.T) {
	t.Parallel()
	w := newWorld(t, options{})
	m := w.accept("u1", "Salom", nil).Message
	w.on = false
	if err := w.stylist.Answer(context.Background(), m.ID, false); err != nil {
		t.Fatal(err)
	}
	if state, reason, _ := w.state(m.ID); state != "failed" || *reason != stylist.ReasonStylistDisabled {
		t.Fatalf("%s %v", state, reason)
	}
	if w.text.calls() != 0 || w.units("u1") != 0 {
		t.Errorf("calls %d, units %d", w.text.calls(), w.units("u1"))
	}
}

func TestAFailedLastMessageIsAnsweredAgainOnlyByRetry(t *testing.T) {
	t.Parallel()
	w := newWorld(t, options{}, malformed(), grounded(), malformed())
	ctx := context.Background()
	m := w.accept("u1", "Birinchi", nil).Message
	if _, err := w.stylist.Retry(ctx, "u1", m.ID); !errors.Is(err, stylist.ErrNotRetriable) {
		t.Fatalf("retry of an answering message: %v", err)
	}
	if err := w.stylist.Answer(ctx, m.ID, false); err != nil {
		t.Fatal(err)
	}
	if _, err := w.stylist.Retry(ctx, "u2", m.ID); !errors.Is(err, stylist.ErrMessageNotFound) {
		t.Fatalf("another user's retry: %v", err)
	}
	again, err := w.stylist.Retry(ctx, "u1", m.ID)
	if err != nil || again.ReplyState != stylist.ReplyAnswering || again.ID != m.ID {
		t.Fatalf("retry: %+v %v", again, err)
	}
	if state, _, charged := w.state(m.ID); state != "answering" || !charged || w.units("u1") != 1 || w.jobs(m.ID) != 2 {
		t.Fatalf("after the retry: %s charged %v units %d jobs %d", state, charged, w.units("u1"), w.jobs(m.ID))
	}
	if err := w.stylist.Answer(ctx, m.ID, false); err != nil {
		t.Fatal(err)
	}
	if state, _, _ := w.state(m.ID); state != "answered" {
		t.Fatalf("answered again: %s", state)
	}

	// A failed message followed by a new one is given up.
	conversation := m.ConversationID
	second := w.accept("u1", "Ikkinchi", &conversation).Message
	if err := w.stylist.Answer(ctx, second.ID, false); err != nil {
		t.Fatal(err)
	}
	w.text.answers = append(w.text.answers, grounded())
	third := w.accept("u1", "Uchinchi", &conversation).Message
	if _, err := w.stylist.Retry(ctx, "u1", second.ID); !errors.Is(err, stylist.ErrNotRetriable) {
		t.Fatalf("retry of a failed message that is not the last: %v", err)
	}
	// What the stylist reads of the conversation leaves the failed message out.
	if err := w.stylist.Answer(ctx, third.ID, false); err != nil {
		t.Fatal(err)
	}
	last := w.text.asked[len(w.text.asked)-1]
	var all []string
	for _, msg := range last {
		all = append(all, msg.Content)
	}
	joined := strings.Join(all, "\n")
	if !strings.Contains(joined, "Birinchi") || strings.Contains(joined, "Ikkinchi") || !strings.Contains(joined, "Uchinchi") {
		t.Errorf("the stylist was given:\n%s", joined)
	}
}

func TestAnswersWaitOneAtATimePerConversationAndThreePerUser(t *testing.T) {
	t.Parallel()
	w := newWorld(t, options{})
	ctx := context.Background()
	first := w.accept("u1", "Bir", nil).Message
	conversation := first.ConversationID
	if _, err := w.stylist.Accept(ctx, "u1", stylist.Request{Message: "Yana", ConversationID: &conversation}, ""); !errors.Is(err, stylist.ErrAnswering) {
		t.Fatalf("a second message in the conversation: %v", err)
	}
	w.accept("u1", "Ikki", nil)
	w.accept("u1", "Uch", nil)
	if _, err := w.stylist.Accept(ctx, "u1", stylist.Request{Message: "To'rt"}, ""); !errors.Is(err, stylist.ErrTooManyAnswering) {
		t.Fatalf("a fourth waiting message: %v", err)
	}
	// The refusals took no unit and stored nothing; another user is not held.
	if w.units("u1") != 3 || w.number(`SELECT count(*)::int FROM "AiConversation" WHERE "userId" = 'u1'`) != 3 {
		t.Errorf("units %d", w.units("u1"))
	}
	w.accept("u2", "Salom", nil)
}

func TestRefusalsBeforeTheMessageStoreNothing(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	off := newWorld(t, options{rollout: &config.AIRollout{}})
	var failure *stylist.Failure
	if _, err := off.stylist.Accept(ctx, "u1", stylist.Request{Message: "Salom"}, ""); !errors.As(err, &failure) || failure.Kind != stylist.Unavailable {
		t.Fatalf("out of the rollout: %v", err)
	}
	if off.number(`SELECT count(*)::int FROM "AiMessage"`) != 0 || off.units("u1") != 0 {
		t.Error("something was stored")
	}

	w := newWorld(t, options{})
	w.exec(`INSERT INTO "AiUsage" ("id","userId","feature","day","count","updatedAt") VALUES ('q1','u1','stylist_chat',(atlas_now() + interval '5 hours')::date, 10, now())`)
	if _, err := w.stylist.Accept(ctx, "u1", stylist.Request{Message: "Salom"}, ""); !errors.As(err, &failure) || failure.Kind != stylist.QuotaExceeded || failure.RetryAfter <= 0 {
		t.Fatalf("the day's limit: %v", err)
	}
	other := "not-mine"
	if _, err := w.stylist.Accept(ctx, "u1", stylist.Request{Message: "Salom", ConversationID: &other}, ""); !errors.Is(err, stylist.ErrConversationNotFound) {
		t.Fatalf("an unknown conversation: %v", err)
	}
	if w.number(`SELECT count(*)::int FROM "AiMessage"`) != 0 {
		t.Error("something was stored")
	}
}

func TestTheSameKeyReturnsTheSameMessageAsItIsNow(t *testing.T) {
	t.Parallel()
	w := newWorld(t, options{}, grounded())
	ctx := context.Background()
	r := stylist.Request{Message: "Bugun nima kiyay?"}
	first, err := w.stylist.Accept(ctx, "u1", r, "chat-key-0001")
	if err != nil {
		t.Fatal(err)
	}
	again, err := w.stylist.Accept(ctx, "u1", r, "chat-key-0001")
	if err != nil || !again.Replayed || again.Message.ID != first.Message.ID || again.Message.ReplyState != stylist.ReplyAnswering {
		t.Fatalf("replay while answering: %+v %v", again, err)
	}
	if err := w.stylist.Answer(ctx, first.Message.ID, false); err != nil {
		t.Fatal(err)
	}
	later, err := w.stylist.Accept(ctx, "u1", r, "chat-key-0001")
	if err != nil || later.Message.ReplyState != stylist.ReplyAnswered {
		t.Fatalf("replay after the answer: %+v %v", later, err)
	}
	if w.units("u1") != 1 || w.number(`SELECT count(*)::int FROM "AiMessage" WHERE role = 'user'`) != 1 {
		t.Errorf("units %d", w.units("u1"))
	}
	if _, err := w.stylist.Accept(ctx, "u1", stylist.Request{Message: "Boshqa"}, "chat-key-0001"); !errors.Is(err, idempotency.ErrMismatch) {
		t.Fatalf("the key with another message: %v", err)
	}
}

func TestADeletedAccountsAnswerWritesNothing(t *testing.T) {
	t.Parallel()
	w := newWorld(t, options{}, grounded())
	m := w.accept("u1", "Salom", nil).Message
	w.exec(`DELETE FROM "User" WHERE "id" = 'u1'`)
	if err := w.stylist.Answer(context.Background(), m.ID, false); err != nil {
		t.Fatal(err)
	}
	if w.number(`SELECT count(*)::int FROM "AiMessage"`) != 0 {
		t.Error("a message outlived its account")
	}
}

func TestTheWeatherAndEventSentAreUsed(t *testing.T) {
	t.Parallel()
	w := newWorld(t, options{}, grounded())
	temperature, feels, chance, humidity, wind, uv, condition := 27.0, 26.0, 10.0, 40.0, 12.0, 5.0, "clear"
	event := "To'y"
	a, err := w.stylist.Accept(context.Background(), "u1", stylist.Request{Message: "Nima kiyay?", Event: &event, Weather: &stylist.PartialWeather{
		Temperature: &temperature, FeelsLike: &feels, Condition: &condition, PrecipitationProbability: &chance, Humidity: &humidity, WindSpeed: &wind, UVIndex: &uv,
	}}, "")
	if err != nil {
		t.Fatal(err)
	}
	if err := w.stylist.Answer(context.Background(), a.Message.ID, false); err != nil {
		t.Fatal(err)
	}
	meta := w.text1(`SELECT "metadataJson" FROM "AiMessage" WHERE role = 'assistant'`)
	if !strings.Contains(*meta, `"weatherProvided":true`) || !strings.Contains(*meta, `"eventProvided":true`) {
		t.Errorf("answer metadata %s", *meta)
	}
	var given []string
	for _, msg := range w.text.asked[0] {
		given = append(given, msg.Content)
	}
	if joined := strings.Join(given, "\n"); !strings.Contains(joined, "To'y") || !strings.Contains(joined, `"temperatureC":27,`) {
		t.Errorf("the stylist was not given the event and the weather:\n%s", joined)
	}
}

func TestTheMockAnswersWithoutAUnit(t *testing.T) {
	t.Parallel()
	w := newWorld(t, options{mock: true})
	m := w.accept("u1", "Salom", nil).Message
	if _, _, charged := w.state(m.ID); charged || w.units("u1") != 0 {
		t.Fatalf("charged %v units %d", charged, w.units("u1"))
	}
	if err := w.stylist.Answer(context.Background(), m.ID, false); err != nil {
		t.Fatal(err)
	}
	if state, _, _ := w.state(m.ID); state != "answered" || w.text.calls() != 0 {
		t.Fatalf("%s, %d calls", state, w.text.calls())
	}
}

// The guard ends a message waiting AbandonedAfter with no answer job that
// can still run: none at all, one River discarded, or one marked running
// whose attempt began longer ago than an attempt can last (its worker
// stopped; River would give it back only after an hour). A job waiting for
// its next attempt, or one running now, still answers; a message sent
// recently waits. The unit comes back once, however often the guard runs.
func TestAbandonedAnswersEndFailed(t *testing.T) {
	t.Parallel()
	w := newWorld(t, options{})
	ctx := context.Background()
	ids := map[string]string{}
	for _, c := range []struct{ name, user string }{
		{"no job", "u1"}, {"discarded", "u1"}, {"stuck", "u1"},
		{"retryable", "u2"}, {"running", "u2"}, {"recent", "u2"},
	} {
		ids[c.name] = w.accept(c.user, c.name, nil).Message.ID
	}
	w.exec(`UPDATE "AiMessage" SET "askedAt" = atlas_now() - interval '11 minutes' WHERE "content" <> 'recent'`)
	job := func(name, set string) {
		w.exec(`UPDATE river.river_job SET `+set+` WHERE args->>'messageId' = $1`, ids[name])
	}
	w.exec(`DELETE FROM river.river_job WHERE args->>'messageId' IN ($1, $2)`, ids["no job"], ids["recent"])
	job("discarded", `state = 'discarded', attempt = 3, attempted_at = now() - interval '12 minutes', finalized_at = now() - interval '12 minutes'`)
	job("stuck", `state = 'running', attempt = 3, attempted_at = now() - interval '11 minutes'`)
	job("retryable", `state = 'retryable', attempt = 2, attempted_at = now() - interval '11 minutes', scheduled_at = now() + interval '16 seconds'`)
	job("running", `state = 'running', attempt = 3, attempted_at = now() - interval '1 minute'`)

	ended, err := w.stylist.EndAbandoned(ctx, 10)
	if err != nil || ended != 3 {
		t.Fatalf("ended %d, %v", ended, err)
	}
	for name, want := range map[string]string{"no job": "failed", "discarded": "failed", "stuck": "failed", "retryable": "answering", "running": "answering", "recent": "answering"} {
		state, reason, charged := w.state(ids[name])
		if state != want || (want == "failed" && (*reason != stylist.ReasonAIUnavailable || charged)) {
			t.Errorf("%s: %s %v charged %v, want %s", name, state, reason, charged, want)
		}
	}
	if w.units("u1") != 0 || w.units("u2") != 3 || len(w.events.refunds()) != 3 {
		t.Errorf("units %d and %d, refunds %v", w.units("u1"), w.units("u2"), w.events.refunds())
	}
	// Again: nothing more is ended, nothing more given back.
	if ended, err := w.stylist.EndAbandoned(ctx, 10); err != nil || ended != 0 {
		t.Fatalf("second run: ended %d, %v", ended, err)
	}
	// The stuck job's late attempt, should River give it back, finds the
	// message ended and gives nothing back again.
	if err := w.stylist.Answer(ctx, ids["stuck"], true); err != nil {
		t.Fatal(err)
	}
	if w.units("u1") != 0 || len(w.events.refunds()) != 3 || w.text.calls() != 0 {
		t.Errorf("after the late attempt: units %d, refunds %v, calls %d", w.units("u1"), w.events.refunds(), w.text.calls())
	}
}

// The account deleted while the model answers: the answer is not stored and
// nothing is left behind.
func TestAnAccountDeletedDuringTheAnswerKeepsNothing(t *testing.T) {
	t.Parallel()
	w := newWorld(t, options{})
	m := w.accept("u1", "Salom", nil).Message
	w.text.answers = append(w.text.answers, func() (ai.TextResult, error) {
		if _, err := w.pool.Exec(context.Background(), `DELETE FROM "User" WHERE "id" = 'u1'`); err != nil {
			return ai.TextResult{}, err
		}
		return grounded()()
	})
	if err := w.stylist.Answer(context.Background(), m.ID, false); err != nil {
		t.Fatal(err)
	}
	if w.text.calls() != 1 || w.number(`SELECT count(*)::int FROM "AiMessage"`) != 0 || w.number(`SELECT count(*)::int FROM "AiUsage"`) != 0 {
		t.Error("something outlived the account")
	}
}

// A failed message ends once: its unit comes back once, whatever runs after.
func TestAFailedMessagesUnitComesBackOnce(t *testing.T) {
	t.Parallel()
	w := newWorld(t, options{}, malformed())
	ctx := context.Background()
	m := w.accept("u1", "Salom", nil).Message
	for _, last := range []bool{false, true, true} {
		if err := w.stylist.Answer(ctx, m.ID, last); err != nil {
			t.Fatal(err)
		}
	}
	w.exec(`UPDATE "AiMessage" SET "askedAt" = atlas_now() - interval '11 minutes' WHERE "id" = $1`, m.ID)
	w.exec(`DELETE FROM river.river_job`)
	if ended, err := w.stylist.EndAbandoned(ctx, 10); err != nil || ended != 0 {
		t.Fatalf("the guard on a failed message: %d, %v", ended, err)
	}
	if w.text.calls() != 1 || w.units("u1") != 0 || len(w.events.refunds()) != 1 {
		t.Errorf("calls %d, units %d, refunds %v", w.text.calls(), w.units("u1"), w.events.refunds())
	}
}

// A retry is refused as a new message would be (three waiting, the day's
// limit, out of the rollout), and a refused retry leaves the message failed,
// with no job and no unit taken.
func TestARetryIsRefusedAsANewMessageWouldBe(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	failedIn := func(w *world) string {
		t.Helper()
		m := w.accept("u1", "Birinchi", nil).Message
		if err := w.stylist.Answer(ctx, m.ID, true); err != nil {
			t.Fatal(err)
		}
		if state, _, _ := w.state(m.ID); state != "failed" {
			t.Fatalf("not failed: %s", state)
		}
		return m.ID
	}
	unchanged := func(w *world, id string, units int) {
		t.Helper()
		if state, _, charged := w.state(id); state != "failed" || charged || w.jobs(id) != 1 || w.units("u1") != units {
			t.Errorf("after the refusal: %s charged %v jobs %d units %d", state, charged, w.jobs(id), w.units("u1"))
		}
	}

	busy := newWorld(t, options{}, malformed())
	id := failedIn(busy)
	for _, text := range []string{"Bir", "Ikki", "Uch"} {
		busy.accept("u1", text, nil)
	}
	if _, err := busy.stylist.Retry(ctx, "u1", id); !errors.Is(err, stylist.ErrTooManyAnswering) {
		t.Fatalf("three waiting: %v", err)
	}
	unchanged(busy, id, 3)

	spent := newWorld(t, options{}, malformed())
	id = failedIn(spent)
	spent.exec(`UPDATE "AiUsage" SET "count" = 10 WHERE "userId" = 'u1'`)
	var failure *stylist.Failure
	if _, err := spent.stylist.Retry(ctx, "u1", id); !errors.As(err, &failure) || failure.Kind != stylist.QuotaExceeded {
		t.Fatalf("the day's limit: %v", err)
	}
	unchanged(spent, id, 10)

	// Out of the rollout (taken out after the message failed).
	out := newWorld(t, options{rollout: &config.AIRollout{}})
	out.exec(`INSERT INTO "AiConversation" ("id","userId","updatedAt") VALUES ('c1','u1',now());
		INSERT INTO "AiMessage" ("id","conversationId","role","content","replyState","replyReason","askedAt") VALUES ('m1','c1','user','Salom','failed','ai_unavailable',atlas_now())`)
	if _, err := out.stylist.Retry(ctx, "u1", "m1"); !errors.As(err, &failure) || failure.Kind != stylist.Unavailable {
		t.Fatalf("out of the rollout: %v", err)
	}
	if state, _, _ := out.state("m1"); state != "failed" || out.jobs("m1") != 0 || out.units("u1") != 0 {
		t.Errorf("after the refusal: %s jobs %d units %d", state, out.jobs("m1"), out.units("u1"))
	}
}

// With the development mock a retry takes no unit either.
func TestTheMocksRetryTakesNoUnit(t *testing.T) {
	t.Parallel()
	w := newWorld(t, options{mock: true})
	ctx := context.Background()
	m := w.accept("u1", "Salom", nil).Message
	w.on = false
	if err := w.stylist.Answer(ctx, m.ID, false); err != nil {
		t.Fatal(err)
	}
	w.on = true
	again, err := w.stylist.Retry(ctx, "u1", m.ID)
	if err != nil || again.ReplyState != stylist.ReplyAnswering {
		t.Fatalf("retry: %+v %v", again, err)
	}
	if _, _, charged := w.state(m.ID); charged || w.units("u1") != 0 {
		t.Errorf("charged %v, units %d", charged, w.units("u1"))
	}
}

// Two messages sent at once into one conversation: one is stored, the other
// refused, and only one unit is taken.
func TestTwoMessagesAtOnceInAConversationStoreOne(t *testing.T) {
	t.Parallel()
	w := newWorld(t, options{}, grounded())
	ctx := context.Background()
	first := w.accept("u1", "Salom", nil).Message
	if err := w.stylist.Answer(ctx, first.ID, false); err != nil {
		t.Fatal(err)
	}
	conversation := first.ConversationID
	start := make(chan struct{})
	errs := make([]error, 2)
	var wg sync.WaitGroup
	for i := range errs {
		wg.Add(1)
		go func() {
			defer wg.Done()
			<-start
			_, errs[i] = w.stylist.Accept(ctx, "u1", stylist.Request{Message: "Yana", ConversationID: &conversation}, "")
		}()
	}
	close(start)
	wg.Wait()
	stored, refused := 0, 0
	for _, err := range errs {
		switch {
		case err == nil:
			stored++
		case errors.Is(err, stylist.ErrAnswering):
			refused++
		default:
			t.Errorf("unexpected: %v", err)
		}
	}
	if stored != 1 || refused != 1 {
		t.Fatalf("stored %d, refused %d", stored, refused)
	}
	if w.units("u1") != 2 || w.number(`SELECT count(*)::int FROM "AiMessage" WHERE "replyState" = 'answering'`) != 1 {
		t.Errorf("units %d", w.units("u1"))
	}
}

// failWithRetries sends one message and asks for its answer again and again
// (as "Qayta urinish" does) until the day's limit refuses it, or 60 times;
// it returns how many answers were tried.
func (w *world) failWithRetries() int {
	w.t.Helper()
	ctx := context.Background()
	m := w.accept("u1", "Salom", nil).Message
	for tried := 1; ; tried++ {
		if err := w.stylist.Answer(ctx, m.ID, true); err != nil {
			w.t.Fatal(err)
		}
		if state, _, _ := w.state(m.ID); state != "failed" {
			w.t.Fatalf("try %d: %s", tried, state)
		}
		_, err := w.stylist.Retry(ctx, "u1", m.ID)
		var failure *stylist.Failure
		switch {
		case errors.As(err, &failure) && failure.Kind == stylist.QuotaExceeded:
			return tried
		case err != nil:
			w.t.Fatal(err)
		case tried == 60:
			return tried
		}
	}
}

// A user whose answers the server always refuses costs a bounded number of
// provider calls a day: the day's ten units, and the three that refused
// answers give back.
func TestAnswersAlwaysRefusedCostABoundedNumberOfCalls(t *testing.T) {
	t.Parallel()
	for name, c := range map[string]struct {
		answer func() (ai.TextResult, error)
		// calls are the provider's per unit: a correction is a second one.
		calls  int
		reason string
	}{
		"malformed":        {malformed(), 1, "malformed_output"},
		"ungrounded twice": {says(map[string]any{"answer": "[W9] kiying.", "referencedItems": []string{"W9"}, "needsMoreInfo": false}), 2, "ungrounded_after_correction"},
		"filtered": {func() (ai.TextResult, error) {
			return ai.TextResult{}, &ai.Error{Kind: ai.ContentFiltered, Provider: "openai"}
		}, 1, "provider_content_filtered"},
	} {
		w := newWorld(t, options{}, slices.Repeat([]func() (ai.TextResult, error){c.answer}, 60*c.calls)...)
		if tried := w.failWithRetries(); tried != 13 {
			t.Errorf("%s: %d answers tried, want 13", name, tried)
		}
		if w.text.calls() != 13*c.calls || w.units("u1") != 10 {
			t.Errorf("%s: %d calls, %d units", name, w.text.calls(), w.units("u1"))
		}
		if got := w.events.refunds(); len(got) != 3 || got[0] != "refunded/"+c.reason {
			t.Errorf("%s: refunds %v", name, got)
		}
	}
}

// A first answer refused, and its correction not answered: the provider
// answered, so the unit comes back within the same bound.
func TestARefusedAnswerWhoseCorrectionFailsIsBoundedToo(t *testing.T) {
	t.Parallel()
	ungrounded := says(map[string]any{"answer": "[W9] kiying.", "referencedItems": []string{"W9"}, "needsMoreInfo": false})
	w := newWorld(t, options{}, slices.Repeat([]func() (ai.TextResult, error){ungrounded, providerDown()}, 60)...)
	if tried := w.failWithRetries(); tried != 13 {
		t.Errorf("%d answers tried, want 13", tried)
	}
}

// The provider that did not answer costs the user nothing, however often:
// also after the refused answers' three.
func TestAProviderThatDidNotAnswerAlwaysGivesTheUnitBack(t *testing.T) {
	t.Parallel()
	answers := append(slices.Repeat([]func() (ai.TextResult, error){malformed()}, 4), slices.Repeat([]func() (ai.TextResult, error){providerDown()}, 56)...)
	w := newWorld(t, options{}, answers...)
	if tried := w.failWithRetries(); tried != 60 {
		t.Errorf("%d answers tried, want no limit", tried)
	}
	// The fourth malformed answer's unit stayed used, and the retry pending
	// holds one.
	if w.units("u1") != 2 {
		t.Errorf("%d units", w.units("u1"))
	}
}

// An attempt whose answer was refused counts however the job ends: a later
// attempt with no answer, or an abandoned message, gives the unit back only
// within the day's bound. A new unit, taken by the user's retry, starts
// clean.
func TestARefusedAnswerOfAnEarlierAttemptIsBounded(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	ungrounded := says(map[string]any{"answer": "[W9] kiying.", "referencedItems": []string{"W9"}, "needsMoreInfo": false})
	for name, end := range map[string]func(w *world, id string) error{
		"the last attempt has no answer": func(w *world, id string) error { return w.stylist.Answer(ctx, id, true) },
		"abandoned": func(w *world, id string) error {
			w.exec(`UPDATE "AiMessage" SET "askedAt" = atlas_now() - interval '11 minutes'`)
			w.exec(`DELETE FROM river.river_job`)
			_, err := w.stylist.EndAbandoned(ctx, 10)
			return err
		},
	} {
		w := newWorld(t, options{}, ungrounded, providerDown(), providerDown(), providerDown())
		w.exec(`INSERT INTO "AiUsage" ("id","userId","feature","day","count","updatedAt") VALUES ('r1', 'u1', 'refused_answer', (atlas_now() + interval '5 hours')::date, $1, now())`, quota.RefusedRefunds)
		m := w.accept("u1", "Salom", nil).Message
		if err := w.stylist.Answer(ctx, m.ID, false); err == nil {
			t.Fatalf("%s: the first attempt is worth another", name)
		}
		if err := end(w, m.ID); err != nil {
			t.Fatal(err)
		}
		if state, _, _ := w.state(m.ID); state != "failed" || w.units("u1") != 1 || len(w.events.refunds()) != 0 {
			t.Errorf("%s: %s, %d units, refunds %v; want the unit used", name, state, w.units("u1"), w.events.refunds())
		}
		if _, err := w.stylist.Retry(ctx, "u1", m.ID); err != nil {
			t.Fatal(err)
		}
		w.text.answers = append(w.text.answers, providerDown())
		if err := w.stylist.Answer(ctx, m.ID, true); err != nil {
			t.Fatal(err)
		}
		if w.units("u1") != 1 || len(w.events.refunds()) != 1 {
			t.Errorf("%s: the retry with no answer: %d units, refunds %v; want its unit back", name, w.units("u1"), w.events.refunds())
		}
	}
}
