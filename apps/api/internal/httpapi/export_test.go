package httpapi

import (
	"log/slog"
	"net/http"
	"slices"
	"strings"
	"time"

	"lookly/internal/apierr"
	"lookly/internal/httpapi/contract"
)

// Gated wraps next as the router wraps a route of the given pattern: the
// middleware (Wrap), the route's name, then the gate. Tests use it for routes
// later stages add (the gate's default: a session and a current consent).
func Gated(g *Gate, log *slog.Logger, route string, next http.Handler) http.Handler {
	return Wrap(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if info := infoFrom(r.Context()); info != nil {
			info.route = route
		}
		g.middleware(next).ServeHTTP(w, r)
	}), log)
}

// IdentityFrom is the caller the gate authenticated.
var IdentityFrom = identityFrom

// RouteRules describes the gate's table: route pattern → "public",
// "optional" or "required", with " exempt" appended for routes served
// although the consent is out of date.
func RouteRules() map[string]string {
	out := map[string]string{}
	for pattern, rule := range routes {
		name := map[access]string{
			public: "public", sessionOptional: "optional", sessionRequired: "required",
			adminSignIn: "admin sign-in", adminSession: "admin", superAdminSession: "super admin",
		}[rule.access]
		if rule.consentExempt {
			name += " exempt"
		}
		out[pattern] = name
	}
	return out
}

// VersionExemptRoutes are the routes served to an app older than the
// minimum version.
func VersionExemptRoutes() []string {
	var out []string
	for pattern, rule := range routes {
		if rule.versionExempt {
			out = append(out, pattern)
		}
	}
	return out
}

// MaintenanceExemptRoutes are the patterns the maintenance step never
// refuses: the app's exempt routes and every admin route.
func MaintenanceExemptRoutes() []string {
	var out []string
	for pattern, rule := range routes {
		if rule.maintenanceExempt || strings.Contains(pattern, " /api/admin/") {
			out = append(out, pattern)
		}
	}
	return out
}

// ServedRoutes are the patterns the generated router registers, and the
// routes served by hand (the media route, the payment callbacks,
// the Telegram bot's webhook).
func ServedRoutes() []string {
	m := &recordingMux{}
	contract.HandlerWithOptions(contract.NewStrictHandler(nil, nil), contract.StdHTTPServerOptions{BaseRouter: m})
	return append(append(m.patterns, mediaRoute, telegramWebhookRoute), paymentRoutes...)
}

type recordingMux struct{ patterns []string }

func (m *recordingMux) HandleFunc(pattern string, _ func(http.ResponseWriter, *http.Request)) {
	m.patterns = append(m.patterns, pattern)
}

func (m *recordingMux) ServeHTTP(http.ResponseWriter, *http.Request) {}

// TerminalCodes are the refresh refusals that clear a web client's cookies.
func TerminalCodes() []string {
	var codes []string
	for code := range terminal {
		codes = append(codes, string(code))
	}
	return codes
}

// WrapWithTimeout is Wrap with another request timeout.
func WrapWithTimeout(next http.Handler, log *slog.Logger, timeout time.Duration) http.Handler {
	return wrap(next, log, func(*http.Request) budget { return budget{body: DefaultBodyLimit, timeout: timeout} })
}

// UploadError maps an upload's error to the answer.
var UploadError = uploadError

// UploadStalled: the upload's error is logged as a step that ran out of
// time.
var UploadStalled = stalled

// RouteBudget is the body limit and the time limit of a route.
func RouteBudget(pattern string) (bodyLimit int64, timeout time.Duration) {
	b := budgetOf(pattern)
	return b.body, b.timeout
}

// InFlight counts uploads in flight as the server counts them.
type InFlight struct{ f inFlight }

// Enter takes a place for an upload of the user's.
func (i *InFlight) Enter(userID string) (leave func(), ok bool) { return i.f.enter(userID) }

// Users is how many users have an upload in flight.
func (i *InFlight) Users() int {
	i.f.mu.Lock()
	defer i.f.mu.Unlock()
	return len(i.f.perUser)
}

// ChatRequest is the turn a judged chat body asks for.
var ChatRequest = chatRequest

// ClientReports are the reports of a judged client errors body.
var ClientReports = clientReports

// RegisterBodyAt is RegisterBody judged at the moment now (the birth date
// must not be after that day in Tashkent).
func RegisterBodyAt(now time.Time) BodyRule {
	return func(raw []byte) ([]byte, *apierr.Error) { return registerBody(raw, now) }
}

// ProfilePatchBodyAt is ProfilePatchBody judged at the moment now.
func ProfilePatchBodyAt(now time.Time) BodyRule {
	return func(raw []byte) ([]byte, *apierr.Error) { return judgeProfilePatch(raw, now) }
}

// LegalConsentBodyAt is LegalConsentBody judged at the moment now.
func LegalConsentBodyAt(now time.Time) BodyRule {
	return func(raw []byte) ([]byte, *apierr.Error) { return legalConsentBody(raw, now) }
}

// AIRoutes are the routes the gate refuses without the AI consents, sorted.
func AIRoutes() []string {
	var out []string
	for pattern, rule := range routes {
		if rule.ai {
			out = append(out, pattern)
		}
	}
	slices.Sort(out)
	return out
}
