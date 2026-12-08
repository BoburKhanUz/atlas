//go:build integration

// The mobile app's version policy and maintenance mode in Tizim sozlamalari
// (docs/plan/P0-app-policy.md): a Super Admin saves the released version,
// each platform's policy and the maintenance mode; an Admin only reads; the
// rules between values are checked against what is stored; every change is
// audited; the gate applies a save at once.

package httpapi_test

import (
	"context"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

const (
	looklyPlay  = "https://play.google.com/store/apps/details?id=uz.lookly.app"
	looklyStore = "https://apps.apple.com/uz/app/lookly/id6740000000"
)

func released(version string) map[string]any {
	return map[string]any{"latestVersion": version, "latestBuild": 15, "releaseNotes": "Yangi obraz tavsiyalari."}
}

func platformPolicy(minimum any, force bool, status string) map[string]any {
	return map[string]any{"minimumVersion": minimum, "forceUpdate": force, "status": status}
}

// refused checks a 400 VALIDATION_ERROR naming the member and saying why.
func (a *api) refused(got answer, member, message string) {
	a.t.Helper()
	if got.status != http.StatusBadRequest || got.body["code"] != "VALIDATION_ERROR" {
		a.t.Fatalf("%d %s, want 400 VALIDATION_ERROR", got.status, got.raw)
	}
	details, _ := got.body["details"].([]any)
	if len(details) == 0 {
		a.t.Fatalf("no details: %s", got.raw)
	}
	d := details[0].(map[string]any)
	if d["path"] != member || d["message"] != message || got.body["error"] != message {
		a.t.Errorf("refused at %v: %v (error %v); want %s: %s", d["path"], d["message"], got.body["error"], member, message)
	}
}

// appAsks is a request of the app on the platform with the version.
func (a *api) appAsks(platform, version, path string) answer {
	a.t.Helper()
	headers := map[string]string{"X-Lookly-App-Version": version}
	if platform != "" {
		headers["X-Lookly-Platform"] = platform
	}
	return a.do(call{method: http.MethodGet, path: path, mobile: true, headers: headers})
}

func TestASuperAdminSetsThePlatformPoliciesAndTheGateFollowsAtOnce(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()

	// Before anything is set, an old app is served.
	a.is(a.appAsks("android", "0.1.0+1", "/api/v1/legal"), http.StatusOK, "")

	// The released version, then the store link, then Android's policy.
	a.is(a.putSettings(token, "mobile-app", released("1.2.0")), http.StatusOK, "")
	a.is(a.putSettings(token, "stores", map[string]any{"googlePlay": looklyPlay, "appStore": nil}), http.StatusOK, "")
	got := a.putSettings(token, "mobile-app/android", platformPolicy("1.1.0", true, "released"))
	a.is(got, http.StatusOK, "")
	android := got.body["mobileApp"].(map[string]any)["android"].(map[string]any)
	if android["enforcedMinimum"] != "1.1.0" || android["storeUrlMatchesApp"] != true {
		t.Errorf("Android after the save: %v", android)
	}

	// At once, with no wait for the cache: Android below the minimum is sent
	// to update; iOS (its own policy, unset) and the website are not.
	if got := a.appAsks("android", "1.0.9+3", "/api/v1/legal"); got.status != http.StatusUpgradeRequired || got.body["code"] != "APP_UPDATE_REQUIRED" {
		t.Errorf("Android below: %d %s", got.status, got.raw)
	}
	a.is(a.appAsks("android", "1.1.0+40", "/api/v1/legal"), http.StatusOK, "")
	a.is(a.appAsks("ios", "1.0.0", "/api/v1/legal"), http.StatusOK, "")
	a.is(a.appAsks("", "1.0.0", "/api/v1/legal"), http.StatusOK, "") // no platform: the server setting, empty
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/legal", headers: map[string]string{"X-Lookly-Platform": "android", "X-Lookly-App-Version": "0.1.0"}}), http.StatusOK, "")

	// The app's start check says it all.
	version := a.appAsks("android", "1.0.9+3", "/api/v1/app/version")
	if version.body["minimumVersion"] != "1.1.0" || version.body["latestVersion"] != "1.2.0" || version.body["storeUrl"] != looklyPlay || version.body["releaseNotes"] != "Yangi obraz tavsiyalari." {
		t.Errorf("Android's version check: %s", version.raw)
	}
	if ios := a.appAsks("ios", "1.0.0", "/api/v1/app/version"); ios.body["minimumVersion"] != nil || ios.body["latestVersion"] != nil {
		t.Errorf("iOS's version check (not released): %s", ios.raw)
	}

	// Saving iOS leaves Android's keys alone.
	a.is(a.putSettings(token, "mobile-app/ios", platformPolicy("1.0.0", false, "in_review")), http.StatusOK, "")
	for _, key := range []string{"app.android.minimumVersion", "app.android.forceUpdate", "app.android.status"} {
		if a.settingValue(key) == "" {
			t.Errorf("%s was touched by the iOS save", key)
		}
	}
	if got := a.appAsks("android", "1.0.9", "/api/v1/legal"); got.status != http.StatusUpgradeRequired {
		t.Errorf("Android after the iOS save: %d", got.status)
	}

	// Force update off: nobody is refused, the minimum stays saved.
	got = a.putSettings(token, "mobile-app/android", platformPolicy("1.1.0", false, "released"))
	a.is(got, http.StatusOK, "")
	a.is(a.appAsks("android", "1.0.9", "/api/v1/legal"), http.StatusOK, "")

	sameAudits(t, a.settingAudits(), [][3]any{
		{"app.latestBuild", nil, "15"},
		{"app.latestVersion", nil, "1.2.0"},
		{"app.releaseNotes", nil, "Yangi obraz tavsiyalari."},
		{"store.googlePlayUrl", nil, looklyPlay},
		{"app.android.forceUpdate", nil, "true"},
		{"app.android.minimumVersion", nil, "1.1.0"},
		{"app.android.status", nil, "released"},
		{"app.ios.forceUpdate", nil, "false"},
		{"app.ios.minimumVersion", nil, "1.0.0"},
		{"app.ios.status", nil, "in_review"},
		{"app.android.forceUpdate", "true", "false"},
	})
	noPrivateData(t, "the settings", a.adminSettings(token))
}

// settingValue is the stored value of key; "" when not stored.
func (a *api) settingValue(key string) string {
	a.t.Helper()
	var v string
	if err := a.pool.QueryRow(context.Background(), `SELECT value FROM "AppSetting" WHERE key = $1`, key).Scan(&v); err != nil && !strings.Contains(err.Error(), "no rows") {
		a.t.Fatal(err)
	}
	return v
}

func TestThePolicySavesRefuseWhatWouldBreakARule(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()

	// V5: force before the released version is saved, its link and minimum given.
	a.is(a.putSettings(token, "stores", map[string]any{"googlePlay": nil, "appStore": looklyStore}), http.StatusOK, "")
	a.refused(a.putSettings(token, "mobile-app/ios", platformPolicy("1.0.0", true, "released")), "forceUpdate", "Majburiy yangilash uchun avval “Yangi versiya”da joriy versiyani saqlang")
	// V6: no minimum before the released version.
	a.refused(a.putSettings(token, "mobile-app/android", platformPolicy("1.0.0", false, "not_released")), "minimumVersion", "Minimal versiyadan oldin “Yangi versiya”da joriy versiyani saqlang")
	a.is(a.putSettings(token, "mobile-app", released("1.2.0")), http.StatusOK, "")
	// V6: the minimum above the released version.
	a.refused(a.putSettings(token, "mobile-app/android", platformPolicy("1.2.1", false, "released")), "minimumVersion", "Minimal versiya joriy versiyadan (1.2.0) yuqori bo‘lmasin")
	// V5: force without a minimum, while not released, without a link.
	a.refused(a.putSettings(token, "mobile-app/android", platformPolicy(nil, true, "released")), "minimumVersion", "Majburiy yangilash uchun minimal versiyani kiriting")
	a.refused(a.putSettings(token, "mobile-app/android", platformPolicy("1.1.0", true, "rolling_out")), "forceUpdate", "Majburiy yangilash uchun avval shu platformaning do‘kon havolasini kiriting")
	a.is(a.putSettings(token, "stores", map[string]any{"googlePlay": looklyPlay, "appStore": nil}), http.StatusOK, "")
	a.refused(a.putSettings(token, "mobile-app/android", platformPolicy("1.1.0", true, "rolling_out")), "status", "Majburiy yangilash faqat holat “Chiqarilgan” bo‘lganda yoqiladi")
	a.is(a.putSettings(token, "mobile-app/android", platformPolicy("1.1.0", true, "released")), http.StatusOK, "")

	// While Android is forced: V8 (status), V7 (released version lowered or
	// cleared), V11 (its link cleared).
	a.refused(a.putSettings(token, "mobile-app/android", platformPolicy("1.1.0", true, "in_review")), "status", "Majburiy yangilash faqat holat “Chiqarilgan” bo‘lganda yoqiladi")
	a.refused(a.putSettings(token, "mobile-app", released("1.0.0")), "latestVersion", "Joriy versiya Android minimal versiyasidan (1.1.0) past bo‘lmasin")
	a.refused(a.putSettings(token, "mobile-app", map[string]any{"latestVersion": nil, "latestBuild": nil, "releaseNotes": nil}), "latestVersion", "Joriy versiyani o‘chirib bo‘lmaydi: Android’da majburiy yangilash yoqilgan")
	a.refused(a.putSettings(token, "stores", map[string]any{"googlePlay": nil, "appStore": nil}), "googlePlay", "Android’da majburiy yangilash yoqilgan: avval uni o‘chiring, keyin havolani o‘zgartiring")
	// iOS's link is not Android's: it can be set and cleared.
	a.is(a.putSettings(token, "stores", map[string]any{"googlePlay": looklyPlay, "appStore": looklyStore}), http.StatusOK, "")
	a.is(a.putSettings(token, "stores", map[string]any{"googlePlay": looklyPlay, "appStore": nil}), http.StatusOK, "")

	// V12: a store link saved now must be Lookly's own page.
	a.refused(a.putSettings(token, "stores", map[string]any{"googlePlay": "https://play.google.com/store/apps/details?id=other.app", "appStore": nil}), "googlePlay",
		"Havola Lookly ilovasining Google Play sahifasi bo‘lsin (https://play.google.com/store/apps/details?id=uz.lookly.app)")
	a.refused(a.putSettings(token, "stores", map[string]any{"googlePlay": looklyPlay, "appStore": "https://apps.apple.com/uz/app/lookly"}), "appStore",
		"Havola Lookly ilovasining App Store sahifasi bo‘lsin (https://apps.apple.com/.../id...)")

	// The values' own rules (V1–V4).
	a.refused(a.putSettings(token, "mobile-app", map[string]any{"latestVersion": "1.2.0+15", "latestBuild": 15, "releaseNotes": nil}), "latestVersion", "Versiya 1.2.0 ko‘rinishida bo‘lsin (har bir qism 0–9999, build raqamisiz)")
	a.refused(a.putSettings(token, "mobile-app", map[string]any{"latestVersion": "1.2.0", "latestBuild": 0, "releaseNotes": nil}), "latestBuild", "Build raqami 1 dan 999 999 999 gacha butun son bo‘lsin")
	a.refused(a.putSettings(token, "mobile-app", map[string]any{"latestVersion": "1.2.0", "latestBuild": 1.5, "releaseNotes": nil}), "latestBuild", "Build raqami 1 dan 999 999 999 gacha butun son bo‘lsin")
	a.refused(a.putSettings(token, "mobile-app", map[string]any{"latestVersion": "1.2.0", "latestBuild": 15, "releaseNotes": strings.Repeat("a", 501)}), "releaseNotes", "Yangilanish izohi 500 belgidan oshmasin")
	a.refused(a.putSettings(token, "mobile-app/ios", map[string]any{"minimumVersion": nil, "forceUpdate": "yes", "status": "released"}), "forceUpdate", "Majburiy yangilash yoqilgan yoki o‘chirilgan bo‘lsin")
	if got := a.putSettings(token, "mobile-app/ios", map[string]any{"minimumVersion": nil, "forceUpdate": false, "status": "live"}); got.status != http.StatusBadRequest {
		t.Errorf("an unknown status: %d", got.status)
	}

	// Nothing refused was stored or audited.
	if v := a.settingValue("app.android.status"); v != "released" {
		t.Errorf("Android's status %q after the refusals", v)
	}
	for _, row := range a.settingAudits() {
		if row[2] == "in_review" || row[2] == "1.0.0" {
			t.Errorf("a refused value was audited: %v", row)
		}
	}
}

func TestMaintenanceStopsTheAppButNotThePanelOrTheWebsite(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()

	// V9, V10.
	a.refused(a.putSettings(token, "maintenance", map[string]any{"enabled": true, "message": nil, "startsAt": nil, "endsAt": nil}), "message", "Tanaffus yoqilganda foydalanuvchiga ko‘rsatiladigan xabarni yozing")
	a.refused(a.putSettings(token, "maintenance", map[string]any{"enabled": true, "message": "Texnik ishlar.", "startsAt": "2099-01-02T10:00:00Z", "endsAt": "2099-01-02T09:00:00Z"}), "endsAt", "Tugash vaqti boshlanish vaqtidan keyin bo‘lsin")
	a.refused(a.putSettings(token, "maintenance", map[string]any{"enabled": true, "message": "Texnik ishlar.", "startsAt": nil, "endsAt": "2020-01-01T00:00:00Z"}), "endsAt", "Tugash vaqti hozirgi vaqtdan keyin bo‘lsin")
	a.refused(a.putSettings(token, "maintenance", map[string]any{"enabled": true, "message": "Texnik ishlar.", "startsAt": "ertaga", "endsAt": nil}), "startsAt", "Vaqt to‘liq sana va vaqt bo‘lsin (masalan, 2026-12-10T21:00:00Z)")

	// On, no end: it lasts until turned off. A time with an offset is kept
	// in UTC.
	got := a.putSettings(token, "maintenance", map[string]any{"enabled": true, "message": " Texnik ishlar. ", "startsAt": nil, "endsAt": "2099-01-02T15:00:00+05:00"})
	a.is(got, http.StatusOK, "")
	m := got.body["maintenance"].(map[string]any)
	if m["state"] != "active" || m["message"] != "Texnik ishlar." || m["endsAt"] != "2099-01-02T10:00:00Z" {
		t.Errorf("maintenance after the save: %v", m)
	}
	if e := got.body["effective"].(map[string]any); e["maintenanceActive"] != true {
		t.Errorf("effective: %v", e)
	}

	// The app is refused at once, with the wait; its exempt routes work.
	refusal := a.appAsks("android", "1.2.0", "/api/v1/legal")
	if refusal.status != http.StatusServiceUnavailable || refusal.body["code"] != "MAINTENANCE" || refusal.header.Get("Retry-After") != "3600" {
		t.Errorf("the app during maintenance: %d %s Retry-After %q", refusal.status, refusal.raw, refusal.header.Get("Retry-After"))
	}
	version := a.appAsks("android", "1.2.0", "/api/v1/app/version")
	if version.status != http.StatusOK {
		t.Fatalf("the version check during maintenance: %d", version.status)
	}
	if mm := version.body["maintenance"].(map[string]any); mm["active"] != true || mm["message"] != "Texnik ishlar." {
		t.Errorf("the version check during maintenance: %s", version.raw)
	}
	for _, path := range []string{"/api/v1/app/support", "/api/health", "/api/v1/app/landing"} {
		if got := a.appAsks("ios", "1.2.0", path); got.status != http.StatusOK {
			t.Errorf("%s during maintenance: %d %s", path, got.status, got.raw)
		}
	}
	// The website and the panel keep working.
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/legal"}), http.StatusOK, "")
	a.is(a.adminSettings(token), http.StatusOK, "")

	// Off: the app is served again.
	a.is(a.putSettings(token, "maintenance", map[string]any{"enabled": false, "message": "Texnik ishlar.", "startsAt": nil, "endsAt": nil}), http.StatusOK, "")
	a.is(a.appAsks("android", "1.2.0", "/api/v1/legal"), http.StatusOK, "")

	sameAudits(t, a.settingAudits(), [][3]any{
		{"maintenance.enabled", nil, "true"},
		{"maintenance.endsAt", nil, "2099-01-02T10:00:00Z"},
		{"maintenance.message", nil, "Texnik ishlar."},
		{"maintenance.enabled", "true", "false"},
		{"maintenance.endsAt", "2099-01-02T10:00:00Z", nil},
	})
}

func TestAnAdminReadsTheAppPolicyButCannotChangeIt(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.signedInAdmin()
	a.newAdminWithRole("helper@lookly.uz")
	helper, _ := a.adminFirstSignIn("helper@lookly.uz", adminPassword)
	a.is(a.adminSettings(helper), http.StatusOK, "")
	for part, body := range map[string]any{
		"mobile-app":         released("1.2.0"),
		"mobile-app/android": platformPolicy(nil, false, "released"),
		"mobile-app/ios":     platformPolicy(nil, false, "released"),
		"maintenance":        map[string]any{"enabled": false, "message": nil, "startsAt": nil, "endsAt": nil},
	} {
		if got := a.putSettings(helper, part, body); got.status != http.StatusForbidden || got.body["code"] != "FORBIDDEN" {
			t.Errorf("%s by an Admin: %d %s", part, got.status, got.raw)
		}
		if got := a.putSettings("", part, body); got.status != http.StatusUnauthorized {
			t.Errorf("%s without a session: %d", part, got.status)
		}
	}
	if n := len(a.settingAudits()); n != 0 {
		t.Errorf("%d setting changes audited", n)
	}
}

func TestAStoredPolicyThatDoesNotHoldIsShownAndNotEnforced(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	// Stored by hand: force on for Android with a link that is not
	// Lookly's page, and a minimum that is not a version for iOS.
	a.exec(`INSERT INTO "AppSetting" (key, value) VALUES
		('app.latestVersion', '1.2.0'), ('store.googlePlayUrl', 'https://play.google.com/x'),
		('app.android.minimumVersion', '1.1.0'), ('app.android.status', 'released'), ('app.android.forceUpdate', 'true'),
		('app.ios.minimumVersion', '1.1')`)
	a.policy.Refresh(context.Background())
	a.is(a.appAsks("android", "0.1.0", "/api/v1/legal"), http.StatusOK, "")
	got := a.adminSettings(token)
	effective := got.body["effective"].(map[string]any)
	if compactJSON(t, effective["invalidKeys"]) != `["app.android.forceUpdate","app.ios.minimumVersion"]` {
		t.Errorf("effective: %v", effective)
	}
	android := got.body["mobileApp"].(map[string]any)["android"].(map[string]any)
	if android["storeUrlMatchesApp"] != false || android["enforcedMinimum"] != nil || android["forceUpdate"] != true {
		t.Errorf("Android: %v", android)
	}
	status := a.adminStatus(token)
	if p := status.body["appPolicy"].(map[string]any); p["state"] != "slow" {
		t.Errorf("the status card: %v", p)
	}
}

func TestAnEndedMaintenanceCannotBeSavedWithAnotherPastEnd(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	// A maintenance that ended by itself (written as it would be stored).
	a.exec(`INSERT INTO "AppSetting" (key, value) VALUES
		('maintenance.enabled', 'true'), ('maintenance.message', 'Texnik ishlar.'), ('maintenance.endsAt', '2020-01-01T00:00:00Z')`)
	a.policy.Refresh(context.Background())
	if m := a.adminSettings(token).body["maintenance"].(map[string]any); m["state"] != "ended" {
		t.Fatalf("stored: %v", m)
	}
	// Saved again as it is (the card sends every value): allowed; another
	// past end: refused (V10).
	a.is(a.putSettings(token, "maintenance", map[string]any{"enabled": true, "message": "Texnik ishlar.", "startsAt": nil, "endsAt": "2020-01-01T00:00:00Z"}), http.StatusOK, "")
	a.refused(a.putSettings(token, "maintenance", map[string]any{"enabled": true, "message": "Texnik ishlar.", "startsAt": nil, "endsAt": "2021-06-01T00:00:00Z"}), "endsAt", "Tugash vaqti hozirgi vaqtdan keyin bo‘lsin")
}

func TestALinkStoredBeforeTheRuleDoesNotBlockSavingTheOther(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	legacy := "https://play.google.com/store/apps/details?id=uz.lookly" // on the store's host, not Lookly's id
	a.exec(`INSERT INTO "AppSetting" (key, value) VALUES ('store.googlePlayUrl', $1)`, legacy)
	a.policy.Refresh(context.Background())
	android := a.adminSettings(token).body["mobileApp"].(map[string]any)["android"].(map[string]any)
	if android["storeUrl"] != legacy || android["storeUrlMatchesApp"] != false {
		t.Fatalf("the stored link: %v", android)
	}
	// The card sends both links: the unchanged one is kept, the new one saved.
	a.is(a.putSettings(token, "stores", map[string]any{"googlePlay": legacy, "appStore": looklyStore}), http.StatusOK, "")
	if v := a.settingValue("store.appStoreUrl"); v != looklyStore {
		t.Errorf("the App Store link: %q", v)
	}
	// Changing it to another link that is not Lookly's page is refused.
	a.refused(a.putSettings(token, "stores", map[string]any{"googlePlay": legacy + "x", "appStore": looklyStore}), "googlePlay",
		"Havola Lookly ilovasining Google Play sahifasi bo‘lsin (https://play.google.com/store/apps/details?id=uz.lookly.app)")
}

func TestSignedImagesKeepTheirChecksDuringMaintenance(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	key := "users/u1/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d_display.webp"
	if err := a.images.Put(context.Background(), key, []byte("the bytes")); err != nil {
		t.Fatal(err)
	}
	a.is(a.putSettings(token, "maintenance", map[string]any{"enabled": true, "message": "Texnik ishlar.", "startsAt": nil, "endsAt": nil}), http.StatusOK, "")
	fetch := func(link string) (int, string) {
		t.Helper()
		w := httptest.NewRecorder()
		r := httptest.NewRequest(http.MethodGet, "http://app.example.uz"+strings.TrimPrefix(link, "http://app.example.uz"), nil)
		r.Header.Set("X-Atlas-Client", "mobile")
		r.Header.Set("X-Lookly-Platform", "android")
		r.Header.Set("X-Lookly-App-Version", "1.2.0")
		a.handler.ServeHTTP(w, r)
		return w.Code, w.Body.String()
	}
	link, _ := a.media.Sign(key, time.Now())
	path := link[strings.Index(link, "/api/"):]
	if status, body := fetch(path); status != http.StatusOK || body != "the bytes" {
		t.Errorf("a signed image during maintenance: %d %q", status, body)
	}
	if status, _ := fetch(path[:len(path)-2] + "xx"); status != http.StatusNotFound {
		t.Errorf("a bad signature during maintenance: %d, want 404", status)
	}
	expired, _ := a.media.Sign(key, time.Now().Add(-30*24*time.Hour))
	if status, _ := fetch(expired[strings.Index(expired, "/api/"):]); status != http.StatusNotFound {
		t.Errorf("an expired link during maintenance: %d, want 404", status)
	}
	// Any other route of the app is refused meanwhile.
	if got := a.appAsks("android", "1.2.0", "/api/v1/legal"); got.status != http.StatusServiceUnavailable {
		t.Errorf("the app: %d", got.status)
	}
}
