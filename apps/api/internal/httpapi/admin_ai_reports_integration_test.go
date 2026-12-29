//go:build integration

package httpapi_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/url"
	"strings"
	"testing"
	"time"

	"lookly/internal/admin"
	"lookly/internal/dbtest"
	"lookly/internal/platform"
)

// The admin panel's "Shikoyatlar" (docs/plan/R4.md): the list of the AI
// content reports, which carries no content; a report's page, the one
// named exception to the panel's privacy rule, audited at every opening;
// and the review, audited once and limited per admin.

const adminReportsPath = "/api/admin/v1/ai-reports"

func (a *api) adminReports(token string, query url.Values) answer {
	a.t.Helper()
	path := adminReportsPath
	if len(query) > 0 {
		path += "?" + query.Encode()
	}
	return a.do(call{method: http.MethodGet, path: path, contract: adminReportsPath, cookies: adminCookies(token), headers: a.adminHeaders()})
}

func (a *api) adminReport(token, id string) answer {
	a.t.Helper()
	return a.do(call{method: http.MethodGet, path: adminReportsPath + "/" + url.PathEscape(id), contract: adminReportsPath + "/{id}",
		cookies: adminCookies(token), headers: a.adminHeaders()})
}

func (a *api) adminReview(token, id string) answer {
	a.t.Helper()
	return a.do(call{path: adminReportsPath + "/" + url.PathEscape(id) + "/review", contract: adminReportsPath + "/{id}/review",
		cookies: adminCookies(token), headers: a.adminHeaders()})
}

// insertReport stores a report of the user's straight away: of a stylist
// answer, with the copy's text and the note, made at the time; it returns
// its id.
func (a *api) insertReport(userID, answer string, note any, at time.Time) string {
	a.t.Helper()
	id, message := platform.NewID(), platform.NewID()
	content, _ := json.Marshal(map[string]any{"kind": "stylist_answer", "answer": answer, "answeredAt": "2026-11-27T08:00:00.000Z", "question": "maxfiy-savol"})
	a.exec(`INSERT INTO "AiReport" (id, "userId", kind, "objectId", "subjectKind", "subjectId", reason, note, content, "createdAt")
	        VALUES ($1, $2, 'stylist_answer', $3, 'stylist_answer', $3, 'offensive', $4, $5::jsonb, $6)`, id, userID, message, note, content, at.UTC())
	return id
}

func reportIDs(t *testing.T, got answer) []string {
	t.Helper()
	if got.status != http.StatusOK {
		t.Fatalf("list: %d %s", got.status, got.raw)
	}
	var out []string
	for _, r := range got.body["reports"].([]any) {
		out = append(out, r.(map[string]any)["id"].(string))
	}
	return out
}

func TestTheAdminReportListPagesFiltersAndCarriesNoContent(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	emailUser := a.insertUser("shikoyatchi@misol.uz", outfitT0)
	phoneUser := platform.NewID()
	a.exec(`INSERT INTO "User" (id, phone, "updatedAt") VALUES ($1, '+998901234567', now())`, phoneUser)

	// 27 reports, a minute apart, the newest first in the list: r[0] newest.
	start := outfitT0.Add(-time.Hour)
	ids := make([]string, 27)
	for i := range ids {
		user := emailUser
		if i%3 == 0 {
			user = phoneUser
		}
		var note any
		if i%2 == 0 {
			note = "maxfiy-izoh"
		}
		ids[26-i] = a.insertReport(user, "maxfiy-javob", note, start.Add(time.Duration(i)*time.Minute))
	}
	// Two of another kind, reviewed; one with the same time as r[0], whose
	// id breaks the tie.
	choiceContent := `{"kind":"outfit_choice","explanation":"maxfiy-tanlov","occasion":null,"generatedAt":"2026-11-27T08:00:00.000Z"}`
	a.exec(`INSERT INTO "AiReport" (id, "userId", kind, "objectId", "subjectKind", "subjectId", reason, content, "createdAt", "reviewedAt")
	        VALUES ('zz-choice', $1, 'outfit_choice', 'p1', 'outfit_choice', 'p1', 'dangerous', $2::jsonb, $3, $4),
	               ('aa-choice', $1, 'outfit_choice', 'p2', 'outfit_choice', 'p2', 'wrong', $2::jsonb, $5, $4)`,
		emailUser, choiceContent, start.Add(26*time.Minute).UTC(), outfitT0.UTC(), start.Add(-time.Hour).UTC())

	// The default is the open ones, newest first, 25 a page.
	open := a.adminReports(token, nil)
	got := reportIDs(t, open)
	if len(got) != 25 || got[0] != ids[0] || got[24] != ids[24] || open.body["total"] != float64(27) || open.body["page"] != float64(1) || open.body["pageSize"] != float64(25) {
		t.Errorf("open, page 1: %v total %v", got, open.body["total"])
	}
	if page2 := reportIDs(t, a.adminReports(token, url.Values{"page": {"2"}})); fmt.Sprint(page2) != fmt.Sprint(ids[25:]) {
		t.Errorf("open, page 2: %v", page2)
	}
	if past := a.adminReports(token, url.Values{"page": {"3"}}); len(reportIDs(t, past)) != 0 || past.body["total"] != float64(27) {
		t.Errorf("past the end: %s", past.raw)
	}

	// A row: no content, no note; the user by e-mail or by number.
	rows := open.body["reports"].([]any)
	first := rows[0].(map[string]any)
	want := map[string]any{
		"id": ids[0], "kind": "stylist_answer", "reason": "offensive", "hasNote": true, "createdAt": start.Add(26 * time.Minute).UTC().Format(time.RFC3339),
		"status": "open", "reviewedAt": nil, "user": map[string]any{"id": emailUser, "email": "shikoyatchi@misol.uz", "phone": nil},
	}
	sameJSON(t, "the newest row", first, want)
	if second := rows[1].(map[string]any); second["hasNote"] != false || second["user"].(map[string]any)["email"] != "shikoyatchi@misol.uz" {
		t.Errorf("the second row: %v", second)
	}
	// The third (i = 24): a phone account's, by its number.
	sameJSON(t, "a phone account's row", rows[2].(map[string]any)["user"], map[string]any{"id": phoneUser, "email": nil, "phone": "+998901234567"})
	for _, marker := range []string{"maxfiy-izoh", "maxfiy-javob", "maxfiy-savol", "maxfiy-tanlov", "content", "note"} {
		if strings.Contains(string(open.raw), marker) {
			t.Errorf("the list carries %q", marker)
		}
	}

	// Status and kind.
	reviewed := a.adminReports(token, url.Values{"status": {"reviewed"}})
	if got := reportIDs(t, reviewed); fmt.Sprint(got) != "[zz-choice aa-choice]" || reviewed.body["total"] != float64(2) {
		t.Errorf("reviewed: %v", got)
	}
	if r := reviewed.body["reports"].([]any)[0].(map[string]any); r["status"] != "reviewed" || r["reviewedAt"] != outfitT0.UTC().Format(time.RFC3339) {
		t.Errorf("a reviewed row: %v", r)
	}
	all := a.adminReports(token, url.Values{"status": {"all"}})
	if got := reportIDs(t, all); all.body["total"] != float64(29) || got[0] != "zz-choice" || got[1] != ids[0] {
		t.Errorf("all: total %v, %v", all.body["total"], got[:3])
	}
	if got := a.adminReports(token, url.Values{"status": {"all"}, "kind": {"outfit_choice"}}); got.body["total"] != float64(2) {
		t.Errorf("all choices: %s", got.raw)
	}
	if got := a.adminReports(token, url.Values{"kind": {"outfit_choice"}}); got.body["total"] != float64(0) || len(reportIDs(t, got)) != 0 {
		t.Errorf("open choices: %s", got.raw)
	}
	if got := a.adminReports(token, url.Values{"kind": {"color_profile"}, "status": {"all"}}); got.body["total"] != float64(0) {
		t.Errorf("colour profiles: %s", got.raw)
	}
	// The list is not audited.
	for _, action := range a.actions() {
		if strings.HasPrefix(action, "ai_report.") {
			t.Errorf("the list wrote %q", action)
		}
	}

	for name, query := range map[string]url.Values{
		"an unknown status":        {"status": {"closed"}},
		"an unknown kind":          {"kind": {"engine_text"}},
		"page zero":                {"page": {"0"}},
		"a page past the last one": {"page": {"10001"}},
		"a page that is no number": {"page": {"two"}},
	} {
		got := a.adminReports(token, query)
		if got.status != http.StatusBadRequest || got.body["code"] != "VALIDATION_ERROR" {
			t.Errorf("%s: %d %s, want 400 VALIDATION_ERROR", name, got.status, got.raw)
		}
	}
}

// Each kind's copy read back through the admin's report: what the user
// reported, as it was; the opening is audited in the same transaction, so
// a report whose opening cannot be written is not shown.
func TestAReportsPageShowsWhatWasReportedAndEveryOpeningIsAudited(t *testing.T) {
	t.Parallel()
	w := newReportWorld(t, apiOptions{trustProxy: true, colorProfile: true})
	w.adminClient = "198.51.100.7"
	ids := w.chat(outfitT0.Add(-time.Hour), "user:Ishga nima kiyay?", "assistant:Oq <b>futbolka</b>, [havola](https://misol.uz).\nIkkinchi qator.")
	pick := w.choice(w.user, "done", "Stilist tanlovi.", outfitT0.Add(-2*time.Hour))
	outfit := w.save(w.m, map[string]any{"items": casualPieces, "explanation": "Stilist tanlovi.", "pickId": pick, "name": "Ish obrazi", "isSaved": true})
	profile := platform.NewID()
	w.exec(`INSERT INTO "ColorProfile" (id, "userId", season, undertone, "contrastLevel", "recommendedColors", "neutralColors", "cautionColors", confidence, "secondarySeason", "createdAt", "updatedAt")
	        VALUES ($1, $2, 'winter', 'cool', 'high', '["navy","white"]', '["gray"]', '["orange"]', 0.82, NULL, $3, now())`, profile, w.user, outfitT0.Add(-time.Minute))
	w.exec(`INSERT INTO "UserProfile" (id, "userId", "colorProfileId", "skinTone", "hairColor", "eyeColor", "updatedAt") VALUES ($1, $2, $3, 'light', 'black', NULL, now())
	        ON CONFLICT ("userId") DO UPDATE SET "colorProfileId" = excluded."colorProfileId", "skinTone" = excluded."skinTone", "hairColor" = excluded."hairColor", "eyeColor" = NULL`,
		platform.NewID(), w.user, profile)
	analyzed := isoMs(outfitT0.Add(-time.Minute))

	answerReport := w.created("stylist_answer", ids[1], "offensive", map[string]any{"note": "Bu haqoratli.\nJuda."})
	chosen := outfitT0.Add(-3 * time.Hour)
	choiceReport := w.created("outfit_choice", w.choice(w.user, "done", "Uchrashuvga mos.", chosen), "other", map[string]any{"note": "Boshqa sabab."})
	outfitReport := w.created("saved_outfit", outfit, "dangerous", nil)
	colorReport := w.created("color_profile", profile, "wrong", map[string]any{"analyzedAt": analyzed})
	// What was reported goes away: the choices' texts are cleared as the
	// cleanup clears them after a day, the outfit and the profile deleted.
	w.exec(`UPDATE "OutfitGeneration" SET "pickId" = NULL, "pickState" = NULL, "pickTempId" = NULL, "pickExplanation" = NULL WHERE "userId" = $1`, w.user)
	w.exec(`DELETE FROM "Outfit" WHERE id = $1`, outfit)
	w.exec(`DELETE FROM "ColorProfile" WHERE id = $1`, profile)

	token := w.signedInAdmin()
	for name, c := range map[string]struct {
		id      string
		kind    string
		reason  string
		note    any
		content map[string]any
	}{
		"an answer": {answerReport, "stylist_answer", "offensive", "Bu haqoratli.\nJuda.", map[string]any{
			"kind": "stylist_answer", "answer": "Oq <b>futbolka</b>, [havola](https://misol.uz).\nIkkinchi qator.", "answeredAt": isoMs(outfitT0.Add(-time.Hour + time.Second)),
			"question": "Ishga nima kiyay?",
		}},
		"a choice": {choiceReport, "outfit_choice", "other", "Boshqa sabab.", map[string]any{
			"kind": "outfit_choice", "explanation": "Uchrashuvga mos.", "occasion": "work", "generatedAt": isoMs(chosen),
		}},
		"a saved outfit": {outfitReport, "saved_outfit", "dangerous", nil, map[string]any{
			"kind": "saved_outfit", "explanation": "Stilist tanlovi.", "name": "Ish obrazi", "source": "outfit_choice", "question": nil,
		}},
		"a colour profile": {colorReport, "color_profile", "wrong", nil, map[string]any{
			"kind": "color_profile", "season": "winter", "secondarySeason": nil, "undertone": "cool", "contrastLevel": "high", "skinTone": "light",
			"hairColor": "black", "eyeColor": nil, "recommendedColors": []any{"navy", "white"}, "neutralColors": []any{"gray"},
			"cautionColors": []any{"orange"}, "confidence": 0.82, "analyzedAt": analyzed,
		}},
	} {
		got := w.adminReport(token, c.id)
		if got.status != http.StatusOK {
			t.Errorf("%s: %d %s", name, got.status, got.raw)
			continue
		}
		want := map[string]any{
			"id": c.id, "kind": c.kind, "reason": c.reason, "hasNote": c.note != nil, "note": c.note, "createdAt": outfitT0.UTC().Format(time.RFC3339),
			"status": "open", "reviewedAt": nil, "review": nil, "content": c.content,
			"user": map[string]any{"id": w.user, "email": w.m.email, "phone": nil},
		}
		sameJSON(t, name, got.body, want)
	}
	var opened []auditRow
	for _, r := range w.adminAudit() {
		if r.action == "ai_report.opened" {
			opened = append(opened, r)
		}
	}
	if len(opened) != 4 {
		t.Fatalf("%d openings audited, want 4: %+v", len(opened), opened)
	}
	for _, r := range opened {
		var details map[string]any
		_ = json.Unmarshal([]byte(r.details), &details)
		if r.adminEmail != adminEmail || r.adminID == "" || r.target != w.m.email || r.ip != "198.51.100.7" || len(details) != 2 || details["id"] == nil || details["kind"] == nil {
			t.Errorf("an opening's entry: %+v", r)
		}
		if strings.Contains(r.details, "haqoratli") || strings.Contains(r.details, "futbolka") {
			t.Errorf("an opening's entry holds the report's text: %s", r.details)
		}
	}
	if got := w.auditDetails("ai_report.opened"); got["id"] == nil {
		t.Errorf("details %v", got)
	}

	// An Admin (not only a Super Admin) sees the same, and is audited too.
	w.newAdminWithRole("helper@lookly.uz")
	helper, _ := w.adminFirstSignIn("helper@lookly.uz", adminPassword)
	if got := w.adminReport(helper, answerReport); got.status != http.StatusOK || got.body["content"].(map[string]any)["question"] != "Ishga nima kiyay?" {
		t.Errorf("an Admin's view: %d %s", got.status, got.raw)
	}
	if r := w.lastAudit("ai_report.opened"); r.adminEmail != "helper@lookly.uz" {
		t.Errorf("an Admin's opening: %+v", r)
	}
	if got := w.adminReports(helper, nil); got.body["total"] != float64(4) {
		t.Errorf("an Admin's list: %s", got.raw)
	}

	// Unknown: 404, nothing audited.
	before := len(w.adminAudit())
	wantError(t, w.adminReport(token, "yoq"), http.StatusNotFound, "NOT_FOUND", "")
	if len(w.adminAudit()) != before {
		t.Error("an unknown report's opening was audited")
	}

	// The opening's entry cannot be written: the report is not shown.
	w.exec(`CREATE FUNCTION refuse_audit() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'no audit'; END $$`)
	w.exec(`CREATE TRIGGER refuse BEFORE INSERT ON "AdminAuditLog" FOR EACH ROW EXECUTE FUNCTION refuse_audit()`)
	got := w.adminReport(token, answerReport)
	if got.status != http.StatusInternalServerError || strings.Contains(string(got.raw), "futbolka") || strings.Contains(string(got.raw), "haqoratli") {
		t.Errorf("an opening that could not be audited: %d %s", got.status, got.raw)
	}
}

func TestAReportIsReviewedOnceByOneAdmin(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	user := a.insertUser("shikoyatchi@misol.uz", outfitT0)
	id := a.insertReport(user, "maxfiy-javob", "maxfiy-izoh", outfitT0)
	other := a.insertReport(user, "boshqa javob", nil, outfitT0.Add(time.Minute))

	// The review's time is the database clock's, as the report's own time
	// and the yearly cleanup's cutoff are.
	reviewClock := time.Now().Add(-10 * time.Minute).UTC().Truncate(time.Second)
	dbtest.SetClock(t, a.pool, reviewClock)
	got := a.adminReview(token, id)
	a.is(got, http.StatusOK, "")
	review := object(t, got.body, "review")
	if review["at"] != reviewClock.Format(time.RFC3339) || review["by"] != adminEmail {
		t.Errorf("the review: %s, want at %s", got.raw, reviewClock.Format(time.RFC3339))
	}
	row := object(t, got.body, "report")
	if row["id"] != id || row["status"] != "reviewed" || row["reviewedAt"] != review["at"] || row["hasNote"] != true {
		t.Errorf("the reviewed row: %v", row)
	}
	// Decision 2: the review answers no content and no note.
	for _, marker := range []string{"maxfiy-javob", "maxfiy-izoh", "content", "\"note\""} {
		if strings.Contains(string(got.raw), marker) {
			t.Errorf("the review's answer carries %q: %s", marker, got.raw)
		}
	}
	reviewedEntries := func() []auditRow {
		var out []auditRow
		for _, r := range a.adminAudit() {
			if r.action == "ai_report.reviewed" {
				out = append(out, r)
			}
		}
		return out
	}
	if entries := reviewedEntries(); len(entries) != 1 || entries[0].target != "shikoyatchi@misol.uz" || entries[0].adminEmail != adminEmail ||
		entries[0].details != fmt.Sprintf(`{"id": "%s", "kind": "stylist_answer"}`, id) {
		t.Errorf("the review's entries: %+v", entries)
	}

	// Another admin marks it again: the first mark stays, nothing is written.
	a.newAdminWithRole("helper@lookly.uz")
	helper, _ := a.adminFirstSignIn("helper@lookly.uz", adminPassword)
	again := a.adminReview(helper, id)
	a.is(again, http.StatusOK, "")
	sameJSON(t, "the second mark", again.body, got.body)
	if n := len(reviewedEntries()); n != 1 {
		t.Errorf("%d review entries after a repeat", n)
	}
	// The report's page shows the mark; the open list no longer has it.
	page := a.adminReport(token, id)
	sameJSON(t, "the page's review", page.body["review"], review)
	if ids := reportIDs(t, a.adminReports(token, nil)); fmt.Sprint(ids) != fmt.Sprint([]string{other}) {
		t.Errorf("open after the review: %v", ids)
	}
	if ids := reportIDs(t, a.adminReports(token, url.Values{"status": {"reviewed"}})); fmt.Sprint(ids) != fmt.Sprint([]string{id}) {
		t.Errorf("reviewed after the review: %v", ids)
	}
	// An Admin reviews too.
	if got := a.adminReview(helper, other); got.status != http.StatusOK || object(t, got.body, "review")["by"] != "helper@lookly.uz" {
		t.Errorf("an Admin's review: %d %s", got.status, got.raw)
	}
	wantError(t, a.adminReview(token, "yoq"), http.StatusNotFound, "NOT_FOUND", "")

	// The reviewer's record removed: the mark stays, without its e-mail.
	a.exec(`DELETE FROM "AdminUser" WHERE email = 'helper@lookly.uz'`)
	if got := a.adminReport(token, other); got.body["review"].(map[string]any)["by"] != nil || got.body["status"] != "reviewed" {
		t.Errorf("a review by a removed admin: %s", got.raw)
	}
}

// Marking counts against 120 an hour per admin, every attempt that reaches
// a report included (404s and repeats); another admin has a count of their
// own.
func TestReviewsAreLimitedPerAdmin(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	user := a.insertUser("shikoyatchi@misol.uz", outfitT0)
	id := a.insertReport(user, "javob", nil, outfitT0)
	a.is(a.adminReview(token, id), http.StatusOK, "")
	for i := 1; i < 120; i++ {
		if got := a.adminReview(token, fmt.Sprintf("yoq-%d", i)); got.status != http.StatusNotFound {
			t.Fatalf("review %d: %d %s", i+1, got.status, got.raw)
		}
	}
	got := a.adminReview(token, id)
	a.is(got, http.StatusTooManyRequests, "RATE_LIMITED")
	if got.header.Get("Retry-After") == "" {
		t.Error("no Retry-After")
	}
	a.newAdminWithRole("helper@lookly.uz")
	helper, _ := a.adminFirstSignIn("helper@lookly.uz", adminPassword)
	a.is(a.adminReview(helper, id), http.StatusOK, "")
	if n := len(a.adminAudit()); n == 0 {
		t.Fatal("no audit at all")
	}
	reviewed := 0
	for _, action := range a.actions() {
		if action == "ai_report.reviewed" {
			reviewed++
		}
	}
	if reviewed != 1 {
		t.Errorf("%d review entries, want 1", reviewed)
	}
	// The limiter counts on the database clock: the hour passes.
	dbtest.SetClock(t, a.pool, time.Now().Add(admin.AiReportReviewsPerAdmin.Window+time.Minute))
	a.is(a.adminReview(token, id), http.StatusOK, "")
	if admin.AiReportReviewsPerAdmin.Limit != 120 || admin.AiReportReviewsPerAdmin.Window != time.Hour {
		t.Errorf("the rule %+v, want 120 an hour", admin.AiReportReviewsPerAdmin)
	}
}

// A Super Admin deletes an account: its reports go with it; the audit
// entries about them stay.
func TestAnAdminsDeletionOfAnAccountDeletesItsReports(t *testing.T) {
	t.Parallel()
	w := newReportWorld(t, apiOptions{})
	ids := w.chat(outfitT0.Add(-time.Hour), "user:Nima kiyay?", "assistant:Oq futbolka.")
	report := w.created("stylist_answer", ids[1], "offensive", nil)
	w.newAdmin(adminEmail, adminPassword)
	token, key := w.adminFirstSignIn(adminEmail, adminPassword)
	w.is(w.adminReport(token, report), http.StatusOK, "")
	w.adminLater(30 * time.Second)
	w.is(w.adminAction(token, w.user, "delete", map[string]any{"email": w.m.email, "code": authenticatorCode(t, key, w.adminNow())}), http.StatusOK, "")
	if n := w.reports(); n != 0 {
		t.Errorf("%d reports left", n)
	}
	if got := w.adminReports(token, url.Values{"status": {"all"}}); got.body["total"] != float64(0) {
		t.Errorf("the list after the deletion: %s", got.raw)
	}
	if r := w.lastAudit("ai_report.opened"); r.target != w.m.email {
		t.Errorf("the opening's entry after the deletion: %+v", r)
	}
	wantError(t, w.adminReport(token, report), http.StatusNotFound, "NOT_FOUND", "")
}
