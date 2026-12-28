package httpapi_test

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"lookly/internal/auth"
	"lookly/internal/contracttest"
	"lookly/internal/httpapi"
)

// The gate's answers when what it asks fails or says no, with its
// dependencies replaced: the paths the database tests cannot reach.

type sessionsSaying struct {
	alive bool
	err   error
}

func (s sessionsSaying) Alive(context.Context, string, string) (bool, error) { return s.alive, s.err }

type usersSaying struct {
	exists     bool
	err        error
	asked      *int
	blocked    bool
	blockedErr error
}

func (u usersSaying) Blocked(context.Context, string) (bool, error) {
	return u.blocked, u.blockedErr
}

func (u usersSaying) Exists(context.Context, string) (bool, error) {
	*u.asked++
	return u.exists, u.err
}

type noConsentNeeded struct{}

func (noConsentNeeded) ConsentRequired(context.Context, string) (bool, error) { return false, nil }
func (noConsentNeeded) AIAllowed(context.Context, string) (bool, error)       { return true, nil }

func TestTheGateWhenTheStoreFailsOrTheAccountIsGone(t *testing.T) {
	t.Parallel()
	tokens := auth.NewTokens([]byte("gate-unit-secret-gate-unit-secret-gate"))
	now := time.Now()
	token := tokens.Sign(auth.Claims{Sub: "cuser", Email: "u@test.local", SID: "csession"}, now, now.Add(time.Minute))
	expired := tokens.Sign(auth.Claims{Sub: "cuser", Email: "u@test.local", SID: "csession"}, now.Add(-time.Hour), now.Add(-time.Minute))
	broken := errors.New("the store is down")

	for _, c := range []struct {
		name     string
		route    string
		token    string
		sessions sessionsSaying
		users    usersSaying
		status   int
		code     string
		asked    int // account look-ups
	}{
		{"deleted account, deletion route", "DELETE /api/v1/account", token, sessionsSaying{}, usersSaying{exists: false}, http.StatusNotFound, "NOT_FOUND", 1},
		{"signed out, deletion route", "DELETE /api/v1/account", token, sessionsSaying{}, usersSaying{exists: true}, http.StatusUnauthorized, "UNAUTHORIZED", 1},
		{"account look-up fails", "DELETE /api/v1/account", token, sessionsSaying{}, usersSaying{err: broken}, http.StatusInternalServerError, "INTERNAL", 1},
		{"expired token of a deleted account", "DELETE /api/v1/account", expired, sessionsSaying{}, usersSaying{exists: false}, http.StatusUnauthorized, "UNAUTHORIZED", 0},
		{"deleted account, another route", "GET /api/v1/profile", token, sessionsSaying{}, usersSaying{exists: false}, http.StatusUnauthorized, "UNAUTHORIZED", 0},
		{"session check fails", "GET /api/v1/profile", token, sessionsSaying{err: broken}, usersSaying{}, http.StatusInternalServerError, "INTERNAL", 0},
		{"session check fails, deletion route", "DELETE /api/v1/account", token, sessionsSaying{err: broken}, usersSaying{}, http.StatusInternalServerError, "INTERNAL", 0},
		{"live session, deletion route", "DELETE /api/v1/account", token, sessionsSaying{alive: true}, usersSaying{exists: false}, http.StatusNoContent, "", 0},
		{"blocked account", "GET /api/v1/profile", token, sessionsSaying{}, usersSaying{exists: true, blocked: true}, http.StatusForbidden, "ACCOUNT_BLOCKED", 0},
		{"blocked account, deletion route", "DELETE /api/v1/account", token, sessionsSaying{}, usersSaying{exists: true, blocked: true}, http.StatusForbidden, "ACCOUNT_BLOCKED", 0},
		{"block look-up fails", "GET /api/v1/profile", token, sessionsSaying{}, usersSaying{blockedErr: broken}, http.StatusInternalServerError, "INTERNAL", 0},
		{"blocked account, expired token", "GET /api/v1/profile", expired, sessionsSaying{}, usersSaying{blocked: true}, http.StatusUnauthorized, "UNAUTHORIZED", 0},
	} {
		asked := 0
		c.users.asked = &asked
		gate := &httpapi.Gate{Tokens: tokens, Sessions: c.sessions, Consent: noConsentNeeded{}, Users: c.users}
		reached := false
		h := httpapi.Gated(gate, slog.New(slog.NewJSONHandler(io.Discard, nil)), c.route, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			reached = true
			w.WriteHeader(http.StatusNoContent)
		}))
		method, path, _ := strings.Cut(c.route, " ")
		r := httptest.NewRequest(method, "http://app.example.uz"+path, nil)
		r.Header.Set("Authorization", "Bearer "+c.token)
		w := httptest.NewRecorder()
		h.ServeHTTP(w, r)
		var body struct{ Code string }
		_ = json.Unmarshal(w.Body.Bytes(), &body)
		if w.Code != c.status || body.Code != c.code || asked != c.asked || reached != (c.status == http.StatusNoContent) {
			t.Errorf("%s: %d %q, %d look-ups, handler reached %v; want %d %q, %d look-ups", c.name, w.Code, body.Code, asked, reached, c.status, c.code, c.asked)
		}
		if w.Code != http.StatusNoContent {
			contracttest.Response(t, method, path, w.Code, w.Header(), w.Body.Bytes())
		}
	}
}

type consentSaying struct {
	required    bool
	requiredErr error
	allowed     bool
	allowedErr  error
	asked       *int
}

func (c consentSaying) ConsentRequired(context.Context, string) (bool, error) {
	return c.required, c.requiredErr
}

func (c consentSaying) AIAllowed(context.Context, string) (bool, error) {
	*c.asked++
	return c.allowed, c.allowedErr
}

// unread is a request body that must not be read.
type unread struct{ t *testing.T }

func (u unread) Read([]byte) (int, error) {
	u.t.Error("the body of a refused request was read")
	return 0, io.EOF
}

// The routes that send something to the AI service need both AI consents;
// the gate says so before the body is read, after the consent to the texts,
// and an answer it cannot get is no permission.
func TestTheGateAsksForTheAIConsentsBeforeTheBodyIsRead(t *testing.T) {
	t.Parallel()
	tokens := auth.NewTokens([]byte("gate-unit-secret-gate-unit-secret-gate"))
	now := time.Now()
	token := tokens.Sign(auth.Claims{Sub: "cuser", Email: "u@test.local", SID: "csession"}, now, now.Add(time.Minute))
	broken := errors.New("the store is down")
	for _, c := range []struct {
		name    string
		consent consentSaying
		status  int
		code    string
		asked   int
	}{
		{"both given", consentSaying{allowed: true}, http.StatusNoContent, "", 1},
		{"one missing", consentSaying{}, http.StatusForbidden, "AI_CONSENT_REQUIRED", 1},
		{"the look-up fails", consentSaying{allowed: true, allowedErr: broken}, http.StatusInternalServerError, "INTERNAL", 1},
		{"the texts come first", consentSaying{required: true}, http.StatusForbidden, "CONSENT_REQUIRED", 0},
	} {
		for _, route := range append(httpapi.AIRoutes(), "GET /api/v1/profile") {
			asked, reached := 0, false
			c.consent.asked = &asked
			gate := &httpapi.Gate{Tokens: tokens, Sessions: sessionsSaying{alive: true}, Consent: c.consent, Users: usersSaying{exists: true, asked: new(int)}}
			h := httpapi.Gated(gate, slog.New(slog.DiscardHandler), route, http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
				reached = true
				w.WriteHeader(http.StatusNoContent)
			}))
			method, path, _ := strings.Cut(route, " ")
			var body io.Reader = unread{t}
			if method == http.MethodGet || c.status == http.StatusNoContent {
				body = nil
			}
			r := httptest.NewRequest(method, "http://app.example.uz"+path, body)
			r.Header.Set("Authorization", "Bearer "+token)
			w := httptest.NewRecorder()
			h.ServeHTTP(w, r)
			status, code, lookups := c.status, c.code, c.asked
			if method == http.MethodGet && !c.consent.required {
				status, code, lookups = http.StatusNoContent, "", 0 // no AI there
			}
			var answer struct{ Code string }
			_ = json.Unmarshal(w.Body.Bytes(), &answer)
			// An admitted request may still be refused for its missing body
			// (the route's own rule), never for the consents.
			if status == http.StatusNoContent && method != http.MethodGet {
				if asked != lookups || strings.Contains(answer.Code, "CONSENT") || w.Code >= http.StatusInternalServerError {
					t.Errorf("%s, %s: %d %q, %d look-ups", c.name, route, w.Code, answer.Code, asked)
				}
				continue
			}
			if w.Code != status || answer.Code != code || asked != lookups || reached != (status == http.StatusNoContent) {
				t.Errorf("%s, %s: %d %q, %d look-ups, handler reached %v; want %d %q, %d look-ups", c.name, route, w.Code, answer.Code, asked, reached, status, code, lookups)
			}
			if w.Code != http.StatusNoContent {
				contracttest.Response(t, method, path, w.Code, w.Header(), w.Body.Bytes())
			}
		}
	}
}
