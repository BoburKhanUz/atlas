//go:build integration

package httpapi_test

import (
	"net/http"
	"net/url"
	"testing"
	"time"

	"lookly/internal/platform"
)

// The wardrobe and outfit statistics (B8.5, docs/plan/B8.md: Garderob
// statistikasi, Obrazlar statistikasi): their counts against records
// counted by hand, per period of Tashkent days.

func (a *api) adminStatistics(token, page string, query url.Values) answer {
	a.t.Helper()
	path := "/api/admin/v1/" + page
	if len(query) > 0 {
		path += "?" + query.Encode()
	}
	return a.do(call{method: http.MethodGet, path: path, contract: "/api/admin/v1/" + page, cookies: adminCookies(token), headers: a.adminHeaders()})
}

// insertStatisticsItem adds an item of category with colors (JSON text)
// added at the given time; analysed says whether it was analysed,
// corrected whether the user corrected it.
func (a *api) insertStatisticsItem(userID, category, colors string, created time.Time, analysed, corrected bool) {
	a.t.Helper()
	var analyzedAt any
	if analysed {
		analyzedAt = created.UTC()
	}
	a.exec(`INSERT INTO "WardrobeItem" (id, "userId", category, colors, "wasCorrected", "createdAt", "updatedAt", "analyzedAt") VALUES ($1, $2, $3, $4, $5, $6, $6, $7)`,
		platform.NewID(), userID, category, colors, corrected, created.UTC(), analyzedAt)
}

// insertOccasionGeneration records a generation asked for occasion (none
// when empty) that answered with candidates.
func (a *api) insertOccasionGeneration(userID string, at time.Time, occasion string, candidates int) {
	a.t.Helper()
	var asked any
	if occasion != "" {
		asked = occasion
	}
	a.exec(`INSERT INTO "OutfitGeneration" ("at", "userId", occasion, outfits) VALUES ($1, $2, $3, $4)`, at.UTC(), userID, asked, candidates)
}

// insertStatisticsOutfit adds an outfit stored at the given time and,
// when savedAt is not zero, saved then; it returns the outfit's id.
func (a *api) insertStatisticsOutfit(userID string, created, savedAt time.Time) string {
	a.t.Helper()
	id := platform.NewID()
	var at any
	if !savedAt.IsZero() {
		at = savedAt.UTC()
	}
	a.exec(`INSERT INTO "Outfit" (id, "userId", "isSaved", "savedAt", "createdAt", "updatedAt") VALUES ($1, $2, $3, $4, $5, $5)`,
		id, userID, at != nil, at, created.UTC())
	return id
}

func (a *api) insertFeedback(userID, outfitID, kind string, at time.Time) {
	a.t.Helper()
	a.exec(`INSERT INTO "OutfitFeedback" (id, "userId", "outfitId", feedback, "createdAt") VALUES ($1, $2, $3, $4, $5)`,
		platform.NewID(), userID, outfitID, kind, at.UTC())
}

var statisticsCategories = []string{"outerwear", "shirt", "pants", "dress", "shoes", "bag", "accessory"}

// perCategory is the catalog's 7 categories in order, each with the
// members fill gives it.
func perCategory(fill func(category string) map[string]any) []any {
	out := []any{}
	for _, c := range statisticsCategories {
		row := map[string]any{"category": c}
		for k, v := range fill(c) {
			row[k] = v
		}
		out = append(out, row)
	}
	return out
}

func TestTheWardrobeStatisticsCountThePeriodAndAllWardrobes(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	today := noon.Add(-12 * time.Hour)
	at := func(days, hour int) time.Time { return today.AddDate(0, 0, -days).Add(time.Duration(hour) * time.Hour) }
	u1 := a.insertUser("u1@misol.uz", at(40, 1))
	u2 := a.insertUser("u2@misol.uz", at(40, 1))
	a.insertUser("u3@misol.uz", at(40, 1)) // no item
	// u1: two shirts today (one corrected), trousers three days ago
	// (corrected), shoes without a colour three days ago (not analysed).
	a.insertStatisticsItem(u1, "shirt", `["white","black"]`, at(0, 2), true, true)
	a.insertStatisticsItem(u1, "shirt", `["white"]`, at(0, 3), true, false)
	a.insertStatisticsItem(u1, "pants", `["navy"]`, at(3, 1), true, true)
	a.insertStatisticsItem(u1, "shoes", `[]`, at(3, 2), false, false)
	// u2: a bag yesterday after noon, a dress eight days ago and a coat
	// ten days ago (both in the 7 days before 7 kun).
	a.insertStatisticsItem(u2, "bag", `["purple"]`, at(1, 13), false, false)
	a.insertStatisticsItem(u2, "dress", `["red"]`, at(8, 1), true, false)
	a.insertStatisticsItem(u2, "outerwear", `["black"]`, at(10, 1), true, true)

	week := a.adminStatistics(token, "wardrobe", url.Values{"period": {"7d"}})
	a.is(week, http.StatusOK, "")
	if want := jsonOf(t, map[string]any{"key": "7d", "from": at(6, 0).UTC().Format(time.RFC3339), "to": noon.UTC().Format(time.RFC3339)}); section(t, week, "period") != want {
		t.Errorf("period %s, want %s", section(t, week, "period"), want)
	}
	// 7 items of 2 owners; 5 added in the 7 days, 2 in the 7 days before.
	if want := `{"added":{"current":5,"previous":2},"averagePerOwner":3.5,"owners":2,"total":7}`; section(t, week, "items") != want {
		t.Errorf("items %s, want %s", section(t, week, "items"), want)
	}
	counts := map[string]int{"outerwear": 1, "shirt": 2, "pants": 1, "dress": 1, "shoes": 1, "bag": 1}
	if want := jsonOf(t, perCategory(func(c string) map[string]any {
		return map[string]any{"items": counts[c], "share": float64(counts[c]) / 7}
	})); section(t, week, "categories") != want {
		t.Errorf("categories %s, want %s", section(t, week, "categories"), want)
	}
	// Main colours of the 6 items with a colour: white twice, then black,
	// navy, red and purple once, in the catalog's order.
	color := func(c string, n int) map[string]any {
		return map[string]any{"color": c, "items": n, "share": float64(n) / 6}
	}
	if want := jsonOf(t, map[string]any{"itemsWithColor": 6, "top": []any{
		color("white", 2), color("black", 1), color("navy", 1), color("red", 1), color("purple", 1),
	}, "other": map[string]any{"items": 0, "share": 0}}); section(t, week, "colors") != want {
		t.Errorf("colours %s, want %s", section(t, week, "colors"), want)
	}
	// Added in the 7 days and analysed: shirts 1 of 2 corrected, trousers
	// 1 of 1; the shoes and the bag were not analysed.
	if want := jsonOf(t, perCategory(func(c string) map[string]any {
		switch c {
		case "shirt":
			return map[string]any{"analysedItems": 2, "correctedItems": 1, "correctedShare": 0.5}
		case "pants":
			return map[string]any{"analysedItems": 1, "correctedItems": 1, "correctedShare": 1}
		}
		return map[string]any{"analysedItems": 0, "correctedItems": 0, "correctedShare": nil}
	})); section(t, week, "corrections") != want {
		t.Errorf("corrections %s, want %s", section(t, week, "corrections"), want)
	}
	added := []int{0, 0, 0, 2, 0, 1, 2} // six days ago .. today
	var days []any
	for i, n := range added {
		days = append(days, map[string]any{"start": at(6-i, 0).UTC().Format(time.RFC3339), "itemsAdded": n})
	}
	if want := jsonOf(t, map[string]any{"unit": "day", "buckets": days}); section(t, week, "series") != want {
		t.Errorf("series %s, want %s", section(t, week, "series"), want)
	}

	// Today until noon: two shirts; yesterday until noon nothing (the bag
	// came after noon). The totals, categories and colours stay all
	// wardrobes now.
	day := a.adminStatistics(token, "wardrobe", url.Values{"period": {"today"}})
	a.is(day, http.StatusOK, "")
	if want := `{"added":{"current":2,"previous":0},"averagePerOwner":3.5,"owners":2,"total":7}`; section(t, day, "items") != want {
		t.Errorf("today's items %s, want %s", section(t, day, "items"), want)
	}
	if section(t, day, "categories") != section(t, week, "categories") || section(t, day, "colors") != section(t, week, "colors") {
		t.Errorf("today's categories or colours differ from the week's: %s %s", section(t, day, "categories"), section(t, day, "colors"))
	}
	if want := jsonOf(t, perCategory(func(c string) map[string]any {
		if c == "shirt" {
			return map[string]any{"analysedItems": 2, "correctedItems": 1, "correctedShare": 0.5}
		}
		return map[string]any{"analysedItems": 0, "correctedItems": 0, "correctedShare": nil}
	})); section(t, day, "corrections") != want {
		t.Errorf("today's corrections %s, want %s", section(t, day, "corrections"), want)
	}
	var hours []any
	for h := 0; h <= 12; h++ {
		n := 0
		if h == 2 || h == 3 {
			n = 1
		}
		hours = append(hours, map[string]any{"start": at(0, h).UTC().Format(time.RFC3339), "itemsAdded": n})
	}
	if want := jsonOf(t, map[string]any{"unit": "hour", "buckets": hours}); section(t, day, "series") != want {
		t.Errorf("today's series %s, want %s", section(t, day, "series"), want)
	}
	noPrivateData(t, "the wardrobe statistics", week, "u1@misol.uz", u1, u2)
}

// Nine main colours and one outside the catalog: the 7 most frequent
// (equal counts in the catalog's order), the rest and the unknown one as
// Boshqa.
func TestTheWardrobeColoursShowTheTopSevenAndTheRestAsOther(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	u := a.insertUser("u@misol.uz", noon.Add(-time.Hour))
	add := func(color string, n int) {
		for range n {
			a.insertStatisticsItem(u, "shirt", `["`+color+`","white"]`, noon.Add(-time.Hour), false, false)
		}
	}
	add("mustard", 3)
	add("rust", 2)
	add("ivory", 2)
	add("cream", 1)
	add("teal", 1)
	add("purple", 1)
	add("yellow", 1)
	add("orange", 1)
	add("pink", 1)
	add("neon", 1) // not a catalog colour
	got := a.adminStatistics(token, "wardrobe", nil)
	a.is(got, http.StatusOK, "")
	color := func(c string, n int) map[string]any {
		return map[string]any{"color": c, "items": n, "share": float64(n) / 14}
	}
	// Catalog order: ... pink, orange, yellow, purple, teal, cream, ivory,
	// rust, mustard. Ones: pink, orange, yellow (purple, teal, cream left).
	if want := jsonOf(t, map[string]any{"itemsWithColor": 14, "top": []any{
		color("mustard", 3), color("ivory", 2), color("rust", 2), color("pink", 1), color("orange", 1), color("yellow", 1), color("purple", 1),
	}, "other": map[string]any{"items": 3, "share": 3.0 / 14}}); section(t, got, "colors") != want {
		t.Errorf("colours %s, want %s", section(t, got, "colors"), want)
	}
}

func TestEmptyStatisticsMeasureZerosAndNoShare(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.databaseAtNoon()
	token := a.signedInAdmin()
	w := a.adminStatistics(token, "wardrobe", url.Values{"period": {"today"}})
	a.is(w, http.StatusOK, "")
	if want := `{"added":{"current":0,"previous":0},"averagePerOwner":null,"owners":0,"total":0}`; section(t, w, "items") != want {
		t.Errorf("items %s, want %s", section(t, w, "items"), want)
	}
	if want := jsonOf(t, perCategory(func(string) map[string]any { return map[string]any{"items": 0, "share": nil} })); section(t, w, "categories") != want {
		t.Errorf("categories %s, want %s", section(t, w, "categories"), want)
	}
	if want := `{"itemsWithColor":0,"other":{"items":0,"share":null},"top":[]}`; section(t, w, "colors") != want {
		t.Errorf("colours %s, want %s", section(t, w, "colors"), want)
	}
	if want := jsonOf(t, perCategory(func(string) map[string]any {
		return map[string]any{"analysedItems": 0, "correctedItems": 0, "correctedShare": nil}
	})); section(t, w, "corrections") != want {
		t.Errorf("corrections %s, want %s", section(t, w, "corrections"), want)
	}
	if buckets := w.body["series"].(map[string]any)["buckets"].([]any); len(buckets) != 13 {
		t.Errorf("%d hours until noon, want 13", len(buckets))
	}

	o := a.adminStatistics(token, "outfits", url.Values{"period": {"30d"}})
	a.is(o, http.StatusOK, "")
	for name, want := range map[string]string{
		"candidates": `{"current":0,"previous":0}`, "savedOutfits": `{"current":0,"previous":0}`,
		"savedShare": `null`, "likedShare": `null`,
		"feedback":  `{"disliked":0,"liked":0,"rejected":0,"saved":0}`,
		"occasions": `{"byOccasion":[{"candidates":0,"occasion":"work"},{"candidates":0,"occasion":"wedding"},{"candidates":0,"occasion":"date"},{"candidates":0,"occasion":"travel"},{"candidates":0,"occasion":"casual"},{"candidates":0,"occasion":"other"}],"withoutOccasion":0}`,
	} {
		if section(t, o, name) != want {
			t.Errorf("%s %s, want %s", name, section(t, o, name), want)
		}
	}
	if buckets := o.body["series"].(map[string]any)["buckets"].([]any); len(buckets) != 30 {
		t.Errorf("%d days, want 30", len(buckets))
	}
}

func TestTheOutfitStatisticsCountThePeriodsRecords(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	today := noon.Add(-12 * time.Hour)
	at := func(days, hour int) time.Time { return today.AddDate(0, 0, -days).Add(time.Duration(hour) * time.Hour) }
	u1 := a.insertUser("u1@misol.uz", at(60, 1))
	u2 := a.insertUser("u2@misol.uz", at(60, 1))
	// Generations: today work (3) and none (2); yesterday before noon
	// travel (1); three days ago wedding (4); eight days ago casual (5, in
	// the 7 days before 7 kun).
	a.insertOccasionGeneration(u1, at(0, 5), "work", 3)
	a.insertOccasionGeneration(u1, at(0, 6), "", 2)
	a.insertOccasionGeneration(u2, at(1, 11), "travel", 1)
	a.insertOccasionGeneration(u2, at(3, 5), "wedding", 4)
	a.insertOccasionGeneration(u2, at(8, 5), "casual", 5)
	// Outfits: saved today; stored forty days ago and saved three days
	// ago; stored today unsaved; saved nine days ago.
	o1 := a.insertStatisticsOutfit(u1, at(0, 6), at(0, 6))
	o2 := a.insertStatisticsOutfit(u2, at(40, 1), at(3, 6))
	o3 := a.insertStatisticsOutfit(u1, at(0, 7), time.Time{})
	o4 := a.insertStatisticsOutfit(u2, at(9, 1), at(9, 1))
	// Feedback: o1 liked twice (one outfit) and saved today; o2 disliked
	// three days ago; o3 liked two days ago and rejected today; o4 liked
	// nine days ago (before the period).
	a.insertFeedback(u1, o1, "liked", at(0, 7))
	a.insertFeedback(u1, o1, "liked", at(0, 8))
	a.insertFeedback(u1, o1, "saved", at(0, 8))
	a.insertFeedback(u2, o2, "disliked", at(3, 7))
	a.insertFeedback(u1, o3, "liked", at(2, 7))
	a.insertFeedback(u1, o3, "rejected", at(0, 9))
	a.insertFeedback(u2, o4, "liked", at(9, 2))

	week := a.adminStatistics(token, "outfits", url.Values{"period": {"7d"}})
	a.is(week, http.StatusOK, "")
	occasions := func(counts map[string]int, none int) string {
		var by []any
		for _, o := range []string{"work", "wedding", "date", "travel", "casual", "other"} {
			by = append(by, map[string]any{"occasion": o, "candidates": counts[o]})
		}
		return jsonOf(t, map[string]any{"byOccasion": by, "withoutOccasion": none})
	}
	for name, want := range map[string]string{
		"candidates":   `{"current":10,"previous":5}`,
		"savedOutfits": `{"current":2,"previous":1}`,
		"savedShare":   `0.2`,
		"likedShare":   jsonOf(t, 2.0/3),
		"feedback":     `{"disliked":1,"liked":2,"rejected":1,"saved":1}`,
		"occasions":    occasions(map[string]int{"work": 3, "travel": 1, "wedding": 4}, 2),
	} {
		if section(t, week, name) != want {
			t.Errorf("7 kun: %s %s, want %s", name, section(t, week, name), want)
		}
	}
	type pair struct{ candidates, saved int }
	perDay := []pair{{}, {}, {}, {4, 1}, {}, {1, 0}, {5, 1}} // six days ago .. today
	var days []any
	for i, p := range perDay {
		days = append(days, map[string]any{"start": at(6-i, 0).UTC().Format(time.RFC3339), "candidates": p.candidates, "savedOutfits": p.saved})
	}
	if want := jsonOf(t, map[string]any{"unit": "day", "buckets": days}); section(t, week, "series") != want {
		t.Errorf("7 kun: series %s, want %s", section(t, week, "series"), want)
	}

	// Today until noon against yesterday until noon (travel).
	day := a.adminStatistics(token, "outfits", url.Values{"period": {"today"}})
	a.is(day, http.StatusOK, "")
	for name, want := range map[string]string{
		"candidates":   `{"current":5,"previous":1}`,
		"savedOutfits": `{"current":1,"previous":0}`,
		"savedShare":   `0.2`,
		"likedShare":   `1`,
		"feedback":     `{"disliked":0,"liked":1,"rejected":1,"saved":1}`,
		"occasions":    occasions(map[string]int{"work": 3}, 2),
	} {
		if section(t, day, name) != want {
			t.Errorf("today: %s %s, want %s", name, section(t, day, name), want)
		}
	}
	var hours []any
	for h := 0; h <= 12; h++ {
		p := map[int]pair{5: {3, 0}, 6: {2, 1}}[h]
		hours = append(hours, map[string]any{"start": at(0, h).UTC().Format(time.RFC3339), "candidates": p.candidates, "savedOutfits": p.saved})
	}
	if want := jsonOf(t, map[string]any{"unit": "hour", "buckets": hours}); section(t, day, "series") != want {
		t.Errorf("today: series %s, want %s", section(t, day, "series"), want)
	}
	noPrivateData(t, "the outfit statistics", week, "u1@misol.uz", u1, o1)

	// The dashboard's Faollik counts the same candidates and saved outfits.
	dash := a.adminDashboard(token, url.Values{"period": {"7d"}})
	a.is(dash, http.StatusOK, "")
	if activity := dash.body["activity"].(map[string]any); activity["candidatesShown"] != 10.0 || activity["savedOutfits"] != 2.0 {
		t.Errorf("the dashboard's activity %v, want 10 candidates and 2 saved outfits as here", activity)
	}
}

// The share saved is not capped (owner decision of 2026-12-05): two
// outfits saved today from one candidate is 2.
func TestTheOutfitSavedShareIsNotCapped(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	u := a.insertUser("u@misol.uz", noon.Add(-48*time.Hour))
	a.insertOccasionGeneration(u, noon.Add(-2*time.Hour), "date", 1)
	a.insertStatisticsOutfit(u, noon.Add(-36*time.Hour), noon.Add(-time.Hour))
	a.insertStatisticsOutfit(u, noon.Add(-time.Hour), noon.Add(-time.Hour))
	got := a.adminStatistics(token, "outfits", url.Values{"period": {"today"}})
	a.is(got, http.StatusOK, "")
	if section(t, got, "savedShare") != `2` {
		t.Errorf("savedShare %s, want 2", section(t, got, "savedShare"))
	}
}

// A category or an occasion outside the catalog has no row, so the cards
// would not add up: the answer is an error, not a silently short count.
func TestStatisticsRefuseRecordsOutsideTheCatalog(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	u := a.insertUser("u@misol.uz", noon.Add(-time.Hour))
	a.insertStatisticsItem(u, "shirt", `["white"]`, noon.Add(-time.Hour), false, false)
	a.insertOccasionGeneration(u, noon.Add(-time.Hour), "work", 1)
	status := func(page string) int { return a.adminStatistics(token, page, nil).status }
	if w, o := status("wardrobe"), status("outfits"); w != http.StatusOK || o != http.StatusOK {
		t.Fatalf("with catalog records: wardrobe %d, outfits %d, want 200", w, o)
	}
	a.insertStatisticsItem(u, "top", `["white"]`, noon.Add(-time.Hour), false, false)
	if w, o := status("wardrobe"), status("outfits"); w != http.StatusInternalServerError || o != http.StatusOK {
		t.Errorf("with the category top: wardrobe %d, outfits %d, want 500 and 200", w, o)
	}
	a.insertOccasionGeneration(u, noon.Add(-time.Hour), "party", 1)
	if got := a.adminStatistics(token, "outfits", nil); got.status != http.StatusInternalServerError || got.body["code"] != "INTERNAL" {
		t.Errorf("with the occasion party: %d %s, want 500 INTERNAL", got.status, got.raw)
	}
}

// An Admin (not only a Super Admin) reads both pages; a bad period, a
// signed-out caller and a user are refused.
func TestStatisticsRefuseABadPeriodAndAnyoneSignedOut(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.newAdmin(adminEmail, adminPassword)
	a.newAdminWithRole("helper@lookly.uz")
	helper, _ := a.adminFirstSignIn("helper@lookly.uz", adminPassword)
	m := a.mobileRegister(nil)
	for _, page := range []string{"wardrobe", "outfits"} {
		if got := a.adminStatistics(helper, page, nil); got.status != http.StatusOK || section(t, got, "period") == "null" {
			t.Errorf("%s: an Admin: %d %s", page, got.status, got.raw)
		}
		for _, bad := range []string{"1y", "", "TODAY"} {
			got := a.adminStatistics(helper, page, url.Values{"period": {bad}})
			if got.status != http.StatusBadRequest || got.body["code"] != "VALIDATION_ERROR" {
				t.Errorf("%s: period %q: %d %s, want 400 VALIDATION_ERROR", page, bad, got.status, got.raw)
			}
		}
		if got := a.adminStatistics("", page, nil); got.status != http.StatusUnauthorized {
			t.Errorf("%s: signed out: %d %s", page, got.status, got.raw)
		}
		if got := a.do(call{method: http.MethodGet, path: "/api/admin/v1/" + page, mobile: true, bearer: m.accessToken}); got.status != http.StatusUnauthorized {
			t.Errorf("%s: a user: %d %s", page, got.status, got.raw)
		}
	}
}

func TestStatisticsShowNoPrivateData(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	phone := a.mobileRegister(nil)
	id := a.userID(phone.email)
	a.seedPrivateLife(id)
	for _, page := range []string{"wardrobe", "outfits"} {
		for _, period := range []string{"today", "7d", "30d"} {
			got := a.adminStatistics(token, page, url.Values{"period": {period}})
			a.is(got, http.StatusOK, "")
			noPrivateData(t, "the "+page+" statistics of "+period, got, phone.email, id)
		}
	}
}

// Colours stored as text that is not a JSON list are read as no colour,
// as the outfit engine reads them: the item is in the totals and its
// category, not in the colours, and the page still answers.
func TestTheWardrobeColoursReadTextThatIsNotAListAsNoColour(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	u := a.insertUser("u@misol.uz", noon.Add(-time.Hour))
	for _, colors := range []string{`["white"]`, ``, `red,blue`, `"red"`} {
		a.insertStatisticsItem(u, "shirt", colors, noon.Add(-time.Hour), false, false)
	}
	got := a.adminStatistics(token, "wardrobe", nil)
	a.is(got, http.StatusOK, "")
	if want := `{"itemsWithColor":1,"other":{"items":0,"share":0},"top":[{"color":"white","items":1,"share":1}]}`; section(t, got, "colors") != want {
		t.Errorf("colours %s, want %s", section(t, got, "colors"), want)
	}
	if total := got.body["items"].(map[string]any)["total"]; total != 4.0 {
		t.Errorf("total %v, want 4", total)
	}
}

// The periods are [from, to) on the database clock, for the old tables
// (milliseconds, the UTC wall clock) and the newer ones (instants, in
// microseconds): a record at today's first instant is today's, one just
// before is not; yesterday counts until the same time as now (noon), so a
// record at yesterday noon is in neither period. The hours are half-open
// too.
func TestStatisticsPeriodsAreHalfOpen(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	today := noon.Add(-12 * time.Hour)
	yesterdayNoon := today.Add(-12 * time.Hour)
	u := a.insertUser("u@misol.uz", today.AddDate(0, 0, -3))
	item := func(at time.Time) { a.insertStatisticsItem(u, "shirt", `["white"]`, at, false, false) }
	item(today)                                                                    // today, hour 0
	item(today.Add(-time.Millisecond))                                             // yesterday after noon: neither
	item(yesterdayNoon)                                                            // neither
	item(yesterdayNoon.Add(-time.Millisecond))                                     // the period before
	item(today.Add(5 * time.Hour))                                                 // hour 5
	item(today.Add(5*time.Hour - time.Millisecond))                                // hour 4
	a.insertOccasionGeneration(u, today, "work", 1)                                // today
	a.insertOccasionGeneration(u, today.Add(-time.Microsecond), "work", 2)         // neither
	a.insertOccasionGeneration(u, yesterdayNoon, "work", 4)                        // neither
	a.insertOccasionGeneration(u, yesterdayNoon.Add(-time.Microsecond), "work", 8) // before
	o := a.insertStatisticsOutfit(u, today.AddDate(0, 0, -2), today)               // saved today
	a.insertStatisticsOutfit(u, today.AddDate(0, 0, -2), today.Add(-time.Microsecond))
	a.insertStatisticsOutfit(u, today.AddDate(0, 0, -2), yesterdayNoon)
	a.insertStatisticsOutfit(u, today.AddDate(0, 0, -2), yesterdayNoon.Add(-time.Microsecond))
	a.insertFeedback(u, o, "liked", today)
	a.insertFeedback(u, o, "disliked", today.Add(-time.Millisecond))

	w := a.adminStatistics(token, "wardrobe", url.Values{"period": {"today"}})
	a.is(w, http.StatusOK, "")
	if added := jsonOf(t, w.body["items"].(map[string]any)["added"]); added != `{"current":3,"previous":1}` {
		t.Errorf("items added %s, want 3 today and 1 before", added)
	}
	buckets := w.body["series"].(map[string]any)["buckets"].([]any)
	for h, want := range map[int]float64{0: 1, 4: 1, 5: 1} {
		if got := buckets[h].(map[string]any)["itemsAdded"]; got != want {
			t.Errorf("hour %d: %v items, want %v", h, got, want)
		}
	}
	out := a.adminStatistics(token, "outfits", url.Values{"period": {"today"}})
	a.is(out, http.StatusOK, "")
	for name, want := range map[string]string{
		"candidates":   `{"current":1,"previous":8}`,
		"savedOutfits": `{"current":1,"previous":1}`,
		"feedback":     `{"disliked":0,"liked":1,"rejected":0,"saved":0}`,
	} {
		if section(t, out, name) != want {
			t.Errorf("%s %s, want %s", name, section(t, out, name), want)
		}
	}
}

// A blocked account's clothes, candidates and saved outfits are counted;
// a deleted account's are gone with it.
func TestStatisticsCountBlockedAccountsAndNotDeletedOnes(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	morning := noon.Add(-3 * time.Hour)
	for _, email := range []string{"blocked@misol.uz", "gone@misol.uz"} {
		u := a.insertUser(email, morning)
		a.insertStatisticsItem(u, "shirt", `["white"]`, morning, false, false)
		a.insertOccasionGeneration(u, morning, "work", 2)
		a.insertStatisticsOutfit(u, morning, morning)
		if email == "gone@misol.uz" {
			a.exec(`DELETE FROM "User" WHERE id = $1`, u)
		} else {
			a.exec(`UPDATE "User" SET "blockedAt" = $2, "blockedReason" = 'spam' WHERE id = $1`, u, morning.Add(time.Hour).UTC())
		}
	}
	w := a.adminStatistics(token, "wardrobe", url.Values{"period": {"today"}})
	a.is(w, http.StatusOK, "")
	if want := `{"added":{"current":1,"previous":0},"averagePerOwner":1,"owners":1,"total":1}`; section(t, w, "items") != want {
		t.Errorf("items %s, want the blocked account's only: %s", section(t, w, "items"), want)
	}
	o := a.adminStatistics(token, "outfits", url.Values{"period": {"today"}})
	a.is(o, http.StatusOK, "")
	if section(t, o, "candidates") != `{"current":2,"previous":0}` || section(t, o, "savedOutfits") != `{"current":1,"previous":0}` {
		t.Errorf("candidates %s, saved %s, want the blocked account's only", section(t, o, "candidates"), section(t, o, "savedOutfits"))
	}
}
