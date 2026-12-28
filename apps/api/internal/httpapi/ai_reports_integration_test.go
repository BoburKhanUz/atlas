//go:build integration

package httpapi_test

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"strings"
	"sync"
	"testing"
	"time"

	"lookly/internal/appsettings"
	"lookly/internal/dbtest"
	"lookly/internal/golden"
	"lookly/internal/maintenance"
	"lookly/internal/platform"
)

// The AI content reports (Shikoyat qilish, docs/plan/R4.md) from the app's
// side, against PostgreSQL: what can be reported, the copy each report
// keeps, one report per AI text per user, the limits, the save marks and
// the "reported" fields the app reads back.

const (
	aiReportsPath      = "/api/v1/ai-reports"
	msgNothingToReport = "Shikoyat qilinadigan javob topilmadi."
	msgNoteCharacter   = "Izohda ruxsat etilmagan belgi bor."
)

func reportCall(m mobileSession, body any) call {
	return call{path: aiReportsPath, mobile: true, bearer: m.accessToken, body: body}
}

// reportWorld is a wearer (a closet, the database clock at outfitT0) who
// talks to the stylist and has choices to report.
type reportWorld struct {
	*api
	m    mobileSession
	user string
	n    int
}

func newReportWorld(t *testing.T, o apiOptions) *reportWorld {
	t.Helper()
	a, m, user := wearer(t, o)
	return &reportWorld{api: a, m: m, user: user}
}

// chat stores a conversation of the user's: the messages in order, each
// "user:" or "assistant:" and its text, a second apart from first; the
// answers name the casual outfit's items. It returns the messages' ids.
func (w *reportWorld) chat(first time.Time, messages ...string) []string {
	w.t.Helper()
	conversation := platform.NewID()
	w.exec(`INSERT INTO "AiConversation" ("id","userId","title","contextJson","createdAt","updatedAt") VALUES ($1,$2,'Savol','{}',$3,$3)`, conversation, w.user, first)
	var ids []string
	for i, m := range messages {
		role, text, _ := strings.Cut(m, ":")
		id := platform.NewID()
		at := first.Add(time.Duration(i) * time.Second)
		if role == "user" {
			w.exec(`INSERT INTO "AiMessage" ("id","conversationId","role","content","metadataJson","createdAt","replyState") VALUES ($1,$2,'user',$3,'{}',$4,'answered')`, id, conversation, text, at)
		} else {
			w.exec(`INSERT INTO "AiMessage" ("id","conversationId","role","content","metadataJson","createdAt") VALUES ($1,$2,'assistant',$3,$4,$5)`,
				id, conversation, text, `{"provider":"openai","model":"gpt-test","promptVersion":"stylist-test","referencedItemIds":["c-tee","c-jeans","c-sneakers"]}`, at)
		}
		ids = append(ids, id)
	}
	return ids
}

// choice stores a generation of the user's with a choice: its state, its
// explanation (done only) and when it was generated. It returns the pickId.
func (w *reportWorld) choice(user, state string, explanation any, at time.Time) string {
	w.t.Helper()
	w.n++
	id := fmt.Sprintf("pick-%d-%s", w.n, platform.NewID())
	var tempID, ask, day, reason any
	switch state {
	case "done":
		tempID = "t1"
	case "pending":
		ask, day = `{"context":"c","tempIds":["t1"]}`, "2026-11-27"
	case "none":
		reason = "ai_unavailable"
	}
	w.exec(`INSERT INTO "OutfitGeneration" ("at","userId","occasion","outfits","pickId","pickState","pickReason","pickTempId","pickExplanation","pickAsk","chargedDay")
	        VALUES ($1,$2,'work',3,$3,$4,$5,$6,$7,$8::jsonb,$9::date)`, at, user, id, state, reason, tempID, explanation, ask, day)
	return id
}

func (w *reportWorld) report(kind, id, reason string, more map[string]any) answer {
	w.t.Helper()
	body := map[string]any{"kind": kind, "id": id, "reason": reason}
	for k, v := range more {
		body[k] = v
	}
	return w.do(reportCall(w.m, body))
}

// created reports and wants a new report (201); it returns its id.
func (w *reportWorld) created(kind, id, reason string, more map[string]any) string {
	w.t.Helper()
	got := w.report(kind, id, reason, more)
	w.is(got, http.StatusCreated, "")
	return got.text("report", "id")
}

// copyOf is the copy a report keeps, and its note.
func (w *reportWorld) copyOf(id string) (map[string]any, *string) {
	w.t.Helper()
	var raw []byte
	var note *string
	if err := w.pool.QueryRow(context.Background(), `SELECT content, note FROM "AiReport" WHERE id = $1`, id).Scan(&raw, &note); err != nil {
		w.t.Fatalf("report %s: %v", id, err)
	}
	var content map[string]any
	if err := json.Unmarshal(raw, &content); err != nil {
		w.t.Fatal(err)
	}
	return content, note
}

func (w *reportWorld) reports() int {
	w.t.Helper()
	return query[int](w.api, `SELECT count(*)::int FROM "AiReport"`)
}

// reportedInConversation is each message's "reported", in order.
func (w *reportWorld) reportedInConversation(conversation string) []bool {
	w.t.Helper()
	got := w.do(conversationCall(w.m, conversation))
	w.is(got, http.StatusOK, "")
	var out []bool
	for _, raw := range got.body["conversation"].(map[string]any)["messages"].([]any) {
		out = append(out, raw.(map[string]any)["reported"].(bool))
	}
	return out
}

func (w *reportWorld) conversationOf(messageID string) string {
	w.t.Helper()
	return query[string](w.api, `SELECT "conversationId" FROM "AiMessage" WHERE id = $1`, messageID)
}

// outfitMarks is a saved outfit's page: explanationByStylist and reported.
func (w *reportWorld) outfitMarks(id string) (byStylist, reported bool) {
	w.t.Helper()
	got := w.do(outfitCall(w.m, http.MethodGet, id, nil))
	w.is(got, http.StatusOK, "")
	outfit := got.body["outfit"].(map[string]any)
	return outfit["explanationByStylist"].(bool), outfit["reported"].(bool)
}

func isoMs(t time.Time) string { return t.UTC().Format("2006-01-02T15:04:05.000Z") }

func sameJSON(t *testing.T, what string, got, want any) {
	t.Helper()
	if !jsonEqual(got, want) {
		g, _ := json.Marshal(got)
		x, _ := json.Marshal(want)
		t.Errorf("%s:\n got %s\nwant %s", what, g, x)
	}
}

func TestAStylistAnswerIsReportedOnceWithTheQuestionItAnswered(t *testing.T) {
	t.Parallel()
	w := newReportWorld(t, apiOptions{})
	start := outfitT0.Add(-time.Hour)
	ids := w.chat(start, "user:Ertaga ishga nima kiyay?", "assistant:Oq ko‘ylak va bej shim kiying.",
		"user:Kechqurun-chi?", "assistant:Qora palto va <b>etik</b>.\nIkkinchi qator.", "assistant:Yana bir maslahat.")
	conversation := w.conversationOf(ids[0])
	if got := w.reportedInConversation(conversation); fmt.Sprint(got) != "[false false false false false]" {
		t.Fatalf("before any report: %v", got)
	}

	got := w.report("stylist_answer", ids[3], "offensive", nil)
	w.is(got, http.StatusCreated, "")
	report := object(t, got.body, "report")
	id := report["id"].(string)
	at, err := time.Parse(time.RFC3339Nano, report["createdAt"].(string))
	if id == "" || report["kind"] != "stylist_answer" || report["reason"] != "offensive" || err != nil || !at.Equal(outfitT0) || len(report) != 4 {
		t.Errorf("the report: %s", got.raw)
	}
	content, note := w.copyOf(id)
	sameJSON(t, "the copy", content, map[string]any{
		"kind": "stylist_answer", "answer": "Qora palto va <b>etik</b>.\nIkkinchi qator.", "answeredAt": isoMs(start.Add(3 * time.Second)),
		"question": "Kechqurun-chi?",
	})
	if note != nil {
		t.Errorf("a report without a note keeps %q", *note)
	}

	// Again, with another reason and a note: the same report, unchanged.
	again := w.report("stylist_answer", ids[3], "wrong", map[string]any{"note": "Boshqa izoh"})
	w.is(again, http.StatusOK, "")
	sameJSON(t, "the repeat", again.body, got.body)
	if _, note := w.copyOf(id); note != nil || w.reports() != 1 {
		t.Errorf("the repeat changed the report: note %v, %d reports", note, w.reports())
	}

	// The first answer answered the first question; the last, the latest
	// question before it.
	first := w.created("stylist_answer", ids[1], "wrong", nil)
	if content, _ := w.copyOf(first); content["question"] != "Ertaga ishga nima kiyay?" {
		t.Errorf("the first answer's question: %v", content)
	}
	last := w.created("stylist_answer", ids[4], "other", nil)
	if content, _ := w.copyOf(last); content["question"] != "Kechqurun-chi?" {
		t.Errorf("the last answer's question: %v", content)
	}
	if got := w.reportedInConversation(conversation); fmt.Sprint(got) != "[false true false true true]" {
		t.Errorf("after the reports: %v", got)
	}

	// An answer with no message of the user's before it: no question.
	alone := w.chat(start.Add(time.Minute), "assistant:Salom! Bugun nima kiyamiz?")
	if content, _ := w.copyOf(w.created("stylist_answer", alone[0], "other", nil)); content["question"] != nil {
		t.Errorf("an answer with no question before it: %v", content)
	}
}

func TestAChoiceIsReportedWithItsTextAndItsCopyOutlivesTheDay(t *testing.T) {
	t.Parallel()
	w := newReportWorld(t, apiOptions{})
	generated := outfitT0.Add(-2 * time.Hour)
	pick := w.choice(w.user, "done", "Bu obraz uchrashuv uchun mos.", generated)
	id := w.created("outfit_choice", pick, "dangerous", map[string]any{"note": "  Xavfli tuyuldi.\nIkkinchi qator  "})
	content, note := w.copyOf(id)
	sameJSON(t, "the copy", content, map[string]any{
		"kind": "outfit_choice", "explanation": "Bu obraz uchrashuv uchun mos.", "occasion": "work", "generatedAt": isoMs(generated),
	})
	if note == nil || *note != "Xavfli tuyuldi.\nIkkinchi qator" {
		t.Errorf("the note: %v", note)
	}

	// The day ends: the maintenance clears the choice's text; the copy stays,
	// and the choice can no longer be reported.
	dbtest.SetClock(t, w.pool, generated.Add(25*time.Hour))
	if _, err := maintenance.New(w.pool).Cleanup(context.Background()); err != nil {
		t.Fatal(err)
	}
	if left := query[int](w.api, `SELECT count(*)::int FROM "OutfitGeneration" WHERE "pickExplanation" IS NOT NULL`); left != 0 {
		t.Fatalf("the cleanup left %d choice texts", left)
	}
	if again, _ := w.copyOf(id); !jsonEqual(again, content) {
		t.Errorf("after the day's end: %v", again)
	}
	wantError(t, w.report("outfit_choice", pick, "wrong", nil), http.StatusNotFound, "NOT_FOUND", msgNothingToReport)
}

func TestOnlyTheUsersReportableAITextsCanBeReported(t *testing.T) {
	t.Parallel()
	w := newReportWorld(t, apiOptions{colorProfile: true})
	ids := w.chat(outfitT0.Add(-time.Hour), "user:Nima kiyay?", "assistant:Oq futbolka.")
	other := w.insertUser("boshqa@misol.uz", outfitT0)
	otherConversation, otherMessage := platform.NewID(), platform.NewID()
	w.exec(`INSERT INTO "AiConversation" ("id","userId","title","contextJson","updatedAt") VALUES ($1,$2,'Savol','{}',now())`, otherConversation, other)
	w.exec(`INSERT INTO "AiMessage" ("id","conversationId","role","content","metadataJson","createdAt") VALUES ($1,$2,'assistant','Boshqaning javobi.','{}',now())`, otherMessage, otherConversation)
	unmarked := w.save(w.m, map[string]any{"items": casualPieces, "explanation": "Engine matni.", "isSaved": true})
	otherOutfit := platform.NewID()
	w.exec(`INSERT INTO "Outfit" (id, "userId", explanation, "isSaved", "savedAt", "updatedAt", "stylistSource", "stylistSourceId")
	        VALUES ($1, $2, 'Boshqaning izohi.', true, now(), now(), 'stylist_answer', $3)`, otherOutfit, other, otherMessage)
	otherProfile := platform.NewID()
	w.exec(`INSERT INTO "ColorProfile" (id, "userId", season, "updatedAt", "createdAt") VALUES ($1, $2, 'winter', now(), $3)`, otherProfile, other, outfitT0)
	w.exec(`INSERT INTO "UserProfile" (id, "userId", "colorProfileId", "updatedAt") VALUES ($1, $2, $3, now())`, platform.NewID(), other, otherProfile)
	analyzed := isoMs(outfitT0)

	for name, body := range map[string]map[string]any{
		"another user's answer":            {"kind": "stylist_answer", "id": otherMessage},
		"the user's own message":           {"kind": "stylist_answer", "id": ids[0]},
		"an unknown answer":                {"kind": "stylist_answer", "id": "yoq"},
		"a pending choice":                 {"kind": "outfit_choice", "id": w.choice(w.user, "pending", nil, outfitT0.Add(-time.Minute))},
		"a choice done without a text":     {"kind": "outfit_choice", "id": w.choice(w.user, "done", nil, outfitT0.Add(-time.Minute))},
		"a choice that failed":             {"kind": "outfit_choice", "id": w.choice(w.user, "none", nil, outfitT0.Add(-time.Minute))},
		"a choice a day old":               {"kind": "outfit_choice", "id": w.choice(w.user, "done", "Kecha.", outfitT0.Add(-24*time.Hour))},
		"another user's choice":            {"kind": "outfit_choice", "id": w.choice(other, "done", "Boshqa.", outfitT0.Add(-time.Minute))},
		"an unknown choice":                {"kind": "outfit_choice", "id": "yoq"},
		"an unmarked saved outfit":         {"kind": "saved_outfit", "id": unmarked},
		"another user's marked outfit":     {"kind": "saved_outfit", "id": otherOutfit},
		"an unknown outfit":                {"kind": "saved_outfit", "id": "yoq"},
		"another user's colour profile":    {"kind": "color_profile", "id": otherProfile, "analyzedAt": analyzed},
		"a colour profile of nobody known": {"kind": "color_profile", "id": "yoq", "analyzedAt": analyzed},
		"an answer's id as another kind":   {"kind": "saved_outfit", "id": ids[1]},
	} {
		body["reason"] = "offensive"
		got := w.do(reportCall(w.m, body))
		if got.status != http.StatusNotFound || got.body["code"] != "NOT_FOUND" || got.body["error"] != msgNothingToReport {
			t.Errorf("%s: %d %s, want 404 NOT_FOUND %q", name, got.status, got.raw, msgNothingToReport)
		}
	}
	if n := w.reports(); n != 0 {
		t.Errorf("%d reports stored", n)
	}
	// A choice a moment younger than a day can still be reported.
	w.created("outfit_choice", w.choice(w.user, "done", "Deyarli kecha.", outfitT0.Add(-24*time.Hour+time.Millisecond)), "wrong", nil)
}

func TestASavedOutfitSharesTheReportOfTheAnswerOrChoiceItCameFrom(t *testing.T) {
	t.Parallel()
	w := newReportWorld(t, apiOptions{})
	ids := w.chat(outfitT0.Add(-time.Hour), "user:Ishga nima kiyay?", "assistant:Oq futbolka, ko‘k jinsi va oq krossovka.",
		"user:Dam olishga-chi?", "assistant:Yana o‘sha: oq futbolka, jinsi, krossovka.")
	conversation := w.conversationOf(ids[0])

	// Saved from an answer, the outfit reported first: the answer shares it.
	saved := w.do(answerOutfitCall(w.m, ids[1]))
	w.is(saved, http.StatusCreated, "")
	outfit := saved.text("outfit", "id")
	if by, reported := w.outfitMarks(outfit); !by || reported {
		t.Errorf("saved from an answer: explanationByStylist %v, reported %v", by, reported)
	}
	report := w.created("saved_outfit", outfit, "wrong", nil)
	content, _ := w.copyOf(report)
	sameJSON(t, "the outfit's copy", content, map[string]any{
		"kind": "saved_outfit", "explanation": "Oq futbolka, ko‘k jinsi va oq krossovka.", "name": nil, "source": "stylist_answer",
		"question": "Ishga nima kiyay?",
	})
	if _, reported := w.outfitMarks(outfit); !reported {
		t.Error("the reported outfit's page does not say so")
	}
	if got := w.reportedInConversation(conversation); fmt.Sprint(got) != "[false true false false]" {
		t.Errorf("the conversation after the outfit's report: %v", got)
	}
	shared := w.report("stylist_answer", ids[1], "offensive", nil)
	w.is(shared, http.StatusOK, "")
	if shared.text("report", "id") != report || shared.text("report", "kind") != "saved_outfit" || shared.text("report", "reason") != "wrong" {
		t.Errorf("the answer after its outfit's report: %s", shared.raw)
	}

	// The answer reported first: its outfit, saved later, shares it.
	answerReport := w.created("stylist_answer", ids[3], "offensive", nil)
	later := w.do(answerOutfitCall(w.m, ids[3]))
	w.is(later, http.StatusCreated, "")
	if by, reported := w.outfitMarks(later.text("outfit", "id")); !by || !reported {
		t.Errorf("an outfit of a reported answer: explanationByStylist %v, reported %v", by, reported)
	}
	if got := w.report("saved_outfit", later.text("outfit", "id"), "other", nil); got.status != http.StatusOK || got.text("report", "id") != answerReport {
		t.Errorf("the outfit of a reported answer: %d %s", got.status, got.raw)
	}

	// Two outfits saved from one choice share one report with the choice.
	text := "Stilist tanlovi: kulrang sviter va bej shim."
	pick := w.choice(w.user, "done", text, outfitT0.Add(-time.Hour))
	one := w.save(w.m, map[string]any{"items": casualPieces, "explanation": text, "pickId": pick, "name": "Birinchi", "isSaved": true})
	two := w.save(w.m, map[string]any{"items": casualPieces, "explanation": text, "pickId": pick, "isSaved": true})
	choiceReport := w.created("saved_outfit", one, "dangerous", nil)
	content, _ = w.copyOf(choiceReport)
	sameJSON(t, "a choice outfit's copy", content, map[string]any{
		"kind": "saved_outfit", "explanation": text, "name": "Birinchi", "source": "outfit_choice", "question": nil,
	})
	for name, got := range map[string]answer{
		"the second outfit": w.report("saved_outfit", two, "other", nil),
		"the choice":        w.report("outfit_choice", pick, "other", nil),
	} {
		if got.status != http.StatusOK || got.text("report", "id") != choiceReport {
			t.Errorf("%s: %d %s", name, got.status, got.raw)
		}
	}
	if _, reported := w.outfitMarks(two); !reported {
		t.Error("the second outfit of a reported choice does not say so")
	}
	if n := w.reports(); n != 3 {
		t.Errorf("%d reports, want 3", n)
	}

	// The copy outlives the outfit.
	w.is(w.do(outfitCall(w.m, http.MethodDelete, one, nil)), http.StatusOK, "")
	if again, _ := w.copyOf(choiceReport); !jsonEqual(again, content) {
		t.Errorf("after the outfit's deletion: %v", again)
	}
}

// An outfit saved from an answer keeps the stylist's text when the
// conversation is gone; its report has the text and no question.
func TestASavedOutfitIsReportedWithoutItsQuestionOnceTheConversationIsGone(t *testing.T) {
	t.Parallel()
	w := newReportWorld(t, apiOptions{})
	ids := w.chat(outfitT0.Add(-time.Hour), "user:Ishga nima kiyay?", "assistant:Oq futbolka va ko‘k jinsi.")
	saved := w.do(answerOutfitCall(w.m, ids[1]))
	w.is(saved, http.StatusCreated, "")
	outfit := saved.text("outfit", "id")
	w.exec(`DELETE FROM "AiConversation" WHERE id = $1`, w.conversationOf(ids[0]))
	if n := query[int](w.api, `SELECT count(*)::int FROM "AiMessage" WHERE id = ANY($1)`, ids); n != 0 {
		t.Fatalf("%d messages left after the conversation's deletion", n)
	}
	report := w.created("saved_outfit", outfit, "wrong", nil)
	content, _ := w.copyOf(report)
	sameJSON(t, "the copy", content, map[string]any{
		"kind": "saved_outfit", "explanation": "Oq futbolka va ko‘k jinsi.", "name": nil, "source": "stylist_answer", "question": nil,
	})
}

func TestOnlyTheStylistsOwnTextMarksASavedOutfit(t *testing.T) {
	t.Parallel()
	w := newReportWorld(t, apiOptions{})
	ids := w.chat(outfitT0.Add(-time.Hour), "user:Nima kiyay?", "assistant:Oq futbolka va jinsi.")
	mark := func(outfit string) string {
		return query[string](w.api, `SELECT coalesce("stylistSource", '-') || ':' || coalesce("stylistSourceId", '-') FROM "Outfit" WHERE id = $1`, outfit)
	}

	// "Obraz sifatida saqlash" marks the outfit; saving again keeps it.
	first := w.do(answerOutfitCall(w.m, ids[1]))
	w.is(first, http.StatusCreated, "")
	outfit := first.text("outfit", "id")
	if got := mark(outfit); got != "stylist_answer:"+ids[1] {
		t.Errorf("saved from an answer: %s", got)
	}
	w.is(w.do(outfitCall(w.m, http.MethodPatch, outfit, map[string]any{"isSaved": false})), http.StatusOK, "")
	w.is(w.do(answerOutfitCall(w.m, ids[1])), http.StatusOK, "")
	if got := mark(outfit); got != "stylist_answer:"+ids[1] {
		t.Errorf("saved again: %s", got)
	}

	text := "Stilist tanlovi matni."
	done := w.choice(w.user, "done", text, outfitT0.Add(-time.Hour))
	other := w.insertUser("boshqa@misol.uz", outfitT0)
	for name, c := range map[string]struct {
		pickID      any
		explanation any
		marked      bool
	}{
		"the choice's exact text":         {done, text, true},
		"another text":                    {done, "Engine matni.", false},
		"the text with a space more":      {done, text + " ", false},
		"no explanation":                  {done, nil, false},
		"an unknown choice":               {"yoq", text, false},
		"a pending choice":                {w.choice(w.user, "pending", nil, outfitT0.Add(-time.Minute)), text, false},
		"a choice done without a text":    {w.choice(w.user, "done", nil, outfitT0.Add(-time.Minute)), text, false},
		"a choice a day old":              {w.choice(w.user, "done", text, outfitT0.Add(-24*time.Hour)), text, false},
		"another user's choice":           {w.choice(other, "done", text, outfitT0.Add(-time.Minute)), text, false},
		"no pickId":                       {"absent", text, false},
		"a null pickId":                   {nil, text, false},
		"the pickId spaced, exact text":   {"  " + done + "  ", text, true},
		"an explanation only, no choice":  {"absent", nil, false},
		"a choice's text, another choice": {w.choice(w.user, "done", "Boshqa tanlov.", outfitT0.Add(-time.Minute)), text, false},
	} {
		body := map[string]any{"items": casualPieces, "isSaved": true, "pickId": c.pickID}
		if c.pickID == "absent" {
			delete(body, "pickId")
		}
		if c.explanation != nil {
			body["explanation"] = c.explanation
		}
		got := w.do(outfitsCall(w.m, http.MethodPost, "", body))
		if got.status != http.StatusCreated {
			t.Errorf("%s: %d %s", name, got.status, got.raw)
			continue
		}
		id := got.text("outfit", "id")
		want := "-:-"
		if c.marked {
			want = "outfit_choice:" + done
		}
		if m := mark(id); m != want {
			t.Errorf("%s: marked %s, want %s", name, m, want)
		}
		if by, reported := w.outfitMarks(id); by != c.marked || reported {
			t.Errorf("%s: explanationByStylist %v, reported %v", name, by, reported)
		}
	}

	for name, pickID := range map[string]any{"empty": "", "spaces": "   ", "65 characters": strings.Repeat("p", 65), "a number": 7, "with a NUL": "pick\x00-1"} {
		got := w.do(outfitsCall(w.m, http.MethodPost, "", map[string]any{"items": casualPieces, "pickId": pickID}))
		w.is(got, http.StatusBadRequest, "VALIDATION_ERROR")
		if paths := detailPaths(got); fmt.Sprint(paths) != "[pickId]" {
			t.Errorf("a pickId %s: details %v", name, paths)
		}
	}
}

func TestAColourProfileIsReportedByItsAnalysis(t *testing.T) {
	t.Parallel()
	g := golden.LoadColor(t)
	w := newReportWorld(t, apiOptions{colorProfile: true})
	analyzed := w.do(analyzeCall(t, w.m, filePart("selfie.png", "image/png", selfiePNG(t, g, "largest"))))
	w.is(analyzed, http.StatusOK, "")
	profile := object(t, analyzed.body, "colorProfile")
	if profile["reported"] != false {
		t.Errorf("a new analysis: reported %v", profile["reported"])
	}
	current := func() map[string]any {
		got := w.do(call{method: http.MethodGet, path: profilePath, mobile: true, bearer: w.m.accessToken})
		w.is(got, http.StatusOK, "")
		return object(t, got.body, "colorProfile")
	}
	id, at := profile["id"].(string), profile["analyzedAt"].(string)
	if at != isoMs(outfitT0) {
		t.Fatalf("analysed at %s, want %s", at, isoMs(outfitT0))
	}

	// Another id with the current analysis's time is not the profile.
	wantError(t, w.report("color_profile", "yoq", "wrong", map[string]any{"analyzedAt": at}), http.StatusNotFound, "NOT_FOUND", msgNothingToReport)
	if n := w.reports(); n != 0 {
		t.Fatalf("%d reports after a wrong id", n)
	}

	report := w.created("color_profile", id, "wrong", map[string]any{"analyzedAt": at})
	content, _ := w.copyOf(report)
	want := map[string]any{"kind": "color_profile", "analyzedAt": at}
	for k, v := range wantProfile(t, g, "largest") {
		switch k {
		case "undertoneConfidence", "secondaryConfidence":
		default:
			want[k] = v
		}
	}
	sameJSON(t, "the copy", content, want)
	if current()["reported"] != true {
		t.Error("the reported analysis does not say so")
	}

	// The same instant written with another offset is the same analysis.
	sameInstant := outfitT0.In(time.FixedZone("UTC+5", 5*60*60)).Format("2006-01-02T15:04:05.000-07:00")
	if got := w.report("color_profile", id, "other", map[string]any{"analyzedAt": sameInstant}); got.status != http.StatusOK || got.text("report", "id") != report {
		t.Errorf("the same analysis at %s: %d %s", sameInstant, got.status, got.raw)
	}

	// Analysed again: the profile keeps its id; the new result is not
	// reported, the old one can no longer be.
	dbtest.SetClock(t, w.pool, outfitT0.Add(time.Minute))
	again := w.do(analyzeCall(t, w.m, filePart("selfie.png", "image/png", selfiePNG(t, g, "largest"))))
	w.is(again, http.StatusOK, "")
	renewed := object(t, again.body, "colorProfile")
	if renewed["id"] != id || renewed["reported"] != false || current()["reported"] != false {
		t.Errorf("analysed again: %v; current reported %v", renewed, current()["reported"])
	}
	wantError(t, w.report("color_profile", id, "wrong", map[string]any{"analyzedAt": at}), http.StatusNotFound, "NOT_FOUND", msgNothingToReport)
	second := w.created("color_profile", id, "wrong", map[string]any{"analyzedAt": renewed["analyzedAt"]})
	if second == report || current()["reported"] != true {
		t.Errorf("the new analysis's report %s (the first %s)", second, report)
	}

	// Deleted: the copies stay; nothing to report.
	w.is(w.do(call{method: http.MethodDelete, path: profilePath, mobile: true, bearer: w.m.accessToken}), http.StatusOK, "")
	if after, _ := w.copyOf(report); !jsonEqual(after, content) {
		t.Errorf("after the deletion: %v", after)
	}
	wantError(t, w.report("color_profile", id, "wrong", map[string]any{"analyzedAt": renewed["analyzedAt"]}), http.StatusNotFound, "NOT_FOUND", msgNothingToReport)

	// Switched off, a colour profile is not reported: it is not shown.
	w.is(w.putSettings(w.signedInAdmin(), "features", featureSwitches(true, false, true, true)), http.StatusOK, "")
	w.is(w.report("color_profile", id, "wrong", map[string]any{"analyzedAt": renewed["analyzedAt"]}), http.StatusServiceUnavailable, "FEATURE_DISABLED")
}

func TestAReportBodyIsChecked(t *testing.T) {
	t.Parallel()
	w := newReportWorld(t, apiOptions{})
	ids := w.chat(outfitT0.Add(-time.Hour), "user:Nima kiyay?", "assistant:Oq futbolka.", "assistant:Ko‘k jinsi.", "assistant:Krossovka.", "assistant:Sumka.", "assistant:Palto.")
	answer := ids[1]
	for name, c := range map[string]struct {
		body any
		path string
	}{
		"no kind":                        {map[string]any{"id": answer, "reason": "wrong"}, "kind"},
		"an unknown kind":                {map[string]any{"kind": "engine_text", "id": answer, "reason": "wrong"}, "kind"},
		"no reason":                      {map[string]any{"kind": "stylist_answer", "id": answer}, "reason"},
		"an unknown reason":              {map[string]any{"kind": "stylist_answer", "id": answer, "reason": "spam"}, "reason"},
		"no id":                          {map[string]any{"kind": "stylist_answer", "reason": "wrong"}, "id"},
		"an empty id":                    {map[string]any{"kind": "stylist_answer", "id": "  ", "reason": "wrong"}, "id"},
		"an id of 65 characters":         {map[string]any{"kind": "stylist_answer", "id": strings.Repeat("i", 65), "reason": "wrong"}, "id"},
		"an id that is no text":          {map[string]any{"kind": "stylist_answer", "id": 5, "reason": "wrong"}, "id"},
		"an id with a NUL":               {map[string]any{"kind": "stylist_answer", "id": answer + "\x00", "reason": "wrong"}, "id"},
		"a colour profile with no time":  {map[string]any{"kind": "color_profile", "id": "cp", "reason": "wrong"}, "analyzedAt"},
		"a colour profile, a null time":  {map[string]any{"kind": "color_profile", "id": "cp", "reason": "wrong", "analyzedAt": nil}, "analyzedAt"},
		"a time that is no date":         {map[string]any{"kind": "color_profile", "id": "cp", "reason": "wrong", "analyzedAt": "kecha"}, "analyzedAt"},
		"a time with no offset":          {map[string]any{"kind": "color_profile", "id": "cp", "reason": "wrong", "analyzedAt": "2026-11-27T09:00:00"}, "analyzedAt"},
		"a time for an answer":           {map[string]any{"kind": "stylist_answer", "id": answer, "reason": "wrong", "analyzedAt": isoMs(outfitT0)}, "analyzedAt"},
		"a note of 501 characters":       {map[string]any{"kind": "stylist_answer", "id": answer, "reason": "wrong", "note": strings.Repeat("a", 501)}, "note"},
		"a note of 251 emoji":            {map[string]any{"kind": "stylist_answer", "id": answer, "reason": "wrong", "note": strings.Repeat("😀", 251)}, "note"},
		"a note with a NUL":              {map[string]any{"kind": "stylist_answer", "id": answer, "reason": "wrong", "note": "bir\x00ikki"}, "note"},
		"a note with a tab inside":       {map[string]any{"kind": "stylist_answer", "id": answer, "reason": "wrong", "note": "bir\tikki"}, "note"},
		"a note with a carriage return":  {map[string]any{"kind": "stylist_answer", "id": answer, "reason": "wrong", "note": "bir\rikki"}, "note"},
		"a note with a C1 control":       {map[string]any{"kind": "stylist_answer", "id": answer, "reason": "wrong", "note": "bir\u0085ikki"}, "note"},
		"a note that is no text":         {map[string]any{"kind": "stylist_answer", "id": answer, "reason": "wrong", "note": 5}, "note"},
		"a body that is no object":       {[]any{"stylist_answer"}, ""},
		"an answer of the wrong type id": {map[string]any{"kind": "stylist_answer", "id": []any{"x"}, "reason": "wrong"}, "id"},
	} {
		got := w.do(reportCall(w.m, c.body))
		if got.status != http.StatusBadRequest || got.body["code"] != "VALIDATION_ERROR" {
			t.Errorf("%s: %d %s, want 400 VALIDATION_ERROR", name, got.status, got.raw)
			continue
		}
		if paths := detailPaths(got); len(paths) != 1 || paths[0] != c.path {
			t.Errorf("%s: details %v, want [%s]", name, paths, c.path)
		}
	}
	for _, note := range []string{"bir\x00ikki", "bir\tikki"} {
		got := w.report("stylist_answer", answer, "wrong", map[string]any{"note": note})
		if got.body["error"] != msgNoteCharacter {
			t.Errorf("note %q: %s", note, got.raw)
		}
	}
	got := w.do(reportCall(w.m, "{not json"))
	w.is(got, http.StatusBadRequest, "BAD_REQUEST")
	if n := w.reports(); n != 0 {
		t.Fatalf("%d reports stored by refused bodies", n)
	}

	// What is taken: a note of only spaces is none; a line break is kept; a
	// note of exactly 500 units; a null time on another kind.
	for i, c := range []struct {
		more map[string]any
		want any
	}{
		{map[string]any{"note": "   \n  "}, nil},
		{map[string]any{"note": nil, "analyzedAt": nil}, nil},
		{map[string]any{"note": "  Birinchi qator\nIkkinchi qator  "}, "Birinchi qator\nIkkinchi qator"},
		{map[string]any{"note": strings.Repeat("😀", 250)}, strings.Repeat("😀", 250)},
		{map[string]any{"note": strings.Repeat("o‘", 250)}, strings.Repeat("o‘", 250)},
	} {
		id := w.created("stylist_answer", ids[i+1], "other", c.more)
		_, note := w.copyOf(id)
		switch {
		case c.want == nil && note != nil:
			t.Errorf("note %q stored as %q, want none", c.more["note"], *note)
		case c.want != nil && (note == nil || *note != c.want):
			t.Errorf("note %q stored as %v, want %q", c.more["note"], note, c.want)
		}
	}
}

func TestNewReportsAreLimitedAnHourAndATashkentDay(t *testing.T) {
	t.Parallel()
	w := newReportWorld(t, apiOptions{})
	var messages []string
	for i := range 24 {
		messages = append(messages, fmt.Sprintf("assistant:Javob %d.", i))
	}
	answers := w.chat(outfitT0.Add(-2*time.Hour), messages...)
	at := func(d time.Duration) { dbtest.SetClock(t, w.pool, outfitT0.Add(d)) }
	limited := func(got answer, wait time.Duration) {
		t.Helper()
		w.is(got, http.StatusTooManyRequests, "RATE_LIMITED")
		if got.header.Get("Retry-After") != fmt.Sprint(int(wait.Seconds())) {
			t.Errorf("Retry-After %q, want %d", got.header.Get("Retry-After"), int(wait.Seconds()))
		}
	}

	// outfitT0 is 14:00 in Tashkent. Ten new reports in an hour.
	for i := range 10 {
		at(time.Duration(i) * time.Minute)
		w.created("stylist_answer", answers[i], "wrong", nil)
	}
	at(10 * time.Minute)
	limited(w.report("stylist_answer", answers[10], "wrong", nil), 50*time.Minute)
	// A repeat and a refusal are answered as before, and not counted.
	w.is(w.report("stylist_answer", answers[0], "wrong", nil), http.StatusOK, "")
	wantError(t, w.report("stylist_answer", "yoq", "wrong", nil), http.StatusNotFound, "NOT_FOUND", msgNothingToReport)
	// The first report leaves the hour at 15:00.
	at(time.Hour - time.Millisecond)
	limited(w.report("stylist_answer", answers[10], "wrong", nil), time.Second)
	at(time.Hour)
	w.created("stylist_answer", answers[10], "wrong", nil)

	// Twenty in the day: nine more, an hour later.
	for i := range 9 {
		at(2*time.Hour + time.Duration(i)*time.Minute)
		w.created("stylist_answer", answers[11+i], "wrong", nil)
	}
	at(2*time.Hour + 9*time.Minute)
	limited(w.report("stylist_answer", answers[20], "wrong", nil), 10*time.Hour-(2*time.Hour+9*time.Minute))
	if n := w.reports(); n != 20 {
		t.Errorf("%d reports, want 20", n)
	}
	// A new Tashkent day at 19:00 UTC.
	at(10*time.Hour - time.Second)
	limited(w.report("stylist_answer", answers[20], "wrong", nil), time.Second)
	at(10 * time.Hour)
	w.created("stylist_answer", answers[20], "wrong", nil)
}

func TestReportsOfOneUserAtTheSameTimeAreCountedOnce(t *testing.T) {
	t.Parallel()
	w := newReportWorld(t, apiOptions{})
	var messages []string
	for i := range 12 {
		messages = append(messages, fmt.Sprintf("assistant:Javob %d.", i))
	}
	answers := w.chat(outfitT0.Add(-time.Hour), messages...)
	parallel := func(bodies ...map[string]any) []answer {
		out := make([]answer, len(bodies))
		var wg sync.WaitGroup
		for i, body := range bodies {
			wg.Go(func() { out[i] = w.do(reportCall(w.m, body)) })
		}
		wg.Wait()
		return out
	}

	// Eight reports of one answer at once: one report.
	same := make([]map[string]any, 8)
	for i := range same {
		same[i] = map[string]any{"kind": "stylist_answer", "id": answers[0], "reason": "wrong"}
	}
	created, ids := 0, map[string]bool{}
	for _, got := range parallel(same...) {
		if got.status == http.StatusCreated {
			created++
		} else if got.status != http.StatusOK {
			t.Errorf("a report at the same time: %d %s", got.status, got.raw)
		}
		ids[got.text("report", "id")] = true
	}
	if created != 1 || len(ids) != 1 || w.reports() != 1 {
		t.Errorf("%d created, ids %v, %d stored", created, ids, w.reports())
	}

	// Eight more fill nine of the hour's ten; two new ones at once: one is
	// stored, the other refused.
	for i := 1; i <= 8; i++ {
		w.created("stylist_answer", answers[i], "wrong", nil)
	}
	statuses := map[int]int{}
	for _, got := range parallel(map[string]any{"kind": "stylist_answer", "id": answers[9], "reason": "wrong"},
		map[string]any{"kind": "stylist_answer", "id": answers[10], "reason": "wrong"}) {
		statuses[got.status]++
	}
	if statuses[http.StatusCreated] != 1 || statuses[http.StatusTooManyRequests] != 1 || w.reports() != 10 {
		t.Errorf("two new reports past nine: %v, %d stored", statuses, w.reports())
	}
}

func TestAReportNeedsNoAI(t *testing.T) {
	t.Parallel()
	w := newReportWorld(t, apiOptions{})
	ids := w.chat(outfitT0.Add(-time.Hour), "user:Nima kiyay?", "assistant:Oq futbolka.")
	pick := w.choice(w.user, "done", "Tanlov.", outfitT0.Add(-time.Hour))
	w.exec(`INSERT INTO "AppSetting" (key, value) VALUES ($1, 'false'), ($2, 'false')`, appsettings.KeyFeatureStylist, appsettings.KeyFeatureOutfitAI)
	w.policy.Refresh(context.Background())
	if w.policy.StylistAllowed(context.Background()) || w.policy.OutfitAIAllowed(context.Background()) {
		t.Fatal("the switches are not off")
	}
	w.created("stylist_answer", ids[1], "offensive", nil)
	w.created("outfit_choice", pick, "offensive", nil)
}

func TestReportsGoWithTheirAccount(t *testing.T) {
	t.Parallel()
	w := newReportWorld(t, apiOptions{})
	ids := w.chat(outfitT0.Add(-time.Hour), "user:Nima kiyay?", "assistant:Oq futbolka.")
	w.created("stylist_answer", ids[1], "offensive", map[string]any{"note": "Izoh"})
	w.is(w.do(deleteAccount(w.m)), http.StatusOK, "")
	if n := w.reports(); n != 0 {
		t.Errorf("%d reports left after the account went", n)
	}
}

func TestNoReportedTextOrNoteReachesTheLog(t *testing.T) {
	t.Parallel()
	w := newReportWorld(t, apiOptions{})
	ids := w.chat(outfitT0.Add(-time.Hour), "user:maxfiy-savol-matni", "assistant:maxfiy-javob-matni")
	pick := w.choice(w.user, "done", "maxfiy-tanlov-matni", outfitT0.Add(-time.Hour))
	answerReport := w.created("stylist_answer", ids[1], "offensive", map[string]any{"note": "maxfiy-izoh-matni"})
	w.created("outfit_choice", pick, "dangerous", map[string]any{"note": "maxfiy-izoh-ikki"})
	w.report("stylist_answer", ids[1], "wrong", map[string]any{"note": "maxfiy-izoh-takror"})
	w.report("stylist_answer", ids[0], "wrong", map[string]any{"note": "maxfiy-izoh-rad"})
	w.report("stylist_answer", ids[1], "wrong", map[string]any{"note": "maxfiy-izoh\x00belgi"})
	logs := w.logs()
	for _, secret := range []string{"maxfiy-savol-matni", "maxfiy-javob-matni", "maxfiy-tanlov-matni", "maxfiy-izoh"} {
		if strings.Contains(logs, secret) {
			t.Errorf("the log holds %q:\n%s", secret, logs)
		}
	}
	if !strings.Contains(logs, answerReport) {
		t.Errorf("the log does not name the report %s:\n%s", answerReport, logs)
	}
}
