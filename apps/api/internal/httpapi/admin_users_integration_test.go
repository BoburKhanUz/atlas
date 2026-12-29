//go:build integration

// The admin panel's users (B8.3, docs/plan/B8.md stories 9 and 10): the
// list with its search, filters and pages, and a user's card, which is
// audited and never carries what is private to the user.

package httpapi_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/url"
	"os"
	"regexp"
	"strings"
	"testing"
	"time"

	"lookly/internal/contracttest"
	"lookly/internal/dbtest"
	"lookly/internal/platform"
)

// tashkentZone is UTC+5, the calendar the sign-up periods count in.
var tashkentZone = time.FixedZone("UTC+5", 5*60*60)

// databaseAtNoon stops the database clock at today's noon in Tashkent, so
// a test that counts calendar days (sign-up periods, AI use) cannot cross
// a midnight.
func (a *api) databaseAtNoon() time.Time {
	a.t.Helper()
	now := time.Now().In(tashkentZone)
	noon := time.Date(now.Year(), now.Month(), now.Day(), 12, 0, 0, 0, tashkentZone)
	dbtest.SetClock(a.t, a.pool, noon)
	return noon
}

// insertUser adds an account straight to the database (no session, no
// password anyone knows), created at the given time.
func (a *api) insertUser(email string, created time.Time) string {
	a.t.Helper()
	id := platform.NewID()
	a.exec(`INSERT INTO "User" (id, email, name, "passwordHash", "createdAt", "updatedAt") VALUES ($1, $2, $3, 'x', $4, $4)`,
		id, email, "Ism "+email, created.UTC())
	return id
}

// signedInAdmin is a signed-in Super Admin's session token.
func (a *api) signedInAdmin() string {
	a.t.Helper()
	a.newAdmin(adminEmail, adminPassword)
	token, _ := a.adminFirstSignIn(adminEmail, adminPassword)
	return token
}

// adminUsers asks for the list with a query.
func (a *api) adminUsers(token string, query url.Values) answer {
	a.t.Helper()
	path := "/api/admin/v1/users"
	if len(query) > 0 {
		path += "?" + query.Encode()
	}
	return a.do(call{method: http.MethodGet, path: path, contract: "/api/admin/v1/users", cookies: adminCookies(token), headers: a.adminHeaders()})
}

// adminCard opens a user's card.
func (a *api) adminCard(token, userID string) answer {
	a.t.Helper()
	return a.do(call{method: http.MethodGet, path: "/api/admin/v1/users/" + url.PathEscape(userID), contract: "/api/admin/v1/users/{id}",
		cookies: adminCookies(token), headers: a.adminHeaders()})
}

func listEmails(t *testing.T, got answer) []string {
	t.Helper()
	if got.status != http.StatusOK {
		t.Fatalf("list: %d %s", got.status, got.raw)
	}
	var out []string
	for _, u := range got.body["users"].([]any) {
		out = append(out, u.(map[string]any)["email"].(string))
	}
	return out
}

func TestTheAdminUserListSearchesFiltersAndPages(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()

	// 27 users, one a day, the newest first: list-00 today, list-26 26 days ago.
	var ids []string
	for i := range 27 {
		ids = append(ids, a.insertUser(fmt.Sprintf("list-%02d@misol.uz", i), noon.AddDate(0, 0, -i)))
	}
	// A registered user (another domain, so outside the counts below) has a session.
	reg := a.mobileRegister(nil)
	regID := a.userID(reg.email)

	all := a.adminUsers(token, url.Values{"search": {"misol.uz"}})
	emails := listEmails(t, all)
	if len(emails) != 25 || emails[0] != "list-00@misol.uz" || emails[24] != "list-24@misol.uz" {
		t.Fatalf("page 1: %v", emails)
	}
	if all.body["total"] != float64(27) || all.body["page"] != float64(1) || all.body["pageSize"] != float64(25) {
		t.Errorf("page 1 figures: %s", all.raw)
	}
	page2 := listEmails(t, a.adminUsers(token, url.Values{"search": {"misol.uz"}, "page": {"2"}}))
	if strings.Join(page2, ",") != "list-25@misol.uz,list-26@misol.uz" {
		t.Errorf("page 2: %v", page2)
	}
	past := a.adminUsers(token, url.Values{"search": {"misol.uz"}, "page": {"3"}})
	if got := listEmails(t, past); len(got) != 0 || past.body["total"] != float64(27) {
		t.Errorf("past the end: %s", past.raw)
	}

	// The search is part of the e-mail in any case, and never a pattern.
	if got := listEmails(t, a.adminUsers(token, url.Values{"search": {"  LIST-0  "}})); len(got) != 10 {
		t.Errorf("search LIST-0 found %v", got)
	}
	if got := listEmails(t, a.adminUsers(token, url.Values{"search": {"%@m"}})); len(got) != 0 {
		t.Errorf("a %% in the search matched %v", got)
	}
	if got := listEmails(t, a.adminUsers(token, url.Values{"search": {"t_0"}})); len(got) != 0 {
		t.Errorf("an _ in the search matched %v", got)
	}

	// Status.
	a.markBlocked(ids[3])
	if got := listEmails(t, a.adminUsers(token, url.Values{"search": {"misol.uz"}, "status": {"blocked"}})); strings.Join(got, ",") != "list-03@misol.uz" {
		t.Errorf("blocked: %v", got)
	}
	active := a.adminUsers(token, url.Values{"search": {"misol.uz"}, "status": {"active"}})
	if listEmails(t, active); active.body["total"] != float64(26) {
		t.Errorf("active: %s", active.raw)
	}

	// Sign-up periods count Tashkent days, today included: 7 kun is from
	// midnight six days ago.
	start := time.Date(noon.Year(), noon.Month(), noon.Day()-6, 0, 0, 0, 0, tashkentZone)
	a.insertUser("edge-in@chegara.uz", start)
	a.insertUser("edge-out@chegara.uz", start.Add(-time.Second))
	if got := listEmails(t, a.adminUsers(token, url.Values{"search": {"chegara.uz"}, "joined": {"7d"}})); strings.Join(got, ",") != "edge-in@chegara.uz" {
		t.Errorf("7 kun at its edge: %v", got)
	}
	for joined, want := range map[string]float64{"7d": 7, "30d": 27, "90d": 27, "all": 27} {
		got := a.adminUsers(token, url.Values{"search": {"misol.uz"}, "joined": {joined}})
		if listEmails(t, got); got.body["total"] != want {
			t.Errorf("joined %s: total %v, want %v", joined, got.body["total"], want)
		}
	}

	// A row: counts and dates; the registered user's last activity is its session.
	a.exec(`INSERT INTO "WardrobeItem" (id, "userId", category, "updatedAt") VALUES ($1, $2, 'shirt', now()), ($3, $2, 'pants', now())`,
		platform.NewID(), ids[0], platform.NewID())
	a.exec(`INSERT INTO "Outfit" (id, "userId", "isSaved", "savedAt", "updatedAt") VALUES ($1, $2, true, now(), now()), ($3, $2, false, NULL, now())`,
		platform.NewID(), ids[0], platform.NewID())
	first := a.adminUsers(token, url.Values{"search": {"list-00"}}).body["users"].([]any)[0].(map[string]any)
	if first["items"] != float64(2) || first["savedOutfits"] != float64(1) || first["status"] != "active" ||
		first["lastActiveAt"] != nil || first["name"] != "Ism list-00@misol.uz" || first["id"] != ids[0] {
		t.Errorf("a row: %v", first)
	}
	row := a.adminUsers(token, url.Values{"search": {reg.email}}).body["users"].([]any)[0].(map[string]any)
	if row["id"] != regID || row["lastActiveAt"] == nil || row["status"] != "active" {
		t.Errorf("a registered user's row: %v", row)
	}

	// Without filters every user is listed; the list itself is not audited.
	if got := a.adminUsers(token, nil); got.body["total"] != float64(30) {
		t.Errorf("everyone: %s", got.raw)
	}
	for _, action := range a.actions() {
		if strings.HasPrefix(action, "user.") {
			t.Errorf("the list wrote %q", action)
		}
	}
}

func TestTheAdminUserListRefusesABadQuery(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	for name, query := range map[string]url.Values{
		"a search of two letters":  {"search": {"ab"}},
		"a search of two, spaced":  {"search": {"  ab  "}},
		"a search too long":        {"search": {strings.Repeat("a", 255)}},
		"an unknown status":        {"status": {"deleted"}},
		"an unknown period":        {"joined": {"1y"}},
		"page zero":                {"page": {"0"}},
		"a page past the last one": {"page": {"10001"}},
		"a page that is no number": {"page": {"two"}},
	} {
		got := a.adminUsers(token, query)
		if got.status != http.StatusBadRequest || got.body["code"] != "VALIDATION_ERROR" {
			t.Errorf("%s: %d %s, want 400 VALIDATION_ERROR", name, got.status, got.raw)
		}
	}
}

// privateMarkers are values only the user may see, seeded in every place
// that holds them; no admin answer may carry one.
var privateMarkers = []string{
	"maxfiy-rasm-kaliti", "maxfiy-eskiz-kaliti", "maxfiy-korinish-kaliti", // picture storage keys
	"maxfiy-kiyim-turi", "maxfiy-material", // a garment's fields
	"maxfiy-obraz-nomi", "maxfiy-obraz-izohi", // an outfit's contents
	"maxfiy-suhbat-nomi", "maxfiy-xabar-matni", // the stylist conversation
	"maxfiy-xotira",                      // the stylist's memory of the user
	"maxfiy-fasl", "maxfiy-rang-tahlili", // the colour profile's result
	"maxfiy-soch-rangi", "maxfiy-jins", "maxfiy-qomat", "maxfiy-teri", "maxfiy-koz", "maxfiy-olcham", // the profile
	"maxfiy-sevimli-rang", "maxfiy-yoqmas-rang", "maxfiy-sevimli-uslub", "maxfiy-yoqmas-uslub", // the preferences
	"maxfiy-kiyim-rangi", "maxfiy-naqsh", "maxfiy-uslub", "maxfiy-bichim", "maxfiy-mavsum", "maxfiy-tuzatish", "maxfiy-ishonch", "maxfiy-xesh", // more of a garment
	"maxfiy-tadbir", "maxfiy-sabablar", "maxfiy-ob-havo", "maxfiy-rol", "maxfiy-fikr", // more of an outfit
	"maxfiy-suhbat-konteksti", "maxfiy-xabar-metama", // more of the stylist
	"maxfiy-ohang", "maxfiy-tavsiya", "maxfiy-neytral", "maxfiy-ehtiyot", "maxfiy-ikkinchi-fasl", // more of the colour profile
	"maxfiy-brauzer", "maxfiy-qurilma", "maxfiy-yopilish", // session details
	"1994-03-17", "1994-03-1", // the birth date
}

// seedPrivateLife gives a user one of everything private, and AI use:
// stylist calls today (3), 10 days ago (4), 29 days ago (2, the 30th day)
// and 30 and 31 days ago (6 and 5, outside the 30 days); one colour
// analysis today.
func (a *api) seedPrivateLife(userID string) {
	a.t.Helper()
	item, outfit, conv := platform.NewID(), platform.NewID(), platform.NewID()
	a.exec(`UPDATE "User" SET "birthDate" = '1994-03-17' WHERE id = $1`, userID)
	a.exec(`INSERT INTO "WardrobeItem" (id, "userId", category, subcategory, material, colors, pattern, style, fit, season, "correctionLog", confidences, "updatedAt")
	        VALUES ($1, $2, 'shirt', 'maxfiy-kiyim-turi', 'maxfiy-material', '["maxfiy-kiyim-rangi"]', 'maxfiy-naqsh', 'maxfiy-uslub', 'maxfiy-bichim', '["maxfiy-mavsum"]', '["maxfiy-tuzatish"]', '{"x":"maxfiy-ishonch"}', now())`, item, userID)
	a.exec(`INSERT INTO "WardrobeImage" (id, "wardrobeItemId", "storageKey", "thumbnailKey", "displayKey", sha256) VALUES ($1, $2, 'maxfiy-rasm-kaliti', 'maxfiy-eskiz-kaliti', 'maxfiy-korinish-kaliti', 'maxfiy-xesh')`, platform.NewID(), item)
	a.exec(`INSERT INTO "Outfit" (id, "userId", name, explanation, occasion, "reasonsJson", "weatherSnapshot", "isSaved", "savedAt", "updatedAt")
	        VALUES ($1, $2, 'maxfiy-obraz-nomi', 'maxfiy-obraz-izohi', 'maxfiy-tadbir', '["maxfiy-sabablar"]', '{"x":"maxfiy-ob-havo"}', true, now(), now())`, outfit, userID)
	a.exec(`INSERT INTO "OutfitItem" (id, "outfitId", "wardrobeItemId", role) VALUES ($1, $2, $3, 'maxfiy-rol')`, platform.NewID(), outfit, item)
	a.exec(`INSERT INTO "OutfitFeedback" (id, "userId", "outfitId", feedback, note) VALUES ($1, $2, $3, 'like', 'maxfiy-fikr')`, platform.NewID(), userID, outfit)
	a.exec(`INSERT INTO "AiConversation" (id, "userId", title, "contextJson", "updatedAt") VALUES ($1, $2, 'maxfiy-suhbat-nomi', '{"x":"maxfiy-suhbat-konteksti"}', now())`, conv, userID)
	a.exec(`INSERT INTO "AiMessage" (id, "conversationId", role, content, "metadataJson", "replyState") VALUES ($1, $2, 'user', 'maxfiy-xabar-matni', '{"x":"maxfiy-xabar-metama"}', 'answered')`, platform.NewID(), conv)
	a.exec(`INSERT INTO "AiMemory" (id, "userId", kind, key, value) VALUES ($1, $2, 'note', 'k', 'maxfiy-xotira')`, platform.NewID(), userID)
	a.exec(`INSERT INTO "ColorProfile" (id, "userId", season, undertone, "recommendedColors", "neutralColors", "cautionColors", "secondarySeason", "analysisJson", "updatedAt")
	        VALUES ($1, $2, 'maxfiy-fasl', 'maxfiy-ohang', '["maxfiy-tavsiya"]', '["maxfiy-neytral"]', '["maxfiy-ehtiyot"]', 'maxfiy-ikkinchi-fasl', '{"x":"maxfiy-rang-tahlili"}', now())`, platform.NewID(), userID)
	a.exec(`INSERT INTO "UserProfile" (id, "userId", "hairColor", gender, "bodyShape", "skinTone", "eyeColor", "clothingSize", "updatedAt")
	        VALUES ($1, $2, 'maxfiy-soch-rangi', 'maxfiy-jins', 'maxfiy-qomat', 'maxfiy-teri', 'maxfiy-koz', 'maxfiy-olcham', now())
	        ON CONFLICT ("userId") DO UPDATE SET "hairColor" = excluded."hairColor", gender = excluded.gender, "bodyShape" = excluded."bodyShape",
	          "skinTone" = excluded."skinTone", "eyeColor" = excluded."eyeColor", "clothingSize" = excluded."clothingSize"`, platform.NewID(), userID)
	a.exec(`INSERT INTO "UserPreferences" (id, "userId", "favoriteColors", "dislikedColors", "preferredStyles", "dislikedStyles", "updatedAt")
	        VALUES ($1, $2, '["maxfiy-sevimli-rang"]', '["maxfiy-yoqmas-rang"]', '["maxfiy-sevimli-uslub"]', '["maxfiy-yoqmas-uslub"]', now())
	        ON CONFLICT ("userId") DO UPDATE SET "favoriteColors" = excluded."favoriteColors", "dislikedColors" = excluded."dislikedColors",
	          "preferredStyles" = excluded."preferredStyles", "dislikedStyles" = excluded."dislikedStyles"`, platform.NewID(), userID)
	a.exec(`UPDATE "Session" SET "userAgent" = 'maxfiy-brauzer', "deviceName" = 'maxfiy-qurilma' WHERE "userId" = $1`, userID)
	a.exec(`UPDATE "SessionFamily" SET "revokeReason" = 'maxfiy-yopilish' WHERE "userId" = $1`, userID)
	for _, u := range []struct {
		feature string
		ago     int
		count   int
	}{{"stylist_chat", 0, 3}, {"stylist_chat", 10, 4}, {"stylist_chat", 29, 2}, {"stylist_chat", 30, 6}, {"stylist_chat", 31, 5}, {"color_analysis", 0, 1}} {
		a.exec(`INSERT INTO "AiUsage" (id, "userId", feature, day, count, "updatedAt")
		        VALUES ($1, $2, $3, (atlas_now() + interval '5 hours')::date - $4::int, $5, now())`,
			platform.NewID(), userID, u.feature, u.ago, u.count)
	}
}

// compactJSON is a decoded value encoded again, keys sorted.
func compactJSON(t *testing.T, v any) string {
	t.Helper()
	raw, err := json.Marshal(v)
	if err != nil {
		t.Fatal(err)
	}
	return string(raw)
}

// noPrivateData fails when an admin answer carries a private value.
func noPrivateData(t *testing.T, what string, got answer, more ...string) {
	t.Helper()
	for _, m := range append(more, privateMarkers...) {
		if strings.Contains(string(got.raw), m) {
			t.Errorf("%s carries the private value %q: %s", what, m, got.raw)
		}
	}
}

// No admin answer carries a user's private value (B8.md Testing): a user
// with one of everything private, blocked and unblocked once so the audit
// holds entries about them, and with an AI content report of a private
// text; then every admin read in the contract, its {id} the user's, is
// scanned with the block and unblock answers. The list comes from the
// contract, so a new read is scanned when it is added. The one named
// exception (docs/plan/R4.md) is a single report's page, which shows what
// the user sent for review: it is read with the report's id and must show
// it, and nothing else is excepted.
func TestNoAdminAnswerCarriesAUsersPrivateData(t *testing.T) {
	t.Parallel()
	a := newTelegramPanel(t, apiOptions{})
	a.connected() // a bot, for the questions about it to have an answer
	token := a.token
	phone := a.mobileRegister(nil)
	id := a.userID(phone.email)
	a.seedPrivateLife(id)
	report := a.insertReport(id, "maxfiy-xabar-matni", "maxfiy-izoh", time.Now())
	exceptions := map[string]string{"/api/admin/v1/ai-reports/{id}": report}
	for _, step := range []struct {
		action string
		body   any
	}{{"block", map[string]any{"reason": "spam", "note": "eslatma"}}, {"unblock", map[string]any{}}} {
		got := a.adminAction(token, id, step.action, step.body)
		if got.status != http.StatusOK && got.status != http.StatusNoContent {
			t.Fatalf("%s: %d %s", step.action, got.status, got.raw)
		}
		noPrivateData(t, step.action, got)
	}

	raw, err := os.ReadFile(contracttest.RepoPath("docs/api/openapi.json"))
	if err != nil {
		t.Fatal(err)
	}
	var doc struct {
		Paths map[string]map[string]struct {
			Role string `json:"x-admin-role"`
		} `json:"paths"`
	}
	if err := json.Unmarshal(raw, &doc); err != nil {
		t.Fatal(err)
	}
	param := regexp.MustCompile(`\{[^}]+\}`)
	scanned := 0
	for path, item := range doc.Paths {
		op, ok := item["get"]
		if !ok || !strings.HasPrefix(path, "/api/admin/") {
			continue
		}
		if op.Role != "admin" && op.Role != "super_admin" {
			continue // the sign-in's own steps
		}
		if reportID, excepted := exceptions[path]; excepted {
			got := a.do(call{method: http.MethodGet, path: param.ReplaceAllString(path, url.PathEscape(reportID)), contract: path, cookies: adminCookies(token)})
			if got.status != http.StatusOK || !strings.Contains(string(got.raw), "maxfiy-xabar-matni") || !strings.Contains(string(got.raw), "maxfiy-izoh") {
				t.Errorf("GET %s, the named exception: %d %s, want the reported text and the note", path, got.status, got.raw)
			}
			// It shows what was reported (the text, its question, the note)
			// and nothing else of the user's private life.
			for _, m := range privateMarkers {
				if m != "maxfiy-xabar-matni" && strings.Contains(string(got.raw), m) {
					t.Errorf("GET %s, the named exception, carries the private value %q: %s", path, m, got.raw)
				}
			}
			delete(exceptions, path)
			continue
		}
		got := a.do(call{method: http.MethodGet, path: param.ReplaceAllString(path, url.PathEscape(id)), contract: path, cookies: adminCookies(token)})
		if got.status != http.StatusOK {
			t.Errorf("GET %s: %d %s, want 200 (an answer to scan)", path, got.status, got.raw)
		}
		noPrivateData(t, "GET "+path, got, "maxfiy-izoh", "maxfiy-savol")
		scanned++
	}
	if scanned < 10 {
		t.Fatalf("only %d admin reads found in the contract", scanned)
	}
	if len(exceptions) != 0 {
		t.Errorf("the named exception is not in the contract: %v", exceptions)
	}
}

func TestAUserCardShowsCountsAndIsAudited(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{trustProxy: true})
	a.adminClient = "198.51.100.7"
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	phone := a.mobileRegister(nil)
	id := a.userID(phone.email)
	a.seedPrivateLife(id)
	a.exec(`INSERT INTO "Outfit" (id, "userId", "isSaved", "updatedAt") VALUES ($1, $2, false, now())`, platform.NewID(), id)
	// Candidates of two generations of this user (one showed none), and
	// another user's, which are not this user's.
	other := a.insertUser("boshqa@misol.uz", noon)
	a.exec(`INSERT INTO "OutfitGeneration" ("userId", occasion, outfits) VALUES ($1, 'work', 3), ($1, NULL, 0), ($1, 'date', 2), ($2, 'work', 5)`, id, other)

	got := a.adminCard(token, id)
	if got.status != http.StatusOK {
		t.Fatalf("card: %d %s", got.status, got.raw)
	}
	noPrivateData(t, "the card", got)
	user := object(t, got.body, "user")
	if user["id"] != id || user["email"] != phone.email || user["status"] != "active" || user["lastClient"] != "mobile" || user["lastActiveAt"] == nil {
		t.Errorf("user: %v", user)
	}
	counts := object(t, got.body, "counts")
	if counts["items"] != float64(1) || counts["savedOutfits"] != float64(1) || counts["candidatesShown"] != float64(5) ||
		counts["conversations"] != float64(1) || counts["colorProfile"] != true {
		t.Errorf("counts: %v", counts)
	}
	wantUse := `[{"dailyLimit":30,"feature":"clothing_analysis","last30Days":0,"today":0},` +
		`{"dailyLimit":10,"feature":"outfit_explanation","last30Days":0,"today":0},` +
		`{"dailyLimit":10,"feature":"stylist_chat","last30Days":9,"today":3},` +
		`{"dailyLimit":10,"feature":"color_analysis","last30Days":1,"today":1},` +
		`{"dailyLimit":5,"feature":"purchase_check","last30Days":0,"today":0}]`
	if use := compactJSON(t, got.body["aiUse"]); use != wantUse {
		t.Errorf("AI use %s, want %s", use, wantUse)
	}
	if got.body["block"] != nil {
		t.Errorf("block %v, want null", got.body["block"])
	}

	// Audited: who, which user, from where; nothing private in the entry.
	var opened []auditRow
	for _, r := range a.adminAudit() {
		if r.action == "user.card_opened" {
			opened = append(opened, r)
		}
	}
	if len(opened) != 1 || opened[0].adminEmail != adminEmail || opened[0].target != phone.email || opened[0].ip != "198.51.100.7" || opened[0].adminID == "" {
		t.Errorf("audit: %+v", opened)
	}

	// A refresh is activity: the time moves to it.
	later := noon.Add(time.Hour)
	dbtest.SetClock(t, a.pool, later)
	if got := a.refreshMobile(phone.refreshToken); got.status != http.StatusOK {
		t.Fatalf("refresh: %d %s", got.status, got.raw)
	}
	user = object(t, a.adminCard(token, id).body, "user")
	if user["lastActiveAt"] != later.UTC().Format("2006-01-02T15:04:05Z") || user["lastClient"] != "mobile" {
		t.Errorf("after a refresh at %s: %v", later.UTC(), user)
	}
	// The last session decides the client: a web sign-in after the app's.
	dbtest.SetClock(t, a.pool, later.Add(time.Minute))
	a.webLoginAs(phone.email)
	if c := object(t, a.adminCard(token, id).body, "user")["lastClient"]; c != "web" {
		t.Errorf("after a web sign-in the last client is %v", c)
	}

	// Blocked: when, by whom, why; the admin's e-mail stays even when the
	// note is empty, and goes when that admin is removed.
	a.exec(`UPDATE "User" SET "blockedAt" = now(), "blockedReason" = 'abuse', "blockedNote" = 'Haqoratli xabarlar',
	        "blockedBy" = (SELECT id FROM "AdminUser" WHERE email = $2) WHERE id = $1`, id, adminEmail)
	blocked := a.adminCard(token, id)
	block := object(t, blocked.body, "block")
	if block["by"] != adminEmail || block["reason"] != "abuse" || block["note"] != "Haqoratli xabarlar" || block["at"] == nil ||
		object(t, blocked.body, "user")["status"] != "blocked" {
		t.Errorf("block: %s", blocked.raw)
	}

	// Blocked with no note, by an admin whose record is gone: both null.
	a.exec(`UPDATE "User" SET "blockedNote" = NULL, "blockedBy" = NULL WHERE id = $1`, id)
	block = object(t, a.adminCard(token, id).body, "block")
	if v, ok := block["by"]; !ok || v != nil {
		t.Errorf("by %v, want null", block["by"])
	}
	if v, ok := block["note"]; !ok || v != nil {
		t.Errorf("note %v, want null", block["note"])
	}

	// A user with no session and nothing else: nulls and zeros.
	bare := a.insertUser("bare@misol.uz", noon)
	empty := a.adminCard(token, bare)
	user = object(t, empty.body, "user")
	if v, ok := user["lastActiveAt"]; !ok || v != nil || user["lastClient"] != nil {
		t.Errorf("no session: %v", user)
	}
	if c := compactJSON(t, empty.body["counts"]); c != `{"candidatesShown":0,"colorProfile":false,"conversations":0,"items":0,"savedOutfits":0}` {
		t.Errorf("no counts: %s", c)
	}
	for _, u := range empty.body["aiUse"].([]any) {
		if u := u.(map[string]any); u["today"] != float64(0) || u["last30Days"] != float64(0) {
			t.Errorf("no AI use: %v", u)
		}
	}

	// A user who is not there: 404, and nothing is audited.
	before := len(a.adminAudit())
	wantError(t, a.adminCard(token, "nobody-has-this-id"), http.StatusNotFound, "NOT_FOUND", "Foydalanuvchi topilmadi")
	if after := len(a.adminAudit()); after != before {
		t.Errorf("a missing user's card wrote %d audit entries", after-before)
	}
	wantError(t, a.adminCard(token, strings.Repeat("x", 65)), http.StatusBadRequest, "VALIDATION_ERROR", "")
}

func TestAnAdminSeesUsersButNothingPrivate(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.newAdmin(adminEmail, adminPassword)
	a.newAdminWithRole("helper@lookly.uz")
	helper, _ := a.adminFirstSignIn("helper@lookly.uz", adminPassword)
	web := a.webLogin()
	id := a.userID(web.email)
	a.seedPrivateLife(id)
	a.exec(`UPDATE "User" SET "passwordHash" = 'maxfiy-parol-xeshi' WHERE id = $1`, id)
	const hash = "maxfiy-parol-xeshi"

	// An Admin (not only a Super Admin) lists and opens cards.
	list := a.adminUsers(helper, url.Values{"search": {web.email}})
	if got := listEmails(t, list); len(got) != 1 {
		t.Fatalf("the Admin's list: %s", list.raw)
	}
	noPrivateData(t, "the list", list, hash)
	noPrivateData(t, "the list without filters", a.adminUsers(helper, nil), hash)
	card := a.adminCard(helper, id)
	if card.status != http.StatusOK {
		t.Fatalf("the Admin's card: %d %s", card.status, card.raw)
	}
	noPrivateData(t, "the card", card, hash)
	// The block's answer and its audit entry carry the block only.
	block := a.adminAction(helper, id, "block", map[string]any{"reason": "abuse", "note": "Izoh"})
	if block.status != http.StatusOK {
		t.Fatalf("the Admin's block: %d %s", block.status, block.raw)
	}
	noPrivateData(t, "the block", block, hash)
	for _, r := range a.adminAudit() {
		for _, m := range append([]string{hash}, privateMarkers...) {
			if strings.Contains(r.details+r.target, m) {
				t.Errorf("the audit entry %s carries %q", r.action, m)
			}
		}
	}
}
