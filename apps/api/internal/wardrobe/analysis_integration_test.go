//go:build integration

package wardrobe_test

import (
	"context"
	"errors"
	"log/slog"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/ai"
	"lookly/internal/dbtest"
	"lookly/internal/jobs"
	"lookly/internal/storage"
	"lookly/internal/vision"
	"lookly/internal/wardrobe"
	"lookly/migrations"
)

// The analysis of an accepted upload in the worker (docs/plan/B12.md),
// against PostgreSQL and a storage directory, with the analyzer faked: its
// own rules are vision's tests.

// cannedAnalyzer answers each analysis with the next of its answers.
type cannedAnalyzer struct {
	mu      sync.Mutex
	answers []func(vision.Stored) (vision.Analysis, error)
	seen    []vision.Stored
}

func (c *cannedAnalyzer) AnalyzeStored(_ context.Context, s vision.Stored) (vision.Analysis, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.seen = append(c.seen, s)
	if len(c.answers) == 0 {
		return vision.Analysis{}, errors.New("not expected")
	}
	answer := c.answers[0]
	c.answers = c.answers[1:]
	return answer(s)
}

type quotaEvents struct {
	mu     sync.Mutex
	events []string
}

func (q *quotaEvents) RecordQuota(_ context.Context, _ ai.Feature, _, action, reason string) {
	q.mu.Lock()
	defer q.mu.Unlock()
	q.events = append(q.events, action+"/"+reason)
}

type analysisWorld struct {
	t        *testing.T
	pool     *pgxpool.Pool
	images   storage.Store
	analyzer *cannedAnalyzer
	events   *quotaEvents
	analyses *wardrobe.Analyses
	// bases are the uploads' file names (without the ending), by upload.
	bases map[string]string
}

func newAnalysisWorld(t *testing.T, answers ...func(vision.Stored) (vision.Analysis, error)) *analysisWorld {
	t.Helper()
	pool := dbtest.Empty(t)
	if err := migrations.Apply(context.Background(), pool); err != nil {
		t.Fatal(err)
	}
	// The end of abandoned analyses reads River's jobs.
	if _, err := jobs.Migrate(context.Background(), pool); err != nil {
		t.Fatal(err)
	}
	local, err := storage.NewLocal(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	w := &analysisWorld{t: t, pool: pool, images: local, analyzer: &cannedAnalyzer{answers: answers}, events: &quotaEvents{}, bases: map[string]string{}}
	w.analyses = wardrobe.NewAnalyses(wardrobe.AnalysesConfig{
		Pool: pool, Images: local, Analyzer: w.analyzer, Events: w.events, Log: slog.New(slog.DiscardHandler),
	})
	w.exec(`INSERT INTO "User" ("id","email","passwordHash","updatedAt") VALUES ('u1', 'u1@test.local', 'x', now())`)
	return w
}

func (w *analysisWorld) exec(sql string, args ...any) {
	w.t.Helper()
	if _, err := w.pool.Exec(context.Background(), sql, args...); err != nil {
		w.t.Fatalf("%s: %v", sql, err)
	}
}

func (w *analysisWorld) number(sql string, args ...any) int {
	w.t.Helper()
	var n int
	if err := w.pool.QueryRow(context.Background(), sql, args...).Scan(&n); err != nil {
		w.t.Fatalf("%s: %v", sql, err)
	}
	return n
}

// upload stores an upload of u1's with its master; charged: it holds a unit
// of today's (counted in "AiUsage"), as one admitted for the provider does.
func (w *analysisWorld) upload(id string, charged bool) {
	w.t.Helper()
	base, err := storage.NewBase("u1")
	if err != nil {
		w.t.Fatal(err)
	}
	w.bases[id] = base
	master := base + ".png"
	if err := w.images.Put(context.Background(), master, []byte("the master")); err != nil {
		w.t.Fatal(err)
	}
	day := "NULL"
	if charged {
		day = "(atlas_now() + interval '5 hours')::date"
		w.exec(`INSERT INTO "AiUsage" ("id","userId","feature","day","count","updatedAt")
			VALUES ('usage-' || $1, 'u1', 'clothing_analysis', (atlas_now() + interval '5 hours')::date, 1, now())
			ON CONFLICT ("userId","feature","day") DO UPDATE SET "count" = "AiUsage"."count" + 1`, id)
	}
	w.exec(`INSERT INTO "WardrobeUpload" (id, "userId", state, "storageKey", "displayKey", "thumbnailKey", width, height, "mimeType", bytes, sha256, sample, "hintName", "chargedDay")
		VALUES ($1, 'u1', 'analysing', $2, $3, $4, 1200, 1600, 'image/png', 4321, 'abcd', decode(repeat('07', 3072), 'hex'), 'my-jeans.png', `+day+`)`,
		id, master, base+"_display.webp", base+"_thumb.webp")
}

// used is today's count of analyses.
func (w *analysisWorld) used() int {
	w.t.Helper()
	return w.number(`SELECT coalesce(sum("count"), 0)::int FROM "AiUsage" WHERE "userId" = 'u1' AND "feature" = 'clothing_analysis'`)
}

func (w *analysisWorld) state(id string) string {
	w.t.Helper()
	var state, reason string
	var charged bool
	err := w.pool.QueryRow(context.Background(), `SELECT state, coalesce(reason, ''), "chargedDay" IS NOT NULL FROM "WardrobeUpload" WHERE id = $1`, id).Scan(&state, &reason, &charged)
	if err != nil {
		return "gone"
	}
	parts := []string{state}
	if reason != "" {
		parts = append(parts, reason)
	}
	if charged {
		parts = append(parts, "(holds a unit)")
	}
	return strings.Join(parts, " ")
}

func jeansAnalysis(used bool) func(vision.Stored) (vision.Analysis, error) {
	return func(vision.Stored) (vision.Analysis, error) {
		sub := "jeans"
		return vision.Analysis{
			Detection: vision.Detection{Category: "pants", Subcategory: &sub, Colors: []string{"blue"}, Season: []string{"spring"},
				Confidence: map[string]float64{"category": 0.9}},
			Provider: "openai", Model: "gpt-test", Version: vision.AnalysisVersion, RawConfidences: map[string]float64{"category": 0.91},
			Used: used,
		}, nil
	}
}

func refused(f *vision.Failure) func(vision.Stored) (vision.Analysis, error) {
	return func(vision.Stored) (vision.Analysis, error) { return vision.Analysis{}, f }
}

// Done: the upload becomes the item with the same id, its picture the
// item's image, and the upload is gone. The unit the analysis used stays
// used. The analyzer was given the stored master and what the mock reads.
func TestAnAnalysedUploadBecomesItsItem(t *testing.T) {
	t.Parallel()
	w := newAnalysisWorld(t, jeansAnalysis(true))
	w.upload("c1", true)
	if err := w.analyses.Analyse(context.Background(), "c1", false); err != nil {
		t.Fatal(err)
	}
	if got := w.state("c1"); got != "gone" {
		t.Errorf("the upload: %s", got)
	}
	var category, subcategory, provider, key, display, mime string
	var width, bytes int
	err := w.pool.QueryRow(context.Background(), `
		SELECT i.category, i.subcategory, i."analysisProvider", img."storageKey", img."displayKey", img."mimeType", img.width, img.bytes
		  FROM "WardrobeItem" i JOIN "WardrobeImage" img ON img."wardrobeItemId" = i.id
		 WHERE i.id = 'c1' AND i."userId" = 'u1' AND img."isPrimary"`).Scan(&category, &subcategory, &provider, &key, &display, &mime, &width, &bytes)
	if err != nil {
		t.Fatalf("the item: %v", err)
	}
	if category != "pants" || subcategory != "jeans" || provider != "openai" || key != w.bases["c1"]+".png" || display != w.bases["c1"]+"_display.webp" ||
		mime != "image/png" || width != 1200 || bytes != 4321 {
		t.Errorf("the item: %s %s %s %s %s %s %d %d", category, subcategory, provider, key, display, mime, width, bytes)
	}
	if w.used() != 1 || len(w.events.events) != 0 {
		t.Errorf("used %d, events %v", w.used(), w.events.events)
	}
	seen := w.analyzer.seen
	if len(seen) != 1 || string(seen[0].Master) != "the master" || seen[0].HintName != "my-jeans.png" || len(seen[0].Sample) != 3072 ||
		seen[0].UserID != "u1" || seen[0].Mock {
		t.Errorf("the analyzer was given %+v", seen)
	}
}

// An upload admitted for the mock holds no unit and is analysed by the
// mock; one the mock analysed although it holds a unit (the owner's switch
// turned off meanwhile) gives its unit back, once.
func TestAnUploadTheMockAnalysedGivesItsUnitBack(t *testing.T) {
	t.Parallel()
	w := newAnalysisWorld(t, jeansAnalysis(false), jeansAnalysis(false))
	w.upload("c1", false)
	w.upload("c2", true)
	for _, id := range []string{"c1", "c2"} {
		if err := w.analyses.Analyse(context.Background(), id, false); err != nil {
			t.Fatal(err)
		}
	}
	if !w.analyzer.seen[0].Mock || w.analyzer.seen[1].Mock {
		t.Errorf("routes %+v", w.analyzer.seen)
	}
	if w.used() != 0 || len(w.events.events) != 1 || w.events.events[0] != "refunded/mock_analysis" {
		t.Errorf("used %d, events %v", w.used(), w.events.events)
	}
	if n := w.number(`SELECT count(*) FROM "WardrobeItem" WHERE id IN ('c1','c2')`); n != 2 {
		t.Errorf("%d items", n)
	}
	// Analysed: a second run of its job finds nothing to do.
	if err := w.analyses.Analyse(context.Background(), "c2", false); err != nil || len(w.analyzer.seen) != 2 {
		t.Errorf("again: %v, %d analyses", err, len(w.analyzer.seen))
	}
}

// Not one garment, or a photo the provider refused: rejected with the
// reason, for the app's notice. The provider looked at it: the unit stays
// used. A refusal the provider was not billed for gives it back.
func TestAnUploadWithoutAGarmentIsRejected(t *testing.T) {
	t.Parallel()
	w := newAnalysisWorld(t,
		refused(&vision.Failure{Kind: vision.NotAGarment, Subject: vision.MultipleGarments, Billable: true}),
		refused(&vision.Failure{Kind: vision.ImageRejected, Billable: true}),
		refused(&vision.Failure{Kind: vision.ImageRejected}),
	)
	for _, id := range []string{"c1", "c2", "c3"} {
		w.upload(id, true)
		if err := w.analyses.Analyse(context.Background(), id, false); err != nil {
			t.Fatal(err)
		}
	}
	for id, want := range map[string]string{"c1": "rejected multiple_garments", "c2": "rejected image_rejected", "c3": "rejected image_rejected"} {
		if got := w.state(id); got != want {
			t.Errorf("%s: %s, want %s", id, got, want)
		}
	}
	if w.used() != 2 || len(w.events.events) != 1 || w.events.events[0] != "refunded/image_rejected" {
		t.Errorf("used %d, events %v", w.used(), w.events.events)
	}
	if n := w.number(`SELECT count(*) FROM "WardrobeItem"`); n != 0 {
		t.Errorf("%d items", n)
	}
}

// The AI failing is tried again (the error goes back to the job) and
// changes nothing; on the job's last attempt the upload is left failed for
// the user to try again, and its unit is given back.
func TestAnUploadTheAIKeepsFailingIsLeftFailed(t *testing.T) {
	t.Parallel()
	down := refused(&vision.Failure{Kind: vision.AIUnavailable})
	w := newAnalysisWorld(t, down, func(vision.Stored) (vision.Analysis, error) { return vision.Analysis{}, errors.New("a bug") }, down)
	w.upload("c1", true)
	for range 2 {
		if err := w.analyses.Analyse(context.Background(), "c1", false); err == nil {
			t.Fatal("a failure that is worth trying again was not returned")
		}
		if got := w.state("c1"); got != "analysing (holds a unit)" || w.used() != 1 {
			t.Fatalf("after a failure: %s, used %d", got, w.used())
		}
	}
	if err := w.analyses.Analyse(context.Background(), "c1", true); err != nil {
		t.Fatal(err)
	}
	if got := w.state("c1"); got != "failed ai_unavailable" {
		t.Errorf("after the last attempt: %s", got)
	}
	if w.used() != 0 || len(w.events.events) != 1 || w.events.events[0] != "refunded/analysis_failed" {
		t.Errorf("used %d, events %v", w.used(), w.events.events)
	}
	// Failed: its job's next run (a retry the user did not ask for) does not
	// analyse it again.
	if err := w.analyses.Analyse(context.Background(), "c1", true); err != nil || len(w.analyzer.seen) != 3 {
		t.Errorf("again: %v, %d analyses", err, len(w.analyzer.seen))
	}
}

// An item that cannot be stored is worth trying again; on the job's last
// attempt the upload ends as failed, its unit given back (the user has
// nothing to show for it), and never stays analysing.
func TestAnUploadWhoseItemCannotBeStoredEndsFailed(t *testing.T) {
	t.Parallel()
	w := newAnalysisWorld(t, jeansAnalysis(true), jeansAnalysis(true))
	w.upload("c1", true)
	w.exec(`CREATE FUNCTION refuse_images() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'the disk of the database is full'; END $$`)
	w.exec(`CREATE TRIGGER refuse_images BEFORE INSERT ON "WardrobeImage" FOR EACH ROW EXECUTE FUNCTION refuse_images()`)
	if err := w.analyses.Analyse(context.Background(), "c1", false); err == nil || !strings.Contains(err.Error(), "the disk of the database is full") {
		t.Fatalf("err %v", err)
	}
	if got := w.state("c1"); got != "analysing (holds a unit)" || w.used() != 1 {
		t.Fatalf("after a failure: %s, used %d", got, w.used())
	}
	if err := w.analyses.Analyse(context.Background(), "c1", true); err != nil {
		t.Fatal(err)
	}
	if got := w.state("c1"); got != "failed ai_unavailable" {
		t.Errorf("after the last attempt: %s", got)
	}
	if n := w.number(`SELECT count(*) FROM "WardrobeItem" WHERE id = 'c1'`); n != 0 || w.used() != 0 || len(w.events.events) != 1 || w.events.events[0] != "refunded/analysis_failed" {
		t.Errorf("%d items, used %d, events %v", n, w.used(), w.events.events)
	}
}

// An upload removed meanwhile, or its account, ends the job without
// writing anything, whether before the analysis or during it.
func TestAnUploadRemovedDuringItsAnalysisWritesNothing(t *testing.T) {
	t.Parallel()
	w := newAnalysisWorld(t)
	if err := w.analyses.Analyse(context.Background(), "never", false); err != nil || len(w.analyzer.seen) != 0 {
		t.Errorf("an upload that is not there: %v, %d analyses", err, len(w.analyzer.seen))
	}
	w.upload("c1", true)
	w.upload("c2", true)
	w.analyzer.answers = []func(vision.Stored) (vision.Analysis, error){
		func(s vision.Stored) (vision.Analysis, error) {
			w.exec(`DELETE FROM "WardrobeUpload" WHERE id = 'c1'`)
			return jeansAnalysis(true)(s)
		},
		func(s vision.Stored) (vision.Analysis, error) {
			w.exec(`DELETE FROM "User" WHERE id = 'u1'`)
			return refused(&vision.Failure{Kind: vision.NotAGarment, Subject: vision.NoGarment})(s)
		},
	}
	for _, id := range []string{"c1", "c2"} {
		if err := w.analyses.Analyse(context.Background(), id, false); err != nil {
			t.Errorf("%s: %v", id, err)
		}
	}
	if n := w.number(`SELECT count(*) FROM "WardrobeItem"`); n != 0 {
		t.Errorf("%d items", n)
	}
	if len(w.events.events) != 0 {
		t.Errorf("events %v", w.events.events)
	}
}

// A stored picture that is missing cannot be analysed now or later: the
// upload is rejected without asking the analyzer, and its unit given back.
func TestAnUploadWhosePictureIsMissingIsRejected(t *testing.T) {
	t.Parallel()
	w := newAnalysisWorld(t)
	w.upload("c1", true)
	if err := w.images.Delete(context.Background(), w.bases["c1"]+".png"); err != nil {
		t.Fatal(err)
	}
	if err := w.analyses.Analyse(context.Background(), "c1", false); err != nil {
		t.Fatal(err)
	}
	if got := w.state("c1"); got != "rejected image_rejected" || len(w.analyzer.seen) != 0 {
		t.Errorf("%s, %d analyses", got, len(w.analyzer.seen))
	}
	if w.used() != 0 || len(w.events.events) != 1 || w.events.events[0] != "refunded/upload_missing_picture" {
		t.Errorf("used %d, events %v", w.used(), w.events.events)
	}
}

// An answer the provider gave but that cannot be used (it broke the
// contract, or was not the expected JSON) may have been billed: the upload
// ends failed at once, its unit given back, without asking the provider
// again on the job's next attempts.
func TestAnAnswerThatCannotBeUsedEndsTheUploadAtOnce(t *testing.T) {
	t.Parallel()
	for _, reason := range []string{vision.InvalidOutput, "provider_malformed_response"} {
		w := newAnalysisWorld(t, refused(&vision.Failure{Kind: vision.AIUnavailable, Refund: reason, Final: true}), jeansAnalysis(true))
		w.upload("c1", true)
		if err := w.analyses.Analyse(context.Background(), "c1", false); err != nil {
			t.Fatalf("%s: not the last attempt, yet tried again: %v", reason, err)
		}
		if got := w.state("c1"); got != "failed ai_unavailable" {
			t.Errorf("%s: state %s", reason, got)
		}
		if w.used() != 0 || len(w.events.events) != 1 || w.events.events[0] != "refunded/"+reason {
			t.Errorf("%s: used %d, events %v", reason, w.used(), w.events.events)
		}
		if err := w.analyses.Analyse(context.Background(), "c1", false); err != nil || len(w.analyzer.seen) != 1 {
			t.Errorf("%s: the job's next attempt: %v, %d analyses", reason, err, len(w.analyzer.seen))
		}
	}
}

// An upload still analysing two hours after it was sent, or retried, has
// no job left: the hourly tidying ends it failed, with its unit back, so
// that it neither spins for ever nor keeps the unit. Younger ones, and
// uploads that already ended, are left as they are; limit bounds a run,
// oldest first.
func TestAbandonedAnalysesEndFailed(t *testing.T) {
	t.Parallel()
	if wardrobe.AbandonedAfter != 2*time.Hour {
		t.Fatalf("abandoned after %s", wardrobe.AbandonedAfter)
	}
	w := newAnalysisWorld(t)
	for _, id := range []string{"old", "older", "young", "mock", "ended", "queued", "gone"} {
		w.upload(id, id != "mock")
	}
	w.exec(`UPDATE "WardrobeUpload" SET "updatedAt" = atlas_now() - interval '121 minutes' WHERE id IN ('old', 'mock', 'queued', 'gone')`)
	// queued still has a job waiting for its next attempt (River gives a
	// stuck job back itself); gone's job was discarded long ago.
	w.exec(`INSERT INTO river.river_job (args, kind, max_attempts, queue, state) VALUES ('{"uploadId":"queued"}', 'wardrobe_analyse_upload', 6, 'analysis', 'retryable')`)
	w.exec(`INSERT INTO river.river_job (args, kind, max_attempts, queue, state, finalized_at) VALUES ('{"uploadId":"gone"}', 'wardrobe_analyse_upload', 6, 'analysis', 'discarded', now())`)
	w.exec(`UPDATE "WardrobeUpload" SET "updatedAt" = atlas_now() - interval '3 hours' WHERE id = 'older'`)
	w.exec(`UPDATE "WardrobeUpload" SET "updatedAt" = atlas_now() - interval '119 minutes' WHERE id = 'young'`)
	w.exec(`UPDATE "WardrobeUpload" SET state = 'failed', reason = 'ai_unavailable', "chargedDay" = NULL, "updatedAt" = atlas_now() - interval '3 hours' WHERE id = 'ended'`)
	before := w.used()

	if n, err := w.analyses.EndAbandoned(context.Background(), 1); err != nil || n != 1 {
		t.Fatalf("first run: %d, %v", n, err)
	}
	if got := w.state("older"); got != "failed ai_unavailable" {
		t.Errorf("the oldest after a run of one: %s", got)
	}
	if got := w.state("old"); got != "analysing (holds a unit)" {
		t.Errorf("past the limit of one: %s", got)
	}
	if n, err := w.analyses.EndAbandoned(context.Background(), 10); err != nil || n != 3 {
		t.Fatalf("second run: %d, %v", n, err)
	}
	want := map[string]string{
		"older": "failed ai_unavailable", "old": "failed ai_unavailable", "mock": "failed ai_unavailable",
		"young": "analysing (holds a unit)", "ended": "failed ai_unavailable",
		"queued": "analysing (holds a unit)", "gone": "failed ai_unavailable",
	}
	for id, state := range want {
		if got := w.state(id); got != state {
			t.Errorf("%s: %s, want %s", id, got, state)
		}
	}
	if got := w.used(); got != before-3 {
		t.Errorf("used %d, want %d (the three units given back)", got, before-3)
	}
	if strings.Join(w.events.events, ",") != "refunded/analysis_abandoned,refunded/analysis_abandoned,refunded/analysis_abandoned" {
		t.Errorf("events %v", w.events.events)
	}
	if len(w.analyzer.seen) != 0 {
		t.Errorf("%d analyses", len(w.analyzer.seen))
	}
}

// Deleting an upload while its analysis makes it the item deletes the
// item: the deletion waits for the analysis's end and finds the item, never
// answering "not found" while the item appears afterwards.
func TestDeletingAnUploadAsItBecomesItsItemDeletesTheItem(t *testing.T) {
	t.Parallel()
	w := newAnalysisWorld(t, jeansAnalysis(true))
	w.upload("c1", true)
	// The analysis's end stops, holding the user and the upload, as it
	// writes the item's image: it waits for a lock the test holds.
	w.exec(`CREATE FUNCTION held_images() RETURNS trigger LANGUAGE plpgsql AS $$
		BEGIN PERFORM pg_advisory_lock_shared(4242); PERFORM pg_advisory_unlock_shared(4242); RETURN NEW; END $$`)
	w.exec(`CREATE TRIGGER held_images BEFORE INSERT ON "WardrobeImage" FOR EACH ROW EXECUTE FUNCTION held_images()`)
	ctx := context.Background()
	gate, err := w.pool.Acquire(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer gate.Release()
	if _, err := gate.Exec(ctx, `SELECT pg_advisory_lock(4242)`); err != nil {
		t.Fatal(err)
	}
	analysed := make(chan error, 1)
	go func() { analysed <- w.analyses.Analyse(ctx, "c1", false) }()
	w.waitFor(`SELECT count(*) FROM pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock' AND wait_event = 'advisory'`)

	deleted := make(chan error, 1)
	svc := wardrobe.New(w.pool, w.images, slog.New(slog.DiscardHandler))
	go func() { deleted <- svc.Delete(ctx, "u1", "c1") }()
	// The deletion waits for the analysis's transaction, not for the test.
	w.waitFor(`SELECT count(*) FROM pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock' AND wait_event <> 'advisory'`)
	if _, err := gate.Exec(ctx, `SELECT pg_advisory_unlock(4242)`); err != nil {
		t.Fatal(err)
	}

	if err := <-analysed; err != nil {
		t.Fatalf("analysis: %v", err)
	}
	if err := <-deleted; err != nil {
		t.Fatalf("delete: %v (the item it became was missed)", err)
	}
	if n := w.number(`SELECT (SELECT count(*) FROM "WardrobeItem") + (SELECT count(*) FROM "WardrobeUpload")`); n != 0 {
		t.Errorf("%d items and uploads left", n)
	}
}

// waitFor waits until the count sql answers is not zero (a state of the
// database, read again and again, never a guessed time).
func (w *analysisWorld) waitFor(sql string) {
	w.t.Helper()
	deadline := time.Now().Add(10 * time.Second)
	for w.number(sql) == 0 {
		if time.Now().After(deadline) {
			w.t.Fatalf("never: %s", sql)
		}
		time.Sleep(10 * time.Millisecond)
	}
}

// Answers that cannot be used give the unit back three times a day; the
// next ones keep it. An upload the provider did not answer about still
// gives its unit back.
func TestUploadsWithUnusableAnswersGiveTheirUnitsBackThreeTimesADay(t *testing.T) {
	t.Parallel()
	unusable := refused(&vision.Failure{Kind: vision.AIUnavailable, Refund: vision.InvalidOutput, Final: true, Answered: true})
	down := refused(&vision.Failure{Kind: vision.AIUnavailable, Refund: "provider_unavailable"})
	w := newAnalysisWorld(t, unusable, unusable, unusable, unusable, unusable, down)
	for i, want := range []int{0, 0, 0, 1, 2, 2} {
		id := "c" + strconv.Itoa(i)
		w.upload(id, true)
		if err := w.analyses.Analyse(context.Background(), id, true); err != nil {
			t.Fatal(err)
		}
		if got := w.state(id); got != "failed ai_unavailable" || w.used() != want {
			t.Errorf("upload %d: %s, %d units used, want %d", i+1, got, w.used(), want)
		}
	}
	if len(w.events.events) != 4 {
		t.Errorf("events %v", w.events.events)
	}
}
