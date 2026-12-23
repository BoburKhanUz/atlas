//go:build integration

package httpapi_test

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"regexp"
	"strings"
	"sync"
	"testing"
	"time"

	"lookly/internal/admin"
	"lookly/internal/apierr"
	"lookly/internal/httpapi"
	"lookly/internal/mail"
)

// The invites (B8.7e, docs/plan/B8.md: Adminlar, decision D2): adding an
// admin, the invite e-mail and its link, sending it again, and the invite
// page's step.

var inviteLinkPattern = regexp.MustCompile(`^https://lookly\.example\.uz/admin/invite#token=([A-Za-z0-9_-]{43})$`)

const invitedPassword = "Yangi-admin-2026"

// sameList: got holds want, in order.
func sameList(got []string, want ...string) bool {
	return strings.Join(got, ",") == strings.Join(want, ",")
}

func (a *api) addAdmin(token string, body any) answer {
	a.t.Helper()
	return a.do(call{path: "/api/admin/v1/admins", body: body, cookies: adminCookies(token), headers: a.adminHeaders()})
}

func (a *api) acceptInvite(body any) answer {
	a.t.Helper()
	return a.do(call{path: "/api/admin/v1/auth/invite", body: body, headers: a.adminHeaders()})
}

func (a *api) inviteMailer(box mail.Sender) *admin.InviteMailer {
	return admin.NewInviteMailer(a.admins, box, linkOrigin, slog.New(slog.NewJSONHandler(lockedWriter{a.logMu, a.log}, nil)))
}

// inviteToken does what the worker does for an invite job of the admin and
// returns the token of the link that was e-mailed.
func (a *api) inviteToken(adminID string) string {
	a.t.Helper()
	box := &outbox{}
	if err := a.inviteMailer(box).Send(context.Background(), adminID); err != nil {
		a.t.Fatal(err)
	}
	if len(box.messages) != 1 {
		a.t.Fatalf("invite e-mails: %d, want 1", len(box.messages))
	}
	m := box.messages[0]
	lines := strings.Split(m.Text, "\n\n")
	if len(lines) < 3 {
		a.t.Fatalf("the invite text: %q", m.Text)
	}
	match := inviteLinkPattern.FindStringSubmatch(lines[2])
	if match == nil {
		a.t.Fatalf("no invite link in %q", m.Text)
	}
	if !strings.Contains(m.HTML, `href="`+lines[2]+`"`) {
		a.t.Errorf("the HTML does not link %s: %s", lines[2], m.HTML)
	}
	return match[1]
}

// invited adds an admin through the API and returns their id.
func (a *api) invited(token, email string) string {
	a.t.Helper()
	got := a.addAdmin(token, map[string]any{"email": email, "name": "Yangi admin", "role": "admin"})
	a.is(got, http.StatusOK, "")
	return got.body["admin"].(map[string]any)["id"].(string)
}

func TestAnInvitedAdminSetsAPasswordAndTheAuthenticator(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{trustProxy: true})
	a.adminClient = "198.51.100.7"
	token := a.signedInAdmin()

	// Added: invited, no link yet, the e-mail job queued with the id only.
	got := a.addAdmin(token, map[string]any{"email": "Yangi@Lookly.UZ", "name": "  Yangi admin ", "role": "admin"})
	a.is(got, http.StatusOK, "")
	added := got.body["admin"].(map[string]any)
	id, _ := added["id"].(string)
	want := jsonOf(t, map[string]any{"id": id, "email": "yangi@lookly.uz", "name": "Yangi admin", "role": "admin", "twoFactor": "pending",
		"lastLoginAt": nil, "status": "invited", "inviteExpiresAt": nil})
	if id == "" || jsonOf(t, added) != want || jsonOf(t, a.accountRow(token, "yangi@lookly.uz")) != want {
		t.Errorf("the admin added: %s\nwant %s", got.raw, want)
	}
	if jobs := a.queued("admin_invite_mail"); len(jobs) != 1 || jobs[0] != `{"adminId": "`+id+`"}` {
		t.Errorf("the invite jobs: %v", jobs)
	}
	if attempts := query[int](a, `SELECT max(max_attempts) FROM river.river_job WHERE kind = 'admin_invite_mail'`); attempts != 4 {
		t.Errorf("the invite job's attempts: %d, want 4", attempts)
	}
	if e := a.lastAudit(admin.ActionAdded); e.adminEmail != adminEmail || e.target != "yangi@lookly.uz" || e.details != `{"role": "admin"}` || e.ip != "198.51.100.7" {
		t.Errorf("the audit entry: %+v", e)
	}

	// The worker's e-mail: to the admin, naming them and the role; the link
	// works 24 hours from when it was made.
	box := &outbox{}
	before := a.adminNow()
	if err := a.inviteMailer(box).Send(context.Background(), id); err != nil {
		t.Fatal(err)
	}
	after := a.adminNow()
	if len(box.messages) != 1 || box.messages[0].To != "yangi@lookly.uz" || box.messages[0].Subject != "Lookly: admin paneliga taklif" ||
		!strings.Contains(box.messages[0].Text, "Assalomu alaykum, Yangi admin!") || !strings.Contains(box.messages[0].Text, " Admin sifatida taklif qilishdi") {
		t.Fatalf("the invite e-mail: %+v", box.messages)
	}
	link := inviteLinkPattern.FindStringSubmatch(strings.Split(box.messages[0].Text, "\n\n")[2])
	if link == nil {
		t.Fatalf("the invite e-mail's link: %q", box.messages[0].Text)
	}
	invite := link[1]
	expires, err := time.Parse(time.RFC3339Nano, a.accountRow(token, "yangi@lookly.uz")["inviteExpiresAt"].(string))
	if err != nil || expires.Before(before.Add(admin.InviteTTL).Truncate(time.Microsecond)) || expires.After(after.Add(admin.InviteTTL)) {
		t.Errorf("the link expires at %v (%v), want 24 hours after %v", expires, err, before)
	}

	// Not yet a password: the sign-in refuses the address as any other.
	wantError(t, a.adminLogin("yangi@lookly.uz", invitedPassword), http.StatusUnauthorized, "UNAUTHORIZED", "")

	// A password that breaks the rule is refused, and the link still works.
	got = a.acceptInvite(map[string]any{"token": invite, "password": "qisqa1"})
	wantError(t, got, http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgNewPassword.String())
	if paths := detailPaths(got); len(paths) != 1 || paths[0] != "password" {
		t.Errorf("the refusal's paths: %v", paths)
	}

	// The invite page's step: the password is set, the sign-in waits at the
	// enrolment, and the code finishes it as at a first sign-in.
	got = a.acceptInvite(map[string]any{"token": invite, "password": invitedPassword})
	a.is(got, http.StatusOK, "")
	enrolment, _ := got.body["enrolment"].(map[string]any)
	if got.body["step"] != "enrol" || enrolment == nil || !strings.HasPrefix(enrolment["uri"].(string), "otpauth://totp/") {
		t.Fatalf("the invite step: %s", got.raw)
	}
	c := got.cookies[httpapi.AdminCookie]
	if c == nil || c.MaxAge != int(admin.SignInTTL.Seconds()) || !c.HttpOnly || c.Path != "/api/admin" {
		t.Fatalf("the sign-in cookie: %+v", c)
	}
	key := enrolment["key"].(string)
	code := a.adminCode(c.Value, authenticatorCode(t, key, a.adminNow()))
	a.is(code, http.StatusOK, "")
	if code.body["admin"].(map[string]any)["role"] != "admin" || a.adminMe(code.cookies[httpapi.AdminCookie].Value).status != http.StatusOK {
		t.Errorf("after the code: %s", code.raw)
	}
	row := a.accountRow(token, "yangi@lookly.uz")
	if row["status"] != "active" || row["twoFactor"] != "enabled" || row["inviteExpiresAt"] != nil {
		t.Errorf("the admin after the invite: %v", row)
	}

	// Once: the link is used up. The password signs in from now on.
	wantError(t, a.acceptInvite(map[string]any{"token": invite, "password": invitedPassword}), http.StatusNotFound, "NOT_FOUND", admin.MsgInviteInvalid.String())
	a.adminSignIn("yangi@lookly.uz", invitedPassword, key)

	// The log: added, the refused sign-in, accepted (by the admin), the
	// enrolment's entries and the sign-in after; neither the link nor the
	// password anywhere.
	var tail []string
	for _, r := range a.adminAudit() {
		if r.target == "yangi@lookly.uz" || r.adminEmail == "yangi@lookly.uz" {
			tail = append(tail, r.action)
		}
	}
	if !sameList(tail, admin.ActionAdded, admin.ActionSignInFailed, admin.ActionInviteAccepted, admin.ActionTwoFactorSet, admin.ActionSignedIn, admin.ActionSignedIn) {
		t.Errorf("the audit entries: %v", tail)
	}
	if e := a.lastAudit(admin.ActionInviteAccepted); e.adminID != id || e.adminEmail != "yangi@lookly.uz" || e.ip != "198.51.100.7" || e.details != "{}" {
		t.Errorf("the accepted entry: %+v", e)
	}
	for what, text := range map[string]string{
		"the audit log": query[string](a, `SELECT coalesce(string_agg(row_to_json(l)::text, ' '), '') FROM "AdminAuditLog" l`),
		"the jobs":      query[string](a, `SELECT coalesce(string_agg(row_to_json(j)::text, ' '), '') FROM river.river_job j`),
		"the log":       a.logs(),
	} {
		if strings.Contains(text, invite) || strings.Contains(text, invitedPassword) {
			t.Errorf("%s carries the link or the password", what)
		}
	}
}

func TestSendingAnInviteAgainEndsTheEarlierLink(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	id := a.invited(token, "yangi@lookly.uz")
	first := a.inviteToken(id)

	got := a.adminAccountAction(token, id, "invite", nil)
	a.is(got, http.StatusOK, "")
	if row := got.body["admin"].(map[string]any); row["status"] != "invited" || row["inviteExpiresAt"] != nil {
		t.Errorf("sent again: %s", got.raw)
	}
	if e := a.lastAudit(admin.ActionInviteResent); e.target != "yangi@lookly.uz" || e.details != "{}" {
		t.Errorf("the audit entry: %+v", e)
	}
	if jobs := a.queued("admin_invite_mail"); len(jobs) != 2 || jobs[1] != `{"adminId": "`+id+`"}` {
		t.Errorf("the invite jobs: %v", jobs)
	}
	// At once, before the new e-mail leaves; and for good after it.
	wantError(t, a.acceptInvite(map[string]any{"token": first, "password": invitedPassword}), http.StatusNotFound, "NOT_FOUND", admin.MsgInviteInvalid.String())
	second := a.inviteToken(id)
	wantError(t, a.acceptInvite(map[string]any{"token": first, "password": invitedPassword}), http.StatusNotFound, "NOT_FOUND", admin.MsgInviteInvalid.String())
	// A later e-mail replaces it too: only the last link works.
	third := a.inviteToken(id)
	wantError(t, a.acceptInvite(map[string]any{"token": second, "password": invitedPassword}), http.StatusNotFound, "NOT_FOUND", admin.MsgInviteInvalid.String())
	a.is(a.acceptInvite(map[string]any{"token": third, "password": invitedPassword}), http.StatusOK, "")
	wantError(t, a.adminAccountAction(token, id, "invite", nil), http.StatusConflict, "CONFLICT", admin.MsgInviteAccepted.String())
}

func TestAnInviteLinkWorksForADay(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	early := a.inviteToken(a.invited(token, "early@lookly.uz"))
	late := a.inviteToken(a.invited(token, "late@lookly.uz"))
	a.adminLater(admin.InviteTTL - time.Minute)
	a.is(a.acceptInvite(map[string]any{"token": early, "password": invitedPassword}), http.StatusOK, "")
	a.adminLater(time.Minute)
	wantError(t, a.acceptInvite(map[string]any{"token": late, "password": invitedPassword}), http.StatusNotFound, "NOT_FOUND", admin.MsgInviteInvalid.String())
}

func TestAnInviteLinkIsUsedOnceWhenTwoTryAtOnce(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	invite := a.inviteToken(a.invited(token, "yangi@lookly.uz"))
	for round := range 10 {
		var wg sync.WaitGroup
		statuses := make([]int, 2)
		for i := range 2 {
			wg.Go(func() {
				statuses[i] = a.acceptInvite(map[string]any{"token": invite, "password": invitedPassword}).status
			})
		}
		wg.Wait()
		if round == 0 && !(statuses[0]+statuses[1] == http.StatusOK+http.StatusNotFound) {
			t.Fatalf("two at once: %v, want one 200 and one 404", statuses)
		}
		if round > 0 && (statuses[0] != http.StatusNotFound || statuses[1] != http.StatusNotFound) {
			t.Fatalf("after it was used: %v", statuses)
		}
	}
	if n := query[int](a, `SELECT count(*) FROM "AdminAuditLog" WHERE action = 'admin.invite_accepted'`); n != 1 {
		t.Errorf("accepted %d times", n)
	}
}

func TestInvitesAreRefused(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	me := a.adminIDOf(adminEmail)
	helperID, helper, _ := a.signedInSecond("helper@lookly.uz", admin.Admin)
	before := len(a.adminAudit())

	// The body.
	for name, c := range map[string]struct {
		body  any
		paths []string
		msg   string
	}{
		"nothing":            {map[string]any{}, []string{"email", "name", "role"}, ""},
		"not an address":     {map[string]any{"email": "yangi", "name": "Yangi", "role": "admin"}, []string{"email"}, "Email noto‘g‘ri"},
		"a blank name":       {map[string]any{"email": "yangi@lookly.uz", "name": "   ", "role": "admin"}, []string{"name"}, admin.MsgAdminName.String()},
		"a name too long":    {map[string]any{"email": "yangi@lookly.uz", "name": strings.Repeat("a", 101), "role": "admin"}, []string{"name"}, admin.MsgAdminName.String()},
		"a name of NUL only": {map[string]any{"email": "yangi@lookly.uz", "name": "\u0000", "role": "admin"}, []string{"name"}, admin.MsgAdminName.String()},
		"an unknown role":    {map[string]any{"email": "yangi@lookly.uz", "name": "Yangi", "role": "owner"}, []string{"role"}, ""},
	} {
		got := a.addAdmin(token, c.body)
		if got.status != http.StatusBadRequest || got.body["code"] != "VALIDATION_ERROR" || !sameList(detailPaths(got), c.paths...) || (c.msg != "" && got.body["error"] != c.msg) {
			t.Errorf("%s: %d %s", name, got.status, got.raw)
		}
	}
	a.is(a.addAdmin(token, map[string]any{"email": "yangi@lookly.uz", "name": strings.Repeat("a", 100), "role": "admin"}), http.StatusOK, "")

	// An e-mail an admin has, whatever its case.
	wantError(t, a.addAdmin(token, map[string]any{"email": "Helper@Lookly.uz", "name": "Yana", "role": "admin"}), http.StatusConflict, "CONFLICT", admin.MsgAdminExists.String())

	// Sending again: on yourself, to nobody, to an admin who has a password,
	// to a disabled one.
	wantError(t, a.adminAccountAction(token, me, "invite", nil), http.StatusConflict, "CONFLICT", admin.MsgNotOnYourself.String())
	wantError(t, a.adminAccountAction(token, "nobody", "invite", nil), http.StatusNotFound, "NOT_FOUND", admin.MsgAdminNotFound.String())
	wantError(t, a.adminAccountAction(token, helperID, "invite", nil), http.StatusConflict, "CONFLICT", admin.MsgInviteAccepted.String())
	off := a.invited(token, "off@lookly.uz")
	offLink := a.inviteToken(off)
	a.is(a.adminAccountAction(token, off, "disable", nil), http.StatusOK, "")
	wantError(t, a.adminAccountAction(token, off, "invite", nil), http.StatusConflict, "CONFLICT", admin.MsgInviteToDisabled.String())

	// The invite page: a disabled admin's link, also once they are enabled
	// again (disabling ended it); an unknown one, before a password that
	// breaks the rule; bodies.
	wantError(t, a.acceptInvite(map[string]any{"token": offLink, "password": invitedPassword}), http.StatusNotFound, "NOT_FOUND", admin.MsgInviteInvalid.String())
	if row := a.accountRow(token, "off@lookly.uz"); row["inviteExpiresAt"] != nil {
		t.Errorf("a disabled admin still has an invite link: %v", row)
	}
	a.is(a.adminAccountAction(token, off, "enable", nil), http.StatusOK, "")
	wantError(t, a.acceptInvite(map[string]any{"token": offLink, "password": invitedPassword}), http.StatusNotFound, "NOT_FOUND", admin.MsgInviteInvalid.String())
	wantError(t, a.acceptInvite(map[string]any{"token": strings.Repeat("A", 43), "password": invitedPassword}), http.StatusNotFound, "NOT_FOUND", admin.MsgInviteInvalid.String())
	wantError(t, a.acceptInvite(map[string]any{"token": strings.Repeat("A", 43), "password": "qisqa1"}), http.StatusNotFound, "NOT_FOUND", admin.MsgInviteInvalid.String())
	for name, body := range map[string]any{
		"no token":        map[string]any{"password": invitedPassword},
		"a long token":    map[string]any{"token": strings.Repeat("A", 201), "password": invitedPassword},
		"no password":     map[string]any{"token": offLink},
		"a long password": map[string]any{"token": offLink, "password": strings.Repeat("a1", 101)},
	} {
		if got := a.acceptInvite(body); got.status != http.StatusBadRequest || got.body["code"] != "VALIDATION_ERROR" {
			t.Errorf("%s: %d %s", name, got.status, got.raw)
		}
	}

	// An Admin may not invite (the gate).
	wantError(t, a.addAdmin(helper, map[string]any{"email": "x@lookly.uz", "name": "X", "role": "admin"}), http.StatusForbidden, "FORBIDDEN", "")
	wantError(t, a.adminAccountAction(helper, off, "invite", nil), http.StatusForbidden, "FORBIDDEN", "")

	var refused []string
	for _, r := range a.adminAudit()[before:] {
		refused = append(refused, r.action)
	}
	if !sameList(refused, admin.ActionAdded, admin.ActionAdded, admin.ActionDisabled, admin.ActionEnabled) {
		t.Errorf("the audit entries: %v, want only the two admins added, the disable and the enable", refused)
	}
}

// An acting Super Admin demoted or disabled after the gate let them in
// adds nobody (the service checks again, under the lock).
func TestAnActingAdminNoLongerASuperAdminAddsNobody(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.signedInAdmin()
	me := a.adminIDOf(adminEmail)
	who := admin.Identity{AdminID: me, Email: adminEmail, Role: admin.SuperAdmin}
	for what, change := range map[string]string{
		"demoted":  `UPDATE "AdminUser" SET role = 'admin' WHERE id = $1`,
		"disabled": `UPDATE "AdminUser" SET role = 'super_admin', "disabledAt" = now() WHERE id = $1`,
	} {
		a.exec(change, me)
		_, err := a.accounts.Add(context.Background(), who, "yangi@lookly.uz", "Yangi", admin.Admin)
		var e *apierr.Error
		if !errors.As(err, &e) || e.Code != apierr.Forbidden {
			t.Errorf("%s: %v, want FORBIDDEN", what, err)
		}
	}
	if n := query[int](a, `SELECT count(*) FROM "AdminUser" WHERE email = 'yangi@lookly.uz'`); n != 0 || len(a.queued("admin_invite_mail")) != 0 {
		t.Errorf("added %d admins, queued %v", n, a.queued("admin_invite_mail"))
	}
}

func TestNoInviteWhileTheServerSendsNoMail(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{mailDisabled: true})
	token := a.signedInAdmin()
	wantError(t, a.addAdmin(token, map[string]any{"email": "yangi@lookly.uz", "name": "Yangi", "role": "admin"}), http.StatusConflict, "CONFLICT", admin.MsgMailDisabled.String())
	a.exec(`INSERT INTO "AdminUser" (id, email, name, role) VALUES ('inv-1', 'inv@lookly.uz', 'Taklif', 'admin')`)
	wantError(t, a.adminAccountAction(token, "inv-1", "invite", nil), http.StatusConflict, "CONFLICT", admin.MsgMailDisabled.String())
	if n := query[int](a, `SELECT count(*) FROM "AdminUser"`); n != 2 || len(a.queued("admin_invite_mail")) != 0 {
		t.Errorf("admins %d, jobs %v", n, a.queued("admin_invite_mail"))
	}
}

func TestAnInviteThatCannotBeQueuedAddsNoAdmin(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{queue: brokenQueue{}})
	token := a.signedInAdmin()
	got := a.addAdmin(token, map[string]any{"email": "yangi@lookly.uz", "name": "Yangi", "role": "admin"})
	a.is(got, http.StatusInternalServerError, apierr.Internal)
	if n := query[int](a, `SELECT count(*) FROM "AdminUser" WHERE email = 'yangi@lookly.uz'`); n != 0 {
		t.Errorf("the admin was added without their invite")
	}
	a.exec(`INSERT INTO "AdminUser" (id, email, name, role, "inviteHash", "inviteExpiresAt") VALUES ('inv-1', 'inv@lookly.uz', 'Taklif', 'admin', '\x01', now() + interval '1 hour')`)
	a.is(a.adminAccountAction(token, "inv-1", "invite", nil), http.StatusInternalServerError, apierr.Internal)
	if n := query[int](a, `SELECT count(*) FROM "AdminUser" WHERE id = 'inv-1' AND "inviteHash" = '\x01'`); n != 1 {
		t.Errorf("the earlier link was ended without a new one queued")
	}
	if n := query[int](a, `SELECT count(*) FROM "AdminAuditLog" WHERE action IN ('admin.added', 'admin.invite_resent')`); n != 0 {
		t.Errorf("audited %d invites that were not queued", n)
	}
}

func TestInvitesCountAgainstTheAdminChangesLimit(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	me := a.adminIDOf(adminEmail)
	for range admin.ChangesPerAdmin.Limit - 1 {
		if d, err := a.limiter.Take(context.Background(), admin.ChangesPerAdmin.For(me)); err != nil || !d.Allowed {
			t.Fatalf("taking the limit: %v %v", d, err)
		}
	}
	id := a.invited(token, "yangi@lookly.uz") // the 60th
	got := a.addAdmin(token, map[string]any{"email": "other@lookly.uz", "name": "Boshqa", "role": "admin"})
	a.is(got, http.StatusTooManyRequests, apierr.RateLimited)
	if got.header.Get("Retry-After") == "" {
		t.Error("no Retry-After")
	}
	a.is(a.adminAccountAction(token, id, "invite", nil), http.StatusTooManyRequests, apierr.RateLimited)
	if n := query[int](a, `SELECT count(*) FROM "AdminUser"`); n != 2 || len(a.queued("admin_invite_mail")) != 1 {
		t.Errorf("admins %d, jobs %v after the limit", n, a.queued("admin_invite_mail"))
	}
}

func TestTheInvitePageIsLimitedPerAddress(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{trustProxy: true})
	a.adminClient = "203.0.113.9"
	for i := range admin.InvitePerAddress.Limit {
		got := a.acceptInvite(map[string]any{"token": strings.Repeat("B", 43), "password": invitedPassword})
		if got.status != http.StatusNotFound {
			t.Fatalf("attempt %d: %d %s", i+1, got.status, got.raw)
		}
	}
	got := a.acceptInvite(map[string]any{"token": strings.Repeat("B", 43), "password": invitedPassword})
	a.is(got, http.StatusTooManyRequests, apierr.RateLimited)
	a.adminClient = "203.0.113.10"
	a.is(a.acceptInvite(map[string]any{"token": strings.Repeat("B", 43), "password": invitedPassword}), http.StatusNotFound, apierr.NotFound)
}

// Without a trusted proxy the address is not known: every attempt counts
// against one shared limit.
func TestTheInvitePageIsLimitedWithoutAnAddress(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	for i := range admin.InviteShared.Limit {
		if got := a.acceptInvite(map[string]any{"token": strings.Repeat("C", 43), "password": invitedPassword}); got.status != http.StatusNotFound {
			t.Fatalf("attempt %d: %d %s", i+1, got.status, got.raw)
		}
	}
	a.is(a.acceptInvite(map[string]any{"token": strings.Repeat("C", 43), "password": invitedPassword}), http.StatusTooManyRequests, apierr.RateLimited)
}

func TestTheInviteMailerSendsOnlyWhatStillHolds(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	ctx := context.Background()
	id := a.invited(token, "yangi@lookly.uz")
	linkOf := func() string {
		return query[string](a, `SELECT coalesce(encode("inviteHash", 'hex'), '') || '/' || coalesce("inviteExpiresAt"::text, '') FROM "AdminUser" WHERE id = $1`, id)
	}

	// A failed send leaves no link (and the job retries).
	failing := &outbox{fail: errors.New("smtp: 421 try later")}
	if err := a.inviteMailer(failing).Send(ctx, id); err == nil || !strings.Contains(err.Error(), "421") {
		t.Errorf("a failed send: %v", err)
	}
	if got := linkOf(); got != "/" {
		t.Errorf("after a failed send the link is %q", got)
	}
	// With mail disabled nothing is retried, and nothing is left.
	if err := a.inviteMailer(mail.Disabled{}).Send(ctx, id); err != nil {
		t.Errorf("mail disabled: %v", err)
	}
	if got := linkOf(); got != "/" || !strings.Contains(a.logs(), "admin invite not sent: mail is disabled") {
		t.Errorf("with mail disabled: link %q", got)
	}
	// A failed send ends only its own link, not a newer one.
	a.inviteToken(id)
	held := linkOf()
	if err := a.inviteMailer(&replacingBox{a: a, id: id}).Send(ctx, id); err == nil {
		t.Error("the replaced send did not fail")
	}
	if got := linkOf(); got == held || got == "/" {
		t.Errorf("the newer link was ended: %q", got)
	}

	// Nothing for an admin who is gone, disabled or no longer invited.
	box := &outbox{}
	if err := a.inviteMailer(box).Send(ctx, "nobody"); err != nil {
		t.Errorf("an unknown admin: %v", err)
	}
	a.exec(`UPDATE "AdminUser" SET "disabledAt" = now() WHERE id = $1`, id)
	if err := a.inviteMailer(box).Send(ctx, id); err != nil {
		t.Errorf("a disabled admin: %v", err)
	}
	a.exec(`UPDATE "AdminUser" SET "disabledAt" = NULL, "passwordHash" = 'x' WHERE id = $1`, id)
	if err := a.inviteMailer(box).Send(ctx, id); err != nil {
		t.Errorf("an admin with a password: %v", err)
	}
	if len(box.messages) != 0 {
		t.Errorf("sent %d e-mails, want none", len(box.messages))
	}
}

// replacingBox is a send that fails after another job made and sent a
// newer link for the same admin meanwhile.
type replacingBox struct {
	a  *api
	id string
}

func (r *replacingBox) Send(context.Context, mail.Message) error {
	r.a.inviteToken(r.id)
	return errors.New("smtp: connection reset")
}
