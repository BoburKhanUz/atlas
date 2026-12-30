//go:build integration

package httpapi_test

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/accounts"
	"lookly/internal/ai"
	"lookly/internal/config"
	"lookly/internal/engine"
	"lookly/internal/jobs"
	"lookly/internal/outfits"
	"lookly/internal/quota"
)

// pickWorld is a server whose outfit choice asks a stand-in of OpenAI, with
// a user and the closet stored.
type pickWorld struct {
	*api
	m        mobileSession
	user     string
	provider *provider
	wardrobe []engine.Item
}

type pickOptions struct {
	rollout *config.AIRollout
	// colorProfile: the colour profile is switched on (apiOptions).
	colorProfile bool
	// delay holds every answer of the stand-in this long.
	delay           time.Duration
	budget, attempt time.Duration
	// queue replaces the job queue.
	queue accounts.Queue
}

func newPickWorld(t *testing.T, o pickOptions, answers ...func(w http.ResponseWriter)) *pickWorld {
	t.Helper()
	p := &provider{answers: answers}
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		body := new(bytes.Buffer)
		_, _ = body.ReadFrom(r.Body)
		p.mu.Lock()
		p.bodies = append(p.bodies, body.Bytes())
		answer := p.answers[min(len(p.bodies)-1, len(p.answers)-1)]
		p.mu.Unlock()
		if o.delay > 0 {
			time.Sleep(o.delay)
		}
		answer(w)
	}))
	t.Cleanup(server.Close)
	settings := testAI(t)
	settings.Outfit = config.AIRoute{Provider: config.AIOpenAI, Model: "gpt-outfit-test", APIKey: "fake-openai-key-never-shown", Timeout: 5 * time.Second, Source: "AI_OUTFIT"}
	if o.rollout != nil {
		settings.Rollout = *o.rollout
	}
	a := newAPI(t, apiOptions{ai: &settings, aiAt: ai.Addresses{Gemini: "http://127.0.0.1:1", OpenAI: server.URL}, rankingBudget: o.budget, rankingAttempt: o.attempt, queue: o.queue, colorProfile: o.colorProfile})
	m := a.mobileRegister(nil)
	w := &pickWorld{api: a, m: m, user: a.userID(m.email), provider: p}
	for _, row := range closet() {
		a.insertItem(w.user, row)
	}
	w.wardrobe = itemsOf(t, closet())
	return w
}

// engineAnswer is the answer the engine gives for a date (three outfits of
// the closet), with the choice's id given.
func (w *pickWorld) engineAnswer(pickID any) map[string]any {
	w.t.Helper()
	want := expectation(w.t, engine.Input{Wardrobe: w.wardrobe, Occasion: "date"}, "date", nil, nil)
	want["pickId"] = pickID
	return want
}

// tempID is the tempId of the engine's outfit at i.
func (w *pickWorld) tempID(i int) string {
	w.t.Helper()
	return w.engineAnswer(nil)["outfits"].([]any)[i].(map[string]any)["tempId"].(string)
}

func (w *pickWorld) generate() answer {
	w.t.Helper()
	got := w.do(generateCall(w.m, map[string]any{"occasion": "date"}))
	if got.status != http.StatusOK {
		w.t.Fatalf("generate: %d %s", got.status, got.raw)
	}
	return got
}

// generated generates and checks the answer is the engine's; it returns the
// choice's id ("" for none).
func (w *pickWorld) generated(withPick bool) string {
	w.t.Helper()
	got := w.generate()
	id, _ := got.body["pickId"].(string)
	if withPick != (id != "") {
		w.t.Fatalf("pickId %v: %s", got.body["pickId"], got.raw)
	}
	var pickID any
	if id != "" {
		pickID = id
	}
	w.answered(got, w.engineAnswer(pickID))
	return id
}

func (w *pickWorld) answered(got answer, want map[string]any) {
	w.t.Helper()
	encoded, _ := json.Marshal(want)
	var expected map[string]any
	_ = json.Unmarshal(encoded, &expected)
	if !jsonEqual(got.body, expected) {
		w.t.Fatalf("generate:\n got %s\nwant %s", got.raw, encoded)
	}
}

func jsonEqual(a, b any) bool {
	x, _ := json.Marshal(a)
	y, _ := json.Marshal(b)
	return bytes.Equal(x, y)
}

// pick reads the choice as its user (m) would.
func (w *pickWorld) pick(m mobileSession, id string) answer {
	w.t.Helper()
	return w.do(call{method: http.MethodGet, path: "/api/v1/outfits/picks/" + id, contract: "/api/v1/outfits/picks/{id}", mobile: true, bearer: m.accessToken})
}

// chose checks the choice id reads state, tempID and explanation (nil:
// null).
func (w *pickWorld) chose(id, state string, tempID, explanation any) {
	w.t.Helper()
	got := w.pick(w.m, id)
	want := map[string]any{"pick": map[string]any{"state": state, "tempId": tempID, "explanation": explanation}}
	if got.status != http.StatusOK || !jsonEqual(got.body, want) {
		w.t.Fatalf("the choice: %d %s", got.status, got.raw)
	}
}

// pickAll makes every pending choice as the worker's job would: its
// attempts, the last told so, until one succeeds.
func (a *api) pickAll() {
	a.t.Helper()
	rows, err := a.pool.Query(context.Background(), `SELECT "pickId" FROM "OutfitGeneration" WHERE "pickState" = 'pending' ORDER BY "at", "pickId"`)
	if err != nil {
		a.t.Fatal(err)
	}
	ids, err := pgx.CollectRows(rows, pgx.RowTo[string])
	if err != nil {
		a.t.Fatal(err)
	}
	for _, id := range ids {
		for attempt := 1; attempt <= jobs.PickMaxAttempts; attempt++ {
			if err := a.picker.Pick(context.Background(), id, attempt == jobs.PickMaxAttempts); err == nil {
				break
			}
		}
	}
}

func (w *pickWorld) choicesToday() int {
	w.t.Helper()
	return query[int](w.api, `SELECT coalesce(sum("count"), 0)::int FROM "AiUsage" WHERE "userId" = $1 AND "feature" = 'outfit_explanation'`, w.user)
}

func (w *pickWorld) events(event string) []map[string]any {
	w.t.Helper()
	var out []map[string]any
	for _, line := range strings.Split(w.logs(), "\n") {
		var l map[string]any
		if json.Unmarshal([]byte(line), &l) == nil && l["msg"] == event {
			out = append(out, l)
		}
	}
	return out
}

// ranks answers with a ranking and an explanation.
func ranks(ranking []string, explanation string) func(w http.ResponseWriter) {
	return says(map[string]any{"selectedCandidate": ranking[0], "ranking": ranking, "explanation": explanation, "needsMoreInfo": false})
}

// saysText answers with the model's text as it is.
func saysText(text string) func(w http.ResponseWriter) {
	body, _ := json.Marshal(map[string]any{"choices": []any{map[string]any{"message": map[string]any{"content": text}}}})
	return func(w http.ResponseWriter) { _, _ = w.Write(body) }
}

const modelExplanation = "Oq futbolka va bej shim uchrashuvga tinch va toza ko‘rinish beradi."

// The outfits answer at once in the engine's order and texts; the choice is
// pending, holds the day's unit, and asks nothing before its job runs. The
// job asks the model and the choice is done on the outfit it chose, with its
// explanation; what the stylist was asked is removed.
func TestTheOutfitsAnswerAtOnceAndTheJobMakesTheChoice(t *testing.T) {
	t.Parallel()
	w := newPickWorld(t, pickOptions{}, ranks([]string{"O3", "O1", "O2"}, "  "+modelExplanation+"\n"))
	id := w.generated(true)
	w.chose(id, "pending", nil, nil)
	if len(w.provider.asked()) != 0 || w.choicesToday() != 1 {
		t.Fatalf("before the job: asked %d times, %d counted", len(w.provider.asked()), w.choicesToday())
	}
	if n := query[int](w.api, `SELECT "outfits" FROM "OutfitGeneration" WHERE "pickId" = $1 AND "pickAsk" IS NOT NULL AND "chargedDay" IS NOT NULL`, id); n != 3 {
		t.Fatalf("the record counts %d outfits", n)
	}

	w.pickAll()
	w.chose(id, "done", w.tempID(2), modelExplanation)
	if w.choicesToday() != 1 {
		t.Errorf("%d counted", w.choicesToday())
	}
	if gone := query[bool](w.api, `SELECT "pickAsk" IS NULL AND "chargedDay" IS NULL FROM "OutfitGeneration" WHERE "pickId" = $1`, id); !gone {
		t.Error("what the stylist was asked is kept after its choice")
	}
	sent := w.provider.asked()
	if len(sent) != 1 {
		t.Fatalf("asked %d times", len(sent))
	}
	var request struct {
		Messages       []struct{ Role, Content string } `json:"messages"`
		Temperature    float64                          `json:"temperature"`
		ResponseFormat struct {
			JSONSchema struct {
				Name string `json:"name"`
			} `json:"json_schema"`
		} `json:"response_format"`
	}
	if err := json.Unmarshal(sent[0], &request); err != nil {
		t.Fatal(err)
	}
	if len(request.Messages) != 3 || request.Messages[0].Content != engine.RankingSystemPrompt || request.Messages[2].Content != engine.RankingUserMessage ||
		!strings.HasPrefix(request.Messages[1].Content, "CONTEXT (") || request.Temperature != 0.3 || request.ResponseFormat.JSONSchema.Name != "outfit_ranking" {
		t.Errorf("the request: %s", sent[0])
	}
	// The model sees references, never the items' ids.
	for _, id := range []string{"c-tee", "c-jeans", "c-sneakers", w.user} {
		if bytes.Contains(sent[0], []byte(id)) {
			t.Errorf("the request names %s", id)
		}
	}
	requests := w.events(ai.EventRequest)
	if len(requests) != 1 || requests[0]["outcome"] != "ok" || requests[0]["billable"] != true || requests[0]["corrected"] != false {
		t.Errorf("requests: %v", requests)
	}
	// A choice made again is left as it is.
	if err := w.picker.Pick(context.Background(), id, true); err != nil || len(w.provider.asked()) != 1 {
		t.Errorf("made again: %v, asked %d times", err, len(w.provider.asked()))
	}
}

func TestAnInvalidAnswerGetsOneCorrection(t *testing.T) {
	t.Parallel()
	w := newPickWorld(t, pickOptions{}, ranks([]string{"O2", "O3", "O1"}, "O2 eng yaxshisi."), ranks([]string{"O2", "O3", "O1"}, modelExplanation))
	id := w.generated(true)
	w.pickAll()
	w.chose(id, "done", w.tempID(1), modelExplanation)
	sent := w.provider.asked()
	// The model's answer is sent back as the assistant's, with the reason.
	if len(sent) != 2 || !bytes.Contains(sent[1], []byte(`{"role":"assistant","content":"{\"explanation\":\"O2 eng yaxshisi.\"`)) ||
		!bytes.Contains(sent[1], []byte("Your previous answer was invalid (reference_in_explanation). Valid references: O1, O2, O3.")) {
		t.Fatalf("asked %d times; the correction: %s", len(sent), sent[len(sent)-1])
	}
	if requests := w.events(ai.EventRequest); len(requests) != 1 || requests[0]["outcome"] != "ok" || requests[0]["corrected"] != true {
		t.Errorf("requests: %v", requests)
	}
	if w.choicesToday() != 1 {
		t.Errorf("%d counted", w.choicesToday())
	}
}

// A failure ends the choice none with its unit given back once: a provider
// that could not answer after both of the job's attempts, at once one that
// answered but broke the contract (it may have billed it).
func TestAFailedChoiceEndsNoneAndCostsNothing(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		name     string
		answers  []func(w http.ResponseWriter)
		reason   string
		asked    int
		attempts int
	}{
		// Two calls per attempt: the provider layer retries a 500 once.
		{"the provider fails", []func(w http.ResponseWriter){failsWith(500)}, "provider_unavailable", 4, 2},
		{"invalid twice", []func(w http.ResponseWriter){saysText(`{"selectedCandidate":"O1"}`)}, "invalid_after_correction_schema", 2, 1},
		{"the provider refuses", []func(w http.ResponseWriter){refuses}, "provider_content_filtered", 1, 1},
		// With a schema, an answer that is no JSON is the adapter's malformed answer.
		{"an answer that is no JSON", []func(w http.ResponseWriter){saysText("Menimcha O2 eng yaxshisi")}, "provider_malformed_response", 1, 1},
		{"the selection is not first", []func(w http.ResponseWriter){says(map[string]any{"selectedCandidate": "O1", "ranking": []string{"O2", "O1", "O3"}, "explanation": "Mos.", "needsMoreInfo": false})}, "invalid_after_correction_selected_not_first", 2, 1},
	} {
		t.Run(c.name, func(t *testing.T) {
			t.Parallel()
			w := newPickWorld(t, pickOptions{}, c.answers...)
			id := w.generated(true)
			w.pickAll()
			w.chose(id, "none", nil, nil)
			if len(w.provider.asked()) != c.asked || w.choicesToday() != 0 {
				t.Errorf("asked %d times, %d counted", len(w.provider.asked()), w.choicesToday())
			}
			if reason := query[string](w.api, `SELECT "pickReason" FROM "OutfitGeneration" WHERE "pickId" = $1`, id); reason != outfits.PickReasonAIUnavailable {
				t.Errorf("reason %q", reason)
			}
			requests := w.events(ai.EventRequest)
			if len(requests) != c.attempts {
				t.Fatalf("requests: %v", requests)
			}
			for _, r := range requests {
				if r["outcome"] != "fallback" || r["reason"] != c.reason {
					t.Errorf("requests: %v", requests)
				}
			}
			if quotas := w.events(ai.EventQuota); len(quotas) != 2 || quotas[0]["action"] != "charged" || quotas[1]["action"] != "refunded" || quotas[1]["reason"] != c.reason {
				t.Errorf("quota events: %v", quotas)
			}
		})
	}
}

// Too little of an attempt's time left for the correction: the attempt
// fails ("deadline"), and so does the next; the choice ends none.
func TestNoCallIsMadeWithTooLittleTimeLeft(t *testing.T) {
	t.Parallel()
	w := newPickWorld(t, pickOptions{delay: 700 * time.Millisecond, budget: 1500 * time.Millisecond}, saysText(`{"selectedCandidate":"O1"}`))
	id := w.generated(true)
	w.pickAll()
	w.chose(id, "none", nil, nil)
	if len(w.provider.asked()) != 2 || w.choicesToday() != 0 {
		t.Errorf("asked %d times, %d counted", len(w.provider.asked()), w.choicesToday())
	}
	requests := w.events(ai.EventRequest)
	if len(requests) != 2 || requests[0]["reason"] != "deadline" || requests[0]["corrected"] != true {
		t.Errorf("requests: %v", requests)
	}
}

// An explanation that does not follow the Uzbek output policy is not
// shown: the choice is done without it (only the label is shown).
func TestWordingAgainstThePolicyIsNotShown(t *testing.T) {
	t.Parallel()
	for name, text := range map[string]string{"English catalog words": "White sneakers bilan kiying.", "Cyrillic": "Белая футболка mos."} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			w := newPickWorld(t, pickOptions{}, ranks([]string{"O2", "O1", "O3"}, text))
			id := w.generated(true)
			w.pickAll()
			w.chose(id, "done", w.tempID(1), nil)
			if !strings.Contains(w.logs(), "ai.outfit.explanation_replaced") || w.choicesToday() != 1 {
				t.Errorf("the replacement was not logged, or %d counted", w.choicesToday())
			}
		})
	}
}

// The day's limit reached: no choice is asked for, never a refusal; the
// generation is still recorded.
func TestTheDaysChoicesAreLimitedWithoutARefusal(t *testing.T) {
	t.Parallel()
	w := newPickWorld(t, pickOptions{}, ranks([]string{"O1", "O2", "O3"}, modelExplanation))
	limit, _ := quota.Limit(ai.OutfitExplanation)
	w.exec(`INSERT INTO "AiUsage" ("id","userId","feature","day","count","updatedAt") VALUES ('u1', $1, 'outfit_explanation', (atlas_now() + interval '5 hours')::date, $2, now())`, w.user, limit)
	w.generated(false)
	w.pickAll()
	if len(w.provider.asked()) != 0 || w.choicesToday() != limit {
		t.Errorf("asked %d times, %d counted", len(w.provider.asked()), w.choicesToday())
	}
	if requests := w.events(ai.EventRequest); len(requests) != 1 || requests[0]["reason"] != "quota_exceeded" {
		t.Errorf("requests: %v", requests)
	}
	if n := query[int](w.api, `SELECT count(*)::int FROM "OutfitGeneration" WHERE "userId" = $1 AND "pickId" IS NULL AND "outfits" = 3`, w.user); n != 1 {
		t.Errorf("%d plain records", n)
	}
}

// Home's own request for today's outfit (automatic, owner decision
// 2026-12-19) gets the engine's outfits with no choice: the stylist is not
// asked, no unit of the day is taken and nothing is told to the monitoring;
// the generation is recorded as a plain one. With one unit left, the user's
// own request after it still gets its choice.
func TestHomesAutomaticRequestAsksForNoChoiceAndTakesNoUnit(t *testing.T) {
	t.Parallel()
	w := newPickWorld(t, pickOptions{}, ranks([]string{"O3", "O1", "O2"}, modelExplanation))
	limit, _ := quota.Limit(ai.OutfitExplanation)
	w.exec(`INSERT INTO "AiUsage" ("id","userId","feature","day","count","updatedAt") VALUES ('u1', $1, 'outfit_explanation', (atlas_now() + interval '5 hours')::date, $2, now())`, w.user, limit-1)

	got := w.do(generateCall(w.m, map[string]any{"occasion": "date", "automatic": true}))
	if got.status != http.StatusOK {
		t.Fatalf("generate: %d %s", got.status, got.raw)
	}
	w.answered(got, w.engineAnswer(nil))
	w.pickAll()
	if len(w.provider.asked()) != 0 || w.choicesToday() != limit-1 {
		t.Errorf("automatic: asked %d times, %d counted", len(w.provider.asked()), w.choicesToday())
	}
	// As Home sends it: no occasion.
	got = w.do(generateCall(w.m, map[string]any{"automatic": true}))
	if got.status != http.StatusOK || got.body["pickId"] != nil || len(got.body["outfits"].([]any)) == 0 {
		t.Fatalf("automatic without an occasion: %d %s", got.status, got.raw)
	}
	w.pickAll()
	if len(w.provider.asked()) != 0 || w.choicesToday() != limit-1 {
		t.Errorf("automatic without an occasion: asked %d times, %d counted", len(w.provider.asked()), w.choicesToday())
	}
	if requests := w.events(ai.EventRequest); len(requests) != 0 {
		t.Errorf("automatic told the monitoring: %v", requests)
	}
	if n := query[int](w.api, `SELECT count(*)::int FROM "OutfitGeneration" WHERE "userId" = $1 AND "pickId" IS NULL AND "outfits" > 0`, w.user); n != 2 {
		t.Errorf("%d plain records", n)
	}

	got = w.do(generateCall(w.m, map[string]any{"occasion": "date", "automatic": false}))
	id, _ := got.body["pickId"].(string)
	if got.status != http.StatusOK || id == "" {
		t.Fatalf("the user's request: %d %s", got.status, got.raw)
	}
	w.pickAll()
	w.chose(id, "done", w.tempID(2), modelExplanation)
	if len(w.provider.asked()) != 1 || w.choicesToday() != limit {
		t.Errorf("the user's request: asked %d times, %d counted", len(w.provider.asked()), w.choicesToday())
	}
}

func TestTheRolloutAndTheMockAskForNoChoice(t *testing.T) {
	t.Parallel()
	w := newPickWorld(t, pickOptions{rollout: &config.AIRollout{Stylist: true, Vision: true, Outfit: false, Percent: 100}}, ranks([]string{"O1", "O2", "O3"}, modelExplanation))
	w.generated(false)
	if len(w.provider.asked()) != 0 || w.choicesToday() != 0 {
		t.Errorf("asked %d times", len(w.provider.asked()))
	}
	if requests := w.events(ai.EventRequest); len(requests) != 1 || requests[0]["outcome"] != "disabled" || requests[0]["reason"] != ai.FeatureDisabled {
		t.Errorf("requests: %v", requests)
	}

	// The mock provider (a test environment's).
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	for _, row := range closet() {
		a.insertItem(a.userID(m.email), row)
	}
	a.generated(generateCall(m, map[string]any{"occasion": "date"}), expectation(t, engine.Input{Wardrobe: itemsOf(t, closet()), Occasion: "date"}, "date", nil, nil))
	var mockRequests int
	for _, line := range strings.Split(a.logs(), "\n") {
		if strings.Contains(line, `"msg":"ai.request"`) && strings.Contains(line, `"reason":"mock_provider"`) && strings.Contains(line, `"outcome":"fallback"`) {
			mockRequests++
		}
	}
	if mockRequests != 1 {
		t.Errorf("%d mock fallbacks told to the monitoring", mockRequests)
	}
}

// The generation waits for no model; each attempt stays within its budget,
// a retry inside an attempt not outlasting it.
func TestTheChoiceStaysWithinItsBudget(t *testing.T) {
	t.Parallel()
	w := newPickWorld(t, pickOptions{delay: time.Second, budget: 1500 * time.Millisecond}, failsWith(500))
	started := time.Now()
	id := w.generated(true)
	if took := time.Since(started); took > time.Second {
		t.Errorf("the generation took %s: it waited for the model", took)
	}
	started = time.Now()
	if err := w.picker.Pick(context.Background(), id, false); err == nil {
		t.Fatal("an attempt out of time is worth trying again")
	}
	if took := time.Since(started); took > 2100*time.Millisecond {
		t.Errorf("the attempt took %s with a budget of 1.5 s", took)
	}
	w.chose(id, "pending", nil, nil)
	// The budget ran out during the retry: the monitoring says so, not that
	// the provider's call was given up.
	if requests := w.events(ai.EventRequest); len(requests) != 1 || requests[0]["reason"] != "deadline" {
		t.Errorf("requests: %v", requests)
	}
	if w.choicesToday() != 1 {
		t.Errorf("%d counted while the choice waits", w.choicesToday())
	}
}

// What the model is asked does not depend on the user's colour profile, not
// even on whether there is one: with the profile switched on, the request of
// a user with a profile that reorders the outfits shown is byte for byte the
// request of the same user without one.
func TestTheModelIsAskedTheSameWithAndWithoutAColourProfile(t *testing.T) {
	t.Parallel()
	w := newPickWorld(t, pickOptions{colorProfile: true}, ranks([]string{"O1", "O2", "O3"}, modelExplanation))
	order := func(got answer) string {
		t.Helper()
		if got.body["pickId"] == nil {
			t.Fatalf("no choice asked: %s", got.raw)
		}
		var ids []string
		for _, o := range got.body["outfits"].([]any) {
			ids = append(ids, o.(map[string]any)["tempId"].(string))
		}
		return strings.Join(ids, ",")
	}
	without := order(w.generate())
	// The colours of the engine's last outfit are the profile's, those of
	// its first the ones to avoid.
	colours := func(i int) string {
		t.Helper()
		var out []string
		for _, item := range w.engineAnswer(nil)["outfits"].([]any)[i].(map[string]any)["items"].([]any) {
			for _, c := range item.(map[string]any)["colors"].([]any) {
				if !slices.Contains(out, c.(string)) {
					out = append(out, c.(string))
				}
			}
		}
		b, err := json.Marshal(out)
		if err != nil {
			t.Fatal(err)
		}
		return string(b)
	}
	w.exec(`INSERT INTO "ColorProfile" ("id","userId","undertone","season","contrastLevel","recommendedColors","neutralColors","cautionColors",
		"analysisJson","confidence","undertoneConfidence","createdAt","updatedAt")
		VALUES ('cp-1',$1,'cool','winter','high',$2,'[]',$3,'{}',0.9,0.8,now(),now())`, w.user, colours(2), colours(0))
	w.exec(`INSERT INTO "UserProfile" ("id","userId","skinTone","skinUndertone","hairColor","eyeColor","colorProfileId","createdAt","updatedAt")
		VALUES ('p-1',$1,'deep','cool','qora','jigarrang','cp-1',now(),now())
		ON CONFLICT ("userId") DO UPDATE SET "skinTone" = 'deep', "skinUndertone" = 'cool', "hairColor" = 'qora', "eyeColor" = 'jigarrang', "colorProfileId" = 'cp-1'`, w.user)
	with := order(w.generate())
	if with == without {
		t.Fatalf("the profile does not reorder the outfits shown (%s): the test proves nothing", with)
	}
	w.pickAll()
	sent := w.provider.asked()
	if len(sent) != 2 {
		t.Fatalf("asked %d times", len(sent))
	}
	if !bytes.Equal(sent[0], sent[1]) {
		t.Errorf("the request with a colour profile differs\n without %s\n    with %s", sent[0], sent[1])
	}
	for _, word := range []string{"colorProfile", "undertone", "winter", "personal_palette", "jigarrang"} {
		if bytes.Contains(sent[1], []byte(word)) {
			t.Errorf("the request names %q", word)
		}
	}
}

// A choice stored by an earlier version of the ranking request may carry the
// user's colour profile: it is never sent, ends none and gives its unit back.
func TestAChoiceAskedByAnEarlierVersionIsNeverSent(t *testing.T) {
	t.Parallel()
	for name, change := range map[string]string{
		"no version":         `"pickAsk" - 'version'`,
		"an earlier version": `jsonb_set("pickAsk", '{version}', '"v2"')`,
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			w := newPickWorld(t, pickOptions{}, ranks([]string{"O1", "O2", "O3"}, modelExplanation))
			id := w.generated(true)
			w.exec(`UPDATE "OutfitGeneration" SET "pickAsk" = `+change+` WHERE "pickId" = $1`, id)
			w.pickAll()
			w.chose(id, "none", nil, nil)
			if len(w.provider.asked()) != 0 || w.choicesToday() != 0 {
				t.Errorf("asked %d times, %d counted", len(w.provider.asked()), w.choicesToday())
			}
		})
	}
}

// A quota that cannot be counted: no choice, not a failure.
func TestAQuotaThatCannotBeCountedAsksForNoChoice(t *testing.T) {
	t.Parallel()
	w := newPickWorld(t, pickOptions{}, ranks([]string{"O1", "O2", "O3"}, modelExplanation))
	w.exec(`ALTER TABLE "AiUsage" RENAME TO "AiUsageGone"`)
	w.generated(false)
	if len(w.provider.asked()) != 0 {
		t.Errorf("asked %d times", len(w.provider.asked()))
	}
	if requests := w.events(ai.EventRequest); len(requests) != 1 || requests[0]["reason"] != "quota_error" {
		t.Errorf("requests: %v", requests)
	}
}

// A choice that cannot be stored with its job: the outfits as always, no
// choice, the unit back and the generation recorded.
func TestAChoiceThatCannotBeQueuedGivesItsUnitBack(t *testing.T) {
	t.Parallel()
	w := newPickWorld(t, pickOptions{queue: brokenQueue{}}, ranks([]string{"O1", "O2", "O3"}, modelExplanation))
	w.generated(false)
	if w.choicesToday() != 0 || !strings.Contains(w.logs(), "the queue is closed") {
		t.Errorf("%d counted; log %s", w.choicesToday(), w.logs())
	}
	if n := query[int](w.api, `SELECT count(*)::int FROM "OutfitGeneration" WHERE "userId" = $1 AND "pickId" IS NULL AND "outfits" = 3`, w.user); n != 1 {
		t.Errorf("%d plain records", n)
	}
	if quotas := w.events(ai.EventQuota); len(quotas) != 2 || quotas[1]["action"] != "refunded" || quotas[1]["reason"] != "store_failed" {
		t.Errorf("quota events: %v", quotas)
	}
}

// A choice is read by its user only, for a day; an unknown id is not found.
func TestAChoiceIsTheUsersForADay(t *testing.T) {
	t.Parallel()
	w := newPickWorld(t, pickOptions{}, ranks([]string{"O1", "O2", "O3"}, modelExplanation))
	id := w.generated(true)
	other := w.mobileRegister(nil)
	w.is(w.pick(other, id), http.StatusNotFound, "NOT_FOUND")
	w.is(w.pick(w.m, "no-such-choice"), http.StatusNotFound, "NOT_FOUND")
	w.chose(id, "pending", nil, nil)
	w.exec(`UPDATE "OutfitGeneration" SET "at" = "at" - interval '1 day 1 minute' WHERE "pickId" = $1`, id)
	w.is(w.pick(w.m, id), http.StatusNotFound, "NOT_FOUND")
	w.is(w.do(call{method: http.MethodGet, path: "/api/v1/outfits/picks/" + id, contract: "/api/v1/outfits/picks/{id}"}), http.StatusUnauthorized, "UNAUTHORIZED")
}

// The owner's switch turned off after the generation: the job ends the
// choice none without a call, the unit back.
func TestTheSwitchTurnedOffEndsTheChoiceWithoutACall(t *testing.T) {
	t.Parallel()
	w := newPickWorld(t, pickOptions{}, ranks([]string{"O1", "O2", "O3"}, modelExplanation))
	id := w.generated(true)
	w.is(w.putSettings(w.signedInAdmin(), "features", featureSwitches(true, true, true, false)), http.StatusOK, "")
	w.pickAll()
	w.chose(id, "none", nil, nil)
	if len(w.provider.asked()) != 0 || w.choicesToday() != 0 {
		t.Errorf("asked %d times, %d counted", len(w.provider.asked()), w.choicesToday())
	}
	if reason := query[string](w.api, `SELECT "pickReason" FROM "OutfitGeneration" WHERE "pickId" = $1`, id); reason != outfits.PickReasonOutfitDisabled {
		t.Errorf("reason %q", reason)
	}
	// Off, the next generation asks for none.
	w.generated(false)
}

// The guard ends a choice still pending ten minutes after its generation
// whose job is gone, with its unit back; one whose job can still run, or a
// younger one, is left.
func TestTheGuardEndsAChoiceWhoseJobIsGone(t *testing.T) {
	t.Parallel()
	w := newPickWorld(t, pickOptions{}, ranks([]string{"O1", "O2", "O3"}, modelExplanation))
	// At most two of a user's choices wait at once (MaxPendingPicksPerUser):
	// the one whose job is gone is ended before the queued one is asked.
	young := w.generated(true)
	gone := w.generated(true)
	w.exec(`UPDATE "OutfitGeneration" SET "at" = "at" - interval '11 minutes' WHERE "pickId" = $1`, gone)
	w.exec(`DELETE FROM river.river_job WHERE kind = 'outfit_pick' AND args->>'pickId' IN ($1, $2)`, young, gone)
	ended, err := w.picker.EndAbandonedPicks(context.Background(), 10)
	if err != nil || ended != 1 {
		t.Fatalf("ended %d: %v", ended, err)
	}
	w.chose(gone, "none", nil, nil)
	w.chose(young, "pending", nil, nil)
	// An old choice whose job still waits in the queue is left to it.
	queued := w.generated(true)
	w.exec(`UPDATE "OutfitGeneration" SET "at" = "at" - interval '11 minutes' WHERE "pickId" = $1`, queued)
	if ended, err := w.picker.EndAbandonedPicks(context.Background(), 10); err != nil || ended != 0 {
		t.Fatalf("ended %d: %v", ended, err)
	}
	w.chose(queued, "pending", nil, nil)
	w.chose(young, "pending", nil, nil)
	if w.choicesToday() != 2 {
		t.Errorf("%d counted", w.choicesToday())
	}
	// A job marked running whose attempt began ten minutes ago has stopped.
	w.exec(`UPDATE river.river_job SET state = 'running', attempted_at = now() - interval '11 minutes' WHERE kind = 'outfit_pick' AND args->>'pickId' = $1`, queued)
	if ended, err := w.picker.EndAbandonedPicks(context.Background(), 10); err != nil || ended != 1 {
		t.Fatalf("ended %d: %v", ended, err)
	}
	w.chose(queued, "none", nil, nil)
	if w.choicesToday() != 1 {
		t.Errorf("%d counted", w.choicesToday())
	}
}

// The worker stops during the last attempt's call (a deploy: River cancels
// the job's context): the choice still ends none with its unit back, since
// the end does not stop with the attempt (a unit is held), instead of
// staying pending until the guard.
func TestALastAttemptStoppedDuringItsCallStillEndsTheChoice(t *testing.T) {
	t.Parallel()
	ctx, stop := context.WithCancel(context.Background())
	defer stop()
	w := newPickWorld(t, pickOptions{}, func(rw http.ResponseWriter) {
		stop()
		time.Sleep(50 * time.Millisecond)
		rw.WriteHeader(http.StatusInternalServerError)
	})
	id := w.generated(true)
	if err := w.picker.Pick(ctx, id, true); err != nil {
		t.Fatalf("the last attempt: %v", err)
	}
	w.chose(id, "none", nil, nil)
	if w.choicesToday() != 0 {
		t.Errorf("%d counted", w.choicesToday())
	}
	if quotas := w.events(ai.EventQuota); len(quotas) != 2 || quotas[1]["action"] != "refunded" {
		t.Errorf("quota events: %v", quotas)
	}
}

// Two of the user's choices waiting: the next generation answers with no
// choice, its unit back and a plain record; once they end, a generation
// asks for one again.
func TestAUserWithTwoChoicesWaitingGetsNoThird(t *testing.T) {
	t.Parallel()
	w := newPickWorld(t, pickOptions{}, ranks([]string{"O1", "O2", "O3"}, modelExplanation))
	first, second := w.generated(true), w.generated(true)
	w.generated(false)
	if w.choicesToday() != 2 || len(w.provider.asked()) != 0 {
		t.Errorf("%d counted, asked %d times", w.choicesToday(), len(w.provider.asked()))
	}
	if quotas := w.events(ai.EventQuota); len(quotas) != 4 || quotas[3]["action"] != "refunded" || quotas[3]["reason"] != "too_many_pending" {
		t.Errorf("quota events: %v", quotas)
	}
	if requests := w.events(ai.EventRequest); len(requests) != 1 || requests[0]["outcome"] != "fallback" || requests[0]["reason"] != "too_many_pending" {
		t.Errorf("requests: %v", requests)
	}
	if n := query[int](w.api, `SELECT count(*)::int FROM "OutfitGeneration" WHERE "userId" = $1 AND "pickId" IS NULL AND "outfits" = 3`, w.user); n != 1 {
		t.Errorf("%d plain records", n)
	}
	// Another user is not held back by this one's choices.
	other := w.mobileRegister(nil)
	for _, row := range closet() {
		row.ID = "other-" + row.ID
		w.insertItem(w.userID(other.email), row)
	}
	if got := w.do(generateCall(other, map[string]any{"occasion": "date"})); got.status != http.StatusOK || got.body["pickId"] == nil {
		t.Errorf("another user's generation: %d %s", got.status, got.raw)
	}
	w.pickAll()
	w.chose(first, "done", w.tempID(0), modelExplanation)
	w.chose(second, "done", w.tempID(0), modelExplanation)
	w.generated(true)
}

// An account deleted while its choice waits, before the job runs or while
// the model answers: nothing of it is kept or written back, and the job
// ends without trying again.
func TestAnAccountDeletedWhileItsChoiceWaits(t *testing.T) {
	t.Parallel()
	gone := func(w *pickWorld) {
		t.Helper()
		if n := query[int](w.api, `SELECT count(*)::int FROM "OutfitGeneration" WHERE "userId" = $1`, w.user); n != 0 {
			t.Errorf("%d generation records kept", n)
		}
		if n := query[int](w.api, `SELECT count(*)::int FROM "User" WHERE "id" = $1`, w.user); n != 0 {
			t.Errorf("the account is still there")
		}
	}
	t.Run("before the job runs", func(t *testing.T) {
		t.Parallel()
		w := newPickWorld(t, pickOptions{}, ranks([]string{"O1", "O2", "O3"}, modelExplanation))
		id := w.generated(true)
		w.exec(`DELETE FROM "User" WHERE "id" = $1`, w.user)
		if err := w.picker.Pick(context.Background(), id, false); err != nil {
			t.Fatalf("the job's attempt: %v", err)
		}
		gone(w)
		if len(w.provider.asked()) != 0 || len(w.events("outfits: a choice to make is gone or ended")) != 1 {
			t.Errorf("asked %d times; log %s", len(w.provider.asked()), w.logs())
		}
	})
	t.Run("while the model answers", func(t *testing.T) {
		t.Parallel()
		var w *pickWorld
		answer := ranks([]string{"O1", "O2", "O3"}, modelExplanation)
		w = newPickWorld(t, pickOptions{}, func(rw http.ResponseWriter) {
			w.exec(`DELETE FROM "User" WHERE "id" = $1`, w.user)
			answer(rw)
		})
		id := w.generated(true)
		if err := w.picker.Pick(context.Background(), id, false); err != nil {
			t.Fatalf("the job's attempt: %v", err)
		}
		gone(w)
		if len(w.provider.asked()) != 1 {
			t.Errorf("asked %d times", len(w.provider.asked()))
		}
	})
}

// Choices the server always refuses cost a bounded number of units a day:
// ten, and the three that refused answers give back. The user still gets
// the engine's outfits, with no choice.
func TestChoicesAlwaysRefusedAreBounded(t *testing.T) {
	t.Parallel()
	w := newPickWorld(t, pickOptions{}, saysText(`{"selectedCandidate":"O1"}`))
	for range 13 {
		w.generated(true)
		w.pickAll()
	}
	w.generated(false)
	if asked := len(w.provider.asked()); asked != 2*13 || w.choicesToday() != 10 {
		t.Errorf("asked %d times, %d counted", asked, w.choicesToday())
	}
}

// An attempt whose choice was refused counts however the job ends: a later
// attempt with no answer, or an abandoned choice, gives the unit back only
// within the day's bound.
func TestARefusedChoiceOfAnEarlierAttemptIsBounded(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	for name, end := range map[string]func(w *pickWorld, id string) error{
		"the last attempt has no answer": func(w *pickWorld, id string) error { return w.picker.Pick(ctx, id, true) },
		"abandoned": func(w *pickWorld, id string) error {
			w.exec(`UPDATE "OutfitGeneration" SET "at" = "at" - interval '11 minutes'`)
			_, err := w.picker.EndAbandonedPicks(ctx, 10)
			return err
		},
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			w := newPickWorld(t, pickOptions{}, saysText(`{"selectedCandidate":"O1"}`), failsWith(500))
			w.exec(`INSERT INTO "AiUsage" ("id","userId","feature","day","count","updatedAt") VALUES ('r1', $1, 'refused_answer', (atlas_now() + interval '5 hours')::date, $2, now())`, w.user, quota.RefusedRefunds)
			id := w.generated(true)
			w.exec(`DELETE FROM river.river_job WHERE kind = 'outfit_pick'`)
			if err := w.picker.Pick(ctx, id, false); err == nil {
				t.Fatal("the first attempt is worth another")
			}
			if err := end(w, id); err != nil {
				t.Fatal(err)
			}
			w.chose(id, "none", nil, nil)
			if w.choicesToday() != 1 {
				t.Errorf("%d counted; want the unit used", w.choicesToday())
			}
		})
	}
}
