//go:build integration

// A blocked account (B8, docs/plan/B8.md story 11 and decision D5): sign-in,
// refresh and every request that needs a session answer 403 ACCOUNT_BLOCKED,
// even when the block reached the database without ending the sessions (a
// sign-in committed at the same moment). Unblocking lets the user sign in
// again; the old sessions stay ended. The admin's block route is B8.3's own
// test; here the mark is set in the database.

package httpapi_test

import (
	"net/http"
	"testing"

	"lookly/internal/apierr"
)

const blockedMessage = "Hisobingiz bloklangan. Savollar bo‘lsa, qo‘llab-quvvatlash xizmatiga yozing."

func (a *api) markBlocked(userID string) {
	a.t.Helper()
	a.exec(`UPDATE "User" SET "blockedAt" = now(), "blockedReason" = 'spam' WHERE id = $1`, userID)
}

func (a *api) unmarkBlocked(userID string) {
	a.t.Helper()
	a.exec(`UPDATE "User" SET "blockedAt" = NULL, "blockedReason" = NULL WHERE id = $1`, userID)
}

func wantBlocked(t *testing.T, what string, got answer) {
	t.Helper()
	if got.status != http.StatusForbidden || got.body["code"] != string(apierr.AccountBlocked) || got.body["error"] != blockedMessage {
		t.Errorf("%s: %d %s, want 403 ACCOUNT_BLOCKED with the owner's text", what, got.status, got.raw)
	}
}

func TestABlockedAccountIsRefusedEverywhere(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	web := a.webLogin()
	phone := a.mobileRegister(nil)
	webID, phoneID := a.userID(web.email), a.userID(phone.email)
	a.markBlocked(webID)
	a.markBlocked(phoneID)

	// Every request that needs a session, with a token that is still valid.
	wantBlocked(t, "web profile", a.do(call{method: http.MethodGet, path: "/api/v1/profile", cookies: map[string]string{"atlas_at": web.at}}))
	wantBlocked(t, "mobile profile", a.do(call{method: http.MethodGet, path: "/api/v1/profile", bearer: phone.accessToken}))
	wantBlocked(t, "me", a.me(call{bearer: phone.accessToken}))
	wantBlocked(t, "account deletion", a.do(call{method: http.MethodDelete, path: "/api/v1/account", bearer: phone.accessToken}))

	// Refresh: refused, and the family ends with the reason "blocked".
	wantBlocked(t, "web refresh", a.refreshWeb(web.rt))
	wantBlocked(t, "mobile refresh", a.refreshMobile(phone.refreshToken))
	if reason := a.revokeReason(a.familyOf(phone.refreshToken)); reason != "blocked" {
		t.Errorf("the family's revoke reason %q, want blocked", reason)
	}
	wantBlocked(t, "mobile refresh again", a.refreshMobile(phone.refreshToken))

	// Sign-in: told only after the right password; a wrong one reveals nothing.
	wantBlocked(t, "sign-in", a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": web.email, "password": password}}))
	wrong := a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": web.email, "password": "boshqa-parol-1"}})
	a.is(wrong, http.StatusUnauthorized, apierr.Unauthorized)

	// Signing out still works (the app clears its tokens).
	if got := a.do(call{path: "/api/v1/auth/logout", mobile: true, body: map[string]any{"refreshToken": phone.refreshToken}, bearer: phone.accessToken}); got.status >= 300 {
		t.Errorf("logout: %d %s", got.status, got.raw)
	}

	// Unblocked: the user signs in again; the old sessions stay ended.
	a.unmarkBlocked(webID)
	a.webLoginAs(web.email)
	a.is(a.refreshWeb(web.rt), http.StatusUnauthorized, apierr.SessionRevoked)
	if got := a.do(call{method: http.MethodGet, path: "/api/v1/profile", cookies: map[string]string{"atlas_at": web.at}}); got.status != http.StatusUnauthorized {
		t.Errorf("an old token after the unblock: %d %s, want 401", got.status, got.raw)
	}
}
