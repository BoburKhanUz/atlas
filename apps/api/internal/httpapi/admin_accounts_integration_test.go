//go:build integration

package httpapi_test

import (
	"context"
	"errors"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"testing"
	"time"

	"lookly/internal/admin"
	"lookly/internal/apierr"
	"lookly/internal/dbtest"
	"lookly/internal/httpapi"
)

// The Adminlar page (B8.7d, docs/plan/B8.md: Adminlar): the list, the role,
// disabling and enabling, the 2FA reset, and their guards.

func (a *api) adminAccounts(token string) answer {
	a.t.Helper()
	return a.do(call{method: http.MethodGet, path: "/api/admin/v1/admins", cookies: adminCookies(token), headers: a.adminHeaders()})
}

// adminAccountAction posts one of the changes (role, disable, enable,
// 2fa-reset) to the admin id.
func (a *api) adminAccountAction(token, id, action string, body any) answer {
	a.t.Helper()
	return a.do(call{path: "/api/admin/v1/admins/" + url.PathEscape(id) + "/" + action, contract: "/api/admin/v1/admins/{id}/" + action,
		body: body, cookies: adminCookies(token), headers: a.adminHeaders()})
}

// accountRow is the list's row of an admin.
func (a *api) accountRow(token, email string) map[string]any {
	a.t.Helper()
	got := a.adminAccounts(token)
	a.is(got, http.StatusOK, "")
	for _, r := range got.body["admins"].([]any) {
		if r.(map[string]any)["email"] == email {
			return r.(map[string]any)
		}
	}
	a.t.Fatalf("%s is not in the list: %s", email, got.raw)
	return nil
}

// signedInSecond is a second admin with the role, signed in; it returns
// the admin's id, session token and authenticator key.
func (a *api) signedInSecond(email string, role admin.Role) (id, token, key string) {
	a.t.Helper()
	id, err := a.admins.CreateSuperAdmin(context.Background(), email, "Ikkinchi admin", adminPassword)
	if err != nil {
		a.t.Fatal(err)
	}
	if role != admin.SuperAdmin {
		a.exec(`UPDATE "AdminUser" SET role = $1 WHERE id = $2`, string(role), id)
	}
	token, key = a.adminFirstSignIn(email, adminPassword)
	return id, token, key
}

func (a *api) adminIDOf(email string) string {
	a.t.Helper()
	var id string
	if err := a.pool.QueryRow(context.Background(), `SELECT id FROM "AdminUser" WHERE email = $1`, email).Scan(&id); err != nil {
		a.t.Fatal(err)
	}
	return id
}

func TestTheAdminsListShowsEveryAdmin(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	me := a.adminIDOf(adminEmail)
	helperID, _, _ := a.signedInSecond("helper@lookly.uz", admin.Admin)
	a.exec(`UPDATE "AdminUser" SET "lastLoginAt" = '2026-12-01T09:00:00Z' WHERE id = $1`, helperID)
	a.exec(`UPDATE "AdminUser" SET "lastLoginAt" = '2026-12-05T08:00:00.5Z' WHERE id = $1`, me)
	a.exec(`INSERT INTO "AdminUser" (id, email, name, role, "inviteHash", "inviteExpiresAt") VALUES ('inv-1', 'new@lookly.uz', 'Yangi admin', 'admin', '\x01', '2026-12-06T10:00:00Z')`)
	a.exec(`INSERT INTO "AdminUser" (id, email, name, role, "passwordHash", "disabledAt") VALUES ('off-1', 'off@lookly.uz', 'Aziz', 'super_admin', 'x', '2026-11-30T10:00:00Z')`)

	got := a.adminAccounts(token)
	a.is(got, http.StatusOK, "")
	want := jsonOf(t, []map[string]any{
		{"id": "off-1", "email": "off@lookly.uz", "name": "Aziz", "role": "super_admin", "twoFactor": "pending", "lastLoginAt": nil, "status": "disabled", "inviteExpiresAt": nil},
		{"id": me, "email": adminEmail, "name": "Bosh admin", "role": "super_admin", "twoFactor": "enabled", "lastLoginAt": "2026-12-05T08:00:00.5Z", "status": "active", "inviteExpiresAt": nil},
		{"id": helperID, "email": "helper@lookly.uz", "name": "Ikkinchi admin", "role": "admin", "twoFactor": "enabled", "lastLoginAt": "2026-12-01T09:00:00Z", "status": "active", "inviteExpiresAt": nil},
		{"id": "inv-1", "email": "new@lookly.uz", "name": "Yangi admin", "role": "admin", "twoFactor": "pending", "lastLoginAt": nil, "status": "invited", "inviteExpiresAt": "2026-12-06T10:00:00Z"},
	})
	if jsonOf(t, got.body["admins"]) != want {
		t.Errorf("the admins:\n%s\nwant:\n%s", jsonOf(t, got.body["admins"]), want)
	}
	noPrivateData(t, "the admins", got, "passwordHash", "totpSecret", "inviteHash", adminPassword)
}

func TestASuperAdminChangesAnotherAdmin(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	id, helper, key := a.signedInSecond("helper@lookly.uz", admin.Admin)
	// row is the admin as the answers show them, but for the last sign-in
	// (the list's test checks it; here the admin signs in again and again).
	row := func(role, twoFactor, status string) string {
		return jsonOf(t, map[string]any{"id": id, "email": "helper@lookly.uz", "name": "Ikkinchi admin", "role": role, "twoFactor": twoFactor,
			"status": status, "inviteExpiresAt": nil})
	}
	shown := func(v any) string {
		m := v.(map[string]any)
		delete(m, "lastLoginAt")
		return jsonOf(t, m)
	}
	signedOut := func(what string, tok string) {
		t.Helper()
		if got := a.adminMe(tok); got.status != http.StatusUnauthorized {
			t.Errorf("after %s the admin is still signed in: %d %s", what, got.status, got.raw)
		}
	}

	// The role: the answer is the admin as the list shows it; their sessions end.
	got := a.adminAccountAction(token, id, "role", map[string]any{"role": "super_admin"})
	a.is(got, http.StatusOK, "")
	if shown(got.body["admin"]) != row("super_admin", "enabled", "active") || shown(a.accountRow(token, "helper@lookly.uz")) != row("super_admin", "enabled", "active") {
		t.Errorf("after the role change: %s", got.raw)
	}
	signedOut("the role change", helper)
	wantError(t, a.adminAccountAction(token, id, "role", map[string]any{"role": "super_admin"}), http.StatusConflict, "CONFLICT", admin.MsgSameRole.String())

	// Disable: the admin cannot sign in; enable: they can again.
	helper = a.adminLoginAgain("helper@lookly.uz", key)
	got = a.adminAccountAction(token, id, "disable", nil)
	a.is(got, http.StatusOK, "")
	if shown(got.body["admin"]) != row("super_admin", "enabled", "disabled") {
		t.Errorf("after disabling: %s", got.raw)
	}
	signedOut("disabling", helper)
	if got := a.adminLogin("helper@lookly.uz", adminPassword); got.status != http.StatusUnauthorized {
		t.Errorf("a disabled admin signs in: %d %s", got.status, got.raw)
	}
	wantError(t, a.adminAccountAction(token, id, "disable", nil), http.StatusConflict, "CONFLICT", admin.MsgAlreadyDisabled.String())
	got = a.adminAccountAction(token, id, "enable", nil)
	a.is(got, http.StatusOK, "")
	if shown(got.body["admin"]) != row("super_admin", "enabled", "active") {
		t.Errorf("after enabling: %s", got.raw)
	}
	wantError(t, a.adminAccountAction(token, id, "enable", nil), http.StatusConflict, "CONFLICT", admin.MsgNotDisabled.String())

	// 2FA reset: the sessions end and the next sign-in sets the authenticator again.
	helper = a.adminLoginAgain("helper@lookly.uz", key)
	got = a.adminAccountAction(token, id, "2fa-reset", nil)
	a.is(got, http.StatusOK, "")
	if shown(got.body["admin"]) != row("super_admin", "pending", "active") {
		t.Errorf("after the 2FA reset: %s", got.raw)
	}
	signedOut("the 2FA reset", helper)
	wantError(t, a.adminAccountAction(token, id, "2fa-reset", nil), http.StatusConflict, "CONFLICT", admin.MsgTwoFactorNotSet.String())
	if login := a.adminLogin("helper@lookly.uz", adminPassword); login.status != http.StatusOK || login.body["step"] != "enrol" {
		t.Errorf("the sign-in after the 2FA reset: %d %s, want the enrolment", login.status, login.raw)
	}

	// Back to Admin (ending the sign-in left waiting for the enrolment), and
	// every change is in the audit log with what it ended.
	a.is(a.adminAccountAction(token, id, "role", map[string]any{"role": "admin"}), http.StatusOK, "")
	var entries []string
	for _, e := range a.adminAuditPage(token, url.Values{"target": {"helper@lookly.uz"}}).body["entries"].([]any) {
		m := e.(map[string]any)
		if !accountAction(m["action"].(string)) {
			continue // the server command's creation of the admin
		}
		target := m["target"].(map[string]any)
		entries = append(entries, m["action"].(string)+" "+jsonOf(t, m["details"])+" "+target["type"].(string)+":"+target["id"].(string)+" by "+m["actor"].(map[string]any)["email"].(string))
	}
	by := " admin:" + id + " by " + adminEmail
	want := []string{
		`admin.role_changed {"from":"super_admin","sessionsEnded":1,"to":"admin"}` + by,
		`admin.2fa_reset {"sessionsEnded":1}` + by,
		`admin.enabled {}` + by,
		`admin.disabled {"sessionsEnded":1}` + by,
		`admin.role_changed {"from":"admin","sessionsEnded":1,"to":"super_admin"}` + by,
	}
	if strings.Join(entries, "\n") != strings.Join(want, "\n") {
		t.Errorf("the audit entries:\n%s\nwant:\n%s", strings.Join(entries, "\n"), strings.Join(want, "\n"))
	}
}

// accountAction: the action is one of the changes to admins.
func accountAction(action string) bool {
	switch action {
	case admin.ActionRoleChanged, admin.ActionDisabled, admin.ActionEnabled, admin.ActionTwoFactorReset:
		return true
	}
	return false
}

// adminLoginAgain signs an enrolled admin in with a fresh code.
func (a *api) adminLoginAgain(email, key string) string {
	a.t.Helper()
	login := a.adminLogin(email, adminPassword)
	if login.status != http.StatusOK || login.body["step"] != "code" {
		a.t.Fatalf("sign-in of %s: %d %s", email, login.status, login.raw)
	}
	a.adminLater(31 * time.Second) // a new time step: the last code is used
	got := a.adminCode(login.cookies[httpapi.AdminCookie].Value, authenticatorCode(a.t, key, a.adminNow()))
	a.is(got, http.StatusOK, "")
	return got.cookies[httpapi.AdminCookie].Value
}

func TestTheAdminChangesAreRefused(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	me := a.adminIDOf(adminEmail)
	for _, c := range []struct {
		action string
		body   any
	}{{"role", map[string]any{"role": "admin"}}, {"disable", nil}, {"enable", nil}, {"2fa-reset", nil}} {
		wantError(t, a.adminAccountAction(token, me, c.action, c.body), http.StatusConflict, "CONFLICT", admin.MsgNotOnYourself.String())
		wantError(t, a.adminAccountAction(token, "nobody", c.action, c.body), http.StatusNotFound, "NOT_FOUND", admin.MsgAdminNotFound.String())
	}
	id, _, _ := a.signedInSecond("helper@lookly.uz", admin.Admin)
	for _, body := range []any{map[string]any{}, map[string]any{"role": "owner"}, map[string]any{"role": nil}} {
		a.is(a.adminAccountAction(token, id, "role", body), http.StatusBadRequest, "VALIDATION_ERROR")
	}
	// Behind the gate, the list checks the role again.
	var e *apierr.Error
	if _, err := a.accounts.List(context.Background(), admin.Identity{AdminID: id, Role: admin.Admin}); !errors.As(err, &e) || e.Code != apierr.Forbidden {
		t.Errorf("an Admin's list: %v, want FORBIDDEN", err)
	}
	big := `{"role":"admin","x":"` + strings.Repeat("a", httpapi.DefaultBodyLimit) + `"}`
	a.is(a.adminAccountAction(token, id, "role", big), http.StatusRequestEntityTooLarge, "PAYLOAD_TOO_LARGE")
	if got := a.adminAccounts(token).body["admins"].([]any); len(got) != 2 {
		t.Errorf("the refusals changed the admins: %v", got)
	}
	for _, e := range a.adminAuditPage(token, url.Values{"target": {"helper@lookly.uz"}}).body["entries"].([]any) {
		if action := e.(map[string]any)["action"].(string); accountAction(action) {
			t.Errorf("a refusal was audited: %s", action)
		}
	}
}

// Two Super Admins demoting or disabling each other at once: the locks put
// one after the other, and the second, no longer a Super Admin (or no
// longer enabled), is refused, so one Super Admin remains.
func TestTwoSuperAdminsActingOnEachOtherLeaveOne(t *testing.T) {
	t.Parallel()
	for _, action := range []string{"role", "disable"} {
		a := newAPI(t, apiOptions{})
		a.signedInAdmin()
		first := a.adminIDOf(adminEmail)
		second, _, _ := a.signedInSecond("second@lookly.uz", admin.SuperAdmin)
		who := func(id, email string) admin.Identity {
			return admin.Identity{AdminID: id, Email: email, Role: admin.SuperAdmin}
		}
		for range 20 {
			errs := make([]error, 2)
			var wg sync.WaitGroup
			for i, pair := range [][2]admin.Identity{{who(first, adminEmail), who(second, "second@lookly.uz")}, {who(second, "second@lookly.uz"), who(first, adminEmail)}} {
				wg.Add(1)
				go func() {
					defer wg.Done()
					if action == "role" {
						_, errs[i] = a.accounts.ChangeRole(context.Background(), pair[0], pair[1].AdminID, admin.Admin)
					} else {
						_, errs[i] = a.accounts.Disable(context.Background(), pair[0], pair[1].AdminID)
					}
				}()
			}
			wg.Wait()
			if (errs[0] == nil) == (errs[1] == nil) {
				t.Fatalf("%s: both or neither went through: %v", action, errs)
			}
			refused := errs[0]
			if refused == nil {
				refused = errs[1]
			}
			var e *apierr.Error
			if !errors.As(refused, &e) || e.Code != apierr.Forbidden {
				t.Fatalf("%s: the second was refused with %v, want FORBIDDEN", action, refused)
			}
			var left int
			if err := a.pool.QueryRow(context.Background(), `SELECT count(*) FROM "AdminUser" WHERE role = 'super_admin' AND "disabledAt" IS NULL`).Scan(&left); err != nil {
				t.Fatal(err)
			}
			if left != 1 {
				t.Fatalf("%s: %d enabled Super Admins left, want 1", action, left)
			}
			a.exec(`UPDATE "AdminUser" SET role = 'super_admin', "disabledAt" = NULL`)
		}
	}
}

// The changes to admins count with the settings saves: 60 an hour per
// admin. The 61st is refused with Retry-After and writes nothing; an hour
// later the admin changes again.
func TestAdminChangesAreLimitedWithTheSettingSaves(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	id, _, _ := a.signedInSecond("helper@lookly.uz", admin.Admin)
	for i := range 30 {
		a.is(a.putSettings(token, "ai-budget", map[string]any{"monthlyBudgetUsd": 10 + i}), http.StatusOK, "")
	}
	for i := range 30 {
		action := []string{"disable", "enable"}[i%2]
		a.is(a.adminAccountAction(token, id, action, nil), http.StatusOK, "")
	}
	before := len(a.adminAudit())
	got := a.adminAccountAction(token, id, "disable", nil)
	wantError(t, got, http.StatusTooManyRequests, "RATE_LIMITED", "")
	if got.header.Get("Retry-After") == "" {
		t.Errorf("no Retry-After: %v", got.header)
	}
	if n := len(a.adminAudit()); n != before {
		t.Errorf("a refused change wrote %d audit entries", n-before)
	}
	if got := a.accountRow(token, "helper@lookly.uz")["status"]; got != "active" {
		t.Errorf("a refused change disabled the admin: %v", got)
	}
	dbtest.SetClock(t, a.pool, time.Now().Add(admin.ChangesPerAdmin.Window+time.Minute))
	a.is(a.adminAccountAction(token, id, "disable", nil), http.StatusOK, "")
}
