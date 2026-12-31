//go:build integration

package httpapi_test

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"net/url"
	"slices"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"lookly/internal/ai"
	"lookly/internal/config"
	"lookly/internal/idempotency"
	"lookly/internal/imaging"
	"lookly/internal/storage"
	"lookly/internal/wardrobe"
)

// The buying advisor's purchase checks (BA2, docs/plan/BA2.md): the
// admission, the analysis in the worker, the result worked out from the
// wardrobe as it is now, the list, the deletion and the week's cleanup.
// Every answer goes through the real router and gate and is checked against
// the contract.

const checksPath = "/api/v1/purchase-checks"

// checkCall sends a photo as a check; key is the Idempotency-Key ("" for none).
func checkCall(t *testing.T, m mobileSession, key string, parts ...formPart) call {
	t.Helper()
	body, contentType := form(t, parts...)
	c := call{path: checksPath, mobile: true, bearer: m.accessToken, body: body, headers: map[string]string{"Content-Type": contentType}}
	if key != "" {
		c.headers["Idempotency-Key"] = key
	}
	return c
}

func checkOne(m mobileSession, method, id string) call {
	return call{method: method, path: checksPath + "/" + url.PathEscape(id), contract: checksPath + "/{id}", mobile: true, bearer: m.accessToken}
}

func checksCall(m mobileSession) call {
	return call{method: http.MethodGet, path: checksPath, mobile: true, bearer: m.accessToken}
}

// checkWorld is a server whose buying advisor is on, with one user whose
// wardrobe is closet() (when filled).
type checkWorld struct {
	*uploadWorld
	token string // a Super Admin's
}

// advisorOn turns the buying advisor on (and the vision AI as given) in the
// admin panel, as the owner does.
func (w *checkWorld) advisorOn(visionAI bool) {
	w.t.Helper()
	switches := featureSwitches(true, true, visionAI, true)
	switches["buyingAdvisor"] = true
	w.is(w.putSettings(w.token, "features", switches), http.StatusOK, "")
}

func newCheckWorld(t *testing.T, o apiOptions, filled bool) *checkWorld {
	t.Helper()
	w := &checkWorld{uploadWorld: newUploadWorld(t, o)}
	w.token = w.signedInAdmin()
	w.advisorOn(true)
	if filled {
		for _, row := range closet() {
			w.insertItem(w.user, row)
		}
	}
	return w
}

// checkProviderWorld is a check world whose vision AI is the stand-in
// provider (OpenAI's vision model), the rollout open.
func checkProviderWorld(t *testing.T, answers ...func(w http.ResponseWriter)) (*checkWorld, *provider) {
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
	return newCheckWorld(t, apiOptions{ai: &settings, aiAt: ai.Addresses{Gemini: "http://127.0.0.1:1", OpenAI: server.URL}}, true), p
}

func (w *checkWorld) send(key string) answer {
	w.t.Helper()
	return w.do(checkCall(w.t, w.m, key, filePart("e2e-white-shirt.png", "image/png", picture(w.t, whiteShirt))))
}

// accepted sends the photo, sees it accepted, and returns the check's id.
func (w *checkWorld) accepted(file []byte) string {
	w.t.Helper()
	got := w.do(checkCall(w.t, w.m, "", filePart("photo.png", "image/png", file)))
	w.is(got, http.StatusAccepted, "")
	return got.body["check"].(map[string]any)["id"].(string)
}

// analyseCheck runs the check's analysis job, as the worker does.
func (w *checkWorld) analyseCheck(id string, last bool) error {
	w.t.Helper()
	return w.checkAnalyses.Analyse(context.Background(), id, last)
}

func (w *checkWorld) read(id string) map[string]any {
	w.t.Helper()
	got := w.do(checkOne(w.m, http.MethodGet, id))
	w.is(got, http.StatusOK, "")
	return got.body["check"].(map[string]any)
}

// checks counts the user's stored checks.
func (w *checkWorld) checks() int {
	w.t.Helper()
	return query[int](w.api, `SELECT count(*) FROM "PurchaseCheck" WHERE "userId" = $1`, w.user)
}

// checksCharged is the user's count of purchase-check units today.
func (w *checkWorld) checksCharged() int {
	w.t.Helper()
	return query[int](w.api, `SELECT coalesce(sum("count"), 0)::int FROM "AiUsage" WHERE "userId" = $1 AND "feature" = 'purchase_check'`, w.user)
}

// attemptsLeft is how many photos may still be processed today without a
// check coming of them; taking one more to learn it is undone.
func (w *checkWorld) attemptsLeft() int {
	w.t.Helper()
	hit := wardrobe.DailyCheckAttemptHit(w.user, w.t0)
	left := 0
	for {
		d, err := w.limiter.Take(context.Background(), hit)
		if err != nil {
			w.t.Fatal(err)
		}
		if !d.Allowed {
			break
		}
		left++
	}
	for range left {
		if err := w.limiter.Refund(context.Background(), hit); err != nil {
			w.t.Fatal(err)
		}
	}
	return left
}

// untouched checks that a refused check left nothing behind: no check, no
// file, no idempotency key, no unit and no attempt.
func (w *checkWorld) untouched(what string) {
	w.t.Helper()
	if n := w.checks(); n != 0 {
		w.t.Errorf("%s: %d checks stored", what, n)
	}
	if files := w.files(); len(files) != 0 {
		w.t.Errorf("%s: files stored %v", what, files)
	}
	if n := w.keys(); n != 0 {
		w.t.Errorf("%s: %d idempotency keys", what, n)
	}
	if n := w.checksCharged(); n != 0 {
		w.t.Errorf("%s: %d units taken", what, n)
	}
	if n := w.attemptsLeft(); n != wardrobe.DailyCheckAttempts {
		w.t.Errorf("%s: %d attempts left", what, n)
	}
}

// A check is accepted at once and analysed in the worker; its result is
// worked out from the wardrobe each time it is read, so a change in the
// wardrobe shows. It is listed, replayed by its key, never part of the
// wardrobe, and deleted with its files.
func TestAPurchaseCheckIsAnalysedAndJudgedAgainstTheWardrobeAsItIsNow(t *testing.T) {
	t.Parallel()
	signedAt := time.Now()
	w := newCheckWorld(t, apiOptions{now: func() time.Time { return signedAt }}, true)
	stamp := w.t0.Format("2006-01-02T15:04:05.000Z")
	expires := w.t0.Add(7 * 24 * time.Hour).Format("2006-01-02T15:04:05.000Z")
	const key = "check-key-0001"

	got := w.send(key)
	w.is(got, http.StatusAccepted, "")
	if got.header.Get("Idempotent-Replayed") != "" {
		t.Error("a first check is marked replayed")
	}
	check := got.body["check"].(map[string]any)
	id := check["id"].(string)
	if check["state"] != "analysing" || check["reason"] != nil || check["garment"] != nil || check["result"] != nil ||
		check["createdAt"] != stamp || check["expiresAt"] != expires || check["addedItemId"] != nil {
		t.Errorf("accepted %s", got.raw)
	}
	// Its three files under the user's folder; its analysis queued.
	var master, display, thumbnail string
	if err := w.pool.QueryRow(context.Background(), `SELECT "storageKey","displayKey","thumbnailKey" FROM "PurchaseCheck" WHERE "id" = $1`, id).
		Scan(&master, &display, &thumbnail); err != nil {
		t.Fatal(err)
	}
	if !strings.HasPrefix(master, "users/"+w.user+"/") || !storage.ValidKey(master) {
		t.Errorf("master %s", master)
	}
	stored := []string{master, display, thumbnail}
	slices.Sort(stored)
	if files := w.files(); !slices.Equal(files, stored) {
		t.Errorf("files %v, want %v", files, stored)
	}
	if n := query[int](w.api, `SELECT count(*) FROM river.river_job WHERE "kind" = 'purchase_check_analyse' AND "args"->>'checkId' = $1`, id); n != 1 {
		t.Errorf("%d analysis jobs", n)
	}
	if strings.Contains(string(got.raw), master) {
		t.Error("the answer names the master")
	}
	// An accepted check gives its attempt back: the day's checks are the
	// quota's to bound (the mock analyses here: no unit).
	if left := w.attemptsLeft(); left != wardrobe.DailyCheckAttempts {
		t.Errorf("%d attempts left", left)
	}

	if err := w.analyseCheck(id, false); err != nil {
		t.Fatal(err)
	}
	ready := w.read(id)
	garment := ready["garment"].(map[string]any)
	if ready["state"] != "ready" || garment["category"] != "shirt" || garment["subcategory"] != "tshirt" || garment["name"] == "" {
		t.Errorf("ready %v", ready)
	}
	result := ready["result"].(map[string]any)
	text := result["text"].(map[string]any)
	if text["state"] != "none" || text["source"] != "rules" || text["text"] == "" {
		t.Errorf("text %v", text)
	}
	verdict := result["verdict"].(map[string]any)
	if !slices.Contains([]string{"worth_it", "think", "skip"}, verdict["level"].(string)) || verdict["label"] == "" || len(verdict["reasons"].([]any)) == 0 {
		t.Errorf("verdict %v", verdict)
	}
	// Each outfit holds the garment, shown with the check's own picture,
	// and the wardrobe's items with theirs.
	image := ready["image"].(map[string]any)
	outfits := result["outfits"].([]any)
	if len(outfits) == 0 {
		t.Fatalf("no outfits: %v", result)
	}
	for _, o := range outfits {
		garments := 0
		for _, p := range o.(map[string]any)["pieces"].([]any) {
			piece := p.(map[string]any)
			if piece["garment"] == true {
				garments++
				if piece["image"].(map[string]any)["url"] != image["url"] || piece["itemId"] != nil {
					t.Errorf("the garment's piece %v", piece)
				}
			} else if itemID, _ := piece["itemId"].(string); !strings.HasPrefix(itemID, "c-") {
				t.Errorf("a piece not of the wardrobe: %v", piece)
			}
		}
		if garments != 1 {
			t.Errorf("an outfit with %d garments: %v", garments, o)
		}
	}
	// The white T-shirt is near the wardrobe's own.
	similarTo := func(r map[string]any) []string {
		var ids []string
		for _, s := range r["similar"].([]any) {
			ids = append(ids, s.(map[string]any)["itemId"].(string))
		}
		return ids
	}
	if ids := similarTo(result); !slices.Contains(ids, "c-tee") {
		t.Errorf("similar %v", ids)
	}

	// Listed with its verdict, in the request's language.
	listed := w.do(checksCall(w.m))
	w.is(listed, http.StatusOK, "")
	// The development mock takes no unit of the day.
	if listed.body["remainingToday"] != 5.0 {
		t.Errorf("remainingToday %v", listed.body["remainingToday"])
	}
	summaries := listed.body["checks"].([]any)
	if len(summaries) != 1 {
		t.Fatalf("listed %s", listed.raw)
	}
	summary := summaries[0].(map[string]any)
	if summary["id"] != id || summary["state"] != "ready" || summary["level"] != verdict["level"] || summary["levelLabel"] != verdict["label"] ||
		summary["name"] != garment["name"] || summary["expiresAt"] != expires {
		t.Errorf("summary %v", summary)
	}

	// The same key answers with the check as it is now.
	again := w.send(key)
	w.is(again, http.StatusAccepted, "")
	if again.header.Get("Idempotent-Replayed") != "true" || again.body["check"].(map[string]any)["id"] != id ||
		again.body["check"].(map[string]any)["state"] != "ready" || again.body["check"].(map[string]any)["result"] == nil {
		t.Errorf("replayed %s", again.raw)
	}
	if n := w.checks(); n != 1 {
		t.Errorf("%d checks after the replay", n)
	}

	// The check is no part of the wardrobe: not an item, not an upload,
	// not counted.
	if n := len(w.do(listCall(w.m, "")).body["items"].([]any)); n != len(closet()) {
		t.Errorf("%d items listed", n)
	}
	if n := len(w.do(uploadsCall(w.m)).body["uploads"].([]any)); n != 0 {
		t.Errorf("%d uploads listed", n)
	}
	stats := w.do(statsCall(w.m))
	w.is(stats, http.StatusOK, "")
	if stats.body["stats"].(map[string]any)["itemCount"] != float64(len(closet())) {
		t.Errorf("stats %s", stats.raw)
	}
	w.is(w.do(itemCall(w.m, http.MethodGet, id, nil)), http.StatusNotFound, "NOT_FOUND")

	// The wardrobe changes: the result follows.
	w.is(w.do(itemCall(w.m, http.MethodDelete, "c-tee", nil)), http.StatusOK, "")
	if ids := similarTo(w.read(id)["result"].(map[string]any)); slices.Contains(ids, "c-tee") {
		t.Errorf("similar after the T-shirt was removed: %v", ids)
	}

	// Another user sees nothing of it.
	other := w.mobileRegister(nil)
	w.is(w.do(checkOne(other, http.MethodGet, id)), http.StatusNotFound, "NOT_FOUND")
	w.is(w.do(checkOne(other, http.MethodDelete, id)), http.StatusNotFound, "NOT_FOUND")
	theirs := w.do(checksCall(other)).body
	if n := len(theirs["checks"].([]any)); n != 0 || theirs["remainingToday"] != 5.0 {
		t.Errorf("another user lists %d checks, %v left today", n, theirs["remainingToday"])
	}

	// Deleted with its files; the key's replay then says it is gone.
	deleted := w.do(checkOne(w.m, http.MethodDelete, id))
	w.is(deleted, http.StatusOK, "")
	if w.checks() != 0 || len(w.files()) != 0 {
		t.Errorf("after the deletion: %d checks, files %v", w.checks(), w.files())
	}
	w.is(w.do(checkOne(w.m, http.MethodGet, id)), http.StatusNotFound, "NOT_FOUND")
	w.is(w.do(checkOne(w.m, http.MethodDelete, id)), http.StatusNotFound, "NOT_FOUND")
	w.is(w.send(key), http.StatusNotFound, "NOT_FOUND")
}

// Everything that refuses a check refuses it before a file is stored, a
// unit taken or a key kept: the switch, the vision AI, a wardrobe too small
// to judge against, and too many checks analysing at once.
func TestAPurchaseCheckIsRefusedBeforeAnythingIsTaken(t *testing.T) {
	t.Parallel()
	w := newCheckWorld(t, apiOptions{}, false)

	// The feature is off until the owner turns it on.
	off := newUploadWorld(t, apiOptions{})
	for _, row := range closet() {
		off.insertItem(off.user, row)
	}
	refused := off.do(checkCall(t, off.m, "off-check-1", filePart("e2e-white-shirt.png", "image/png", picture(t, whiteShirt))))
	off.is(refused, http.StatusServiceUnavailable, "FEATURE_DISABLED")
	if n := query[int](off.api, `SELECT count(*) FROM "PurchaseCheck"`); n != 0 || len(off.files()) != 0 || off.keys() != 0 {
		t.Errorf("a check of a feature off left %d checks, files %v, %d keys", n, off.files(), off.keys())
	}

	// Fewer than three garments: nothing to judge against. Uploads not yet
	// analysed do not count.
	w.insertItem(w.user, plainRow("small-1"))
	w.insertItem(w.user, plainRow("small-2"))
	w.exec(`INSERT INTO "WardrobeUpload" ("id","userId","state","storageKey","displayKey","thumbnailKey","width","height","mimeType","bytes","sha256","sample","hintName")
		SELECT 'pending-up', $1, 'analysing', 'users/' || $1 || '/aaaaaaaa-4e5f-4a6b-8c7d-9e0f1a2b3c4d.png', 'users/' || $1 || '/aaaaaaaa-4e5f-4a6b-8c7d-9e0f1a2b3c4d_display.webp',
			'users/' || $1 || '/aaaaaaaa-4e5f-4a6b-8c7d-9e0f1a2b3c4d_thumb.webp', 10, 10, 'image/png', 10, repeat('a', 64), decode(repeat('00', 3072), 'hex'), 'x'`, w.user)
	small := w.send("small-check-key")
	w.is(small, http.StatusConflict, "WARDROBE_TOO_SMALL")
	details, _ := small.body["details"].([]any)
	if len(details) != 1 || details[0].(map[string]any)["path"] != "minimum" || details[0].(map[string]any)["message"] != "3" {
		t.Errorf("too small %s", small.raw)
	}
	w.exec(`DELETE FROM "WardrobeUpload" WHERE "id" = 'pending-up'`)
	w.untouched("a wardrobe too small")

	// The vision AI off: no check (it would be a made-up verdict).
	w.insertItem(w.user, plainRow("small-3"))
	w.advisorOn(false)
	w.is(w.send("vision-off-check"), http.StatusServiceUnavailable, "AI_UNAVAILABLE")
	w.untouched("the vision AI off")
	w.advisorOn(true)

	// Three analysing: the fourth waits.
	for range wardrobe.MaxChecksAnalysing {
		w.accepted(picture(t, whiteShirt))
	}
	files, keys := len(w.files()), w.keys()
	busy := w.send("fourth-check")
	w.is(busy, http.StatusTooManyRequests, "RATE_LIMITED")
	if busy.header.Get("Retry-After") == "" {
		t.Error("the fourth check is not told when to try again")
	}
	if w.checks() != wardrobe.MaxChecksAnalysing || len(w.files()) != files || w.keys() != keys || w.attemptsLeft() != wardrobe.DailyCheckAttempts {
		t.Errorf("the fourth left %d checks, %d files, %d keys, %d attempts", w.checks(), len(w.files()), w.keys(), w.attemptsLeft())
	}
}

// On a deployed server the development mock never makes a check's
// analysis: the check is refused, and nothing is kept.
func TestADeployedServerNeverChecksWithTheMock(t *testing.T) {
	t.Parallel()
	w := newCheckWorld(t, apiOptions{checkEnv: config.Production}, true)
	w.is(w.send("mock-check-key"), http.StatusServiceUnavailable, "AI_UNAVAILABLE")
	w.untouched("the mock on a deployed server")
	refusals := 0
	for _, e := range w.events("ai.request") {
		if e["feature"] == "purchase_check" && e["outcome"] == "disabled" && e["reason"] == "mock_provider" {
			refusals++
		}
	}
	if refusals != 1 {
		t.Errorf("%d refusals told to the monitoring: %s", refusals, w.logs())
	}
}

// With payments on, the buying advisor is Premium's unless the owner says
// otherwise; with payments off it is everyone's (as in the other tests).
func TestPurchaseChecksArePremiumOnlyWhenPaymentsAreOn(t *testing.T) {
	t.Parallel()
	w := newCheckWorld(t, apiOptions{}, true)
	w.paymentsOn(w.token)
	w.is(w.send("free-check-1"), http.StatusForbidden, "PREMIUM_REQUIRED")
	w.untouched("a free user")
	if e := w.entitlement(w.m); !slices.Contains(strs(e["lockedFeatures"]), "buyingAdvisor") || e["limits"].(map[string]any)["purchaseCheck"] != 3.0 ||
		e["premiumLimits"].(map[string]any)["purchaseCheck"] != 20.0 {
		t.Errorf("entitlement %v", e)
	}
	// Reading is the user's own data, whatever the switches say.
	w.is(w.do(checksCall(w.m)), http.StatusOK, "")

	// The owner opens it to everyone.
	w.is(w.putPayments(w.token, "features", map[string]any{
		"colorProfile": true, "wardrobeInsights": true, "unlimitedWardrobe": true, "calendar": false, "buyingAdvisor": false,
	}), http.StatusOK, "")
	w.is(w.send("free-check-2"), http.StatusAccepted, "")
}

// A check takes one unit of its own day's limit when the provider will
// analyse it, never a garment analysis's. The unit stays used when the
// provider looked at the photo, and goes back when it could not.
func TestAPurchaseCheckTakesOneUnitOfItsOwnLimit(t *testing.T) {
	t.Parallel()
	w, p := checkProviderWorld(t, says(jeans()))
	photo := garmentPhoto(t)

	id := w.accepted(photo)
	if w.checksCharged() != 1 || w.analysesToday() != 0 {
		t.Errorf("accepted: %d check units, %d analysis units", w.checksCharged(), w.analysesToday())
	}
	if err := w.analyseCheck(id, false); err != nil {
		t.Fatal(err)
	}
	if got := w.read(id); got["state"] != "ready" || got["garment"].(map[string]any)["category"] != "pants" || w.checksCharged() != 1 {
		t.Errorf("analysed: %v, %d units", got, w.checksCharged())
	}
	if n := len(p.asked()); n != 1 {
		t.Errorf("the provider was asked %d times", n)
	}

	// Not one garment: rejected, the unit used.
	p.answers = []func(http.ResponseWriter){says(notOne("multiple_garments"))}
	rejected := w.accepted(photo)
	if err := w.analyseCheck(rejected, false); err != nil {
		t.Fatal(err)
	}
	if got := w.read(rejected); got["state"] != "rejected" || got["reason"] != "multiple_garments" || got["message"] == nil || w.checksCharged() != 2 {
		t.Errorf("rejected: %v, %d units", got, w.checksCharged())
	}

	// The provider down three times: failed, the unit back.
	p.answers = []func(http.ResponseWriter){failsWith(http.StatusInternalServerError)}
	failed := w.accepted(photo)
	if w.checksCharged() != 3 {
		t.Errorf("%d units after the third", w.checksCharged())
	}
	for _, last := range []bool{false, false} {
		if err := w.analyseCheck(failed, last); err == nil {
			t.Fatal("a failed attempt is not tried again")
		}
	}
	if err := w.analyseCheck(failed, true); err != nil {
		t.Fatal(err)
	}
	if got := w.read(failed); got["state"] != "failed" || got["result"] != nil || w.checksCharged() != 2 {
		t.Errorf("failed: %v, %d units", got, w.checksCharged())
	}

	// The owner turns the vision AI off while one waits: it ends failed,
	// the unit back, the provider not asked.
	p.answers = []func(http.ResponseWriter){says(jeans())}
	waiting := w.accepted(photo)
	asked := len(p.asked())
	switches := featureSwitches(true, true, false, true)
	switches["buyingAdvisor"] = true
	w.is(w.putSettings(w.token, "features", switches), http.StatusOK, "")
	if err := w.analyseCheck(waiting, false); err != nil {
		t.Fatal(err)
	}
	if got := w.read(waiting); got["state"] != "failed" || w.checksCharged() != 2 || len(p.asked()) != asked {
		t.Errorf("switched off: %v, %d units, asked %d", got, w.checksCharged(), len(p.asked())-asked)
	}
	w.advisorOn(true)

	// The list says how many are left of the day's five.
	left := func() any { return w.do(checksCall(w.m)).body["remainingToday"] }
	if n := left(); n != 3.0 {
		t.Errorf("two of five used: %v left today", n)
	}

	// The built-in limit is five: three more, then the day's limit.
	for range 3 {
		next := w.accepted(photo)
		if err := w.analyseCheck(next, false); err != nil {
			t.Fatal(err)
		}
	}
	if w.checksCharged() != 5 {
		t.Fatalf("%d units", w.checksCharged())
	}
	if n := left(); n != 0.0 {
		t.Errorf("all used: %v left today", n)
	}
	checks, files := w.checks(), len(w.files())
	w.is(w.do(checkCall(t, w.m, "sixth-check", filePart("photo.png", "image/png", photo))), http.StatusTooManyRequests, "AI_QUOTA_EXCEEDED")
	if w.checks() != checks || len(w.files()) != files || w.keys() != 0 || w.checksCharged() != 5 || w.analysesToday() != 0 {
		t.Errorf("the sixth left %d checks, %d files, %d keys, %d units", w.checks()-checks, len(w.files())-files, w.keys(), w.checksCharged())
	}
	// A garment upload still has its own limit.
	w.is(w.do(uploadCall(t, w.m, "", filePart("photo.png", "image/png", photo))), http.StatusAccepted, "")
}

// A check whose job never ran ends failed after half an hour, its unit
// back; checks older than a week are removed with their files, those still
// analysing and younger ones are kept.
func TestOldAndAbandonedPurchaseChecksAreTidied(t *testing.T) {
	t.Parallel()
	w, _ := checkProviderWorld(t, says(jeans()))
	photo := garmentPhoto(t)
	abandoned := w.accepted(photo)
	w.exec(`DELETE FROM river.river_job WHERE "kind" = 'purchase_check_analyse' AND "args"->>'checkId' = $1`, abandoned)

	w.clock(w.t0.Add(wardrobe.ChecksAbandonedAfter - time.Minute))
	if n, err := w.checkAnalyses.EndAbandoned(context.Background(), 10); err != nil || n != 0 {
		t.Errorf("too early: %d ended, %v", n, err)
	}
	w.clock(w.t0.Add(wardrobe.ChecksAbandonedAfter + time.Minute))
	if n, err := w.checkAnalyses.EndAbandoned(context.Background(), 10); err != nil || n != 1 {
		t.Errorf("abandoned: %d ended, %v", n, err)
	}
	if got := w.read(abandoned); got["state"] != "failed" || w.checksCharged() != 0 {
		t.Errorf("abandoned: %v, %d units", got, w.checksCharged())
	}

	// Six days later, one more, ready.
	w.clock(w.t0.Add(6 * 24 * time.Hour))
	young := w.accepted(photo)
	if err := w.analyseCheck(young, false); err != nil {
		t.Fatal(err)
	}
	// And one still analysing, sent long ago (its job is late).
	old := w.accepted(photo)
	w.exec(`UPDATE "PurchaseCheck" SET "createdAt" = "createdAt" - interval '30 days' WHERE "id" = $1`, old)
	youngFiles := query[[]string](w.api, `SELECT ARRAY["storageKey","displayKey","thumbnailKey"] FROM "PurchaseCheck" WHERE "id" = $1`, young)
	oldFiles := query[[]string](w.api, `SELECT ARRAY["storageKey","displayKey","thumbnailKey"] FROM "PurchaseCheck" WHERE "id" = $1`, old)

	// A week and a minute after the first.
	w.clock(w.t0.Add(7*24*time.Hour + time.Minute))
	tidy := wardrobe.New(w.pool, w.images, slog.New(slog.NewJSONHandler(io.Discard, nil)))
	if n, err := tidy.RemoveExpiredChecks(context.Background(), 10); err != nil || n != 1 {
		t.Errorf("removed %d, %v", n, err)
	}
	left := query[[]string](w.api, `SELECT coalesce(array_agg("id" ORDER BY "id"), '{}') FROM "PurchaseCheck" WHERE "userId" = $1`, w.user)
	want := []string{young, old}
	slices.Sort(want)
	if !slices.Equal(left, want) {
		t.Errorf("left %v, want %v", left, want)
	}
	stored := slices.Concat(youngFiles, oldFiles)
	slices.Sort(stored)
	if files := w.files(); !slices.Equal(files, stored) {
		t.Errorf("files %v, want %v", files, stored)
	}
	// The list shows a week only.
	listed := w.do(checksCall(w.m))
	w.is(listed, http.StatusOK, "")
	if n := len(listed.body["checks"].([]any)); n != 1 {
		t.Errorf("listed %s", listed.raw)
	}
}

// A deleted account takes its checks with it (their files go with the
// owner's folder), and the admin panel never shows one.
func TestAnAccountsChecksGoWithItAndTheAdminPanelNeverShowsThem(t *testing.T) {
	t.Parallel()
	w := newCheckWorld(t, apiOptions{}, true)
	id := w.accepted(picture(t, whiteShirt))
	if err := w.analyseCheck(id, false); err != nil {
		t.Fatal(err)
	}
	card := w.adminCard(w.token, w.user)
	w.is(card, http.StatusOK, "")
	if strings.Contains(string(card.raw), id) {
		t.Errorf("the admin card names the check: %s", card.raw)
	}
	for what, got := range map[string]answer{"the users' list": w.adminUsers(w.token, url.Values{}), "the dashboard": w.adminDashboard(w.token, nil)} {
		w.is(got, http.StatusOK, "")
		if strings.Contains(string(got.raw), id) {
			t.Errorf("%s names the check", what)
		}
	}

	w.is(w.do(deleteAccount(w.m)), http.StatusOK, "")
	if n := query[int](w.api, `SELECT count(*) FROM "PurchaseCheck" WHERE "id" = $1`, id); n != 0 {
		t.Errorf("%d checks left of a deleted account", n)
	}
	var args []map[string]string
	for _, raw := range w.queued("account_purge_images") {
		var a map[string]string
		if err := json.Unmarshal([]byte(raw), &a); err != nil {
			t.Fatal(err)
		}
		args = append(args, a)
	}
	if len(args) != 1 || args[0]["userId"] != w.user {
		t.Errorf("purge jobs %v", args)
	}
}

// placed is a processor that counts the places taken for its results; a
// refusal is what Keep, or Process, answers instead.
type placed struct {
	wardrobe.Processor
	held                   atomic.Int32
	noPlace, cannotProcess error
}

func (p *placed) Keep(ctx context.Context) (func(), error) {
	if p.noPlace != nil {
		return nil, p.noPlace
	}
	leave, err := p.Processor.Keep(ctx)
	if err != nil {
		return nil, err
	}
	p.held.Add(1)
	return func() { p.held.Add(-1); leave() }, nil
}

func (p *placed) Process(ctx context.Context, data []byte) (imaging.Variants, error) {
	if p.cannotProcess != nil {
		return imaging.Variants{}, p.cannotProcess
	}
	return p.Processor.Process(ctx, data)
}

// placedStore records how many places were taken while a file was stored.
type placedStore struct {
	storage.Store
	p      *placed
	stored atomic.Int32
	min    atomic.Int32
}

func (s *placedStore) Put(ctx context.Context, key string, data []byte) error {
	s.stored.Add(1)
	s.min.Store(min(s.min.Load(), s.p.held.Load()))
	return s.Store.Put(ctx, key, data)
}

// An upload and a purchase check hold a place for their picture's results
// until these are stored, whatever becomes of them. A picture whose master
// comes out too large took all of a picture's work: it stays counted
// against the day, else it could be sent for ever. One that found no place
// took none: it is given back.
func TestAPicturesResultsHoldAPlaceUntilTheyAreStored(t *testing.T) {
	t.Parallel()
	w := newCheckWorld(t, apiOptions{}, true)
	p := &placed{Processor: w.processor}
	images := &placedStore{Store: w.images, p: p}
	images.min.Store(99)
	keys, log := idempotency.New(w.pool), slog.New(slog.DiscardHandler)
	uploads := wardrobe.NewUploads(wardrobe.UploadsConfig{
		Pool: w.pool, Images: images, Processor: p, Analyzer: w.analyzer, Limiter: w.limiter, Keys: keys, Queue: w.analysisQueue, Log: log,
	})
	checks := wardrobe.NewChecks(wardrobe.ChecksConfig{
		Pool: w.pool, Images: images, Processor: p, Analyzer: w.analyzer, Limiter: w.limiter, Keys: keys, Queue: w.analysisQueue.(wardrobe.CheckQueue), Log: log,
	})
	file := picture(t, whiteShirt)
	for name, c := range map[string]struct {
		send func() error
		left func() int
	}{
		"an upload": {
			func() error {
				_, err := uploads.Create(context.Background(), wardrobe.Upload{UserID: w.user, File: file, FileName: "shirt.png", HintName: "shirt.png", Fields: map[string]string{}})
				return err
			},
			func() int { return w.uploadsLeft(w.t0) },
		},
		"a purchase check": {
			func() error {
				_, err := checks.Create(context.Background(), wardrobe.CheckUpload{UserID: w.user, File: file, FileName: "shirt.png", HintName: "shirt.png"})
				return err
			},
			w.attemptsLeft,
		},
	} {
		before := c.left()
		p.noPlace, p.cannotProcess = imaging.ErrBusy, nil
		if err := c.send(); !errors.Is(err, imaging.ErrBusy) || c.left() != before {
			t.Errorf("%s without a place: %v, %d left of %d", name, err, c.left(), before)
		}
		p.noPlace, p.cannotProcess = nil, imaging.ErrDimensions
		if err := c.send(); !errors.Is(err, imaging.ErrDimensions) || c.left() != before {
			t.Errorf("%s refused by its header: %v, %d left of %d", name, err, c.left(), before)
		}
		p.cannotProcess = imaging.ErrMasterTooLarge
		if err := c.send(); !errors.Is(err, imaging.ErrMasterTooLarge) || c.left() != before-1 {
			t.Errorf("%s with too large a master: %v, %d left of %d", name, err, c.left(), before)
		}
		p.cannotProcess = nil
		if err := c.send(); err != nil {
			t.Errorf("%s: %v", name, err)
		}
		if n := images.stored.Swap(0); n != 3 || images.min.Load() != 1 {
			t.Errorf("%s: %d files stored with at least %d places taken, want 3 with 1", name, n, images.min.Load())
		}
		if n := p.held.Load(); n != 0 {
			t.Errorf("%s: %d places still taken", name, n)
		}
	}
}

// Checks whose answers can never be used are bounded: the day's five units
// and the three that such answers give back, over all AI features together.
func TestChecksWithUnusableAnswersAreBounded(t *testing.T) {
	t.Parallel()
	w, p := checkProviderWorld(t, says(map[string]any{"subject": "single_garment"}))
	photo := garmentPhoto(t)
	// One of the three went to a garment upload.
	up := w.do(uploadCall(t, w.m, "", filePart("photo.png", "image/png", photo)))
	w.is(up, http.StatusAccepted, "")
	w.analyse(up.body["upload"].(map[string]any)["id"].(string))
	if w.analysesToday() != 0 {
		t.Fatalf("%d analysis units", w.analysesToday())
	}
	for range 7 {
		if err := w.analyseCheck(w.accepted(photo), false); err != nil {
			t.Fatal(err)
		}
	}
	w.is(w.do(checkCall(t, w.m, "", filePart("photo.png", "image/png", photo))), http.StatusTooManyRequests, "AI_QUOTA_EXCEEDED")
	if n := len(p.asked()); n != 8 || w.checksCharged() != 5 {
		t.Errorf("asked %d times, %d units", n, w.checksCharged())
	}
}
