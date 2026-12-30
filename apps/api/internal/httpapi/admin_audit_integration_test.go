//go:build integration

// The admin panel's audit log (B8.7b, docs/plan/B8.md "Audit jurnali"): the
// list for both roles, its filters and pages, and who made each entry.

package httpapi_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/url"
	"slices"
	"strings"
	"testing"
	"time"

	"lookly/internal/admin"
)

// adminAuditPage asks for the audit log with a query.
func (a *api) adminAuditPage(token string, query url.Values) answer {
	a.t.Helper()
	path := "/api/admin/v1/audit"
	if len(query) > 0 {
		path += "?" + query.Encode()
	}
	return a.do(call{method: http.MethodGet, path: path, contract: "/api/admin/v1/audit", cookies: adminCookies(token), headers: a.adminHeaders()})
}

// adminID is the id of the admin with this e-mail.
func (a *api) adminID(email string) string {
	a.t.Helper()
	return query[string](a, `SELECT id FROM "AdminUser" WHERE email = $1`, email)
}

// auditEntry writes an entry straight to the log. adminID "" is none;
// target "" leaves the target out.
func (a *api) auditEntry(at time.Time, adminID, adminEmail, action, target, targetID, label, details string) {
	a.t.Helper()
	var admin, tType, tID, tLabel any
	if adminID != "" {
		admin = adminID
	}
	if target != "" {
		tType, tID, tLabel = target, targetID, label
	}
	a.exec(`INSERT INTO "AdminAuditLog" (at, "adminId", "adminEmail", action, "targetType", "targetId", "targetLabel", details, ip)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8::jsonb, '203.0.113.9')`, at.UTC(), admin, adminEmail, action, tType, tID, tLabel, details)
}

func auditEntries(t *testing.T, got answer) []map[string]any {
	t.Helper()
	if got.status != http.StatusOK {
		t.Fatalf("audit: %d %s", got.status, got.raw)
	}
	var out []map[string]any
	for _, e := range got.body["entries"].([]any) {
		out = append(out, e.(map[string]any))
	}
	return out
}

func jsonText(t *testing.T, v any) string {
	t.Helper()
	b, err := json.Marshal(v)
	if err != nil {
		t.Fatal(err)
	}
	return string(b)
}

func TestTheAuditLogListsFiltersAndPages(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	noon := a.databaseAtNoon()
	token := a.signedInAdmin()
	bossID := a.adminID(adminEmail)
	a.newAdminWithRole("helper@lookly.uz")
	// Start from an empty log: the sign-in above wrote its own entries.
	a.exec(`DELETE FROM "AdminAuditLog"`)
	day := func(daysAgo, hour, minute, second int) time.Time {
		return time.Date(noon.Year(), noon.Month(), noon.Day()-daysAgo, hour, minute, second, 0, tashkentZone)
	}

	// Today: 52 cards opened, a minute apart, the newest an hour ago; the
	// last seven (45 to 51) at one instant, across the end of page 1, so
	// the later written of them comes first.
	for i := range 52 {
		a.auditEntry(noon.Add(-time.Hour-time.Duration(min(i, 45))*time.Minute), bossID, adminEmail, "user.card_opened", "user", fmt.Sprintf("u%02d", i), fmt.Sprintf("card-%02d@misol.uz", i), `{}`)
	}
	// A failed sign-in with an e-mail no admin has, which happens to be "server".
	a.auditEntry(day(2, 9, 0, 0), "", "server", "admin.sign_in_failed", "", "", "", `{"reason":"unknown_or_disabled"}`)
	a.auditEntry(day(3, 9, 0, 0), "helper-helper@lookly.uz", "helper@lookly.uz", "user.unblocked", "user", "ut", "target@misol.uz", `{}`)
	// The 7-day period starts at 00:00 six days ago, Tashkent time.
	a.auditEntry(day(6, 0, 0, 0), bossID, adminEmail, "user.blocked", "user", "ub1", "b1@misol.uz", `{"reason":"spam"}`)
	a.auditEntry(day(7, 23, 59, 59), bossID, adminEmail, "user.blocked", "user", "ub2", "b2@misol.uz", `{"reason":"abuse","note":"x"}`)
	// The 30-day period starts at 00:00 29 days ago.
	a.auditEntry(day(29, 0, 0, 0), bossID, adminEmail, "setting.changed", "setting", "stores.googlePlay", "stores.googlePlay", `{"old":null,"new":"https://play.google.com/x"}`)
	a.auditEntry(day(30, 23, 59, 59), bossID, adminEmail, "setting.changed", "setting", "support.email", "support.email", `{"old":null,"new":"a@b.uz"}`)
	a.auditEntry(day(40, 9, 0, 0), "", "server", "ai.budget_warning_sent", "admin", bossID, adminEmail, `{"threshold":70}`)
	a.auditEntry(day(100, 9, 0, 0), "", "server command", "admin.created_by_command", "admin", bossID, adminEmail, `{}`)

	all := a.adminAuditPage(token, nil)
	page1 := auditEntries(t, all)
	if all.body["total"] != 60.0 || all.body["page"] != 1.0 || all.body["pageSize"] != 50.0 || len(page1) != 50 {
		t.Fatalf("page 1: total %v page %v size %v, %d entries", all.body["total"], all.body["page"], all.body["pageSize"], len(page1))
	}
	label := func(e map[string]any) any { return e["target"].(map[string]any)["label"] }
	if label(page1[0]) != "card-00@misol.uz" || label(page1[44]) != "card-44@misol.uz" || label(page1[45]) != "card-51@misol.uz" || label(page1[49]) != "card-47@misol.uz" {
		t.Errorf("page 1 is not newest first, ties by the later written: %v, %v, %v, %v", label(page1[0]), label(page1[44]), label(page1[45]), label(page1[49]))
	}
	first := page1[0]
	if at, _ := time.Parse(time.RFC3339Nano, first["at"].(string)); !at.Equal(noon.Add(-time.Hour)) {
		t.Errorf("first entry at %v, want %v", first["at"], noon.Add(-time.Hour).UTC())
	}
	if want := fmt.Sprintf(`{"email":%q,"id":%q,"kind":"admin","name":"Bosh admin"}`, adminEmail, bossID); jsonText(t, first["actor"]) != want {
		t.Errorf("an admin's entry: actor %s, want %s", jsonText(t, first["actor"]), want)
	}
	if first["action"] != "user.card_opened" || jsonText(t, first["details"]) != `{}` || first["ip"] != "203.0.113.9" {
		t.Errorf("first entry: %s", jsonText(t, first))
	}

	page2 := auditEntries(t, a.adminAuditPage(token, url.Values{"page": {"2"}}))
	if len(page2) != 10 {
		t.Fatalf("page 2 has %d entries", len(page2))
	}
	if label(page2[0]) != "card-46@misol.uz" || label(page2[1]) != "card-45@misol.uz" {
		t.Errorf("page 2 does not go on where page 1 ended: %v, %v", label(page2[0]), label(page2[1]))
	}
	byAction := map[string]map[string]any{}
	for _, e := range page2 {
		byAction[e["action"].(string)] = e
	}
	for action, want := range map[string]string{
		"admin.sign_in_failed":     `{"email":"server","id":null,"kind":"unknown","name":null}`,
		"user.unblocked":           `{"email":"helper@lookly.uz","id":"helper-helper@lookly.uz","kind":"admin","name":"Yordamchi"}`,
		"ai.budget_warning_sent":   `{"email":"server","id":null,"kind":"server","name":null}`,
		"admin.created_by_command": `{"email":"server command","id":null,"kind":"command","name":null}`,
	} {
		if got := jsonText(t, byAction[action]["actor"]); got != want {
			t.Errorf("%s: actor %s, want %s", action, got, want)
		}
	}
	if byAction["admin.sign_in_failed"]["target"] != nil || jsonText(t, byAction["admin.sign_in_failed"]["details"]) != `{"reason":"unknown_or_disabled"}` {
		t.Errorf("failed sign-in: %s", jsonText(t, byAction["admin.sign_in_failed"]))
	}
	if want := `{"id":"ut","label":"target@misol.uz","type":"user"}`; jsonText(t, byAction["user.unblocked"]["target"]) != want {
		t.Errorf("unblock target %s, want %s", jsonText(t, byAction["user.unblocked"]["target"]), want)
	}
	if page2[9]["action"] != "admin.created_by_command" {
		t.Errorf("the oldest entry is not last: %s", jsonText(t, page2[9]))
	}
	past := a.adminAuditPage(token, url.Values{"page": {"3"}})
	if got := auditEntries(t, past); len(got) != 0 || past.body["total"] != 60.0 {
		t.Errorf("past the end: %s", past.raw)
	}

	// Every admin, by name, for the Admin filter.
	if want := fmt.Sprintf(`[{"email":%q,"id":%q,"name":"Bosh admin"},{"email":"helper@lookly.uz","id":"helper-helper@lookly.uz","name":"Yordamchi"}]`, adminEmail, bossID); jsonText(t, all.body["admins"]) != want {
		t.Errorf("admins %s, want %s", jsonText(t, all.body["admins"]), want)
	}

	count := func(q url.Values) float64 {
		t.Helper()
		got := a.adminAuditPage(token, q)
		auditEntries(t, got)
		return got.body["total"].(float64)
	}
	custom := func(from, to time.Time) url.Values {
		return url.Values{"period": {"custom"}, "from": {from.Format(time.DateOnly)}, "to": {to.Format(time.DateOnly)}}
	}
	for name, c := range map[string]struct {
		q    url.Values
		want float64
	}{
		"one action":                     {url.Values{"action": {"user.blocked"}}, 2},
		"one admin":                      {url.Values{"admin": {"helper-helper@lookly.uz"}}, 1},
		"an admin with no entries":       {url.Values{"admin": {"nobody"}}, 0},
		"a target, trimmed, in any case": {url.Values{"target": {"  TARGET@Misol.UZ "}}, 1},
		"a target is never a fragment":   {url.Values{"target": {"target@misol"}}, 0},
		"today":                          {url.Values{"period": {"today"}}, 52},
		"7 days":                         {url.Values{"period": {"7d"}}, 55},
		"30 days":                        {url.Values{"period": {"30d"}}, 57},
		"one custom day, its 23:59:59":   {custom(day(30, 0, 0, 0), day(30, 0, 0, 0)), 1},
		"one custom day, its 00:00":      {custom(day(29, 0, 0, 0), day(29, 0, 0, 0)), 1},
		"custom days around both":        {custom(day(101, 0, 0, 0), day(7, 0, 0, 0)), 5},
		"filters together":               {url.Values{"action": {"setting.changed"}, "period": {"30d"}}, 1},
	} {
		if got := count(c.q); got != c.want {
			t.Errorf("%s (%s): %v entries, want %v", name, c.q.Encode(), got, c.want)
		}
	}
	if got := auditEntries(t, a.adminAuditPage(token, url.Values{"action": {"user.card_opened"}, "period": {"today"}, "page": {"2"}})); len(got) != 2 {
		t.Errorf("page 2 of today's cards: %d entries", len(got))
	}

	// An Admin reads the log too, and reading it writes nothing.
	helper, _ := a.adminFirstSignIn("helper@lookly.uz", adminPassword)
	before := count(nil)
	if got := a.adminAuditPage(helper, url.Values{"period": {"today"}}); got.status != http.StatusOK {
		t.Errorf("an Admin: %d %s", got.status, got.raw)
	}
	if after := count(nil); after != before {
		t.Errorf("reading the log wrote %v entries", after-before)
	}
}

func TestTheAuditLogRefusesABadQuery(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	for name, c := range map[string]struct {
		q             url.Values
		path, message string
	}{
		"an unknown action":           {url.Values{"action": {"user.nothing"}}, "action", `Noto‘g‘ri variant: quyidagilardan biri kutilgan "admin.created_by_command"|"admin.reset_by_command"|"admin.signed_in"|"admin.sign_in_failed"|"admin.signed_out"|"admin.2fa_set"|"admin.password_changed"|"admin.role_changed"|"admin.disabled"|"admin.enabled"|"admin.2fa_reset"|"admin.added"|"admin.invite_resent"|"admin.invite_accepted"|"ai.budget_warning_sent"|"setting.changed"|"user.blocked"|"user.unblocked"|"user.deleted"|"user.card_opened"|"ai_report.opened"|"ai_report.reviewed"|"user.subscription_viewed"|"subscriptions.listed"|"user.premium_ended"|"telegram.connected"|"telegram.disconnected"|"telegram.test_link_made"|"telegram.test_message_sent"|"sms.connected"|"sms.limit_changed"|"sms.disconnected"|"sms.test_message_sent"|"payments.way_connected"|"payments.way_disconnected"`},
		"an unknown period":           {url.Values{"period": {"week"}}, "period", `Noto‘g‘ri variant: quyidagilardan biri kutilgan "all"|"today"|"7d"|"30d"|"custom"`},
		"a custom period, no dates":   {url.Values{"period": {"custom"}}, "period", "O‘z davri uchun boshlanish va tugash sanasini kiriting"},
		"a custom period, no to":      {url.Values{"period": {"custom"}, "from": {"2026-01-01"}}, "period", "O‘z davri uchun boshlanish va tugash sanasini kiriting"},
		"a custom period, no from":    {url.Values{"period": {"custom"}, "to": {"2026-01-01"}}, "period", "O‘z davri uchun boshlanish va tugash sanasini kiriting"},
		"dates without custom":        {url.Values{"from": {"2026-01-01"}, "to": {"2026-01-02"}}, "period", "Sanalar faqat o‘z davri bilan beriladi"},
		"a date with another period":  {url.Values{"period": {"7d"}, "to": {"2026-01-01"}}, "period", "Sanalar faqat o‘z davri bilan beriladi"},
		"a day that does not exist":   {url.Values{"period": {"custom"}, "from": {"2026-02-30"}, "to": {"2026-03-01"}}, "from", "Sanani YYYY-MM-DD ko‘rinishida kiriting"},
		"a date in another shape":     {url.Values{"period": {"custom"}, "from": {"2026-03-01"}, "to": {"2026-3-02"}}, "to", "Sanani YYYY-MM-DD ko‘rinishida kiriting"},
		"to before from":              {url.Values{"period": {"custom"}, "from": {"2026-03-02"}, "to": {"2026-03-01"}}, "to", "Tugash sanasi boshlanishidan oldin bo‘lmasin va undan 731 kundan oshmasin"},
		"more than 731 days":          {url.Values{"period": {"custom"}, "from": {"2024-01-01"}, "to": {"2026-01-02"}}, "to", "Tugash sanasi boshlanishidan oldin bo‘lmasin va undan 731 kundan oshmasin"},
		"a target shorter than three": {url.Values{"target": {" ab "}}, "target", "Qidirish uchun kamida 3 ta belgi kiriting"},
		"page 0":                      {url.Values{"page": {"0"}}, "page", "Juda kichik: kutilgan number >=1"},
		"an empty admin":              {url.Values{"admin": {""}}, "admin", "Juda kichik: kutilgan string >=1 belgi bo‘lishi kerak"},
		"a blank admin":               {url.Values{"admin": {"  "}}, "admin", "Juda kichik: kutilgan string >=1 belgi bo‘lishi kerak"},
	} {
		got := a.adminAuditPage(token, c.q)
		wantError(t, got, http.StatusBadRequest, "VALIDATION_ERROR", c.message)
		if paths := detailPaths(got); len(paths) != 1 || paths[0] != c.path {
			t.Errorf("%s (%s): refused at %v, want %s", name, c.q.Encode(), paths, c.path)
		}
	}
	// 731 days apart is the longest custom period.
	if got := a.adminAuditPage(token, url.Values{"period": {"custom"}, "from": {"2024-01-01"}, "to": {"2026-01-01"}}); got.status != http.StatusOK {
		t.Errorf("731 days: %d %s", got.status, got.raw)
	}
}

// The entries the server itself writes, as the log shows them: who made
// each (a failed sign-in on an admin's e-mail is tied to that admin's
// account, one on an e-mail no admin has to nobody), every action one the
// Amal filter takes, and nothing private of the user they are about.
func TestTheAuditLogShowsWhatTheServerWrote(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{trustProxy: true})
	a.adminClient = "198.51.100.7"
	token := a.signedInAdmin()
	bossID := a.adminID(adminEmail)
	for _, email := range []string{"hech-kim@lookly.uz", adminEmail} {
		if got := a.adminLogin(email, "Notogri-parol-2026"); got.status != http.StatusUnauthorized {
			t.Fatalf("a failed sign-in with %s: %d %s", email, got.status, got.raw)
		}
	}
	phone := a.mobileRegister(nil)
	userID := a.userID(phone.email)
	a.seedPrivateLife(userID)
	a.is(a.adminCard(token, userID), http.StatusOK, "")
	a.is(a.adminBlock(token, userID, map[string]any{"reason": "spam"}), http.StatusOK, "")
	a.is(a.adminAction(token, userID, "unblock", nil), http.StatusOK, "")

	got := a.adminAuditPage(token, nil)
	noPrivateData(t, "the audit log", got)
	var rows []string
	for _, e := range auditEntries(t, got) {
		if !slices.Contains(admin.AuditActions(), e["action"].(string)) {
			t.Errorf("an entry the Amal filter cannot find: %s", jsonText(t, e))
		}
		rows = append(rows, fmt.Sprintf("%s %s %s %v %s", e["action"], jsonText(t, e["actor"]), jsonText(t, e["target"]), e["ip"], jsonText(t, e["details"])))
	}
	boss := fmt.Sprintf(`{"email":%q,"id":%q,"kind":"admin","name":"Bosh admin"}`, adminEmail, bossID)
	user := fmt.Sprintf(`{"id":%q,"label":%q,"type":"user"}`, userID, phone.email)
	self := fmt.Sprintf(`{"id":%q,"label":%q,"type":"admin"}`, bossID, adminEmail)
	want := []string{
		"user.unblocked " + boss + " " + user + ` 198.51.100.7 {}`,
		"user.blocked " + boss + " " + user + ` 198.51.100.7 {"note":null,"reason":"spam","sessionsEnded":1}`,
		"user.card_opened " + boss + " " + user + ` 198.51.100.7 {}`,
		"admin.sign_in_failed " + boss + ` null 198.51.100.7 {"reason":"password"}`,
		`admin.sign_in_failed {"email":"hech-kim@lookly.uz","id":null,"kind":"unknown","name":null} null 198.51.100.7 {"reason":"unknown_or_disabled"}`,
		"admin.signed_in " + boss + ` null 198.51.100.7 {}`,
		"admin.2fa_set " + boss + " " + self + ` 198.51.100.7 {}`,
		`admin.created_by_command {"email":"server command","id":null,"kind":"command","name":null} ` + self + ` <nil> {"role":"super_admin"}`,
	}
	if !slices.Equal(rows, want) {
		t.Errorf("the log:\n%s\nwant:\n%s", strings.Join(rows, "\n"), strings.Join(want, "\n"))
	}
}
