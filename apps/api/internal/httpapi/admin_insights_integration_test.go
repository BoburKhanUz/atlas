//go:build integration

package httpapi_test

import (
	"fmt"
	"net/http"
	"net/url"
	"strings"
	"testing"
	"time"

	"lookly/internal/admin"
	"lookly/internal/platform"
)

// The admin insights (P1, docs/plan/P1-admin-insights.md): the user
// analytics, the AI centre's latency and error codes and the client error
// statistics, against records counted by hand.

func (a *api) adminInsight(token, page string, query url.Values) answer {
	a.t.Helper()
	path := "/api/admin/v1/" + page
	if len(query) > 0 {
		path += "?" + query.Encode()
	}
	return a.do(call{method: http.MethodGet, path: path, contract: "/api/admin/v1/" + page, cookies: adminCookies(token), headers: a.adminHeaders()})
}

// insertSession adds a session of a family of client created at the given
// time.
func (a *api) insertSession(userID, client string, created time.Time) {
	a.t.Helper()
	family := platform.NewID()
	a.exec(`INSERT INTO "SessionFamily" (id, "userId", "clientType", "createdAt", "absoluteExpiresAt") VALUES ($1, $2, $3, $4::timestamp, $4::timestamp + interval '90 days')`,
		family, userID, client, created.UTC())
	a.exec(`INSERT INTO "Session" (id, "userId", "tokenHash", "expiresAt", "createdAt", "familyId") VALUES ($1, $2, $1, $3::timestamp + interval '30 days', $3::timestamp, $4)`,
		platform.NewID(), userID, created.UTC(), family)
}

func TestTheAnalyticsCountTheThirtyDays(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	today := noon.Add(-12 * time.Hour) // the Tashkent day's start
	at := func(days int) time.Time { return today.AddDate(0, 0, -days).Add(2 * time.Hour) }
	day := func(days int) string { return today.AddDate(0, 0, -days).Format("2006-01-02") }

	u1 := a.insertUser("u1@misol.uz", at(40)) // signed up 40 days ago
	u2 := a.insertUser("u2@misol.uz", at(10))
	u3 := a.insertUser("u3@misol.uz", at(0))
	u4 := a.insertUser("u4@misol.uz", at(45))
	for _, d := range []int{0, 3, 10} {
		a.insertActiveDay(u1, at(d))
	}
	// u2 came back the day after signing up and a week after.
	for _, d := range []int{10, 9, 3} {
		a.insertActiveDay(u2, at(d))
	}
	a.insertActiveDay(u3, at(0))
	a.insertActiveDay(u4, at(35)) // before the 30 days

	a.insertSession(u1, "web", at(2))
	a.insertSession(u1, "mobile", at(5))
	a.insertSession(u2, "mobile", at(31)) // before the 30 days

	// The funnel's accounts are u2 and u3.
	a.exec(`INSERT INTO "UserProfile" (id, "userId", "updatedAt") VALUES ($1, $2, now())`, platform.NewID(), u2)
	a.insertDashboardItem(u2, at(9), false, false)
	a.insertGeneration(u3, at(0), 3)
	a.insertOutfit(u2, at(9), at(9))
	a.insertOutfit(u3, at(0), time.Time{}) // not saved
	a.insertMessage(u3, "user", at(0))
	a.insertMessage(u2, "assistant", at(9)) // not a message to the stylist
	a.insertDashboardItem(u1, at(3), false, false)

	got := a.adminInsight(token, "analytics", nil)
	a.is(got, http.StatusOK, "")
	if got.body["from"] != day(29) || got.body["to"] != noon.UTC().Format(time.RFC3339) {
		t.Errorf("from %v to %v", got.body["from"], got.body["to"])
	}
	// Today u1 and u3; in 7 days also u2; the same 3 in 30 days, with 7
	// active days among them.
	if want := jsonOf(t, map[string]any{"today": 2, "week": 3, "month": 3, "stickiness": 7.0 / 30 / 3}); section(t, got, "activeUsers") != want {
		t.Errorf("active users %s, want %s", section(t, got, "activeUsers"), want)
	}
	days := got.body["days"].([]any)
	if len(days) != 30 {
		t.Fatalf("%d days", len(days))
	}
	want := map[int]map[string]any{
		0: {"day": day(0), "active": 2, "newUsers": 1}, 3: {"day": day(3), "active": 2, "newUsers": 0},
		9: {"day": day(9), "active": 1, "newUsers": 0}, 10: {"day": day(10), "active": 2, "newUsers": 1},
		29: {"day": day(29), "active": 0, "newUsers": 0},
	}
	for ago, w := range want {
		if g := jsonOf(t, days[29-ago]); g != jsonOf(t, w) {
			t.Errorf("%d days ago: %s, want %s", ago, g, jsonOf(t, w))
		}
	}

	retention := got.body["retention"].([]any)
	if len(retention) != 8 {
		t.Fatalf("%d cohorts", len(retention))
	}
	none := map[string]any{"users": nil, "share": nil}
	measured := func(users, size int) map[string]any {
		return map[string]any{"users": users, "share": float64(users) / float64(size)}
	}
	cohort := func(n int, size int, d1, d7, d30 map[string]any) map[string]any {
		// Cohort n (0 the oldest) starts 56 - 7n days ago.
		return map[string]any{"from": day(56 - 7*n), "to": day(50 - 7*n), "size": size, "day1": d1, "day7": d7, "day30": d30}
	}
	empty := func(n int) map[string]any {
		r := cohort(n, 0, map[string]any{"users": 0, "share": nil}, map[string]any{"users": 0, "share": nil}, map[string]any{"users": 0, "share": nil})
		if 50-7*n-30 < 1 {
			r["day30"] = none
		}
		return r
	}
	wantCohorts := []map[string]any{
		// The newest week (7 to 1 days ago): no day of it has ended for
		// all, so nothing is measured.
		cohort(7, 0, none, none, none),
		// u2 (10 days ago) came back after 1 and 7 days; day 30 is ahead.
		cohort(6, 1, measured(1, 1), measured(1, 1), none),
		empty(5), empty(4), empty(3),
		// u1 (40 days ago) came back after 30 days only.
		cohort(2, 1, measured(0, 1), measured(0, 1), measured(1, 1)),
		// u4 (45 days ago) never came back.
		cohort(1, 1, measured(0, 1), measured(0, 1), measured(0, 1)),
		empty(0),
	}
	for i, w := range wantCohorts {
		if g := jsonOf(t, retention[i]); g != jsonOf(t, w) {
			t.Errorf("cohort %d: %s\nwant %s", i, g, jsonOf(t, w))
		}
	}

	if want := `{"mobile":1,"web":1}`; section(t, got, "clients") != want {
		t.Errorf("clients %s, want %s", section(t, got, "clients"), want)
	}
	step := func(name string, users int) map[string]any {
		return map[string]any{"step": name, "users": users, "share": float64(users) / 2}
	}
	if want := jsonOf(t, []any{step("registered", 2), step("profile", 1), step("wardrobe", 1), step("outfit", 1), step("saved", 1), step("stylist", 1)}); section(t, got, "funnel") != want {
		t.Errorf("funnel %s\nwant %s", section(t, got, "funnel"), want)
	}
}

// insertPurchaseCheck adds a buying advisor's check made at the given time,
// in a state, added to the wardrobe or not.
func (a *api) insertPurchaseCheck(userID string, created time.Time, state string, added bool) {
	a.t.Helper()
	id := platform.NewID()
	a.exec(`INSERT INTO "PurchaseCheck" (id, "userId", state, reason, "storageKey", "displayKey", "thumbnailKey", width, height, "mimeType", bytes, sha256, sample, "hintName",
			category, "analyzedAt", "boughtAt", "createdAt", "updatedAt")
		VALUES ($1, $2, $3, CASE $3 WHEN 'failed' THEN 'ai_unavailable' WHEN 'rejected' THEN 'unclear' END, 'k/' || $1, 'k/' || $1 || '_display', 'k/' || $1 || '_thumb', 600, 800, 'image/webp', 1, $1, decode(repeat('00', 3072), 'hex'), 'photo.jpg',
			CASE WHEN $3 = 'ready' THEN 'shirt' END, CASE WHEN $3 = 'ready' THEN $4::timestamp END, CASE WHEN $5 THEN $4::timestamp END, $4::timestamp, $4::timestamp)`,
		id, userID, state, created.UTC(), added)
}

// The buying advisor's checks are counted by the Tashkent day they were
// made, over the 7 days a check is kept; the share added with "Sotib oldim"
// is of the analysed ones.
func TestTheAnalyticsCountThePurchaseChecksOfTheWeek(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	today := noon.Add(-12 * time.Hour)
	day := func(days int) string { return today.AddDate(0, 0, -days).Format("2006-01-02") }
	u := a.insertUser("pc@misol.uz", today.AddDate(0, 0, -20))
	a.insertPurchaseCheck(u, today.Add(time.Minute), "ready", true) // today, just after the Tashkent midnight
	a.insertPurchaseCheck(u, today.Add(2*time.Hour), "ready", false)
	a.insertPurchaseCheck(u, today.Add(3*time.Hour), "failed", false)
	a.insertPurchaseCheck(u, today.Add(4*time.Hour), "analysing", false)
	a.insertPurchaseCheck(u, today.Add(-time.Minute), "ready", true)                      // yesterday, just before midnight
	a.insertPurchaseCheck(u, today.AddDate(0, 0, -6).Add(time.Minute), "rejected", false) // the first day
	a.insertPurchaseCheck(u, today.AddDate(0, 0, -6).Add(-time.Minute), "ready", true)    // before the 7 days

	got := a.adminInsight(token, "analytics", nil)
	a.is(got, http.StatusOK, "")
	pcDay := func(ago, checks, ready, added int) map[string]any {
		return map[string]any{"day": day(ago), "checks": checks, "ready": ready, "added": added}
	}
	want := map[string]any{
		"days":   []any{pcDay(6, 1, 0, 0), pcDay(5, 0, 0, 0), pcDay(4, 0, 0, 0), pcDay(3, 0, 0, 0), pcDay(2, 0, 0, 0), pcDay(1, 1, 1, 1), pcDay(0, 4, 2, 1)},
		"checks": 6, "ready": 3, "added": 2, "addedShare": 2.0 / 3,
	}
	if g := section(t, got, "purchaseChecks"); g != jsonOf(t, want) {
		t.Errorf("purchase checks %s\nwant %s", g, jsonOf(t, want))
	}
}

func TestTheAnalyticsOfAnEmptyAppShowNothingToMeasure(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.databaseAtNoon()
	token := a.signedInAdmin()
	got := a.adminInsight(token, "analytics", nil)
	a.is(got, http.StatusOK, "")
	if want := `{"month":0,"stickiness":null,"today":0,"week":0}`; section(t, got, "activeUsers") != want {
		t.Errorf("active users %s", section(t, got, "activeUsers"))
	}
	for _, s := range got.body["funnel"].([]any) {
		if s.(map[string]any)["users"] != 0.0 || s.(map[string]any)["share"] != nil {
			t.Errorf("funnel step %v", s)
		}
	}
	pc := got.body["purchaseChecks"].(map[string]any)
	if len(pc["days"].([]any)) != 7 || pc["checks"] != 0.0 || pc["ready"] != 0.0 || pc["added"] != 0.0 || pc["addedShare"] != nil {
		t.Errorf("purchase checks %v", pc)
	}
}

func TestTheAICentreGivesTheLatencyAndTheErrorCodes(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	today := noon.Add(-12 * time.Hour)
	at := func(days, minute int) time.Time {
		return today.AddDate(0, 0, -days).Add(time.Hour + time.Duration(minute)*time.Minute)
	}
	a.seedAICalls(
		aiCall{at(0, 1), "stylist_chat", "openai", "m", "ok", "", 400, 1, 1, "0.001"},
		aiCall{at(0, 2), "stylist_chat", "openai", "m", "ok", "", 100, 1, 1, "0.001"},
		aiCall{at(0, 3), "stylist_chat", "openai", "m", "ok", "", 300, 1, 1, "0.001"},
		aiCall{at(0, 4), "stylist_chat", "openai", "m", "ok", "", 200, 1, 1, "0.001"},
		aiCall{at(0, 5), "clothing_analysis", "openai", "m", "ok", "", 1000, 1, 1, "0.001"},
		aiCall{at(0, 6), "stylist_chat", "openai", "m", "error", "rate_limited", 50, 0, 0, ""},
		aiCall{at(0, 7), "stylist_chat", "openai", "m", "error", "rate_limited", 60, 0, 0, ""},
		aiCall{at(0, 8), "clothing_analysis", "openai", "m", "timeout", "timeout", 30000, 0, 0, ""},
		aiCall{at(0, 9), "outfit_explanation", "openai", "m", "error", "", 70, 0, 0, ""},
		// Not failures: the user left, a selfie that could not be used.
		aiCall{at(0, 10), "stylist_chat", "openai", "m", "error", "cancelled", 80, 0, 0, ""},
		aiCall{at(0, 11), "color_analysis", "deterministic", "c", "error", "invalid_request", 5, 0, 0, ""},
		// Eight days ago: outside 7 kun.
		aiCall{at(8, 1), "stylist_chat", "openai", "m", "ok", "", 9000, 1, 1, "0.001"},
		aiCall{at(8, 2), "stylist_chat", "openai", "m", "error", "server_error", 10, 0, 0, ""},
	)
	got := a.adminAI(token, url.Values{"period": {"7d"}})
	a.is(got, http.StatusOK, "")
	latency := map[string]map[string]any{
		"stylist_chat":      {"feature": "stylist_chat", "calls": 4, "p50Ms": 200, "p95Ms": 400},
		"clothing_analysis": {"feature": "clothing_analysis", "calls": 1, "p50Ms": 1000, "p95Ms": 1000},
	}
	var wantLatency []any
	for _, p := range got.body["parts"].([]any) {
		f := p.(map[string]any)["feature"].(string)
		if l, ok := latency[f]; ok {
			wantLatency = append(wantLatency, l)
		} else {
			wantLatency = append(wantLatency, map[string]any{"feature": f, "calls": 0, "p50Ms": nil, "p95Ms": nil})
		}
	}
	if section(t, got, "latency") != jsonOf(t, wantLatency) {
		t.Errorf("latency %s\nwant %s", section(t, got, "latency"), jsonOf(t, wantLatency))
	}
	if want := jsonOf(t, []any{
		map[string]any{"feature": "stylist_chat", "outcome": "error", "errorCode": "rate_limited", "calls": 2},
		map[string]any{"feature": "clothing_analysis", "outcome": "timeout", "errorCode": "timeout", "calls": 1},
		map[string]any{"feature": "outfit_explanation", "outcome": "error", "errorCode": "unknown", "calls": 1},
	}); section(t, got, "errorCodes") != want {
		t.Errorf("error codes %s\nwant %s", section(t, got, "errorCodes"), want)
	}
}

// clientReport is a report with the members given over the defaults.
func clientReport(members map[string]any) map[string]any {
	r := map[string]any{"platform": "android", "appVersion": "1.2.0+15", "kind": "flutter", "errorType": "StateError", "message": "Bad state"}
	for k, v := range members {
		r[k] = v
	}
	return r
}

func TestClientErrorsAreStoredWithoutStackAndCounted(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	today := noon.Add(-12 * time.Hour)

	a.is(a.do(call{path: reportsPath, body: map[string]any{"reports": []any{
		clientReport(map[string]any{"message": "Bad state for aziza@example.uz", "stack": "#0 main (package:lookly/main.dart:1)", "route": "/wardrobe/item/cm0abcdefghijklmnop12?x=1", "osVersion": "Android 14", "occurredAt": "2026-11-28T07:00Z"}),
		clientReport(map[string]any{"message": "Bad state for aziza@example.uz"}),
		clientReport(map[string]any{"platform": "ios", "appVersion": "1.1.0+9", "kind": "dart", "errorType": "TypeError", "message": "null", "fatal": true}),
	}}}), http.StatusOK, "")
	stored := query[string](a, `SELECT jsonb_agg(to_jsonb(e) - 'id' - 'at' ORDER BY e.id)::text FROM "ClientError" e`)
	want := `[{"kind": "flutter", "fatal": false, "route": "/wardrobe/item/:id", "message": "Bad state for [REDACTED_EMAIL]", "platform": "android", "errorType": "StateError", "osVersion": "Android 14", "appVersion": "1.2.0+15", "occurredAt": "2026-11-28T07:00:00+00:00"}, ` +
		`{"kind": "flutter", "fatal": false, "route": null, "message": "Bad state for [REDACTED_EMAIL]", "platform": "android", "errorType": "StateError", "osVersion": null, "appVersion": "1.2.0+15", "occurredAt": null}, ` +
		`{"kind": "dart", "fatal": true, "route": null, "message": "null", "platform": "ios", "errorType": "TypeError", "osVersion": null, "appVersion": "1.1.0+9", "occurredAt": null}]`
	if stored != want {
		t.Errorf("stored %s\nwant %s", stored, want)
	}
	if n := query[int](a, `SELECT count(*)::int FROM "ClientError" WHERE "at" = $1`, noon.UTC()); n != 3 {
		t.Errorf("%d reports received at the database clock's now", n)
	}
	// A report of 3 days ago and one of 9 days ago (the 7 days before).
	a.exec(`INSERT INTO "ClientError" ("at", platform, kind, fatal, "appVersion", "errorType", message) VALUES
		($1, 'web', 'web_error', false, 'web', 'TypeError', 'x is undefined'), ($2, 'web', 'web_error', false, 'web', 'TypeError', 'x is undefined')`,
		today.AddDate(0, 0, -3).Add(time.Hour).UTC(), today.AddDate(0, 0, -9).Add(time.Hour).UTC())

	week := a.adminInsight(token, "client-errors", url.Values{"period": {"7d"}})
	a.is(week, http.StatusOK, "")
	if want := `{"current":4,"previous":1}`; section(t, week, "reports") != want || week.body["fatal"] != 1.0 {
		t.Errorf("reports %s fatal %v", section(t, week, "reports"), week.body["fatal"])
	}
	if want := `[{"platform":"android","reports":2},{"platform":"ios","reports":1},{"platform":"web","reports":1}]`; section(t, week, "platforms") != want {
		t.Errorf("platforms %s", section(t, week, "platforms"))
	}
	if want := `[{"appVersion":"1.2.0+15","reports":2},{"appVersion":"1.1.0+9","reports":1},{"appVersion":"web","reports":1}]`; section(t, week, "appVersions") != want {
		t.Errorf("app versions %s", section(t, week, "appVersions"))
	}
	buckets := week.body["series"].(map[string]any)["buckets"].([]any)
	if week.body["series"].(map[string]any)["unit"] != "day" || len(buckets) != 7 || buckets[6].(map[string]any)["reports"] != 3.0 || buckets[3].(map[string]any)["reports"] != 1.0 {
		t.Errorf("series %s", section(t, week, "series"))
	}
	groups := week.body["groups"].([]any)
	if want := jsonOf(t, map[string]any{
		"platform": "android", "kind": "flutter", "errorType": "StateError", "message": "Bad state for [REDACTED_EMAIL]",
		"reports": 2, "fatal": 0, "lastAt": noon.UTC().Format(time.RFC3339), "appVersion": "1.2.0+15",
	}); len(groups) != 3 || jsonOf(t, groups[0]) != want {
		t.Errorf("groups %s\nwant first %s", section(t, week, "groups"), want)
	}

	todayAnswer := a.adminInsight(token, "client-errors", url.Values{"period": {"today"}})
	a.is(todayAnswer, http.StatusOK, "")
	if want := `{"current":3,"previous":0}`; section(t, todayAnswer, "reports") != want {
		t.Errorf("today: reports %s", section(t, todayAnswer, "reports"))
	}
	hours := todayAnswer.body["series"].(map[string]any)["buckets"].([]any)
	if len(hours) != 13 || hours[12].(map[string]any)["reports"] != 3.0 {
		t.Errorf("today: series %s", section(t, todayAnswer, "series"))
	}
}

func TestEveryAdminReadsTheInsightsAndNobodyElse(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.databaseAtNoon()
	a.signedInAdmin()
	_, token, _ := a.signedInSecond("oddiy@lookly.uz", admin.Admin)
	for _, page := range []string{"analytics", "client-errors"} {
		a.is(a.adminInsight(token, page, nil), http.StatusOK, "")
		a.is(a.do(call{method: http.MethodGet, path: "/api/admin/v1/" + page, contract: "/api/admin/v1/" + page, headers: a.adminHeaders()}), http.StatusUnauthorized, "UNAUTHORIZED")
	}
	a.is(a.adminInsight(token, "client-errors", url.Values{"period": {"90d"}}), http.StatusBadRequest, "VALIDATION_ERROR")
}

func TestTheInsightsKeepTheirLimits(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	today := noon.Add(-12 * time.Hour)
	long := strings.Repeat("x", 300)
	// 25 groups (one report each, the 25th has 2), 12 app versions; a
	// message of 300 characters.
	for i := range 25 {
		a.exec(`INSERT INTO "ClientError" ("at", platform, kind, fatal, "appVersion", "errorType", message) VALUES ($1, 'web', 'web_error', false, $2, $3, $4)`,
			today.Add(time.Duration(i)*time.Minute).UTC(), fmt.Sprintf("v%d", i%12), fmt.Sprintf("E%02d", i), long)
	}
	// The later of two reports of a group gives its time and version, even
	// when it was stored first.
	a.exec(`INSERT INTO "ClientError" ("at", platform, kind, fatal, "appVersion", "errorType", message) VALUES ($1, 'web', 'web_error', false, 'old', 'E24', $2)`,
		today.Add(time.Minute).UTC(), long)
	got := a.adminInsight(token, "client-errors", url.Values{"period": {"today"}})
	a.is(got, http.StatusOK, "")
	groups := got.body["groups"].([]any)
	if len(groups) != 20 || len(got.body["appVersions"].([]any)) != 10 {
		t.Fatalf("%d groups, %d app versions", len(groups), len(got.body["appVersions"].([]any)))
	}
	first := groups[0].(map[string]any)
	if first["errorType"] != "E24" || first["reports"] != 2.0 || first["appVersion"] != "v0" ||
		first["lastAt"] != today.Add(24*time.Minute).UTC().Format(time.RFC3339) || first["message"] != long[:200] {
		t.Errorf("first group %v", first)
	}
	// Then newest first among equals.
	if second := groups[1].(map[string]any); second["errorType"] != "E23" {
		t.Errorf("second group %v", second)
	}

	var calls []aiCall
	for i := range 12 {
		calls = append(calls, aiCall{today.Add(time.Hour), "stylist_chat", "openai", "m", "error", fmt.Sprintf("code_%02d", i), 1, 0, 0, ""})
	}
	a.seedAICalls(calls...)
	ai := a.adminAI(token, url.Values{"period": {"today"}})
	a.is(ai, http.StatusOK, "")
	if n := len(ai.body["errorCodes"].([]any)); n != 10 {
		t.Errorf("%d error codes", n)
	}
}

// The web and mobile users of the 30 days start at the first day's
// Tashkent midnight, whatever the connection's time zone.
func TestTheClientsCountFromTheFirstTashkentMidnight(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	first := noon.Add(-12*time.Hour).AddDate(0, 0, -29)
	in, out := a.insertUser("in@misol.uz", first.AddDate(0, 0, -40)), a.insertUser("out@misol.uz", first.AddDate(0, 0, -40))
	a.insertSession(in, "web", first.Add(time.Minute))      // 00:01 Tashkent: the previous UTC day
	a.insertSession(out, "mobile", first.Add(-time.Minute)) // 23:59 the day before
	// Every new connection of the server's pool reads its clock in another
	// zone.
	a.exec(`ALTER DATABASE ` + query[string](a, `SELECT current_database()`) + ` SET timezone = 'America/Los_Angeles'`)
	a.pool.Reset()
	if zone := query[string](a, `SHOW timezone`); zone != "America/Los_Angeles" {
		t.Fatalf("the connection's time zone is %s", zone)
	}
	got := a.adminInsight(token, "analytics", nil)
	a.is(got, http.StatusOK, "")
	if want := `{"mobile":0,"web":1}`; section(t, got, "clients") != want {
		t.Errorf("clients %s, want %s", section(t, got, "clients"), want)
	}
}
