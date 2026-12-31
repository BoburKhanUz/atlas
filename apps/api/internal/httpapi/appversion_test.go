package httpapi_test

import (
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"os"
	"slices"
	"strings"
	"testing"
	"time"

	"lookly/internal/appversion"
	"lookly/internal/auth"
	"lookly/internal/contracttest"
	"lookly/internal/httpapi"
)

// The oldest app version served (docs/plan/M7.md): a mobile request from an
// older app is refused with APP_UPDATE_REQUIRED before anything else of it
// is looked at; everything else is served as before.

func minimum(t *testing.T, s string) *appversion.Version {
	t.Helper()
	v, err := appversion.ParseMinimum(s)
	if err != nil {
		t.Fatal(err)
	}
	return &v
}

func TestTheGateRefusesAnAppOlderThanTheMinimum(t *testing.T) {
	t.Parallel()
	mobile := func(version string) http.Header {
		h := http.Header{"X-Atlas-Client": {"mobile"}}
		if version != "" {
			h.Set("X-Lookly-App-Version", version)
		}
		return h
	}
	for _, c := range []struct {
		name    string
		min     string // "" = no minimum
		route   string
		header  http.Header
		refused bool
	}{
		{"below the minimum", "1.2.0", "GET /api/v1/profile", mobile("1.1.9+40"), true},
		{"below, on a public route", "1.2.0", "POST /api/v1/auth/login", mobile("0.1.0+1"), true},
		{"below, on a gated public route", "1.2.0", "GET /api/v1/legal", mobile("1.1.0"), true},
		{"below, on the version check (it tells the old app what it needs)", "1.2.0", "GET /api/v1/app/version", mobile("1.1.0"), false},
		{"below, mobile written in capitals", "1.2.0", "GET /api/v1/profile", http.Header{"X-Atlas-Client": {"MOBILE"}, "X-Lookly-App-Version": {"1.0.0"}}, true},
		{"at the minimum", "1.2.0", "GET /api/v1/profile", mobile("1.2.0+41"), false},
		{"at the minimum, no build number", "1.2.0", "GET /api/v1/profile", mobile("1.2.0"), false},
		{"above the minimum", "1.2.0", "GET /api/v1/profile", mobile("1.10.0+90"), false},
		{"no minimum", "", "GET /api/v1/profile", mobile("0.0.1"), false},
		{"no version header", "1.2.0", "GET /api/v1/profile", mobile(""), false},
		{"not a version", "1.2.0", "GET /api/v1/profile", mobile("old"), false},
		{"the website", "1.2.0", "GET /api/v1/profile", http.Header{"X-Lookly-App-Version": {"0.1.0"}}, false},
		{"health check", "1.2.0", "GET /api/health", mobile("0.1.0"), false},
		{"signed image", "1.2.0", "GET /api/v1/media/{key}", mobile("0.1.0"), false},
		{"contract document", "1.2.0", "GET /api/v1/openapi.json", mobile("0.1.0"), false},
		{"error reports", "1.2.0", "POST /api/v1/client-errors", mobile("0.1.0"), false},
		{"session refresh", "1.2.0", "POST /api/v1/auth/refresh", mobile("0.1.0"), false},
		{"sign-out", "1.2.0", "POST /api/v1/auth/logout", mobile("0.1.0"), false},
	} {
		gate := &httpapi.Gate{Tokens: nobody{}, Sessions: sessionsSaying{}, Consent: noConsentNeeded{}}
		if c.min != "" {
			gate.MinAppVersion = minimum(t, c.min)
		}
		reached := false
		h := httpapi.Gated(gate, slog.New(slog.NewJSONHandler(io.Discard, nil)), c.route, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			reached = true
			w.WriteHeader(http.StatusNoContent)
		}))
		method, path, _ := strings.Cut(c.route, " ")
		w := do(h, method, "http://app.example.uz"+path, nil, c.header)
		if !c.refused {
			// Served: what the route does next (here, the stand-in handler
			// or the session check of a route that needs one) decides.
			if w.Code == http.StatusUpgradeRequired {
				t.Errorf("%s: refused, want served", c.name)
			}
			continue
		}
		if reached || w.Code != http.StatusUpgradeRequired {
			t.Fatalf("%s: %d, handler reached %v; want 426", c.name, w.Code, reached)
		}
		e := decodeEnvelope(t, w)
		if e.Code != "APP_UPDATE_REQUIRED" || e.Error != "Ilovaning yangi versiyasi chiqdi. Davom etish uchun ilovani yangilang." || e.RequestID == "" {
			t.Errorf("%s: %+v", c.name, e)
		}
		contracttest.Response(t, method, path, w.Code, w.Header(), w.Body.Bytes())
	}
}

// nobody verifies no token.
type nobody struct{}

func (nobody) Verify(string, time.Time) (auth.Claims, bool) { return auth.Claims{}, false }

func TestTheVersionCheckNamesTheMinimum(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		min  *appversion.Version
		want string
	}{
		// A request that names no platform (today's app): the server
		// setting, and no platform values (docs/plan/P0-app-policy.md).
		{nil, `{"features":{"buyingAdvisor":false,"colorProfile":false,"demoSignIn":false,"emailSignIn":false,"emailVerification":false,"smsSignIn":false,"stylist":true,"telegramNotifications":false,"telegramSignIn":false},"latestBuild":null,"latestVersion":null,"maintenance":{"active":false,"endsAt":null,"message":null,"startsAt":null},"minimumVersion":null,"releaseNotes":null,"storeUrl":null}`},
		{minimum(t, "1.2.0"), `{"features":{"buyingAdvisor":false,"colorProfile":false,"demoSignIn":false,"emailSignIn":false,"emailVerification":false,"smsSignIn":false,"stylist":true,"telegramNotifications":false,"telegramSignIn":false},"latestBuild":null,"latestVersion":null,"maintenance":{"active":false,"endsAt":null,"message":null,"startsAt":null},"minimumVersion":"1.2.0","releaseNotes":null,"storeUrl":null}`},
	} {
		s := httpapi.NewServer(httpapi.Services{MinAppVersion: c.min})
		h := httpapi.New(s, slog.New(slog.NewJSONHandler(io.Discard, nil)), &httpapi.Gate{MinAppVersion: c.min})
		// An app below the minimum gets the answer too: the update screen
		// shows the version it needs.
		w := do(h, http.MethodGet, "/api/v1/app/version", nil, http.Header{"X-Atlas-Client": {"mobile"}, "X-Lookly-App-Version": {"1.0.0+7"}})
		if w.Code != http.StatusOK || strings.TrimSpace(w.Body.String()) != c.want {
			t.Errorf("minimum %v: %d %s, want 200 %s", c.min, w.Code, w.Body, c.want)
		}
		if cc := w.Header().Get("Cache-Control"); cc != "no-store" {
			t.Errorf("Cache-Control %q", cc)
		}
		contracttest.Response(t, http.MethodGet, "/api/v1/app/version", w.Code, w.Header(), w.Body.Bytes())
	}
}

// The contract documents 426 on exactly the routes the gate checks the
// version of.
func TestTheContractDocumentsTheVersionRefusalWhereTheGateChecks(t *testing.T) {
	t.Parallel()
	raw, err := os.ReadFile(contracttest.RepoPath("docs/api/openapi.json"))
	if err != nil {
		t.Fatal(err)
	}
	var doc struct {
		Paths map[string]map[string]struct {
			Responses map[string]struct {
				Codes []string `json:"x-error-codes"`
			} `json:"responses"`
		} `json:"paths"`
	}
	if err := json.Unmarshal(raw, &doc); err != nil {
		t.Fatal(err)
	}
	exempt := httpapi.VersionExemptRoutes()
	// The app's eight exempt routes (the suggested language since B10) and
	// the website's store links; the website's checkout and the payment
	// providers' and stores' callbacks (B11), which no app sends; every route
	// of the admin panel (a web page, never the app) is exempt too.
	app := slices.DeleteFunc(slices.Clone(exempt), func(p string) bool { return strings.Contains(p, " /api/admin/") })
	slices.Sort(app)
	want := []string{
		"GET /api/health", "GET /api/v1/app/landing", "GET /api/v1/app/language", "GET /api/v1/app/version", "GET /api/v1/billing/orders/{id}",
		"GET /api/v1/billing/plans", "GET /api/v1/media/{key}", "GET /api/v1/openapi.json", "POST /api/v1/auth/logout", "POST /api/v1/auth/refresh",
		"POST /api/v1/billing/checkout", "POST /api/v1/client-errors",
		"POST /api/v1/payments/apple/notifications", "POST /api/v1/payments/click/complete", "POST /api/v1/payments/click/prepare",
		"POST /api/v1/payments/google/rtdn", "POST /api/v1/payments/payme", "POST /api/v1/payments/payx",
		"POST /api/v1/telegram/webhook",
	}
	if !slices.Equal(app, want) {
		t.Errorf("the app's exempt routes %v, want %v", app, want)
	}
	for _, pattern := range httpapi.ServedRoutes() {
		if strings.Contains(pattern, " /api/admin/") && !slices.Contains(exempt, pattern) {
			t.Errorf("%s: an admin route the version check applies to", pattern)
		}
	}
	for _, pattern := range httpapi.ServedRoutes() {
		method, path, _ := strings.Cut(pattern, " ")
		op := doc.Paths[path][strings.ToLower(method)]
		documented := slices.Equal(op.Responses["426"].Codes, []string{"APP_UPDATE_REQUIRED"})
		if isExempt := slices.Contains(exempt, pattern); documented == isExempt {
			t.Errorf("%s: the contract documents 426: %v; the gate exempts it: %v", pattern, documented, isExempt)
		}
	}
}
