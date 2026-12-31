package httpapi_test

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"os"
	"slices"
	"strconv"
	"strings"
	"testing"
	"time"

	"lookly/internal/apppolicy"
	"lookly/internal/appsettings"
	"lookly/internal/contracttest"
	"lookly/internal/httpapi"
)

// The mobile app's version policy per platform and the maintenance mode
// (docs/plan/P0-app-policy.md), as the gate applies them.

// policyOf is a fixed snapshot in force.
type policyOf struct{ snap apppolicy.Snapshot }

func (p policyOf) Current(context.Context) apppolicy.Snapshot { return p.snap }

func snapshotOf(values map[string]string) policyOf {
	return policyOf{snap: apppolicy.Snapshot{Policy: appsettings.PolicyFrom(values), State: apppolicy.OK}}
}

const (
	playStore = "https://play.google.com/store/apps/details?id=uz.lookly.app"
	appStore  = "https://apps.apple.com/uz/app/lookly/id6740000000"
)

// forceOn is a policy with force update on for the platforms named, each
// with the minimum 1.1.0 and the released version 1.2.0.
func forceOn(platforms ...appsettings.Platform) map[string]string {
	v := map[string]string{
		appsettings.KeyLatestVersion: "1.2.0",
		appsettings.KeyGooglePlayURL: playStore,
		appsettings.KeyAppStoreURL:   appStore,
	}
	for _, p := range appsettings.Platforms {
		v[appsettings.KeyMinimumVersion(p)] = "1.1.0"
		v[appsettings.KeyReleaseStatus(p)] = "released"
		v[appsettings.KeyForceUpdate(p)] = strconv.FormatBool(slices.Contains(platforms, p))
	}
	return v
}

func mobileOn(platform, version string) http.Header {
	h := http.Header{"X-Atlas-Client": {"mobile"}, "X-Lookly-App-Version": {version}}
	if platform != "" {
		h.Set("X-Lookly-Platform", platform)
	}
	return h
}

func gateWith(policy httpapi.AppPolicy, legacy string, t *testing.T) *httpapi.Gate {
	g := &httpapi.Gate{Tokens: nobody{}, Sessions: sessionsSaying{}, Consent: noConsentNeeded{}, Policy: policy}
	if legacy != "" {
		g.MinAppVersion = minimum(t, legacy)
	}
	return g
}

// status is what the gate answers for the route: the stand-in handler's
// 204, or the refusal.
func status(t *testing.T, g *httpapi.Gate, route string, header http.Header) (int, *http.Response) {
	t.Helper()
	h := httpapi.Gated(g, slog.New(slog.NewJSONHandler(io.Discard, nil)), route, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusNoContent)
	}))
	method, path, _ := strings.Cut(route, " ")
	w := do(h, method, "http://app.example.uz"+path, nil, header)
	return w.Code, w.Result()
}

func TestEachPlatformHasItsOwnForcedMinimum(t *testing.T) {
	t.Parallel()
	android, ios := appsettings.Android, appsettings.IOS
	const route = "GET /api/v1/legal" // public: only the version step can refuse it
	for _, c := range []struct {
		name    string
		policy  map[string]string
		legacy  string
		header  http.Header
		refused bool
	}{
		{"Android below, force on", forceOn(android), "", mobileOn("android", "1.0.9+3"), true},
		{"Android below, force off", forceOn(), "", mobileOn("android", "1.0.9+3"), false},
		{"Android at the minimum, another build", forceOn(android), "", mobileOn("android", "1.1.0+99"), false},
		{"Android above", forceOn(android), "", mobileOn("android", "1.2.0"), false},
		{"iOS below while only Android is forced", forceOn(android), "", mobileOn("ios", "1.0.0"), false},
		{"iOS below, iOS forced", forceOn(ios), "", mobileOn("ios", "1.0.0"), true},
		{"Android below while only iOS is forced", forceOn(ios), "", mobileOn("android", "1.0.0"), false},
		{"platform in capitals", forceOn(ios), "", mobileOn("IOS", "1.0.0"), true},
		{"no minimum stored", map[string]string{appsettings.KeyForceUpdate(android): "true"}, "", mobileOn("android", "0.0.1"), false},
		{"no platform, no server setting", forceOn(android, ios), "", mobileOn("", "1.0.0"), false},
		{"no platform: the server setting", forceOn(), "1.1.0", mobileOn("", "1.0.0"), true},
		{"an unknown platform: the server setting", forceOn(android, ios), "", mobileOn("windows", "1.0.0"), false},
		{"an unknown platform below the server setting", forceOn(), "1.1.0", mobileOn("windows", "1.0.0"), true},
		{"a platform is never held to the server setting", forceOn(), "9.0.0", mobileOn("android", "1.0.0"), false},
		{"the website", forceOn(android, ios), "1.1.0", http.Header{"X-Lookly-Platform": {"android"}, "X-Lookly-App-Version": {"0.1.0"}}, false},
		{"no version header", forceOn(android), "", http.Header{"X-Atlas-Client": {"mobile"}, "X-Lookly-Platform": {"android"}}, false},
	} {
		code, _ := status(t, gateWith(snapshotOf(c.policy), c.legacy, t), route, c.header)
		if got := code == http.StatusUpgradeRequired; got != c.refused {
			t.Errorf("%s: %d; refused %v, want %v", c.name, code, got, c.refused)
		}
	}
	// The version check itself answers every app.
	if code, _ := status(t, gateWith(snapshotOf(forceOn(android)), "", t), "GET /api/v1/app/version", mobileOn("android", "1.0.0")); code == http.StatusUpgradeRequired {
		t.Error("the version check refused an old app")
	}
}

func TestAPolicyThatCannotBeReadRefusesNothing(t *testing.T) {
	t.Parallel()
	unavailable := policyOf{snap: apppolicy.Snapshot{State: apppolicy.Unavailable}}
	if code, _ := status(t, gateWith(unavailable, "", t), "GET /api/v1/legal", mobileOn("android", "0.0.1")); code != http.StatusNoContent {
		t.Errorf("unavailable policy: %d, want served", code)
	}
	invalid := snapshotOf(map[string]string{ // force on without a store link: cannot hold
		appsettings.KeyLatestVersion: "1.2.0", appsettings.KeyMinimumVersion(appsettings.Android): "1.1.0",
		appsettings.KeyReleaseStatus(appsettings.Android): "released", appsettings.KeyForceUpdate(appsettings.Android): "true",
	})
	if code, _ := status(t, gateWith(invalid, "", t), "GET /api/v1/legal", mobileOn("android", "0.0.1")); code != http.StatusNoContent {
		t.Errorf("a policy that does not hold: %d, want served", code)
	}
}

// maintenanceAt is a policy with the maintenance mode stored as given.
func maintenanceAt(enabled bool, startsAt, endsAt string) map[string]string {
	v := map[string]string{appsettings.KeyMaintenanceEnabled: strconv.FormatBool(enabled), appsettings.KeyMaintenanceMessage: "Texnik ishlar."}
	if startsAt != "" {
		v[appsettings.KeyMaintenanceStartsAt] = startsAt
	}
	if endsAt != "" {
		v[appsettings.KeyMaintenanceEndsAt] = endsAt
	}
	return v
}

var maintenanceNow = time.Date(2026, 12, 10, 21, 0, 0, 0, time.UTC)

func maintenanceGate(t *testing.T, values map[string]string) *httpapi.Gate {
	g := gateWith(snapshotOf(values), "", t)
	g.Now = func() time.Time { return maintenanceNow }
	return g
}

func TestMaintenanceRefusesTheAppButNotItsExemptRoutes(t *testing.T) {
	t.Parallel()
	on := maintenanceAt(true, "", "")
	app := mobileOn("android", "1.2.0")
	for _, route := range []string{
		"GET /api/v1/profile", "POST /api/v1/auth/login", "POST /api/v1/auth/register", "GET /api/v1/legal",
		"POST /api/v1/auth/password/reset", "GET /api/v1/wardrobe/items", "POST /api/v1/stylist/chat",
	} {
		code, res := status(t, maintenanceGate(t, on), route, app)
		if code != http.StatusServiceUnavailable {
			t.Errorf("%s: %d, want 503", route, code)
			continue
		}
		var e struct {
			Code, Error, RequestID string
		}
		body, _ := io.ReadAll(res.Body)
		if err := json.Unmarshal(body, &e); err != nil || e.Code != "MAINTENANCE" || e.Error != "Ilovada texnik ishlar olib borilmoqda. Birozdan so‘ng qayta urinib ko‘ring." {
			t.Errorf("%s: %s", route, body)
		}
		if ra := res.Header.Get("Retry-After"); ra != "300" {
			t.Errorf("%s: Retry-After %q, want 300 without an end", route, ra)
		}
		method, path, _ := strings.Cut(route, " ")
		contracttest.Response(t, method, path, code, res.Header, body)
	}
	for _, route := range httpapi.MaintenanceExemptRoutes() {
		if code, _ := status(t, maintenanceGate(t, on), route, app); code == http.StatusServiceUnavailable {
			t.Errorf("%s: refused during maintenance; it is exempt", route)
		}
	}
	// The website and other clients are never refused by it.
	web := http.Header{"X-Lookly-Platform": {"android"}}
	for _, route := range []string{"POST /api/v1/auth/password/reset", "GET /api/v1/legal", "GET /api/v1/profile"} {
		if code, _ := status(t, maintenanceGate(t, on), route, web); code == http.StatusServiceUnavailable {
			t.Errorf("%s from the website: refused during maintenance", route)
		}
	}
	// A mobile request without a platform or version is the app too.
	if code, _ := status(t, maintenanceGate(t, on), "GET /api/v1/legal", http.Header{"X-Atlas-Client": {"mobile"}}); code != http.StatusServiceUnavailable {
		t.Errorf("a mobile request without headers: %d, want 503", code)
	}
}

func TestMaintenanceFollowsItsStartAndEnd(t *testing.T) {
	t.Parallel()
	app := mobileOn("ios", "1.2.0")
	const route = "GET /api/v1/legal"
	for _, c := range []struct {
		name       string
		values     map[string]string
		refused    bool
		retryAfter string
	}{
		{"off", maintenanceAt(false, "", ""), false, ""},
		{"on, no times", maintenanceAt(true, "", ""), true, "300"},
		{"start ahead", maintenanceAt(true, "2026-12-10T21:00:01Z", ""), false, ""},
		{"start reached", maintenanceAt(true, "2026-12-10T21:00:00Z", ""), true, "300"},
		{"end past", maintenanceAt(true, "", "2026-12-10T21:00:00Z"), false, ""},
		{"end in 30 minutes", maintenanceAt(true, "", "2026-12-10T21:30:00Z"), true, "1800"},
		{"end in 10 seconds: at least a minute", maintenanceAt(true, "", "2026-12-10T21:00:10Z"), true, "60"},
		{"end in 5 hours: at most an hour", maintenanceAt(true, "", "2026-12-11T02:00:00Z"), true, "3600"},
		{"no end: it lasts", maintenanceAt(true, "2020-01-01T00:00:00Z", ""), true, "300"},
		{"on without its message: ignored", map[string]string{appsettings.KeyMaintenanceEnabled: "true"}, false, ""},
	} {
		code, res := status(t, maintenanceGate(t, c.values), route, app)
		if got := code == http.StatusServiceUnavailable; got != c.refused {
			t.Errorf("%s: %d; refused %v, want %v", c.name, code, got, c.refused)
			continue
		}
		if c.refused && res.Header.Get("Retry-After") != c.retryAfter {
			t.Errorf("%s: Retry-After %q, want %s", c.name, res.Header.Get("Retry-After"), c.retryAfter)
		}
	}
}

func TestAnOldAppIsSentToUpdateEvenDuringMaintenance(t *testing.T) {
	t.Parallel()
	values := forceOn(appsettings.Android)
	for k, v := range maintenanceAt(true, "", "") {
		values[k] = v
	}
	if code, _ := status(t, maintenanceGate(t, values), "GET /api/v1/legal", mobileOn("android", "1.0.0")); code != http.StatusUpgradeRequired {
		t.Errorf("%d, want 426: updating is what the user can do", code)
	}
}

// The contract documents 503 MAINTENANCE on exactly the routes the
// maintenance step checks.
func TestTheContractDocumentsMaintenanceWhereTheGateChecks(t *testing.T) {
	t.Parallel()
	raw, err := os.ReadFile(contracttest.RepoPath("docs/api/openapi.json"))
	if err != nil {
		t.Fatal(err)
	}
	var doc struct {
		Paths map[string]map[string]struct {
			Responses map[string]struct {
				Codes   []string       `json:"x-error-codes"`
				Headers map[string]any `json:"headers"`
			} `json:"responses"`
		} `json:"paths"`
	}
	if err := json.Unmarshal(raw, &doc); err != nil {
		t.Fatal(err)
	}
	exempt := httpapi.MaintenanceExemptRoutes()
	app := slices.DeleteFunc(slices.Clone(exempt), func(p string) bool { return strings.Contains(p, " /api/admin/") })
	slices.Sort(app)
	// The providers' and stores' callbacks (B11) are exempt too: a payment
	// made before maintenance must still be confirmed during it; and so are
	// the website's plans and order read (a buyer who has paid sees the
	// order). The checkout is not: a request that says it is the app's is
	// stopped like any other app request.
	want := []string{
		"GET /api/health", "GET /api/v1/app/landing", "GET /api/v1/app/language", "GET /api/v1/app/support", "GET /api/v1/app/version",
		"GET /api/v1/billing/orders/{id}", "GET /api/v1/billing/plans",
		"GET /api/v1/media/{key}", "GET /api/v1/openapi.json", "POST /api/v1/auth/logout", "POST /api/v1/auth/refresh",
		"POST /api/v1/client-errors",
		"POST /api/v1/payments/apple/notifications", "POST /api/v1/payments/click/complete", "POST /api/v1/payments/click/prepare",
		"POST /api/v1/payments/google/rtdn", "POST /api/v1/payments/payme", "POST /api/v1/payments/payx",
		"POST /api/v1/telegram/webhook",
	}
	if !slices.Equal(app, want) {
		t.Errorf("the app's maintenance-exempt routes %v, want %v", app, want)
	}
	for _, pattern := range httpapi.ServedRoutes() {
		method, path, _ := strings.Cut(pattern, " ")
		r := doc.Paths[path][strings.ToLower(method)].Responses["503"]
		documented := slices.Contains(r.Codes, "MAINTENANCE")
		isExempt := slices.Contains(exempt, pattern)
		if strings.Contains(pattern, " /api/admin/") && !isExempt {
			t.Errorf("%s: an admin route the maintenance step applies to", pattern)
		}
		if documented == isExempt {
			t.Errorf("%s: the contract documents 503 MAINTENANCE: %v; the gate exempts it: %v", pattern, documented, isExempt)
		}
		if documented && r.Headers["Retry-After"] == nil {
			t.Errorf("%s: 503 without Retry-After", pattern)
		}
	}
}

func TestTheVersionCheckAnswersThePlatformsPolicy(t *testing.T) {
	t.Parallel()
	values := forceOn(appsettings.Android)
	values[appsettings.KeyLatestBuild] = "15"
	values[appsettings.KeyReleaseNotes] = "Yangi obraz tavsiyalari."
	values[appsettings.KeyReleaseStatus(appsettings.IOS)] = "in_review"
	values[appsettings.KeyMaintenanceEnabled] = "true"
	values[appsettings.KeyMaintenanceMessage] = "Texnik ishlar."
	values[appsettings.KeyMaintenanceStartsAt] = "2026-12-10T22:00:00Z"
	policy := snapshotOf(values)
	for _, c := range []struct {
		name   string
		header http.Header
		want   string
	}{
		{"Android", mobileOn("android", "1.0.0"),
			`{"features":{"buyingAdvisor":false,"colorProfile":false,"demoSignIn":false,"emailSignIn":false,"emailVerification":false,"smsSignIn":false,"stylist":true,"telegramNotifications":false,"telegramSignIn":false},"latestBuild":15,"latestVersion":"1.2.0","maintenance":{"active":false,"endsAt":null,"message":"Texnik ishlar.","startsAt":"2026-12-10T22:00:00Z"},"minimumVersion":"1.1.0","releaseNotes":"Yangi obraz tavsiyalari.","storeUrl":"` + playStore + `"}`},
		{"iOS in review: nothing offered, nothing forced", mobileOn("ios", "1.0.0"),
			`{"features":{"buyingAdvisor":false,"colorProfile":false,"demoSignIn":false,"emailSignIn":false,"emailVerification":false,"smsSignIn":false,"stylist":true,"telegramNotifications":false,"telegramSignIn":false},"latestBuild":null,"latestVersion":null,"maintenance":{"active":false,"endsAt":null,"message":"Texnik ishlar.","startsAt":"2026-12-10T22:00:00Z"},"minimumVersion":null,"releaseNotes":null,"storeUrl":"` + appStore + `"}`},
		{"no platform", mobileOn("", "1.0.0"),
			`{"features":{"buyingAdvisor":false,"colorProfile":false,"demoSignIn":false,"emailSignIn":false,"emailVerification":false,"smsSignIn":false,"stylist":true,"telegramNotifications":false,"telegramSignIn":false},"latestBuild":null,"latestVersion":null,"maintenance":{"active":false,"endsAt":null,"message":"Texnik ishlar.","startsAt":"2026-12-10T22:00:00Z"},"minimumVersion":null,"releaseNotes":null,"storeUrl":null}`},
	} {
		s := httpapi.NewServer(httpapi.Services{AppPolicy: policy, Now: func() time.Time { return maintenanceNow }})
		g := &httpapi.Gate{Policy: policy, Now: func() time.Time { return maintenanceNow }}
		h := httpapi.New(s, slog.New(slog.NewJSONHandler(io.Discard, nil)), g)
		w := do(h, http.MethodGet, "/api/v1/app/version", nil, c.header)
		if w.Code != http.StatusOK || strings.TrimSpace(w.Body.String()) != c.want {
			t.Errorf("%s: %d\n got %s\nwant %s", c.name, w.Code, w.Body, c.want)
		}
		contracttest.Response(t, http.MethodGet, "/api/v1/app/version", w.Code, w.Header(), w.Body.Bytes())
	}
	// Active: the app's maintenance screen reads it here, and is not refused.
	values[appsettings.KeyMaintenanceStartsAt] = "2026-12-10T20:00:00Z"
	values[appsettings.KeyMaintenanceEndsAt] = "2026-12-10T23:00:00Z"
	policy = snapshotOf(values)
	s := httpapi.NewServer(httpapi.Services{AppPolicy: policy, Now: func() time.Time { return maintenanceNow }})
	h := httpapi.New(s, slog.New(slog.NewJSONHandler(io.Discard, nil)), &httpapi.Gate{Policy: policy, Now: func() time.Time { return maintenanceNow }})
	w := do(h, http.MethodGet, "/api/v1/app/version", nil, mobileOn("android", "1.2.0"))
	if !strings.Contains(w.Body.String(), `"maintenance":{"active":true,"endsAt":"2026-12-10T23:00:00Z","message":"Texnik ishlar.","startsAt":"2026-12-10T20:00:00Z"}`) {
		t.Errorf("during maintenance: %d %s", w.Code, w.Body)
	}
}

// A new app must read the answer of a server without the policy (only
// minimumVersion), and the answer of this server: the contract takes both;
// this server always sends every field.
func TestTheVersionAnswerOfAnOlderServerStillMeetsTheContract(t *testing.T) {
	t.Parallel()
	for _, body := range []string{
		`{"minimumVersion":"1.2.0"}`,
		`{"minimumVersion":null}`,
		`{"features":{"colorProfile":true,"stylist":true,"telegramSignIn":false},"latestBuild":15,"latestVersion":"1.2.0","maintenance":{"active":false,"endsAt":null,"message":null,"startsAt":null},"minimumVersion":"1.1.0","releaseNotes":"Yangi obraz tavsiyalari.","storeUrl":"` + playStore + `"}`,
	} {
		contracttest.Response(t, http.MethodGet, "/api/v1/app/version", http.StatusOK, http.Header{"Content-Type": {"application/json"}}, []byte(body))
	}
	// (minimumVersion stays required: contracttest's own table.)
	// This server sends every field, with or without a platform.
	for _, header := range []http.Header{mobileOn("android", "1.0.0"), mobileOn("", "1.0.0")} {
		policy := snapshotOf(forceOn(appsettings.Android))
		s := httpapi.NewServer(httpapi.Services{AppPolicy: policy})
		h := httpapi.New(s, slog.New(slog.NewJSONHandler(io.Discard, nil)), &httpapi.Gate{Policy: policy})
		w := do(h, http.MethodGet, "/api/v1/app/version", nil, header)
		var got map[string]any
		if err := json.Unmarshal(w.Body.Bytes(), &got); err != nil {
			t.Fatal(err)
		}
		for _, key := range []string{"minimumVersion", "latestVersion", "latestBuild", "releaseNotes", "storeUrl", "maintenance"} {
			if _, ok := got[key]; !ok {
				t.Errorf("%v: %s missing from %s", header, key, w.Body)
			}
		}
	}
}

// The app reads the sections switched on at every start (P1.4); a policy
// that could not be read turns nothing off.
func TestTheVersionCheckNamesTheSectionsSwitchedOff(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		name   string
		policy policyOf
		want   string
	}{
		{"stylist off", snapshotOf(map[string]string{appsettings.KeyFeatureStylist: "false", appsettings.KeyFeatureVisionAI: "false"}), `"features":{"buyingAdvisor":false,"colorProfile":false,"demoSignIn":false,"emailSignIn":false,"emailVerification":false,"smsSignIn":false,"stylist":false,"telegramNotifications":false,"telegramSignIn":false}`},
		// The colour profile is off until it is turned on (owner decision of
		// 2026-12-28); the snapshot has the server's flag applied.
		{"colour profile on", snapshotOf(map[string]string{appsettings.KeyFeatureColorProfile: "true"}), `"features":{"buyingAdvisor":false,"colorProfile":true,"demoSignIn":false,"emailSignIn":false,"emailVerification":false,"smsSignIn":false,"stylist":true,"telegramNotifications":false,"telegramSignIn":false}`},
		{"colour profile off", snapshotOf(map[string]string{appsettings.KeyFeatureColorProfile: "false"}), `"features":{"buyingAdvisor":false,"colorProfile":false,"demoSignIn":false,"emailSignIn":false,"emailVerification":false,"smsSignIn":false,"stylist":true,"telegramNotifications":false,"telegramSignIn":false}`},
		{"no policy read", policyOf{snap: apppolicy.Snapshot{State: apppolicy.Unavailable}}, `"features":{"buyingAdvisor":false,"colorProfile":false,"demoSignIn":false,"emailSignIn":false,"emailVerification":false,"smsSignIn":false,"stylist":true,"telegramNotifications":false,"telegramSignIn":false}`},
		// SMS sign-in (B9): the switch alone does not offer it on a server
		// without an SMS provider (the integration tests cover one with).
		{"sms switched on, no provider", snapshotOf(map[string]string{appsettings.KeyFeatureSMSSignIn: "true"}), `"features":{"buyingAdvisor":false,"colorProfile":false,"demoSignIn":false,"emailSignIn":false,"emailVerification":false,"smsSignIn":false,"stylist":true,"telegramNotifications":false,"telegramSignIn":false}`},
		// The e-mail code (B9) likewise needs the server's mail.
		{"e-mail code switched on, no mail", snapshotOf(map[string]string{appsettings.KeyFeatureEmailCode: "true"}), `"features":{"buyingAdvisor":false,"colorProfile":false,"demoSignIn":false,"emailSignIn":false,"emailVerification":false,"smsSignIn":false,"stylist":true,"telegramNotifications":false,"telegramSignIn":false}`},
		// The buying advisor (BA2) is off until the owner turns it on.
		{"buying advisor switched on", snapshotOf(map[string]string{appsettings.KeyFeatureBuyingAdvisor: "true"}), `"features":{"buyingAdvisor":true,"colorProfile":false,"demoSignIn":false,"emailSignIn":false,"emailVerification":false,"smsSignIn":false,"stylist":true,"telegramNotifications":false,"telegramSignIn":false}`},
		{"buying advisor stored invalid", snapshotOf(map[string]string{appsettings.KeyFeatureBuyingAdvisor: "yes"}), `"features":{"buyingAdvisor":false,"colorProfile":false,"demoSignIn":false,"emailSignIn":false,"emailVerification":false,"smsSignIn":false,"stylist":true,"telegramNotifications":false,"telegramSignIn":false}`},
	} {
		s := httpapi.NewServer(httpapi.Services{AppPolicy: c.policy, Now: func() time.Time { return maintenanceNow }})
		h := httpapi.New(s, slog.New(slog.NewJSONHandler(io.Discard, nil)), &httpapi.Gate{Policy: c.policy, Now: func() time.Time { return maintenanceNow }})
		w := do(h, http.MethodGet, "/api/v1/app/version", nil, mobileOn("android", "1.0.0"))
		if w.Code != http.StatusOK || !strings.Contains(w.Body.String(), c.want) {
			t.Errorf("%s: %d %s", c.name, w.Code, w.Body)
		}
		contracttest.Response(t, http.MethodGet, "/api/v1/app/version", w.Code, w.Header(), w.Body.Bytes())
	}
}
