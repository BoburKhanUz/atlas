//go:build integration

package httpapi_test

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"net/url"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/subscriptions"
	"lookly/internal/wardrobe"
)

// What the user does with a purchase check after its analysis (BA2.3,
// docs/plan/BA2.md): the correction, the retry of a failed check, and
// "Sotib oldim", which makes a wardrobe item of the check. Every answer goes
// through the real router and gate and is checked against the contract.

func checkAction(m mobileSession, id, action string, body any) call {
	c := call{path: checksPath + "/" + url.PathEscape(id), contract: checksPath + "/{id}", mobile: true, bearer: m.accessToken, body: body}
	switch action {
	case "correct":
		c.method = http.MethodPatch
	default:
		c.method = http.MethodPost
		c.path += "/" + action
		c.contract += "/" + action
	}
	return c
}

// ready sends a photo and analyses it: the id of a ready check.
func (w *checkWorld) ready(file []byte) string {
	w.t.Helper()
	id := w.accepted(file)
	if err := w.analyseCheck(id, false); err != nil {
		w.t.Fatal(err)
	}
	if got := w.read(id); got["state"] != "ready" {
		w.t.Fatalf("not ready: %v", got)
	}
	return id
}

// itemCount is how many items the user's wardrobe holds.
func (w *checkWorld) itemCount() int {
	w.t.Helper()
	return query[int](w.api, `SELECT count(*)::int FROM "WardrobeItem" WHERE "userId" = $1`, w.user)
}

// The user corrects the garment: each change is logged, the result is
// worked out again at once, and no AI is asked and no unit taken. A check
// that is not ready, or was added, is not corrected.
func TestACheckIsCorrectedAndJudgedAgainAtOnce(t *testing.T) {
	t.Parallel()
	w, p := checkProviderWorld(t, says(jeans()))
	id := w.ready(garmentPhoto(t))
	before := w.read(id)
	if g := before["garment"].(map[string]any); g["category"] != "pants" || g["wasCorrected"] != false {
		t.Fatalf("analysed %v", g)
	}
	asked, units := len(p.asked()), w.checksCharged()

	// It was a white T-shirt after all: the wardrobe's own white T-shirt is
	// now the near one.
	got := w.do(checkAction(w.m, id, "correct", map[string]any{"category": "shirt", "subcategory": "tshirt", "colors": []string{"white"}, "pattern": "solid"}))
	w.is(got, http.StatusOK, "")
	check := got.body["check"].(map[string]any)
	garment := check["garment"].(map[string]any)
	if garment["category"] != "shirt" || garment["subcategory"] != "tshirt" || !slices.Equal(strs(garment["colors"]), []string{"white"}) ||
		garment["pattern"] != "solid" || garment["wasCorrected"] != true {
		t.Errorf("corrected %v", garment)
	}
	var fields []string
	for _, c := range garment["correctionLog"].([]any) {
		fields = append(fields, c.(map[string]any)["field"].(string))
	}
	if !slices.Contains(fields, "category") || !slices.Contains(fields, "subcategory") || !slices.Contains(fields, "colors") {
		t.Errorf("log %v", garment["correctionLog"])
	}
	result := check["result"].(map[string]any)
	if result["slot"] != "top" {
		t.Errorf("slot after the correction %v", result["slot"])
	}
	var similar []string
	for _, s := range result["similar"].([]any) {
		similar = append(similar, s.(map[string]any)["itemId"].(string))
	}
	if !slices.Contains(similar, "c-tee") {
		t.Errorf("similar after the correction %v", similar)
	}
	if len(p.asked()) != asked || w.checksCharged() != units || w.analysesToday() != 0 {
		t.Errorf("the correction asked the AI %d times, took %d units", len(p.asked())-asked, w.checksCharged()-units)
	}

	// Nothing to change: nothing written.
	updated := check["updatedAt"]
	same := w.do(checkAction(w.m, id, "correct", map[string]any{"category": "shirt"}))
	w.is(same, http.StatusOK, "")
	if same.body["check"].(map[string]any)["updatedAt"] != updated || len(same.body["check"].(map[string]any)["garment"].(map[string]any)["correctionLog"].([]any)) != len(fields) {
		t.Errorf("an empty correction wrote %s", same.raw)
	}

	// The item correction's rules.
	mismatch := w.do(checkAction(w.m, id, "correct", map[string]any{"subcategory": "jeans"}))
	w.is(mismatch, http.StatusBadRequest, "VALIDATION_ERROR")
	if details, _ := mismatch.body["details"].([]any); len(details) == 0 || details[0].(map[string]any)["path"] != "subcategory" {
		t.Errorf("mismatch %s", mismatch.raw)
	}
	w.is(w.do(checkAction(w.m, id, "correct", map[string]any{"colors": []string{"sparkly"}})), http.StatusBadRequest, "VALIDATION_ERROR")
	w.is(w.do(checkAction(w.m, id, "correct", map[string]any{"category": nil})), http.StatusBadRequest, "VALIDATION_ERROR")

	// Not the user's; not ready; added.
	other := w.mobileRegister(nil)
	w.is(w.do(checkAction(other, id, "correct", map[string]any{"category": "pants"})), http.StatusNotFound, "NOT_FOUND")
	analysing := w.accepted(garmentPhoto(t))
	w.is(w.do(checkAction(w.m, analysing, "correct", map[string]any{"category": "pants"})), http.StatusConflict, "CONFLICT")
	w.is(w.do(checkAction(w.m, id, "wardrobe", nil)), http.StatusCreated, "")
	w.is(w.do(checkAction(w.m, id, "correct", map[string]any{"category": "pants"})), http.StatusConflict, "CONFLICT")
}

// A failed check is analysed again for a new unit, refused as a new check
// is (the switches, Premium, the vision AI, the wardrobe's size, three at
// once, the day's limit), and only while it is failed.
func TestAFailedCheckIsAnalysedAgainForANewUnit(t *testing.T) {
	t.Parallel()
	w, p := checkProviderWorld(t, failsWith(http.StatusInternalServerError))
	failed := w.accepted(garmentPhoto(t))
	for _, last := range []bool{false, false, true} {
		_ = w.analyseCheck(failed, last)
	}
	if got := w.read(failed); got["state"] != "failed" || w.checksCharged() != 0 {
		t.Fatalf("failed: %v, %d units", got, w.checksCharged())
	}

	// Refused while the owner says no, before any unit is taken.
	switches := featureSwitches(true, true, true, true)
	switches["buyingAdvisor"] = false
	w.is(w.putSettings(w.token, "features", switches), http.StatusOK, "")
	w.is(w.do(checkAction(w.m, failed, "retry", nil)), http.StatusServiceUnavailable, "FEATURE_DISABLED")
	w.advisorOn(false)
	w.is(w.do(checkAction(w.m, failed, "retry", nil)), http.StatusServiceUnavailable, "AI_UNAVAILABLE")
	w.advisorOn(true)
	w.paymentsOn(w.token)
	w.is(w.do(checkAction(w.m, failed, "retry", nil)), http.StatusForbidden, "PREMIUM_REQUIRED")
	w.audience(w.token, "off")
	if w.checksCharged() != 0 {
		t.Errorf("%d units taken by refused retries", w.checksCharged())
	}

	// The wardrobe shrank below three: nothing to judge against.
	elsewhere := w.userID(w.mobileRegister(nil).email)
	w.exec(`UPDATE "WardrobeItem" SET "userId" = $2 WHERE "userId" = $1 AND "id" NOT IN ('c-tee', 'c-jeans')`, w.user, elsewhere)
	small := w.do(checkAction(w.m, failed, "retry", nil))
	w.is(small, http.StatusConflict, "WARDROBE_TOO_SMALL")
	if details, _ := small.body["details"].([]any); len(details) != 1 || details[0].(map[string]any)["message"] != "3" {
		t.Errorf("too small %s", small.raw)
	}
	w.exec(`UPDATE "WardrobeItem" SET "userId" = $1 WHERE "userId" = $2`, w.user, elsewhere)

	// The day's checks used up.
	w.exec(`INSERT INTO "AiUsage" ("id", "userId", "feature", "day", "count", "updatedAt") VALUES ('usage-full', $1, 'purchase_check', $2::date, 5, now())
		ON CONFLICT ("userId", "feature", "day") DO UPDATE SET "count" = 5`, w.user, w.t0.Add(5*time.Hour).Format(time.DateOnly))
	w.is(w.do(checkAction(w.m, failed, "retry", nil)), http.StatusTooManyRequests, "AI_QUOTA_EXCEEDED")
	w.exec(`UPDATE "AiUsage" SET "count" = 0 WHERE "userId" = $1 AND "feature" = 'purchase_check'`, w.user)

	// Analysed again: one new unit, the job queued, the check analysing.
	p.answers = []func(http.ResponseWriter){says(jeans())}
	retried := w.do(checkAction(w.m, failed, "retry", nil))
	w.is(retried, http.StatusAccepted, "")
	if c := retried.body["check"].(map[string]any); c["state"] != "analysing" || c["reason"] != nil || c["id"] != failed {
		t.Errorf("retried %s", retried.raw)
	}
	if w.checksCharged() != 1 {
		t.Errorf("%d units after the retry", w.checksCharged())
	}
	if n := query[int](w.api, `SELECT count(*) FROM river.river_job WHERE "kind" = 'purchase_check_analyse' AND "args"->>'checkId' = $1`, failed); n != 2 {
		t.Errorf("%d analysis jobs", n)
	}
	// Only a failed check is analysed again.
	w.is(w.do(checkAction(w.m, failed, "retry", nil)), http.StatusConflict, "CONFLICT")
	if err := w.analyseCheck(failed, false); err != nil {
		t.Fatal(err)
	}
	if got := w.read(failed); got["state"] != "ready" || w.checksCharged() != 1 {
		t.Errorf("after the retry: %v, %d units", got, w.checksCharged())
	}
	w.is(w.do(checkAction(w.m, failed, "retry", nil)), http.StatusConflict, "CONFLICT")
	w.is(w.do(checkAction(w.m, "no-such-check", "retry", nil)), http.StatusNotFound, "NOT_FOUND")

	// Three analysing: a retry waits like a new check.
	p.answers = []func(http.ResponseWriter){failsWith(http.StatusInternalServerError)}
	again := w.accepted(garmentPhoto(t))
	for _, last := range []bool{false, false, true} {
		_ = w.analyseCheck(again, last)
	}
	for range wardrobe.MaxChecksAnalysing {
		w.accepted(garmentPhoto(t))
	}
	units := w.checksCharged()
	busy := w.do(checkAction(w.m, again, "retry", nil))
	w.is(busy, http.StatusTooManyRequests, "RATE_LIMITED")
	if busy.header.Get("Retry-After") == "" || w.checksCharged() != units {
		t.Errorf("busy: Retry-After %q, %d units taken", busy.header.Get("Retry-After"), w.checksCharged()-units)
	}
}

// "Sotib oldim" makes one item of a ready check: its pictures (the same
// files), its attributes as corrected, its log and its analysis, with no
// analysis and no unit; a repeat answers that item. The check's files are
// the item's from then on: deleting the check, or the week's cleanup,
// leaves them.
func TestSotibOldimMakesOneItemWithTheChecksPictureAndAttributes(t *testing.T) {
	t.Parallel()
	w, p := checkProviderWorld(t, says(jeans()))
	id := w.ready(garmentPhoto(t))
	w.is(w.do(checkAction(w.m, id, "correct", map[string]any{"colors": []string{"black"}})), http.StatusOK, "")
	var master string
	if err := w.pool.QueryRow(context.Background(), `SELECT "storageKey" FROM "PurchaseCheck" WHERE "id" = $1`, id).Scan(&master); err != nil {
		t.Fatal(err)
	}

	// Not ready: not added.
	analysing := w.accepted(garmentPhoto(t))
	w.is(w.do(checkAction(w.m, analysing, "wardrobe", nil)), http.StatusConflict, "CONFLICT")
	if err := w.analyseCheck(analysing, false); err != nil {
		t.Fatal(err)
	}
	files := w.files()
	asked, units, items := len(p.asked()), w.checksCharged(), w.itemCount()
	expires := w.read(id)["expiresAt"]

	got := w.do(checkAction(w.m, id, "wardrobe", nil))
	w.is(got, http.StatusCreated, "")
	item := got.body["item"].(map[string]any)
	itemID := item["id"].(string)
	if itemID == id || item["category"] != "pants" || !slices.Equal(strs(item["colors"]), []string{"black"}) || item["wasCorrected"] != true ||
		len(item["correctionLog"].([]any)) != 1 || len(item["images"].([]any)) != 1 || item["primaryImage"] == nil {
		t.Errorf("item %s", got.raw)
	}
	// The same files, now the item's; the analysis is the check's.
	if key := query[string](w.api, `SELECT "storageKey" FROM "WardrobeImage" WHERE "wardrobeItemId" = $1`, itemID); key != master {
		t.Errorf("the item's picture %s, the check's %s", key, master)
	}
	if provider := query[string](w.api, `SELECT coalesce("analysisProvider", '') FROM "WardrobeItem" WHERE "id" = $1`, itemID); provider != "openai" {
		t.Errorf("the item's analysis provider %q", provider)
	}
	if now := w.files(); !slices.Equal(now, files) {
		t.Errorf("files %v, before %v", now, files)
	}
	if len(p.asked()) != asked || w.checksCharged() != units || w.analysesToday() != 0 || w.itemCount() != items+1 {
		t.Errorf("asked %d, units %d, analyses %d, items %d", len(p.asked())-asked, w.checksCharged()-units, w.analysesToday(), w.itemCount()-items)
	}
	listed := w.do(listCall(w.m, ""))
	if n := len(listed.body["items"].([]any)); n != items+1 {
		t.Errorf("%d items listed", n)
	}
	// The check says where it went; it is still removed a week after it
	// was made, as any check.
	check := w.read(id)
	if check["addedItemId"] != itemID || expires == nil || check["expiresAt"] != expires {
		t.Errorf("the added check %v", check)
	}

	// A second tap: the same item, nothing written.
	repeat := w.do(checkAction(w.m, id, "wardrobe", nil))
	w.is(repeat, http.StatusOK, "")
	if repeat.body["item"].(map[string]any)["id"] != itemID || w.itemCount() != items+1 {
		t.Errorf("repeat %s, %d items", repeat.raw, w.itemCount())
	}
	other := w.mobileRegister(nil)
	w.is(w.do(checkAction(other, id, "wardrobe", nil)), http.StatusNotFound, "NOT_FOUND")

	// The check deleted: the item keeps its picture.
	w.is(w.do(checkOne(w.m, http.MethodDelete, id)), http.StatusOK, "")
	if now := w.files(); !slices.Equal(now, files) {
		t.Errorf("files after the check's deletion %v, before %v", now, files)
	}
	w.is(w.do(itemCall(w.m, http.MethodGet, itemID, nil)), http.StatusOK, "")

	// The other check added, then its item deleted: not added again.
	second := w.do(checkAction(w.m, analysing, "wardrobe", nil))
	w.is(second, http.StatusCreated, "")
	secondItem := second.body["item"].(map[string]any)["id"].(string)
	w.is(w.do(itemCall(w.m, http.MethodDelete, secondItem, nil)), http.StatusOK, "")
	gone := w.read(analysing)
	if gone["addedItemId"] != nil || gone["expiresAt"] == nil {
		t.Errorf("a check whose item was deleted %v", gone)
	}
	w.is(w.do(checkAction(w.m, analysing, "wardrobe", nil)), http.StatusConflict, "CONFLICT")

	// A week on, the cleanup removes an added check's row, never the item's
	// files.
	third := w.ready(garmentPhoto(t))
	w.is(w.do(checkAction(w.m, third, "wardrobe", nil)), http.StatusCreated, "")
	kept := w.files()
	w.clock(w.t0.Add(7*24*time.Hour + time.Minute))
	tidy := wardrobe.New(w.pool, w.images, slog.New(slog.NewJSONHandler(io.Discard, nil)))
	if n, err := tidy.RemoveExpiredChecks(context.Background(), 10); err != nil || n != 2 {
		t.Errorf("removed %d, %v", n, err)
	}
	if n := w.checks(); n != 0 {
		t.Errorf("%d checks left", n)
	}
	if now := w.files(); !slices.Equal(now, kept) {
		t.Errorf("files after the cleanup %v, before %v", now, kept)
	}
}

// The free wardrobe's limit holds for "Sotib oldim" as for an upload, also
// when several checks are added at once: the user is locked, the limit read
// without a second connection.
func TestSotibOldimKeepsTheFreeWardrobeLimitUnderConcurrentCalls(t *testing.T) {
	t.Parallel()
	w := newCheckWorld(t, apiOptions{}, true) // closet(): nine items
	const n = 5
	ids := make([]string, n+1)
	for i := range ids {
		ids[i] = w.ready(picture(t, whiteShirt))
	}
	w.paymentsOn(w.token)
	w.is(w.putPayments(w.token, "limits", map[string]any{"free": tierLimits(10, 30, 10, 10), "premium": tierLimits(50, 30, 50, 10), "freeWardrobeItems": 10}), http.StatusOK, "")

	// A pool of exactly as many connections as additions at once.
	cfg := w.pool.Config().Copy()
	cfg.MaxConns, cfg.MinConns = n, 0
	pool, err := pgxpool.NewWithConfig(context.Background(), cfg)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(pool.Close)
	checks := wardrobe.NewChecks(wardrobe.ChecksConfig{
		Pool: pool, Images: w.images, Log: slog.New(slog.DiscardHandler),
		Tiers: subscriptions.Tiers{S: subscriptions.New(pool, w.policy, slog.New(slog.DiscardHandler))},
	})
	deadline, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	var wg sync.WaitGroup
	outcomes := make([]string, n)
	for i := range n {
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, err := checks.AddToWardrobe(deadline, w.user, ids[i])
			var limit *wardrobe.TierLimitError
			switch {
			case err == nil:
				outcomes[i] = "added"
			case errors.As(err, &limit) && limit.Limit == 10:
				outcomes[i] = "limit"
			default:
				outcomes[i] = err.Error()
			}
		}()
	}
	wg.Wait()
	slices.Sort(outcomes)
	if !slices.Equal(outcomes, []string{"added", "limit", "limit", "limit", "limit"}) {
		t.Errorf("outcomes %v", outcomes)
	}
	if w.itemCount() != 10 {
		t.Errorf("the wardrobe holds %d, want 10", w.itemCount())
	}
	if bought := query[int](w.api, `SELECT count(*)::int FROM "PurchaseCheck" WHERE "userId" = $1 AND "boughtAt" IS NOT NULL`, w.user); bought != 1 {
		t.Errorf("%d checks marked added", bought)
	}

	// Through the API: the limit, said as an upload says it; the check stays.
	full := w.do(checkAction(w.m, ids[n], "wardrobe", nil))
	w.is(full, http.StatusForbidden, "WARDROBE_LIMIT_REACHED")
	if details, _ := full.body["details"].([]any); len(details) != 1 || details[0].(map[string]any)["path"] != "limit" || details[0].(map[string]any)["message"] != "10" {
		t.Errorf("full %s", full.raw)
	}
	if c := w.read(ids[n]); c["addedItemId"] != nil {
		t.Errorf("a refused check %v", c)
	}
}

// The style part says in words when the garment is of the user's style,
// as the other parts carry their labels; a disliked style has none (its
// reason is in the verdict).
func TestTheStylePartIsWorded(t *testing.T) {
	t.Parallel()
	w, _ := checkProviderWorld(t, says(jeans())) // a casual garment
	id := w.ready(garmentPhoto(t))
	prefer := func(preferred, disliked string) map[string]any {
		w.t.Helper()
		w.exec(`INSERT INTO "UserPreferences" (id, "userId", "preferredStyles", "dislikedStyles", "updatedAt") VALUES ($1 || '_p', $1, $2, $3, now())
			ON CONFLICT ("userId") DO UPDATE SET "preferredStyles" = excluded."preferredStyles", "dislikedStyles" = excluded."dislikedStyles"`, w.user, preferred, disliked)
		return w.read(id)["result"].(map[string]any)["style"].(map[string]any)
	}
	if s := prefer(`[]`, `["casual"]`); s["matches"] != false || s["dislikedStyle"] != true || s["label"] != nil {
		t.Errorf("a disliked style %v", s)
	}
	if s := prefer(`["casual"]`, `[]`); s["matches"] != true || s["label"] != "Uslubingizga mos" {
		t.Errorf("the user's style %v", s)
	}
	// The style it matches is named only when most of the wardrobe has it,
	// not for being preferred.
	if s := prefer(`["streetwear"]`, `[]`); s["matchedStyle"] != "casual" {
		t.Errorf("the wardrobe's most common style %v", s)
	}
	w.exec(`UPDATE "WardrobeItem" SET style = 'streetwear' WHERE "userId" = $1`, w.user)
	if s := prefer(`["streetwear"]`, `[]`); s["matches"] != true || s["matchedStyle"] != "streetwear" {
		t.Errorf("a style of its family %v", s)
	}
	if s := prefer(`[]`, `["casual"]`); s["matches"] != false || s["matchedStyle"] != nil {
		t.Errorf("no match %v", s)
	}
	w.exec(`UPDATE "WardrobeItem" SET style = 'formal' WHERE "userId" = $1`, w.user)
	if s := prefer(`["casual"]`, `[]`); s["matches"] != true || s["label"] != "Uslubingizga mos" || s["matchedStyle"] != nil {
		t.Errorf("preferred, but not what the wardrobe is made of %v", s)
	}
}

// The list is the user's own checks: a count of today's units that could not
// be read is left out, and the checks still come.
func TestTheChecksAreListedWhenTheDaysCountCannotBeRead(t *testing.T) {
	t.Parallel()
	w, _ := checkProviderWorld(t, says(jeans()))
	w.ready(garmentPhoto(t))
	w.exec(`ALTER TABLE "AiUsage" RENAME TO "AiUsageAway"`)
	got := w.do(checksCall(w.m))
	w.is(got, http.StatusOK, "")
	if _, said := got.body["remainingToday"]; said || len(got.body["checks"].([]any)) != 1 {
		t.Errorf("the list %v", got.body)
	}
}

// A user who leaves while the day's count is read is not a server error.
func TestLeavingWhileTheDaysCountIsReadIsNoError(t *testing.T) {
	t.Parallel()
	w, _ := checkProviderWorld(t, says(jeans()))
	bg := context.Background()
	held, err := w.pool.Begin(bg)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = held.Rollback(bg) }()
	if _, err := held.Exec(bg, `LOCK TABLE "AiUsage" IN ACCESS EXCLUSIVE MODE`); err != nil {
		t.Fatal(err)
	}
	ctx, leave := context.WithCancel(bg)
	defer leave()
	r := httptest.NewRequest(http.MethodGet, "http://app.example.uz"+checksPath, nil).WithContext(ctx)
	r.Header.Set("X-Atlas-Client", "mobile")
	r.Header.Set("Authorization", "Bearer "+w.m.accessToken)
	done := make(chan struct{})
	go func() {
		defer close(done)
		w.handler.ServeHTTP(httptest.NewRecorder(), r)
	}()
	for deadline := time.Now().Add(10 * time.Second); ; time.Sleep(20 * time.Millisecond) {
		var waiting int
		if err := w.pool.QueryRow(bg, `SELECT count(*) FROM pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock'`).Scan(&waiting); err != nil {
			t.Fatal(err)
		}
		if waiting > 0 {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("the count was not read")
		}
	}
	leave()
	<-done
	if strings.Contains(w.logs(), "could not be read") {
		t.Errorf("logged as an error: %s", w.logs())
	}
}

// With payments on, the day's checks are the tier's: a free user's 4th
// and a Premium user's 21st are refused, with no unit taken
// (BA2.md, "Access, limits and switches").
func TestTheDaysChecksAreTheTiersWhenPaymentsAreOn(t *testing.T) {
	t.Parallel()
	w, _ := checkProviderWorld(t, says(jeans()))
	w.paymentsOn(w.token)
	// Open to everyone, so a free user may check at all.
	w.is(w.putPayments(w.token, "features", map[string]any{
		"colorProfile": true, "wardrobeInsights": true, "unlimitedWardrobe": true, "calendar": false, "buyingAdvisor": false,
	}), http.StatusOK, "")
	checkUntil := func(n int) {
		t.Helper()
		for w.checksCharged() < n {
			w.ready(garmentPhoto(t))
		}
	}
	refused := func(who string, units int) {
		t.Helper()
		got := w.do(checkCall(w.t, w.m, "", filePart("photo.png", "image/png", garmentPhoto(t))))
		w.is(got, http.StatusTooManyRequests, "AI_QUOTA_EXCEEDED")
		if got.header.Get("Retry-After") == "" || w.checksCharged() != units {
			t.Errorf("%s: Retry-After %q, %d units, want %d", who, got.header.Get("Retry-After"), w.checksCharged(), units)
		}
	}
	checkUntil(3)
	refused("a free user's 4th", 3)

	w.is(w.startTrial(w.m), http.StatusCreated, "")
	checkUntil(20)
	refused("a Premium user's 21st", 20)
}

// A check deleted while it is analysing: its job finds nothing to do. It
// asks no provider and writes nothing; the unit stays taken (as an upload
// deleted during its analysis keeps it), and the files went with the check.
func TestACheckDeletedMidAnalysisIsNotAnalysed(t *testing.T) {
	t.Parallel()
	w, p := checkProviderWorld(t, says(jeans()))
	before := w.files()
	id := w.accepted(garmentPhoto(t))
	units := w.checksCharged()
	if units != 1 || len(w.files()) != len(before)+3 {
		t.Fatalf("%d units, %d files for an accepted check", units, len(w.files())-len(before))
	}
	w.is(w.do(checkOne(w.m, http.MethodDelete, id)), http.StatusOK, "")
	if err := w.analyseCheck(id, false); err != nil {
		t.Errorf("the job of a deleted check: %v", err)
	}
	if len(p.asked()) != 0 || w.checksCharged() != units || w.checks() != 0 || w.analysesToday() != 0 {
		t.Errorf("asked %d, units %d, checks %d, analyses %d", len(p.asked()), w.checksCharged(), w.checks(), w.analysesToday())
	}
	if now := w.files(); !slices.Equal(now, before) {
		t.Errorf("files %v, before %v", now, before)
	}
}

// The account deleted while a check is analysing: the job finds nothing to
// do and asks no provider; the account's files are purged with it.
func TestAChecksAccountDeletedMidAnalysisIsNotAnalysed(t *testing.T) {
	t.Parallel()
	w, p := checkProviderWorld(t, says(jeans()))
	id := w.accepted(garmentPhoto(t))
	w.is(w.do(deleteAccount(w.m)), http.StatusOK, "")
	if err := w.analyseCheck(id, false); err != nil {
		t.Errorf("the job of a deleted account's check: %v", err)
	}
	if n := query[int](w.api, `SELECT count(*)::int FROM "PurchaseCheck" WHERE "id" = $1`, id); n != 0 || len(p.asked()) != 0 {
		t.Errorf("%d checks left, asked %d", n, len(p.asked()))
	}
	if n := query[int](w.api, `SELECT count(*)::int FROM "AiUsage" WHERE "userId" = $1`, w.user); n != 0 {
		t.Errorf("%d usage rows left of a deleted account", n)
	}
	purged := false
	for _, raw := range w.queued("account_purge_images") {
		purged = purged || strings.Contains(raw, w.user)
	}
	if !purged {
		t.Errorf("the account's files are not purged")
	}
}

// The item "Sotib oldim" answers with can be deleted between the addition
// and its read (another device): the answer is NOT_FOUND, not a server
// error. The window is made here by pointing an added check at an item
// that is gone, past the foreign key.
func TestSotibOldimWhoseItemIsGoneByItsReadIsNotFound(t *testing.T) {
	t.Parallel()
	w, _ := checkProviderWorld(t, says(jeans()))
	id := w.ready(garmentPhoto(t))
	w.is(w.do(checkAction(w.m, id, "wardrobe", nil)), http.StatusCreated, "")
	ctx := context.Background()
	tx, err := w.pool.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if _, err := tx.Exec(ctx, `SET LOCAL session_replication_role = replica`); err != nil {
		t.Fatal(err)
	}
	if _, err := tx.Exec(ctx, `UPDATE "PurchaseCheck" SET "addedItemId" = 'item-gone' WHERE "id" = $1`, id); err != nil {
		t.Fatal(err)
	}
	if err := tx.Commit(ctx); err != nil {
		t.Fatal(err)
	}
	w.is(w.do(checkAction(w.m, id, "wardrobe", nil)), http.StatusNotFound, "NOT_FOUND")
}

// An admin tab opened before the buying advisor's deploy sends the
// payments' limits and Premium-only switches without its members: they are
// saved, and the buying advisor's stored values are kept.
func TestPaymentsSavedWithoutTheBuyingAdvisorsMembersKeepItsValues(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.premiumAdmin()
	a.is(a.putPayments(token, "limits", map[string]any{"free": tierLimits(10, 10, 30, 4), "premium": tierLimits(50, 30, 50, 25), "freeWardrobeItems": 10}), http.StatusOK, "")
	a.is(a.putPayments(token, "features", map[string]any{"colorProfile": true, "wardrobeInsights": true, "unlimitedWardrobe": true, "calendar": false, "buyingAdvisor": false}), http.StatusOK, "")

	old := func(chat, outfit, clothing, colour int) map[string]any {
		l := tierLimits(chat, outfit, clothing, colour)
		delete(l, "purchaseCheck")
		return l
	}
	a.is(a.putPayments(token, "limits", map[string]any{"free": old(11, 10, 30, 10), "premium": old(50, 30, 50, 10), "freeWardrobeItems": 10}), http.StatusOK, "")
	a.is(a.putPayments(token, "features", map[string]any{"colorProfile": false, "wardrobeInsights": true, "unlimitedWardrobe": true, "calendar": false}), http.StatusOK, "")

	p := a.adminPayments(token)
	a.is(p, http.StatusOK, "")
	payments := p.body["payments"].(map[string]any)
	limits := payments["limits"].(map[string]any)
	free, premium := limits["free"].(map[string]any), limits["premium"].(map[string]any)
	only := payments["premiumOnly"].(map[string]any)
	if free["stylistChat"] != 11.0 || free["purchaseCheck"] != 4.0 || premium["purchaseCheck"] != 25.0 || only["colorProfile"] != false || only["buyingAdvisor"] != false {
		t.Errorf("after saves without the buying advisor's members: %s", p.raw)
	}
	// Present, they are still checked.
	a.is(a.putPayments(token, "features", map[string]any{"colorProfile": false, "wardrobeInsights": true, "unlimitedWardrobe": true, "calendar": false, "buyingAdvisor": "yes"}), http.StatusBadRequest, "VALIDATION_ERROR")
	bad := old(11, 10, 30, 10)
	bad["purchaseCheck"] = 0
	a.is(a.putPayments(token, "limits", map[string]any{"free": bad, "premium": old(50, 30, 50, 10), "freeWardrobeItems": 10}), http.StatusBadRequest, "VALIDATION_ERROR")
}
