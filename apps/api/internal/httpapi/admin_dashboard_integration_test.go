//go:build integration

package httpapi_test

import (
	"encoding/json"
	"net/http"
	"net/url"
	"testing"
	"time"

	"lookly/internal/platform"
)

// The dashboard (B8.5, docs/plan/B8.md: Boshqaruv paneli): its counts
// against records counted by hand, per period of Tashkent days.

func (a *api) adminDashboard(token string, query url.Values) answer {
	a.t.Helper()
	path := "/api/admin/v1/dashboard"
	if len(query) > 0 {
		path += "?" + query.Encode()
	}
	return a.do(call{method: http.MethodGet, path: path, contract: "/api/admin/v1/dashboard", cookies: adminCookies(token), headers: a.adminHeaders()})
}

// insertActiveDay records that the user used the app at the given time,
// as a sign-in or a refresh does: the Tashkent day and its first time.
func (a *api) insertActiveDay(userID string, at time.Time) {
	a.t.Helper()
	a.exec(`INSERT INTO "UserActiveDay" ("userId", day, "firstAt") VALUES ($1, $2::date, $3)
		ON CONFLICT ("userId", day) DO UPDATE SET "firstAt" = LEAST("UserActiveDay"."firstAt", EXCLUDED."firstAt")`,
		userID, at.In(tashkentZone).Format("2006-01-02"), at.UTC())
}

// insertDashboardItem adds a wardrobe item added at the given time; analysed says
// whether it was analysed, corrected whether the user corrected it.
func (a *api) insertDashboardItem(userID string, created time.Time, analysed, corrected bool) {
	a.t.Helper()
	var analyzedAt any
	if analysed {
		analyzedAt = created.UTC()
	}
	a.exec(`INSERT INTO "WardrobeItem" (id, "userId", category, "wasCorrected", "createdAt", "updatedAt", "analyzedAt") VALUES ($1, $2, 'top', $3, $4, $4, $5)`,
		platform.NewID(), userID, corrected, created.UTC(), analyzedAt)
}

// insertOutfit adds an outfit stored at the given time and, when savedAt
// is not zero, saved then.
func (a *api) insertOutfit(userID string, created, savedAt time.Time) {
	a.t.Helper()
	var at any
	if !savedAt.IsZero() {
		at = savedAt.UTC()
	}
	a.exec(`INSERT INTO "Outfit" (id, "userId", "isSaved", "savedAt", "createdAt", "updatedAt") VALUES ($1, $2, $3, $4, $5, $5)`,
		platform.NewID(), userID, at != nil, at, created.UTC())
}

func (a *api) insertGeneration(userID string, at time.Time, candidates int) {
	a.t.Helper()
	a.exec(`INSERT INTO "OutfitGeneration" ("at", "userId", occasion, outfits) VALUES ($1, $2, NULL, $3)`, at.UTC(), userID, candidates)
}

// insertMessage adds a message of role to a conversation of its own.
func (a *api) insertMessage(userID, role string, created time.Time) {
	a.t.Helper()
	conversation := platform.NewID()
	a.exec(`INSERT INTO "AiConversation" (id, "userId", "createdAt", "updatedAt") VALUES ($1, $2, $3, $3)`, conversation, userID, created.UTC())
	a.exec(`INSERT INTO "AiMessage" (id, "conversationId", role, content, "createdAt", "replyState")
		VALUES ($1, $2, $3::text, 'matn', $4, CASE WHEN $3::text = 'user' THEN 'answered' END)`,
		platform.NewID(), conversation, role, created.UTC())
}

// section is a member of the answer's body as compact JSON.
func section(t *testing.T, got answer, name string) string {
	t.Helper()
	return jsonOf(t, got.body[name])
}

func TestTheDashboardCountsThePeriodsRecords(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	today := noon.Add(-12 * time.Hour) // the Tashkent day's start
	at := func(days int, hour, minute int) time.Time {
		return today.AddDate(0, 0, -days).Add(time.Duration(hour)*time.Hour + time.Duration(minute)*time.Minute)
	}

	// Accounts: two today (01:10 and 09:30), yesterday before and after
	// noon, three, eight and forty days ago.
	u1 := a.insertUser("u1@misol.uz", at(0, 1, 10))
	a.insertUser("u2@misol.uz", at(0, 9, 30))
	a.insertUser("u3@misol.uz", at(1, 11, 0))
	a.insertUser("u4@misol.uz", at(1, 13, 0))
	u5 := a.insertUser("u5@misol.uz", at(3, 1, 0))
	u6 := a.insertUser("u6@misol.uz", at(8, 1, 0))
	u7 := a.insertUser("u7@misol.uz", at(40, 1, 0))
	// Active: u1 twice today (one user), u5 yesterday before noon, u6 ten
	// days ago, u7 twenty days ago and (in the 30 days before 30 kun)
	// forty-five days ago.
	a.insertActiveDay(u1, at(0, 2, 0))
	a.insertActiveDay(u1, at(0, 3, 0))
	a.insertActiveDay(u5, at(1, 10, 0))
	a.insertActiveDay(u6, at(10, 1, 0))
	a.insertActiveDay(u7, at(20, 1, 0))
	a.insertActiveDay(u7, at(45, 1, 0))
	a.seedAICalls(
		aiCall{at(0, 1, 30), "stylist_chat", "openai", "gpt-5-mini", "ok", "", 1000, 1000, 200, "0.004"},
		aiCall{at(0, 1, 40), "clothing_analysis", "openai", "gpt-5", "error", "rate_limited", 200, 0, 0, ""},
		aiCall{at(3, 2, 0), "outfit_explanation", "openai", "gpt-5-mini", "ok", "", 2000, 500, 100, "0.001"},
		aiCall{at(8, 2, 0), "color_analysis", "deterministic", "color-analysis-v2", "ok", "", 50, 0, 0, ""},
	)
	// Items: today two analysed (one corrected) and one not; three days
	// ago one corrected; ten days ago one analysed.
	a.insertDashboardItem(u1, at(0, 2, 0), true, true)
	a.insertDashboardItem(u1, at(0, 3, 0), true, false)
	a.insertDashboardItem(u1, at(0, 4, 0), false, false)
	a.insertDashboardItem(u5, at(3, 2, 0), true, true)
	a.insertDashboardItem(u6, at(10, 2, 0), true, false)
	a.insertGeneration(u1, at(0, 5, 0), 3)
	a.insertGeneration(u5, at(3, 5, 0), 2)
	a.insertGeneration(u6, at(10, 5, 0), 5)
	a.insertOutfit(u1, at(0, 6, 0), at(0, 6, 0))
	a.insertOutfit(u1, at(0, 6, 30), time.Time{}) // not saved: not counted
	a.insertOutfit(u5, at(3, 6, 0), at(3, 6, 0))
	// Stored forty days ago, saved today: today's.
	a.insertOutfit(u7, at(40, 2, 0), at(0, 8, 0))
	a.insertMessage(u1, "user", at(0, 7, 0))
	a.insertMessage(u1, "assistant", at(0, 7, 1)) // the stylist's: not counted
	a.insertMessage(u5, "user", at(3, 7, 0))

	figures := func(calls, failures int, share, avg any, in, out int, cost any) json.RawMessage {
		return json.RawMessage(jsonOf(t, map[string]any{"calls": calls, "failures": failures, "failureShare": share, "avgLatencyMs": avg, "inputTokens": in, "outputTokens": out, "costUsd": cost}))
	}
	noCalls := figures(0, 0, nil, nil, 0, 0, 0)
	users := func(total, newNow, newBefore, activeNow int, activeBefore any) string {
		return jsonOf(t, map[string]any{"total": total,
			"newUsers": map[string]any{"current": newNow, "previous": newBefore},
			"active":   map[string]any{"current": activeNow, "previous": activeBefore}})
	}
	corrections := func(analysed, corrected int, share any) string {
		return jsonOf(t, map[string]any{"analysedItems": analysed, "correctedItems": corrected, "correctedShare": share})
	}
	activity := func(items, candidates, saved, messages int) string {
		return jsonOf(t, map[string]any{"itemsAdded": items, "candidatesShown": candidates, "savedOutfits": saved, "stylistMessages": messages})
	}
	// bucket is a bucket's start with its new users and the calls of the
	// five parts in the contract's order (the purchase check's, BA2, has
	// none here).
	bucket := func(start time.Time, newUsers int, clothing, outfit, stylist, color int) map[string]any {
		return map[string]any{"start": start.UTC().Format(time.RFC3339), "newUsers": newUsers, "aiCalls": []any{
			map[string]any{"feature": "clothing_analysis", "calls": clothing},
			map[string]any{"feature": "outfit_explanation", "calls": outfit},
			map[string]any{"feature": "stylist_chat", "calls": stylist},
			map[string]any{"feature": "color_analysis", "calls": color},
			map[string]any{"feature": "purchase_check", "calls": 0},
		}}
	}

	// Today until noon against yesterday until noon.
	day := a.adminDashboard(token, url.Values{"period": {"today"}})
	a.is(day, http.StatusOK, "")
	if want := jsonOf(t, map[string]any{"key": "today", "from": today.UTC().Format(time.RFC3339), "to": noon.UTC().Format(time.RFC3339)}); section(t, day, "period") != want {
		t.Errorf("today's period %s, want %s", section(t, day, "period"), want)
	}
	// New: u1, u2; yesterday until noon u3 (u4 came after noon). Active:
	// u1; yesterday until noon u5.
	if want := users(7, 2, 1, 1, 1); section(t, day, "users") != want {
		t.Errorf("today's users %s, want %s", section(t, day, "users"), want)
	}
	// Two calls, one failed; (1000+200)/2 ms.
	if want := jsonOf(t, map[string]any{"current": figures(2, 1, 0.5, 600, 1000, 200, 0.004), "previous": noCalls}); section(t, day, "ai") != want {
		t.Errorf("today's AI %s, want %s", section(t, day, "ai"), want)
	}
	// 13 hours, 00:00 to 12:00: u1 and both calls at 01:00, u2 at 09:00.
	var hours []any
	for h := range 13 {
		switch h {
		case 1:
			hours = append(hours, bucket(today.Add(time.Hour), 1, 1, 0, 1, 0))
		case 9:
			hours = append(hours, bucket(today.Add(9*time.Hour), 1, 0, 0, 0, 0))
		default:
			hours = append(hours, bucket(today.Add(time.Duration(h)*time.Hour), 0, 0, 0, 0, 0))
		}
	}
	if want := jsonOf(t, map[string]any{"unit": "hour", "buckets": hours}); section(t, day, "series") != want {
		t.Errorf("today's series:\n%s\nwant:\n%s", section(t, day, "series"), want)
	}
	if want := corrections(2, 1, 0.5); section(t, day, "corrections") != want {
		t.Errorf("today's corrections %s, want %s", section(t, day, "corrections"), want)
	}
	if want := activity(3, 3, 2, 1); section(t, day, "activity") != want {
		t.Errorf("today's activity %s, want %s", section(t, day, "activity"), want)
	}
	// The budget card is the AI centre's.
	centre := a.adminAI(token, url.Values{"period": {"today"}})
	a.is(centre, http.StatusOK, "")
	if section(t, day, "budget") != section(t, centre, "budget") {
		t.Errorf("the dashboard's budget %s, the AI centre's %s", section(t, day, "budget"), section(t, centre, "budget"))
	}

	// 7 kun (the default) against the 7 days before until the same time.
	week := a.adminDashboard(token, nil)
	a.is(week, http.StatusOK, "")
	if week.body["period"].(map[string]any)["key"] != "7d" || week.body["period"].(map[string]any)["from"] != today.AddDate(0, 0, -6).UTC().Format(time.RFC3339) {
		t.Errorf("the week %v", week.body["period"])
	}
	// New: u1 to u5; before: u6. Active: u1, u5; before: u6.
	if want := users(7, 5, 1, 2, 1); section(t, week, "users") != want {
		t.Errorf("the week's users %s, want %s", section(t, week, "users"), want)
	}
	if want := jsonOf(t, map[string]any{
		"current":  figures(3, 1, 1.0/3, 1067, 1500, 300, 0.005),
		"previous": figures(1, 0, 0, 50, 0, 0, 0),
	}); section(t, week, "ai") != want {
		t.Errorf("the week's AI %s, want %s", section(t, week, "ai"), want)
	}
	days := []any{
		bucket(today.AddDate(0, 0, -6), 0, 0, 0, 0, 0),
		bucket(today.AddDate(0, 0, -5), 0, 0, 0, 0, 0),
		bucket(today.AddDate(0, 0, -4), 0, 0, 0, 0, 0),
		bucket(today.AddDate(0, 0, -3), 1, 0, 1, 0, 0),
		bucket(today.AddDate(0, 0, -2), 0, 0, 0, 0, 0),
		bucket(today.AddDate(0, 0, -1), 2, 0, 0, 0, 0),
		bucket(today, 2, 1, 0, 1, 0),
	}
	if want := jsonOf(t, map[string]any{"unit": "day", "buckets": days}); section(t, week, "series") != want {
		t.Errorf("the week's series:\n%s\nwant:\n%s", section(t, week, "series"), want)
	}
	if want := corrections(3, 2, 2.0/3); section(t, week, "corrections") != want {
		t.Errorf("the week's corrections %s, want %s", section(t, week, "corrections"), want)
	}
	if want := activity(4, 5, 3, 2); section(t, week, "activity") != want {
		t.Errorf("the week's activity %s, want %s", section(t, week, "activity"), want)
	}

	// 30 kun against the 30 days before until the same time.
	month := a.adminDashboard(token, url.Values{"period": {"30d"}})
	a.is(month, http.StatusOK, "")
	// New: u1 to u6; before: u7. Active: u1, u5, u6, u7; before: u7.
	if want := users(7, 6, 1, 4, 1); section(t, month, "users") != want {
		t.Errorf("the month's users %s, want %s", section(t, month, "users"), want)
	}
	series := month.body["series"].(map[string]any)
	buckets := series["buckets"].([]any)
	if series["unit"] != "day" || len(buckets) != 30 || buckets[0].(map[string]any)["start"] != today.AddDate(0, 0, -29).UTC().Format(time.RFC3339) {
		t.Errorf("the month's series: unit %v, %d buckets, first %v", series["unit"], len(buckets), buckets[0])
	}
	if want := jsonOf(t, bucket(today.AddDate(0, 0, -8), 1, 0, 0, 0, 1)); jsonOf(t, buckets[21]) != want {
		t.Errorf("eight days ago %s, want %s", jsonOf(t, buckets[21]), want)
	}
	if want := corrections(4, 2, 0.5); section(t, month, "corrections") != want {
		t.Errorf("the month's corrections %s, want %s", section(t, month, "corrections"), want)
	}
	if want := activity(5, 10, 3, 2); section(t, month, "activity") != want {
		t.Errorf("the month's activity %s, want %s", section(t, month, "activity"), want)
	}
}

// With nothing recorded every count is 0 and every share null, so the
// panel can say "Hozircha ma’lumot yo‘q"; the series still has its buckets.
func TestAnEmptyDashboardMeasuresZerosAndNoShare(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	got := a.adminDashboard(token, url.Values{"period": {"today"}})
	a.is(got, http.StatusOK, "")
	if want := `{"active":{"current":0,"previous":0},"newUsers":{"current":0,"previous":0},"total":0}`; section(t, got, "users") != want {
		t.Errorf("users %s, want %s", section(t, got, "users"), want)
	}
	if want := `{"analysedItems":0,"correctedItems":0,"correctedShare":null}`; section(t, got, "corrections") != want {
		t.Errorf("corrections %s, want %s", section(t, got, "corrections"), want)
	}
	if want := `{"candidatesShown":0,"itemsAdded":0,"savedOutfits":0,"stylistMessages":0}`; section(t, got, "activity") != want {
		t.Errorf("activity %s, want %s", section(t, got, "activity"), want)
	}
	current := got.body["ai"].(map[string]any)["current"].(map[string]any)
	if current["calls"] != 0.0 || current["failureShare"] != nil || current["avgLatencyMs"] != nil || current["costUsd"] != 0.0 {
		t.Errorf("AI %v", current)
	}
	if buckets := got.body["series"].(map[string]any)["buckets"].([]any); len(buckets) != 13 {
		t.Errorf("%d hours until noon, want 13", len(buckets))
	}
	budget := got.body["budget"].(map[string]any)
	if budget["month"] != noon.Format("2006-01") || budget["budgetUsd"] != nil || budget["share"] != nil {
		t.Errorf("budget %v", budget)
	}
}

// The periods are [from, to) on the database clock: an account created at
// today's first instant is today's, one a millisecond before (the column
// keeps milliseconds) is yesterday's; yesterday is counted until the same time as now. An Admin
// (not only a Super Admin) reads the dashboard.
func TestTheDashboardPeriodsAreHalfOpenAndTheSameLength(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	a.newAdmin(adminEmail, adminPassword)
	a.newAdminWithRole("helper@lookly.uz")
	token, _ := a.adminFirstSignIn("helper@lookly.uz", adminPassword)
	today := noon.Add(-12 * time.Hour)
	a.insertUser("first@misol.uz", today)                                 // today
	a.insertUser("last@misol.uz", today.Add(-time.Millisecond))           // yesterday, after noon
	a.insertUser("noon@misol.uz", today.Add(-12*time.Hour))               // yesterday at noon: not before it
	a.insertUser("before@misol.uz", today.Add(-12*time.Hour-time.Second)) // yesterday before noon
	// The hours are half-open too: 05:00:00.000 is the fifth hour's, a
	// millisecond before is the fourth's; an AI call (microseconds kept)
	// at 09:00 is the ninth's, a microsecond before the eighth's.
	a.insertUser("five@misol.uz", today.Add(5*time.Hour))
	a.insertUser("four@misol.uz", today.Add(5*time.Hour-time.Millisecond))
	call := func(at time.Time) aiCall {
		return aiCall{at, "stylist_chat", "openai", "gpt-5-mini", "ok", "", 100, 10, 10, "0.001"}
	}
	a.seedAICalls(call(today.Add(9*time.Hour)), call(today.Add(9*time.Hour-time.Microsecond)))
	got := a.adminDashboard(token, url.Values{"period": {"today"}})
	a.is(got, http.StatusOK, "")
	newUsers := got.body["users"].(map[string]any)["newUsers"]
	if want := `{"current":3,"previous":1}`; jsonOf(t, newUsers) != want {
		t.Errorf("new users %s, want %s", jsonOf(t, newUsers), want)
	}
	if total := got.body["users"].(map[string]any)["total"]; total != 6.0 {
		t.Errorf("total %v, want every account (6)", total)
	}
	buckets := got.body["series"].(map[string]any)["buckets"].([]any)
	hour := func(h int) (any, any) {
		b := buckets[h].(map[string]any)
		return b["newUsers"], b["aiCalls"].([]any)[2].(map[string]any)["calls"] // stylist_chat
	}
	for h, want := range map[int][2]float64{0: {1, 0}, 4: {1, 0}, 5: {1, 0}, 8: {0, 1}, 9: {0, 1}} {
		if users, calls := hour(h); users != want[0] || calls != want[1] {
			t.Errorf("hour %d: %v new users, %v stylist calls; want %v", h, users, calls, want)
		}
	}
}

// A user's private life is nowhere in the answers (the plan's privacy
// check of every admin answer): counts only, for every period.
func TestTheDashboardShowsNoPrivateData(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	phone := a.mobileRegister(nil)
	id := a.userID(phone.email)
	a.seedPrivateLife(id)
	a.insertMessage(id, "user", time.Now())
	for _, period := range []string{"today", "7d", "30d"} {
		got := a.adminDashboard(token, url.Values{"period": {period}})
		a.is(got, http.StatusOK, "")
		noPrivateData(t, "the dashboard of "+period, got, phone.email, id, "matn")
	}
}

// A user is active in a period when they used the app in it: yesterday
// only after noon is not "yesterday until noon"; twice yesterday counts
// once. For 30 kun the 30 days before start 59 days back and end 29.5 days
// back: 59 days ago is in them, 60 days ago is not; 30 days ago before noon
// is in them, after noon is in neither period.
func TestTheDashboardsActiveUsersAreThoseWhoUsedTheAppInThePeriod(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	today := noon.Add(-12 * time.Hour)
	day := func(days, hour int) time.Time { return today.AddDate(0, 0, -days).Add(time.Duration(hour) * time.Hour) }
	user := func(name string, active ...time.Time) {
		id := a.insertUser(name+"@misol.uz", day(70, 1))
		for _, at := range active {
			a.insertActiveDay(id, at)
		}
	}
	user("afternoon", day(1, 14))         // yesterday after noon only
	user("twice", day(1, 10), day(1, 14)) // yesterday before noon (first) and after
	user("edge", day(1, 12))              // yesterday at noon: not before it
	user("in59", day(59, 0))              // the 30 days before: their first day
	user("out60", day(60, 23))            // before them
	user("morning30", day(30, 11))        // their last day, before noon
	user("evening30", day(30, 13))        // after noon: in neither period
	active := func(period string) string {
		got := a.adminDashboard(token, url.Values{"period": {period}})
		a.is(got, http.StatusOK, "")
		return jsonOf(t, got.body["users"].(map[string]any)["active"])
	}
	// Today: nobody; yesterday until noon: twice.
	if got, want := active("today"), `{"current":0,"previous":1}`; got != want {
		t.Errorf("today: active %s, want %s", got, want)
	}
	// 30 kun (from 29 days back): afternoon, twice, edge; before: in59,
	// morning30.
	if got, want := active("30d"), `{"current":3,"previous":2}`; got != want {
		t.Errorf("30 kun: active %s, want %s", got, want)
	}
}

// A blocked account is in the total; a deleted one leaves nothing: not in
// the total, the new users or the active users.
func TestTheDashboardCountsBlockedAccountsAndNotDeletedOnes(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	morning := noon.Add(-3 * time.Hour)
	blocked := a.insertUser("blocked@misol.uz", morning)
	a.insertActiveDay(blocked, morning)
	a.exec(`UPDATE "User" SET "blockedAt" = $2, "blockedReason" = 'spam' WHERE id = $1`, blocked, morning.Add(time.Hour).UTC())
	gone := a.insertUser("gone@misol.uz", morning)
	a.insertActiveDay(gone, morning)
	a.exec(`DELETE FROM "User" WHERE id = $1`, gone)
	got := a.adminDashboard(token, url.Values{"period": {"today"}})
	a.is(got, http.StatusOK, "")
	if want := `{"active":{"current":1,"previous":0},"newUsers":{"current":1,"previous":0},"total":1}`; section(t, got, "users") != want {
		t.Errorf("users %s, want the blocked account only: %s", section(t, got, "users"), want)
	}
}

func TestTheDashboardRefusesABadPeriodAndAnyoneSignedOut(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	for _, bad := range []string{"1y", "", "TODAY"} {
		got := a.adminDashboard(token, url.Values{"period": {bad}})
		if got.status != http.StatusBadRequest || got.body["code"] != "VALIDATION_ERROR" {
			t.Errorf("period %q: %d %s, want 400 VALIDATION_ERROR", bad, got.status, got.raw)
		}
	}
	if got := a.adminDashboard("", nil); got.status != http.StatusUnauthorized {
		t.Errorf("signed out: %d %s", got.status, got.raw)
	}
	m := a.mobileRegister(nil)
	if got := a.do(call{method: http.MethodGet, path: "/api/admin/v1/dashboard", mobile: true, bearer: m.accessToken}); got.status != http.StatusUnauthorized {
		t.Errorf("a user: %d %s", got.status, got.raw)
	}
}
