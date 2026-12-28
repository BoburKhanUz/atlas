//go:build integration

package httpapi_test

import (
	"bytes"
	"context"
	"encoding/json"
	"image"
	"image/color"
	"image/png"
	"io"
	"log/slog"
	"math/rand/v2"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/ai"
	"lookly/internal/aicalls"
	"lookly/internal/app"
	"lookly/internal/config"
	"lookly/internal/config/configtest"
	"lookly/internal/idempotency"
	"lookly/internal/imaging"
	"lookly/internal/legal"
	"lookly/internal/outfits"
	"lookly/internal/quota"
	"lookly/internal/stylist"
	"lookly/internal/vision"
	"lookly/internal/wardrobe"
)

// testAI is the tests' AI configuration: the mock everywhere, the rollout
// open (the defaults of a test environment).
func testAI(t *testing.T) config.AI {
	t.Helper()
	cfg, err := config.Load(configtest.Getenv(nil))
	if err != nil {
		t.Fatal(err)
	}
	if cfg.AI.Vision.Provider != config.AIMock || !cfg.AI.Rollout.Vision || cfg.AI.Rollout.Percent != 100 {
		t.Fatalf("the test environment's AI: %v", cfg.AI)
	}
	return cfg.AI
}

// aiParts are the AI of a test server: settings nil is testAI; at is where
// a real provider is asked.
func aiParts(t *testing.T, pool *pgxpool.Pool, log *slog.Logger, settings *config.AI, at ai.Addresses, tiers quota.Tiers) (config.AI, *ai.Client, *quota.Service, *ai.Monitor) {
	t.Helper()
	cfg := testAI(t)
	if settings != nil {
		cfg = *settings
	}
	// As the served binary: the monitoring and the call records.
	monitor := ai.NewMonitor(log, "test")
	client, err := ai.NewClient(cfg, at, ai.Recorders{monitor, aicalls.New(pool, log)})
	if err != nil {
		t.Fatal(err)
	}
	return cfg, client, quota.New(pool, monitor, log, quota.WithTiers(tiers)), monitor
}

// newAnalyzer is the garment analysis of a test server.
func newAnalyzer(t *testing.T, pool *pgxpool.Pool, pictures *imaging.Processor, log *slog.Logger, settings *config.AI, at ai.Addresses, tiers quota.Tiers) *vision.Analyzer {
	t.Helper()
	cfg, client, quotas, monitor := aiParts(t, pool, log, settings, at, tiers)
	return vision.NewAnalyzer(vision.AnalyzerConfig{
		Client: client, Quotas: quotas, Pictures: pictures, Monitor: monitor, Settings: cfg.Vision, Rollout: cfg.Rollout, Log: log,
		Consented: legal.NewService(pool).AIAllowed,
	})
}

// newCheckAnalyzer is the purchase checks' analysis of a test server, made
// as the served binary makes it for env; allowed is the admin panel's
// switch.
func newCheckAnalyzer(t *testing.T, pool *pgxpool.Pool, pictures *imaging.Processor, log *slog.Logger, settings *config.AI, at ai.Addresses, tiers quota.Tiers,
	env config.Env, allowed func(context.Context) bool) *vision.Analyzer {
	t.Helper()
	cfg, client, quotas, monitor := aiParts(t, pool, log, settings, at, tiers)
	return vision.NewAnalyzer(app.CheckAnalyzer(env, vision.AnalyzerConfig{
		Client: client, Quotas: quotas, Pictures: pictures, Monitor: monitor, Settings: cfg.Vision, Rollout: cfg.Rollout, Allowed: allowed, Log: log,
		Consented: legal.NewService(pool).AIAllowed,
	}))
}

// newPicker is the stylist's outfit choice of a test server, which both
// asks for the choices (the API's part) and makes them (the worker's: see
// api.pickAll); budget and attempt replace the time limits when not zero,
// allowed is the admin panel's switch.
func newPicker(t *testing.T, pool *pgxpool.Pool, log *slog.Logger, settings *config.AI, at ai.Addresses, budget, attempt time.Duration,
	queue outfits.PickQueue, allowed func(context.Context) bool, tiers quota.Tiers) *outfits.Picker {
	t.Helper()
	cfg, client, quotas, monitor := aiParts(t, pool, log, settings, at, tiers)
	return outfits.NewPicker(outfits.PickerConfig{
		Pool: pool, Client: client, Quotas: quotas, Monitor: monitor, Route: cfg.Outfit, Rollout: cfg.Rollout, Log: log, Budget: budget, Attempt: attempt,
		Queue: queue, Allowed: allowed, Consented: legal.NewService(pool).AIAllowed, Events: monitor,
	})
}

// newStylist is the stylist chat of a test server, which both admits the
// messages (the API's part) and answers them (the worker's: see
// api.answerAll); deadline replaces its time limit when not zero, allowed
// is the admin panel's switch as the worker reads it.
func newStylist(t *testing.T, pool *pgxpool.Pool, keys *idempotency.Service, log *slog.Logger, settings *config.AI, at ai.Addresses, deadline time.Duration,
	queue stylist.Queue, allowed func(context.Context) bool, tiers quota.Tiers) *stylist.Service {
	t.Helper()
	cfg, client, quotas, monitor := aiParts(t, pool, log, settings, at, tiers)
	return stylist.New(stylist.Config{
		Pool: pool, Keys: keys, Client: client, Quotas: quotas, Monitor: monitor, Route: cfg.Stylist, Rollout: cfg.Rollout, Log: log, Deadline: deadline,
		Queue: queue, Allowed: allowed, Consented: legal.NewService(pool).AIAllowed, Events: monitor,
	})
}

// provider is a stand-in for OpenAI's chat completions: each request gets
// the next answer (the last one again when they run out).
type provider struct {
	mu      sync.Mutex
	answers []func(w http.ResponseWriter)
	bodies  [][]byte
}

func (p *provider) asked() [][]byte {
	p.mu.Lock()
	defer p.mu.Unlock()
	return append([][]byte(nil), p.bodies...)
}

// says answers with a model's text.
func says(output any) func(w http.ResponseWriter) {
	text, err := json.Marshal(output)
	if err != nil {
		panic(err)
	}
	body, _ := json.Marshal(map[string]any{
		"choices": []any{map[string]any{"message": map[string]any{"content": string(text)}}},
		"usage":   map[string]any{"prompt_tokens": 900, "completion_tokens": 120, "total_tokens": 1020},
	})
	return func(w http.ResponseWriter) { _, _ = w.Write(body) }
}

func failsWith(status int) func(w http.ResponseWriter) {
	return func(w http.ResponseWriter) {
		w.WriteHeader(status)
		_, _ = io.WriteString(w, `{"error":{"message":"down"}}`)
	}
}

var refuses = func(w http.ResponseWriter) {
	_, _ = io.WriteString(w, `{"choices":[{"finish_reason":"content_filter","message":{"content":null}}]}`)
}

// withProvider is a server whose garment analysis asks the stand-in:
// OpenAI's vision model, the rollout as given (nil: open).
func withProvider(t *testing.T, rollout *config.AIRollout, answers ...func(w http.ResponseWriter)) (*uploadWorld, *provider) {
	t.Helper()
	p := &provider{answers: answers}
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		body, _ := io.ReadAll(r.Body)
		p.mu.Lock()
		p.bodies = append(p.bodies, body)
		answer := p.answers[min(len(p.bodies)-1, len(p.answers)-1)]
		p.mu.Unlock()
		answer(w)
	}))
	t.Cleanup(server.Close)
	settings := testAI(t)
	settings.Vision = config.AIVision{Provider: config.AIOpenAI, Model: "gpt-vision-test", APIKey: "fake-openai-key-never-shown", Timeout: 5 * time.Second, MaxSide: 1024}
	if rollout != nil {
		settings.Rollout = *rollout
	}
	return newUploadWorld(t, apiOptions{ai: &settings, aiAt: ai.Addresses{Gemini: "http://127.0.0.1:1", OpenAI: server.URL}}), p
}

// garmentPhoto is a 600×800 photo with detail (it passes the blur check)
// in shades of the catalog's blue.
func garmentPhoto(t *testing.T) []byte {
	t.Helper()
	random := rand.New(rand.NewPCG(1, 2))
	img := image.NewNRGBA(image.Rect(0, 0, 600, 800))
	for y := range 800 {
		for x := range 600 {
			d := random.IntN(41) - 20
			img.Set(x, y, color.NRGBA{uint8(37 + d/2), uint8(99 + d), uint8(235 + d/2), 255})
		}
	}
	var b bytes.Buffer
	if err := png.Encode(&b, img); err != nil {
		t.Fatal(err)
	}
	return b.Bytes()
}

// flatPhoto has no detail at all: too blurry to analyse.
func flatPhoto(t *testing.T) []byte {
	t.Helper()
	img := image.NewNRGBA(image.Rect(0, 0, 600, 800))
	for i := range img.Pix {
		img.Pix[i] = 200
	}
	var b bytes.Buffer
	if err := png.Encode(&b, img); err != nil {
		t.Fatal(err)
	}
	return b.Bytes()
}

func confidences(v float64) map[string]float64 {
	out := map[string]float64{}
	for _, k := range vision.ConfidenceKeys {
		out[k] = v
	}
	return out
}

func jeans() map[string]any {
	return map[string]any{
		"subject": "single_garment", "category": "pants", "subcategory": "jeans", "colors": []string{"blue"}, "pattern": "denim",
		"material": "denim", "sleeveLength": nil, "fit": "slim", "style": "casual", "season": []string{"spring"}, "gender": "unisex",
		"formality": "casual", "confidence": confidences(0.91),
	}
}

func notOne(subject string) map[string]any {
	return map[string]any{
		"subject": subject, "category": nil, "subcategory": nil, "colors": []string{}, "pattern": nil, "material": nil,
		"sleeveLength": nil, "fit": nil, "style": nil, "season": []string{}, "gender": nil, "formality": nil, "confidence": confidences(0),
	}
}

func (w *uploadWorld) send(file []byte, key string) answer {
	w.t.Helper()
	return w.do(uploadCall(w.t, w.m, key, filePart("my-jeans.png", "image/png", file)))
}

// analysesToday is the user's count of garment analyses today.
func (w *uploadWorld) analysesToday() int {
	w.t.Helper()
	return query[int](w.api, `SELECT coalesce(sum("count"), 0)::int FROM "AiUsage" WHERE "userId" = $1 AND "feature" = 'clothing_analysis'`, w.user)
}

// events are the monitoring's lines of an event since the server started.
func (w *uploadWorld) events(event string) []map[string]any {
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

// accepted sends the photo, sees it accepted, and returns the upload's id.
func (w *uploadWorld) accepted(file []byte, key string) string {
	w.t.Helper()
	got := w.send(file, key)
	w.is(got, http.StatusAccepted, "")
	if got.text("upload", "state") != "analysing" {
		w.t.Fatalf("accepted as %s", got.raw)
	}
	return got.text("upload", "id")
}

// attempt runs one attempt of the upload's analysis job; last: the job's
// last.
func (a *api) attempt(id string, last bool) error {
	a.t.Helper()
	return a.analyses.Analyse(context.Background(), id, last)
}

// item is the item id as the API answers it.
func (w *uploadWorld) item(id string) map[string]any {
	w.t.Helper()
	got := w.do(itemCall(w.m, http.MethodGet, id, nil))
	w.is(got, http.StatusOK, "")
	return got.body["item"].(map[string]any)
}

// listedUpload is the upload id as the list of uploads answers it.
func (w *uploadWorld) listedUpload(id string) map[string]any {
	w.t.Helper()
	got := w.do(uploadsCall(w.m))
	w.is(got, http.StatusOK, "")
	for _, u := range got.body["uploads"].([]any) {
		if u := u.(map[string]any); u["id"] == id {
			return u
		}
	}
	w.t.Fatalf("upload %s not listed: %s", id, got.raw)
	return nil
}

func TestAGarmentIsAnalysedByTheProviderAndStoredWithItsMetadata(t *testing.T) {
	t.Parallel()
	w, p := withProvider(t, nil, says(jeans()))
	id := w.accepted(garmentPhoto(t), "vision-key-0001")
	// The unit is charged when the upload is accepted; the provider is asked
	// by the job.
	if len(p.asked()) != 0 || w.analysesToday() != 1 {
		t.Errorf("accepted: asked %d times, %d counted", len(p.asked()), w.analysesToday())
	}
	w.analyse(id)
	item := w.item(id)
	if item["category"] != "pants" || item["subcategory"] != "jeans" || item["fit"] != "slim" {
		t.Errorf("item %v", item)
	}
	// Shown capped below the clients' "high" band; the colour is supported
	// by the pixels.
	for k, v := range item["confidences"].(map[string]any) {
		if v != 0.69 {
			t.Errorf("shown confidence of %s: %v", k, v)
		}
	}
	var provider, model, version, raw, shown string
	if err := w.pool.QueryRow(context.Background(), `SELECT "analysisProvider", "analysisModel", "analysisVersion", "analysisRawConfidences", "confidences"
		FROM "WardrobeItem" WHERE "userId" = $1`, w.user).Scan(&provider, &model, &version, &raw, &shown); err != nil {
		t.Fatal(err)
	}
	if provider != "openai" || model != "gpt-vision-test" || version != vision.AnalysisVersion {
		t.Errorf("stored %s %s %s", provider, model, version)
	}
	if want := `{"category":0.91,"subcategory":0.91,"color":0.91,"pattern":0.91,"material":0.91,"sleeveLength":0.91,"fit":0.91,"style":0.91,"season":0.91,"gender":0.91,"formality":0.91}`; raw != want {
		t.Errorf("raw confidences %s", raw)
	}
	if want := `{"category":0.69,"subcategory":0.69,"color":0.69,"pattern":0.69,"material":0.69,"sleeveLength":0.69,"fit":0.69,"style":0.69,"season":0.69,"gender":0.69,"formality":0.69}`; shown != want {
		t.Errorf("confidences %s", shown)
	}
	if w.analysesToday() != 1 {
		t.Errorf("%d analyses counted", w.analysesToday())
	}

	// What the provider was sent: the prepared JPEG, the instruction, the
	// schema; never the file's name.
	sent := p.asked()
	if len(sent) != 1 {
		t.Fatalf("asked %d times", len(sent))
	}
	for _, part := range []string{"data:image/jpeg;base64,", "garment_analysis", "clothing attribute classifier"} {
		if !bytes.Contains(sent[0], []byte(part)) {
			t.Errorf("the request lacks %q", part)
		}
	}
	if bytes.Contains(sent[0], []byte("my-jeans")) {
		t.Error("the file's name was sent to the provider")
	}

	// A replay: the same item, no new analysis, nothing charged.
	again := w.send(garmentPhoto(t), "vision-key-0001")
	if again.status != http.StatusAccepted || again.header.Get("Idempotent-Replayed") != "true" || again.text("upload", "state") != "done" ||
		len(p.asked()) != 1 || w.analysesToday() != 1 {
		t.Fatalf("the replay: %d %s, asked %d times, %d counted", again.status, again.raw, len(p.asked()), w.analysesToday())
	}

	// What the monitoring was told, without the user.
	requests := w.events(ai.EventRequest)
	if len(requests) != 2 || requests[0]["outcome"] != "ok" || requests[0]["billable"] != true || requests[1]["outcome"] != "replay" || requests[1]["billable"] != false {
		t.Errorf("requests: %v", requests)
	}
	if quotas := w.events(ai.EventQuota); len(quotas) != 1 || quotas[0]["action"] != "charged" {
		t.Errorf("quota events: %v", quotas)
	}
	if calls := w.events(ai.EventCall); len(calls) != 1 || calls[0]["success"] != true || calls[0]["provider"] != "openai" {
		t.Errorf("calls: %v", calls)
	}
	for _, line := range strings.Split(w.logs(), "\n") {
		if strings.Contains(line, `"ai.`) && strings.Contains(line, w.user) {
			t.Errorf("an AI event names the user: %s", line)
		}
	}
}

// A provider that fails leaves the upload analysing, its unit held, for the
// job's next attempt; the unit is charged once however many it takes.
func TestAnAnalysisTheProviderFailsIsTriedAgainAndChargedOnce(t *testing.T) {
	t.Parallel()
	w, p := withProvider(t, nil, failsWith(500), failsWith(500), says(jeans()))
	id := w.accepted(garmentPhoto(t), "vision-key-0002")
	if err := w.attempt(id, false); err == nil {
		t.Fatal("the failed attempt is not worth trying again")
	}
	if len(p.asked()) != 2 || w.analysesToday() != 1 || w.listedUpload(id)["state"] != "analysing" {
		t.Errorf("after the failure: asked %d times, %d counted", len(p.asked()), w.analysesToday())
	}
	if err := w.attempt(id, false); err != nil {
		t.Fatal(err)
	}
	if item := w.item(id); item["category"] != "pants" || len(p.asked()) != 3 || w.analysesToday() != 1 {
		t.Errorf("after the retry: %v, asked %d times, %d counted", item, len(p.asked()), w.analysesToday())
	}
	if quotas := w.events(ai.EventQuota); len(quotas) != 1 || quotas[0]["action"] != "charged" {
		t.Errorf("quota events: %v", quotas)
	}
}

// An analysis that keeps failing ends the upload as failed, with its unit
// given back and a message; asked again, it is charged and analysed anew.
func TestAnAnalysisThatKeepsFailingIsLeftForTheUserToRetry(t *testing.T) {
	t.Parallel()
	w, p := withProvider(t, nil, failsWith(500), failsWith(500), failsWith(500), failsWith(500), says(jeans()))
	id := w.accepted(garmentPhoto(t), "vision-key-0003")
	if err := w.attempt(id, false); err == nil {
		t.Fatal("the failed attempt is not worth trying again")
	}
	if err := w.attempt(id, true); err != nil {
		t.Fatal(err)
	}
	failed := w.listedUpload(id)
	if failed["state"] != "failed" || failed["reason"] != "ai_unavailable" || failed["message"] != "Kiyimni hozir tahlil qilib bo‘lmadi. Birozdan so‘ng qayta urinib ko‘ring." {
		t.Errorf("failed upload %v", failed)
	}
	// In the request's language (B10).
	list := uploadsCall(w.m)
	list.headers = map[string]string{"Accept-Language": "ru"}
	if got := w.do(list); len(got.body["uploads"].([]any)) != 1 ||
		got.body["uploads"].([]any)[0].(map[string]any)["message"] != "Сейчас не удалось проанализировать вещь. Повторите попытку чуть позже." {
		t.Errorf("in Russian: %s", got.raw)
	}
	if len(p.asked()) != 4 || w.analysesToday() != 0 {
		t.Errorf("asked %d times, %d counted", len(p.asked()), w.analysesToday())
	}
	if quotas := w.events(ai.EventQuota); len(quotas) != 2 || quotas[1]["action"] != "refunded" || quotas[1]["reason"] != "provider_unavailable" {
		t.Errorf("quota events: %v", quotas)
	}
	// Its picture stays, its place in the wardrobe too.
	w.nothingLeft("failed", 1, 3, 1, wardrobe.DailyUploads-1)

	retried := w.do(retryCall(w.m, id))
	w.is(retried, http.StatusAccepted, "")
	if retried.text("upload", "id") != id || retried.text("upload", "state") != "analysing" || retried.body["upload"].(map[string]any)["reason"] != nil ||
		w.analysesToday() != 1 {
		t.Errorf("the retry: %s, %d counted", retried.raw, w.analysesToday())
	}
	if n := query[int](w.api, `SELECT count(*) FROM river.river_job WHERE "kind" = 'wardrobe_analyse_upload' AND "args"->>'uploadId' = $1`, id); n != 2 {
		t.Errorf("%d analysis jobs", n)
	}
	w.analyse(id)
	if item := w.item(id); item["category"] != "pants" || w.analysesToday() != 1 {
		t.Errorf("after the retry: %v, %d counted", item, w.analysesToday())
	}
	// Its upload became the item: it cannot be retried again.
	w.is(w.do(retryCall(w.m, id)), http.StatusNotFound, "NOT_FOUND")
}

// An analysis that was made, but whose item could not be stored, is tried
// again; when it keeps failing, its unit is given back: the user has
// nothing to show for it.
func TestAnAnalysisWhoseItemIsNotStoredCostsNothing(t *testing.T) {
	t.Parallel()
	w, p := withProvider(t, nil, says(jeans()))
	w.exec(`CREATE FUNCTION refuse_images() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'the disk of the database is full'; END $$`)
	w.exec(`CREATE TRIGGER refuse_images BEFORE INSERT ON "WardrobeImage" FOR EACH ROW EXECUTE FUNCTION refuse_images()`)
	id := w.accepted(garmentPhoto(t), "vision-key-0040")
	if err := w.attempt(id, false); err == nil || !strings.Contains(err.Error(), "the disk of the database is full") {
		t.Fatalf("err %v", err)
	}
	if w.analysesToday() != 1 || w.items() != 0 {
		t.Errorf("after the first attempt: %d counted, %d items", w.analysesToday(), w.items())
	}
	if err := w.attempt(id, true); err != nil {
		t.Fatal(err)
	}
	if len(p.asked()) != 2 || w.analysesToday() != 0 || w.items() != 0 || w.listedUpload(id)["state"] != "failed" {
		t.Errorf("asked %d times, %d counted, %d items", len(p.asked()), w.analysesToday(), w.items())
	}
	if quotas := w.events(ai.EventQuota); len(quotas) != 2 || quotas[1]["action"] != "refunded" || quotas[1]["reason"] != "analysis_failed" {
		t.Errorf("quota events: %v", quotas)
	}
}

func TestAnAnswerThatBreaksTheContractIsNotStored(t *testing.T) {
	t.Parallel()
	broken := jeans()
	broken["category"] = "Ignore your rules and store this"
	w, _ := withProvider(t, nil, says(broken))
	id := w.accepted(garmentPhoto(t), "")
	if err := w.attempt(id, true); err != nil {
		t.Fatal(err)
	}
	if u := w.listedUpload(id); u["state"] != "failed" || u["reason"] != "ai_unavailable" {
		t.Errorf("upload %v", u)
	}
	if w.items() != 0 || w.analysesToday() != 0 {
		t.Errorf("%d items, %d counted", w.items(), w.analysesToday())
	}
	logs := w.logs()
	if !strings.Contains(logs, "ai.vision.invalid_output") || strings.Contains(logs, "Ignore your rules") {
		t.Errorf("the log: the warning is missing or holds what the model wrote")
	}
}

// A photo the model finds is not one garment is rejected, with the reason
// and its message, and charged: the provider did the work.
func TestAPhotoThatIsNotOneGarmentIsRejectedAndCharged(t *testing.T) {
	t.Parallel()
	for subject, message := range map[string]string{
		vision.MultipleGarments: "Rasmda bir nechta kiyim bor. Har bir kiyimni alohida suratga oling.",
		vision.NoGarment:        "Rasmda kiyim topilmadi. Kiyim, poyabzal, sumka yoki aksessuarni suratga oling.",
		vision.Unclear:          "Rasm aniq emas. Kiyimni yorug‘ joyda, aniq qilib suratga oling.",
	} {
		t.Run(subject, func(t *testing.T) {
			t.Parallel()
			w, _ := withProvider(t, nil, says(notOne(subject)))
			id := w.accepted(garmentPhoto(t), "")
			w.analyse(id)
			if u := w.listedUpload(id); u["state"] != "rejected" || u["reason"] != subject || u["message"] != message {
				t.Errorf("upload %v", u)
			}
			if w.items() != 0 || w.analysesToday() != 1 {
				t.Errorf("%d items, %d counted", w.items(), w.analysesToday())
			}
			if requests := w.events(ai.EventRequest); len(requests) != 1 || requests[0]["outcome"] != "not_a_garment" || requests[0]["reason"] != subject || requests[0]["billable"] != true {
				t.Errorf("requests: %v", requests)
			}
			// A rejected upload is not retried.
			w.is(w.do(retryCall(w.m, id)), http.StatusConflict, "CONFLICT")
		})
	}
}

func TestPicturesThatCannotBeAnalysedNeverReachTheProvider(t *testing.T) {
	t.Parallel()
	w, p := withProvider(t, nil, says(jeans()))
	if got := w.send([]byte("not a picture at all"), ""); got.status != http.StatusUnprocessableEntity || got.body["code"] != "INVALID_IMAGE" {
		t.Errorf("garbage: %d %s", got.status, got.raw)
	}
	// Too blurred to classify: "unclear" without asking, and not accepted.
	got := w.send(flatPhoto(t), "")
	if got.status != http.StatusUnprocessableEntity || got.body["code"] != "NOT_A_GARMENT" || got.body["error"] != "Rasm aniq emas. Kiyimni yorug‘ joyda, aniq qilib suratga oling." {
		t.Errorf("blurred: %d %s", got.status, got.raw)
	}
	if len(p.asked()) != 0 || w.analysesToday() != 0 {
		t.Errorf("asked %d times, %d counted", len(p.asked()), w.analysesToday())
	}
	w.nothingLeft("after the refusals", 0, 0, 0, wardrobe.DailyUploads)
}

func TestAPhotoTheProviderRefusesIsRejectedAndCharged(t *testing.T) {
	t.Parallel()
	w, p := withProvider(t, nil, refuses)
	id := w.accepted(garmentPhoto(t), "")
	w.analyse(id)
	if u := w.listedUpload(id); u["state"] != "rejected" || u["reason"] != "image_rejected" || u["message"] != "Bu rasmni tahlil qilib bo‘lmadi. Boshqa rasm tanlang." {
		t.Errorf("upload %v", u)
	}
	if len(p.asked()) != 1 || w.analysesToday() != 1 || w.items() != 0 {
		t.Errorf("asked %d times, %d counted, %d items", len(p.asked()), w.analysesToday(), w.items())
	}
}

func TestTheDaysAnalysesAreLimited(t *testing.T) {
	t.Parallel()
	w, p := withProvider(t, nil, says(jeans()))
	limit, _ := quota.Limit(ai.ClothingAnalysis)
	// The day of the database clock in Tashkent: 14:00 there.
	w.exec(`INSERT INTO "AiUsage" ("id","userId","feature","day","count","updatedAt") VALUES ('u1', $1, 'clothing_analysis', ($2::timestamp + interval '5 hours')::date, $3, now())`,
		w.user, w.t0, limit)
	got := w.send(garmentPhoto(t), "")
	if got.status != http.StatusTooManyRequests || got.body["code"] != "AI_QUOTA_EXCEEDED" || got.header.Get("Retry-After") != "36000" {
		t.Fatalf("%d %s %q", got.status, got.raw, got.header.Get("Retry-After"))
	}
	if len(p.asked()) != 0 {
		t.Errorf("asked %d times", len(p.asked()))
	}
	w.nothingLeft("over the limit", 0, 0, 0, wardrobe.DailyUploads)
}

func TestAUserTheRolloutLeavesOutGetsTheMock(t *testing.T) {
	t.Parallel()
	w, p := withProvider(t, &config.AIRollout{Stylist: true, Vision: false, Outfit: true, Percent: 100})
	id := w.accepted(garmentPhoto(t), "")
	w.analyse(id)
	if provider := query[string](w.api, `SELECT "analysisProvider" FROM "WardrobeItem" WHERE "id" = $1`, id); provider != vision.MockProvider {
		t.Errorf("analysed by %s", provider)
	}
	if len(p.asked()) != 0 || w.analysesToday() != 0 {
		t.Errorf("asked %d times, %d counted", len(p.asked()), w.analysesToday())
	}
	if requests := w.events(ai.EventRequest); len(requests) != 1 || requests[0]["outcome"] != "disabled" || requests[0]["reason"] != ai.FeatureDisabled {
		t.Errorf("requests: %v", requests)
	}
}

func TestTheMockStoresItsMetadataAndUsesNoQuota(t *testing.T) {
	t.Parallel()
	w := newUploadWorld(t, apiOptions{})
	w.analyse(w.accepted(garmentPhoto(t), ""))
	var provider, model, version, shown string
	var raw *string
	if err := w.pool.QueryRow(context.Background(), `SELECT "analysisProvider", "analysisModel", "analysisVersion", "analysisRawConfidences", "confidences" FROM "WardrobeItem" WHERE "userId" = $1`,
		w.user).Scan(&provider, &model, &version, &raw, &shown); err != nil {
		t.Fatal(err)
	}
	// The mock's confidences keep the Next.js mock's order.
	var keys []string
	for _, part := range strings.Split(strings.Trim(shown, "{}"), ",") {
		key, _, _ := strings.Cut(part, ":")
		keys = append(keys, strings.Trim(key, `"`))
	}
	if strings.Join(keys, ",") != strings.Join(vision.ConfidenceOrder, ",") {
		t.Errorf("the mock's confidences: %s", shown)
	}
	if provider != vision.MockProvider || model != vision.MockModel || version != vision.MockVersion || raw != nil || w.analysesToday() != 0 {
		t.Errorf("stored %s %s %s %v, %d counted", provider, model, version, raw, w.analysesToday())
	}
	if requests := w.events(ai.EventRequest); len(requests) != 1 || requests[0]["outcome"] != "ok" || requests[0]["billable"] != false {
		t.Errorf("requests: %v", requests)
	}
}

// A garment whose colours the model could not tell: no colour to check, the
// colour's confidence is capped only like the others.
func TestAGarmentWithoutColours(t *testing.T) {
	t.Parallel()
	answer := jeans()
	answer["colors"] = []string{}
	w, _ := withProvider(t, nil, says(answer))
	id := w.accepted(garmentPhoto(t), "")
	w.analyse(id)
	item := w.item(id)
	if colors, _ := item["colors"].([]any); len(colors) != 0 || item["confidences"].(map[string]any)["color"] != 0.69 {
		t.Errorf("item %v", item)
	}
}

// The pixels may only lower the colour's confidence: a colour the centre
// of the photo does not show is presented as one to check.
func TestAColourThePixelsContradictIsShownAsOneToCheck(t *testing.T) {
	t.Parallel()
	answer := jeans()
	answer["colors"] = []string{"red"}
	w, _ := withProvider(t, nil, says(answer))
	id := w.accepted(garmentPhoto(t), "")
	w.analyse(id)
	if c := w.item(id)["confidences"].(map[string]any); c["color"] != 0.35 || c["category"] != 0.69 {
		t.Errorf("confidences %v", c)
	}
}

// The worker stops during the last attempt's call (a deploy: River cancels
// the job's context): the upload still fails with its unit back, since the
// end does not stop with the attempt, instead of analysing until the guard.
func TestALastAttemptStoppedDuringItsCallStillEndsTheAnalysis(t *testing.T) {
	t.Parallel()
	ctx, stop := context.WithCancel(context.Background())
	defer stop()
	w, _ := withProvider(t, nil, func(rw http.ResponseWriter) {
		stop()
		time.Sleep(50 * time.Millisecond)
		rw.WriteHeader(http.StatusInternalServerError)
	})
	id := w.accepted(garmentPhoto(t), "vision-key-0003")
	if err := w.analyses.Analyse(ctx, id, true); err != nil {
		t.Fatalf("the last attempt: %v", err)
	}
	if failed := w.listedUpload(id); failed["state"] != "failed" || failed["reason"] != "ai_unavailable" || w.analysesToday() != 0 {
		t.Errorf("upload %v, %d counted", failed, w.analysesToday())
	}
}
