//go:build integration

// Tizim sozlamalari (B8.6, docs/plan/B8.md stories 22 and 23 and the AI
// budget): a Super Admin reads and changes the support contacts, the store
// links and the monthly AI budget; an Admin only reads; each changed value
// is audited; the app's "About and help" contacts and the website's store
// links follow at once; the saves are limited per admin.

package httpapi_test

import (
	"context"
	"encoding/json"
	"net/http"
	"strings"
	"testing"
	"time"

	"lookly/internal/admin"
	"lookly/internal/dbtest"
	"lookly/internal/httpapi"
)

// The settings as the migrations seed them: the support e-mail and the FAQ
// link (migration 00002), nothing else.
var seededSettings = withDefaultPolicy(`{"aiBudget":{"monthlyBudgetUsd":null},` +
	`"stores":{"appStore":null,"googlePlay":null},` +
	`"support":{"email":"support@lookly.uz","faqUrl":"https://lookly.uz/#savollar","telegram":null}}`)

// policyPart is the mobile app's part of the settings while none of it is
// set (docs/plan/P0-app-policy.md): nothing forced, not released, no
// maintenance, the policy read (at the test servers' fixed time), every
// feature switch on (P1.4; the test servers' own AI switches off), and the
// store links given ("" for none; the links are the landing page's).
func policyPart(googlePlay, appStore string) string {
	link := func(s string) string {
		if s == "" {
			return `"storeUrl":null,"storeUrlMatchesApp":false`
		}
		return `"storeUrl":"` + s + `","storeUrlMatchesApp":true`
	}
	return `"effective":{"invalidKeys":[],"maintenanceActive":false,"policy":"ok","since":"2026-12-01T07:30:00Z"},` +
		`"features":{"buyingAdvisor":false,"colorProfile":false,"demoSignIn":false,"emailVerification":false,"outfitAi":true,"serverAi":{"outfitAi":false,"stylist":false,"visionAi":false},"serverColorProfile":false,"serverMail":true,"serverSms":false,"smsSignIn":false,"stylist":true,"visionAi":true},` +
		`"maintenance":{"enabled":false,"endsAt":null,"message":null,"startsAt":null,"state":"off"},` +
		`"mobileApp":{` +
		`"android":{"enforcedMinimum":null,"forceUpdate":false,"minimumVersion":null,"status":"not_released",` + link(googlePlay) + `},` +
		`"ios":{"enforcedMinimum":null,"forceUpdate":false,"minimumVersion":null,"status":"not_released",` + link(appStore) + `},` +
		`"latestBuild":null,"latestVersion":null,"legacyMinimumVersion":null,"releaseNotes":null},`
}

// withDefaultPolicy is the settings (their B8 part, as compact JSON) with
// the mobile app's part unset, in the order the answer's keys sort in.
func withDefaultPolicy(b8 string) string { return withPolicy(b8, "", "") }

func withPolicy(b8, googlePlay, appStore string) string {
	at := strings.Index(b8, `"stores":`)
	return b8[:at] + policyPart(googlePlay, appStore) + b8[at:]
}

func (a *api) adminSettings(token string) answer {
	a.t.Helper()
	return a.do(call{method: http.MethodGet, path: "/api/admin/v1/settings", cookies: adminCookies(token), headers: a.adminHeaders()})
}

func (a *api) putSettings(token, part string, body any) answer {
	a.t.Helper()
	path := "/api/admin/v1/settings/" + part
	return a.do(call{method: http.MethodPut, path: path, body: body, cookies: adminCookies(token), headers: a.adminHeaders()})
}

// publicJSON answers a public GET with no session and no client header, as
// the website and a signed-out app ask; it must never be cached.
func (a *api) publicJSON(path string) string {
	a.t.Helper()
	got := a.do(call{method: http.MethodGet, path: path})
	if got.status != http.StatusOK {
		a.t.Fatalf("%s: %d %s", path, got.status, got.raw)
	}
	if cc := got.header.Get("Cache-Control"); cc != "no-store" {
		a.t.Errorf("%s: Cache-Control %q, want no-store", path, cc)
	}
	return strings.TrimSpace(string(got.raw))
}

// settingAudits is the setting changes in the audit log: key, old, new.
func (a *api) settingAudits() [][3]any {
	a.t.Helper()
	var out [][3]any
	for _, r := range a.adminAudit() {
		if r.action != admin.ActionSettingChanged {
			continue
		}
		var d map[string]any
		if err := json.Unmarshal([]byte(r.details), &d); err != nil {
			a.t.Fatal(err)
		}
		out = append(out, [3]any{r.target, d["old"], d["new"]})
	}
	return out
}

func sameAudits(t *testing.T, got, want [][3]any) {
	t.Helper()
	g, _ := json.Marshal(got)
	w, _ := json.Marshal(want)
	if string(g) != string(w) {
		t.Errorf("setting audits\n got %s\nwant %s", g, w)
	}
}

func TestASuperAdminChangesTheSettingsAndTheAppAndWebsiteFollow(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()

	a.is(a.adminSettings(token), http.StatusOK, "")
	if got := compactJSON(t, a.adminSettings(token).body); got != seededSettings {
		t.Fatalf("settings as seeded:\n got %s\nwant %s", got, seededSettings)
	}
	if got := a.publicJSON("/api/v1/app/landing"); got != `{"appStore":null,"googlePlay":null}` {
		t.Errorf("landing as seeded: %s", got)
	}

	// The contacts: trimmed, the Telegram "@" dropped, an empty value
	// cleared.
	got := a.putSettings(token, "support", map[string]any{"email": "  yordam@lookly.uz ", "telegram": "@lookly_uz", "faqUrl": ""})
	a.is(got, http.StatusOK, "")
	want := withDefaultPolicy(`{"aiBudget":{"monthlyBudgetUsd":null},"stores":{"appStore":null,"googlePlay":null},` +
		`"support":{"email":"yordam@lookly.uz","faqUrl":null,"telegram":"lookly_uz"}}`)
	if c := compactJSON(t, got.body); c != want {
		t.Errorf("after the contacts:\n got %s\nwant %s", c, want)
	}
	if c := a.publicJSON("/api/v1/app/support"); c != `{"email":"yordam@lookly.uz","faqUrl":null,"telegram":"lookly_uz"}` {
		t.Errorf("the app's contacts after the save: %s", c)
	}
	sameAudits(t, a.settingAudits(), [][3]any{
		{"support.email", "support@lookly.uz", "yordam@lookly.uz"},
		{"support.faqUrl", "https://lookly.uz/#savollar", nil},
		{"support.telegram", nil, "lookly_uz"},
	})
	row := a.lastAudit(admin.ActionSettingChanged)
	if row.adminEmail != adminEmail || row.adminID == "" {
		t.Errorf("audit entry by %q (%q)", row.adminEmail, row.adminID)
	}

	// The same values again (spelled differently) change nothing and write
	// no entry.
	a.is(a.putSettings(token, "support", map[string]any{"email": "yordam@lookly.uz", "telegram": "lookly_uz", "faqUrl": nil}), http.StatusOK, "")
	if n := len(a.settingAudits()); n != 3 {
		t.Errorf("an unchanged save wrote %d entries", n-3)
	}

	// The store links: the website reads them at once.
	gp := "https://play.google.com/store/apps/details?id=uz.lookly.app"
	as := "https://apps.apple.com/uz/app/lookly/id6740000000"
	a.is(a.putSettings(token, "stores", map[string]any{"googlePlay": gp, "appStore": " " + as + " "}), http.StatusOK, "")
	if c := a.publicJSON("/api/v1/app/landing"); c != `{"appStore":"`+as+`","googlePlay":"`+gp+`"}` {
		t.Errorf("landing after the save: %s", c)
	}
	a.is(a.putSettings(token, "stores", map[string]any{"googlePlay": gp, "appStore": nil}), http.StatusOK, "")
	if c := a.publicJSON("/api/v1/app/landing"); c != `{"appStore":null,"googlePlay":"`+gp+`"}` {
		t.Errorf("landing after clearing the App Store link: %s", c)
	}

	// The budget: set, changed, cleared; the AI centre reads it.
	a.is(a.putSettings(token, "ai-budget", map[string]any{"monthlyBudgetUsd": 50}), http.StatusOK, "")
	got = a.putSettings(token, "ai-budget", map[string]any{"monthlyBudgetUsd": 100000})
	a.is(got, http.StatusOK, "")
	if b := got.body["aiBudget"].(map[string]any)["monthlyBudgetUsd"]; b != float64(100000) {
		t.Errorf("budget %v, want 100000", b)
	}
	centre := a.do(call{method: http.MethodGet, path: "/api/admin/v1/ai?period=today", contract: "/api/admin/v1/ai", cookies: adminCookies(token), headers: a.adminHeaders()})
	a.is(centre, http.StatusOK, "")
	if b := centre.body["budget"].(map[string]any)["budgetUsd"]; b != float64(100000) {
		t.Errorf("the AI centre's budget %v, want 100000", b)
	}
	a.is(a.putSettings(token, "ai-budget", map[string]any{"monthlyBudgetUsd": nil}), http.StatusOK, "")

	all := a.settingAudits()
	sameAudits(t, all[3:], [][3]any{
		{"store.appStoreUrl", nil, as},
		{"store.googlePlayUrl", nil, gp},
		{"store.appStoreUrl", as, nil},
		{"ai.monthlyBudgetUsd", nil, "50"},
		{"ai.monthlyBudgetUsd", "50", "100000"},
		{"ai.monthlyBudgetUsd", "100000", nil},
	})
	want = withPolicy(`{"aiBudget":{"monthlyBudgetUsd":null},"stores":{"appStore":null,"googlePlay":"`+gp+`"},`+
		`"support":{"email":"yordam@lookly.uz","faqUrl":null,"telegram":"lookly_uz"}}`, gp, "")
	if c := compactJSON(t, a.adminSettings(token).body); c != want {
		t.Errorf("settings at the end:\n got %s\nwant %s", c, want)
	}
}

func TestTheSettingsRefuseValuesTheAppCouldNotUse(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	long := "https://play.google.com/" + strings.Repeat("a", 2048)
	for _, c := range []struct {
		name, part string
		body       any
		paths      []string
	}{
		{"not an object", "support", []any{"yordam@lookly.uz"}, []string{""}},
		{"a member missing", "support", map[string]any{"email": "a@lookly.uz", "telegram": nil}, []string{"faqUrl"}},
		{"not an address", "support", map[string]any{"email": "yordam", "telegram": nil, "faqUrl": nil}, []string{"email"}},
		{"a Telegram name too short", "support", map[string]any{"email": nil, "telegram": "@abc", "faqUrl": nil}, []string{"telegram"}},
		{"a Telegram name with a dot", "support", map[string]any{"email": nil, "telegram": "lookly.uz", "faqUrl": nil}, []string{"telegram"}},
		{"an http FAQ link", "support", map[string]any{"email": nil, "telegram": nil, "faqUrl": "http://lookly.uz/faq"}, []string{"faqUrl"}},
		{"a number for a contact", "support", map[string]any{"email": 5, "telegram": nil, "faqUrl": nil}, []string{"email"}},
		{"Google Play on another site", "stores", map[string]any{"googlePlay": "https://play.google.com.evil.uz/x", "appStore": nil}, []string{"googlePlay"}},
		{"Google Play over http", "stores", map[string]any{"googlePlay": "http://play.google.com/x", "appStore": nil}, []string{"googlePlay"}},
		{"Google Play with a port", "stores", map[string]any{"googlePlay": "https://play.google.com:8443/x", "appStore": nil}, []string{"googlePlay"}},
		{"the App Store link in the Google Play box", "stores", map[string]any{"googlePlay": "https://apps.apple.com/app/id1", "appStore": "https://play.google.com/x"}, []string{"googlePlay", "appStore"}},
		{"no path after the host", "stores", map[string]any{"googlePlay": "https://play.google.com", "appStore": "https://apps.apple.com?id=1"}, []string{"googlePlay", "appStore"}},
		{"a fragment after the host", "stores", map[string]any{"googlePlay": "https://play.google.com#x", "appStore": nil}, []string{"googlePlay"}},
		{"a link too long", "stores", map[string]any{"googlePlay": long, "appStore": nil}, []string{"googlePlay"}},
		{"an address of 255 characters", "support", map[string]any{"email": strings.Repeat("a", 64) + "@" + strings.Repeat("b", 187) + ".uz", "telegram": nil, "faqUrl": nil}, []string{"email"}},
		{"a Telegram name too long", "support", map[string]any{"email": nil, "telegram": strings.Repeat("a", 33), "faqUrl": nil}, []string{"telegram"}},
		{"no budget member", "ai-budget", map[string]any{}, []string{"monthlyBudgetUsd"}},
		{"a budget of zero", "ai-budget", map[string]any{"monthlyBudgetUsd": 0}, []string{"monthlyBudgetUsd"}},
		{"a budget too big", "ai-budget", map[string]any{"monthlyBudgetUsd": 100001}, []string{"monthlyBudgetUsd"}},
		{"a budget with cents", "ai-budget", map[string]any{"monthlyBudgetUsd": 12.5}, []string{"monthlyBudgetUsd"}},
		{"a budget as text", "ai-budget", map[string]any{"monthlyBudgetUsd": "50"}, []string{"monthlyBudgetUsd"}},
	} {
		got := a.putSettings(token, c.part, c.body)
		if got.status != http.StatusBadRequest || got.body["code"] != "VALIDATION_ERROR" {
			t.Errorf("%s: %d %s", c.name, got.status, got.raw)
			continue
		}
		if c.paths != nil && strings.Join(detailPaths(got), ",") != strings.Join(c.paths, ",") {
			t.Errorf("%s: details at %v, want %v", c.name, detailPaths(got), c.paths)
		}
	}
	// Not JSON: 400 BAD_REQUEST; over the body limit: 413.
	wantError(t, a.putSettings(token, "support", "not json"), http.StatusBadRequest, "BAD_REQUEST", "")
	big := `{"email":"` + strings.Repeat("a", httpapi.DefaultBodyLimit) + `","telegram":null,"faqUrl":null}`
	wantError(t, a.putSettings(token, "support", big), http.StatusRequestEntityTooLarge, "PAYLOAD_TOO_LARGE", "")
	if n := len(a.settingAudits()); n != 0 {
		t.Errorf("refused saves wrote %d entries", n)
	}
	if got := compactJSON(t, a.adminSettings(token).body); got != seededSettings {
		t.Errorf("refused saves changed the settings: %s", got)
	}
	// Spaces alone clear a value, as empty text does.
	a.is(a.putSettings(token, "support", map[string]any{"email": " \t ", "telegram": nil, "faqUrl": "https://lookly.uz/#savollar"}), http.StatusOK, "")
	if c := a.publicJSON("/api/v1/app/support"); c != `{"email":null,"faqUrl":"https://lookly.uz/#savollar","telegram":null}` {
		t.Errorf("after spaces for the address: %s", c)
	}
}

// A stored value that is not valid (written before the rules, or by hand)
// is served as null by every read, and the key, never the value, is logged.
func TestStoredValuesThatAreNotValidAreServedAsNull(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	a.exec(`INSERT INTO "AppSetting" (key, value) VALUES
		('store.googlePlayUrl', 'https://evil.uz/play'), ('store.appStoreUrl', 'https://apps.apple.com'),
		('ai.monthlyBudgetUsd', '0'), ('support.telegram', '@lookly_uz')`)
	if c := a.publicJSON("/api/v1/app/landing"); c != `{"appStore":null,"googlePlay":null}` {
		t.Errorf("landing: %s", c)
	}
	// The policy in force reads the store links too, and names the ones it
	// ignores (docs/plan/P0-app-policy.md).
	want := strings.Replace(withDefaultPolicy(`{"aiBudget":{"monthlyBudgetUsd":null},"stores":{"appStore":null,"googlePlay":null},`+
		`"support":{"email":"support@lookly.uz","faqUrl":"https://lookly.uz/#savollar","telegram":null}}`),
		`"invalidKeys":[]`, `"invalidKeys":["store.appStoreUrl","store.googlePlayUrl"]`, 1)
	a.policy.Refresh(context.Background()) // the values were written underneath the server
	if c := compactJSON(t, a.adminSettings(token).body); c != want {
		t.Errorf("settings:\n got %s\nwant %s", c, want)
	}
	logs := a.logs()
	for _, key := range []string{"store.googlePlayUrl", "store.appStoreUrl", "ai.monthlyBudgetUsd", "support.telegram"} {
		if !strings.Contains(logs, key) {
			t.Errorf("the log does not name %s", key)
		}
	}
	if strings.Contains(logs, "evil.uz") {
		t.Error("the log holds a stored value")
	}
	// Saving null over a value that is not valid removes it; the entry
	// keeps the text it replaced.
	a.is(a.putSettings(token, "stores", map[string]any{"googlePlay": nil, "appStore": nil}), http.StatusOK, "")
	sameAudits(t, a.settingAudits(), [][3]any{
		{"store.appStoreUrl", "https://apps.apple.com", nil},
		{"store.googlePlayUrl", "https://evil.uz/play", nil},
	})
}

func TestAnAdminReadsTheSettingsButCannotChangeThem(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.newAdminWithRole("helper@lookly.uz")
	helper, _ := a.adminFirstSignIn("helper@lookly.uz", adminPassword)
	a.is(a.adminSettings(helper), http.StatusOK, "")
	for _, part := range []string{"support", "stores", "ai-budget"} {
		wantError(t, a.putSettings(helper, part, map[string]any{"monthlyBudgetUsd": 5, "googlePlay": nil, "appStore": nil, "email": nil, "telegram": nil, "faqUrl": nil}), http.StatusForbidden, "FORBIDDEN", "")
		// Refused for the role before the body is looked at.
		wantError(t, a.putSettings(helper, part, "not json"), http.StatusForbidden, "FORBIDDEN", "")
		wantError(t, a.putSettings("", part, map[string]any{}), http.StatusUnauthorized, "UNAUTHORIZED", "")
	}
	wantError(t, a.adminSettings(""), http.StatusUnauthorized, "UNAUTHORIZED", "")
	if n := len(a.settingAudits()); n != 0 {
		t.Errorf("refused saves wrote %d entries", n)
	}
}

// 60 saves an hour per admin, the unchanged ones included; the 61st is
// refused with Retry-After and writes nothing; reading is not limited, and
// an hour later the admin saves again.
func TestSettingSavesAreLimitedPerAdmin(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	for i := range 60 {
		budget := 10 + i/2 // each value saved twice: every other save changes nothing
		if got := a.putSettings(token, "ai-budget", map[string]any{"monthlyBudgetUsd": budget}); got.status != http.StatusOK {
			t.Fatalf("save %d: %d %s", i+1, got.status, got.raw)
		}
	}
	if n := len(a.settingAudits()); n != 30 {
		t.Fatalf("%d entries for 60 saves of 30 values", n)
	}
	before := len(a.adminAudit())
	got := a.putSettings(token, "stores", map[string]any{"googlePlay": "https://play.google.com/store/apps/details?id=uz.lookly.app", "appStore": nil})
	wantError(t, got, http.StatusTooManyRequests, "RATE_LIMITED", "")
	if got.header.Get("Retry-After") == "" {
		t.Errorf("no Retry-After: %v", got.header)
	}
	if n := len(a.adminAudit()); n != before {
		t.Errorf("a refused save wrote %d audit entries", n-before)
	}
	a.is(a.adminSettings(token), http.StatusOK, "")
	if c := a.publicJSON("/api/v1/app/landing"); c != `{"appStore":null,"googlePlay":null}` {
		t.Errorf("a refused save changed the links: %s", c)
	}
	dbtest.SetClock(t, a.pool, time.Now().Add(admin.ChangesPerAdmin.Window+time.Minute))
	a.is(a.putSettings(token, "stores", map[string]any{"googlePlay": "https://play.google.com/store/apps/details?id=uz.lookly.app", "appStore": nil}), http.StatusOK, "")
}
