//go:build integration

package wardrobe_test

import (
	"context"
	"errors"
	"log/slog"
	"strings"
	"sync"
	"testing"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/ai"
	"lookly/internal/dbtest"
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
