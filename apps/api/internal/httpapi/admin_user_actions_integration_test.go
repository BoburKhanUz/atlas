//go:build integration

// An admin blocks and unblocks a user, and a Super Admin deletes an account
// (B8.3, docs/plan/B8.md stories 11 to 14): what each does to the user's
// sessions and data, what the audit log keeps, the refusals, and the limit
// of 30 actions an hour per admin.

package httpapi_test

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/url"
	"slices"
	"strings"
	"testing"
	"time"

	"lookly/internal/admin"
	"lookly/internal/apierr"
	"lookly/internal/dbtest"
	"lookly/internal/httpapi"

	"github.com/jackc/pgx/v5"
)

func (a *api) adminAction(token, userID, action string, body any) answer {
	a.t.Helper()
	return a.do(call{path: "/api/admin/v1/users/" + url.PathEscape(userID) + "/" + action, contract: "/api/admin/v1/users/{id}/" + action,
		body: body, cookies: adminCookies(token), headers: a.adminHeaders()})
}

func (a *api) adminBlock(token, userID string, body any) answer {
	a.t.Helper()
	return a.adminAction(token, userID, "block", body)
}

// lastAudit is the last audit entry with that action.
func (a *api) lastAudit(action string) auditRow {
	a.t.Helper()
	rows := a.adminAudit()
	for i := len(rows) - 1; i >= 0; i-- {
		if rows[i].action == action {
			return rows[i]
		}
	}
	a.t.Fatalf("no audit entry %s in %v", action, a.actions())
	return auditRow{}
}

// auditDetails is the details of the last audit entry with that action.
func (a *api) auditDetails(action string) map[string]any {
	a.t.Helper()
	var out map[string]any
	if err := json.Unmarshal([]byte(a.lastAudit(action).details), &out); err != nil {
		a.t.Fatal(err)
	}
	return out
}

func TestBlockingAUserEndsTheirSessionsAndUnblockingLetsThemBack(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{trustProxy: true})
	a.adminClient = "198.51.100.7"
	token := a.signedInAdmin()
	web := a.webLogin()
	phone := a.mobileRegister(nil)
	webID, phoneID := a.userID(web.email), a.userID(phone.email)

	got := a.adminBlock(token, phoneID, map[string]any{"reason": "abuse", "note": "  Haqoratli xabarlar\u0000  "})
	a.is(got, http.StatusOK, "")
	block := got.body["block"].(map[string]any)
	if block["reason"] != "abuse" || block["note"] != "Haqoratli xabarlar" || block["by"] != adminEmail || block["at"] == nil {
		t.Errorf("the block: %s", got.raw)
	}

	// Every session of the user ended at once, with the reason "blocked";
	// the other user's stayed.
	if reason := a.revokeReason(a.familyOf(phone.refreshToken)); reason != "blocked" {
		t.Errorf("the family's revoke reason %q, want blocked", reason)
	}
	wantBlocked(t, "profile", a.do(call{method: http.MethodGet, path: "/api/v1/profile", bearer: phone.accessToken}))
	wantBlocked(t, "refresh", a.refreshMobile(phone.refreshToken))
	wantBlocked(t, "sign-in", a.do(call{path: "/api/v1/auth/login", mobile: true, body: map[string]any{"email": phone.email, "password": password}}))
	a.is(a.do(call{method: http.MethodGet, path: "/api/v1/profile", cookies: map[string]string{"atlas_at": web.at}}), http.StatusOK, "")

	// The card shows the block; the audit log has it.
	card := a.adminCard(token, phoneID)
	if b, _ := card.body["block"].(map[string]any); b == nil || b["reason"] != "abuse" || b["by"] != adminEmail || b["note"] != "Haqoratli xabarlar" {
		t.Errorf("the card's block: %s", card.raw)
	}
	details := a.auditDetails(admin.ActionUserBlocked)
	if details["reason"] != "abuse" || details["note"] != "Haqoratli xabarlar" || details["sessionsEnded"] != float64(1) {
		t.Errorf("the audit details: %v", details)
	}
	if r := a.lastAudit(admin.ActionUserBlocked); r.target != phone.email || r.adminEmail != adminEmail || r.ip != "198.51.100.7" {
		t.Errorf("the audit entry: %+v", r)
	}
	// The entry's time is the block's own, the one the card shows.
	var sameTime bool
	if err := a.pool.QueryRow(context.Background(), `SELECT u."blockedAt" = l.at FROM "User" u, "AdminAuditLog" l
WHERE u.email = $1 AND l.action = $2`, phone.email, admin.ActionUserBlocked).Scan(&sameTime); err != nil || !sameTime {
		t.Errorf("the audit entry's time is the block's: %v %v", sameTime, err)
	}

	// Blocking again is a conflict and writes nothing.
	before := len(a.adminAudit())
	wantError(t, a.adminBlock(token, phoneID, map[string]any{"reason": "spam"}), http.StatusConflict, "CONFLICT", admin.MsgAlreadyBlocked.String())
	if n := len(a.adminAudit()); n != before {
		t.Errorf("a refused block wrote %d audit entries", n-before)
	}

	// No note: null on the card; the web user had two sessions (register and
	// sign-in), both end.
	got = a.adminBlock(token, webID, map[string]any{"reason": "spam", "note": nil})
	a.is(got, http.StatusOK, "")
	if b := got.body["block"].(map[string]any); b["note"] != nil {
		t.Errorf("a block without a note: %s", got.raw)
	}
	if details := a.auditDetails(admin.ActionUserBlocked); details["sessionsEnded"] != float64(2) || details["note"] != nil {
		t.Errorf("the audit details: %v", details)
	}
	wantBlocked(t, "web refresh", a.refreshWeb(web.rt))

	// Unblocked: the user signs in again; the old sessions stay ended.
	a.is(a.adminAction(token, phoneID, "unblock", nil), http.StatusOK, "")
	if a.actions()[len(a.actions())-1] != admin.ActionUserUnblocked {
		t.Errorf("the last audit entry: %v", a.actions())
	}
	a.is(a.refreshMobile(phone.refreshToken), http.StatusUnauthorized, apierr.SessionRevoked)
	a.is(a.do(call{path: "/api/v1/auth/login", mobile: true, body: map[string]any{"email": phone.email, "password": password}}), http.StatusOK, "")
	if card := a.adminCard(token, phoneID); card.body["block"] != nil || card.body["user"].(map[string]any)["status"] != "active" {
		t.Errorf("the card after the unblock: %s", card.raw)
	}
	before = len(a.adminAudit())
	wantError(t, a.adminAction(token, phoneID, "unblock", nil), http.StatusConflict, "CONFLICT", admin.MsgNotBlocked.String())
	if n := len(a.adminAudit()); n != before {
		t.Errorf("a refused unblock wrote %d audit entries", n-before)
	}
}

func TestBlockAndUnblockRefusals(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	id := a.userID(a.webLogin().email)

	// An unknown user: 404 for every action, nothing audited.
	before := len(a.adminAudit())
	wantError(t, a.adminBlock(token, "yoq-foydalanuvchi", map[string]any{"reason": "spam"}), http.StatusNotFound, "NOT_FOUND", admin.MsgUserNotFound.String())
	wantError(t, a.adminAction(token, "yoq-foydalanuvchi", "unblock", nil), http.StatusNotFound, "NOT_FOUND", admin.MsgUserNotFound.String())
	wantError(t, a.adminAction(token, "yoq-foydalanuvchi", "delete", map[string]any{"email": "a@b.uz", "code": "123456"}), http.StatusNotFound, "NOT_FOUND", admin.MsgUserNotFound.String())
	if n := len(a.adminAudit()); n != before {
		t.Errorf("refusals wrote %d audit entries", n-before)
	}

	// Bad bodies.
	for name, body := range map[string]any{
		"no reason":       map[string]any{},
		"an empty reason": map[string]any{"reason": ""},
		"a wrong reason":  map[string]any{"reason": "boring"},
		"a null reason":   map[string]any{"reason": nil},
		"a long note":     map[string]any{"reason": "other", "note": strings.Repeat("a", 501)},
		"a note number":   map[string]any{"reason": "other", "note": 5},
	} {
		got := a.adminBlock(token, id, body)
		if got.status != http.StatusBadRequest || got.body["code"] != "VALIDATION_ERROR" {
			t.Errorf("%s: %d %s, want 400 VALIDATION_ERROR", name, got.status, got.raw)
		}
	}
	// A note of exactly 500 characters, and one that is only spaces (none).
	a.is(a.adminBlock(token, id, map[string]any{"reason": "other", "note": strings.Repeat("ў", 500)}), http.StatusOK, "")
	a.is(a.adminAction(token, id, "unblock", nil), http.StatusOK, "")
	got := a.adminBlock(token, id, map[string]any{"reason": "security", "note": "   "})
	a.is(got, http.StatusOK, "")
	if got.body["block"].(map[string]any)["note"] != nil {
		t.Errorf("a blank note: %s", got.raw)
	}
	wantError(t, a.adminBlock(token, strings.Repeat("x", 65), map[string]any{"reason": "spam"}), http.StatusBadRequest, "VALIDATION_ERROR", "")
}

func TestASuperAdminDeletesAnAccountWithTheEmailAndACode(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.newAdmin(adminEmail, adminPassword)
	// Signed in by hand, to keep the code the sign-in used.
	login := a.adminLogin(adminEmail, adminPassword)
	if login.status != http.StatusOK || login.body["step"] != "enrol" {
		t.Fatalf("first sign-in: %d %s", login.status, login.raw)
	}
	key := login.body["enrolment"].(map[string]any)["key"].(string)
	signInCode := authenticatorCode(t, key, a.adminNow())
	signedIn := a.adminCode(login.cookies[httpapi.AdminCookie].Value, signInCode)
	a.is(signedIn, http.StatusOK, "")
	token := signedIn.cookies[httpapi.AdminCookie].Value
	phone := a.mobileRegister(nil)
	id := a.userID(phone.email)
	// The sign-in's code is used: it does not delete. The very code is sent:
	// one worked out again from the real clock can belong to the next step.
	used := a.adminAction(token, id, "delete", map[string]any{"email": phone.email, "code": signInCode})
	wantError(t, used, http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgWrongCode.String())
	a.adminLater(30 * time.Second)
	code := authenticatorCode(t, key, a.adminNow())
	del := func(email, code any) answer {
		t.Helper()
		body := map[string]any{}
		if email != nil {
			body["email"] = email
		}
		if code != nil {
			body["code"] = code
		}
		return a.adminAction(token, id, "delete", body)
	}

	// Refusals: 400 naming what is wrong; nothing deleted, queued or
	// audited, and the right code stays unused.
	before := len(a.adminAudit())
	for name, c := range map[string]struct {
		got   answer
		paths []string
	}{
		"a wrong e-mail":      {del("boshqa@lookly.uz", code), []string{"email"}},
		"a wrong code":        {del(phone.email, otherCode(code)), []string{"code"}},
		"both wrong":          {del("boshqa@lookly.uz", otherCode(code)), []string{"email", "code"}},
		"no code":             {del(phone.email, nil), []string{"code"}},
		"a code of five":      {del(phone.email, "12345"), []string{"code"}},
		"no e-mail":           {del(nil, code), []string{"email"}},
		"an empty e-mail":     {del("", code), []string{"email"}},
		"an e-mail as number": {del(5, code), []string{"email"}},
	} {
		if c.got.status != http.StatusBadRequest || c.got.body["code"] != "VALIDATION_ERROR" || !slices.Equal(detailPaths(c.got), c.paths) {
			t.Errorf("%s: %d %s, want 400 on %v", name, c.got.status, c.got.raw, c.paths)
		}
	}
	if got := del("x@lookly.uz", otherCode(code)); got.body["error"] != admin.MsgEmailMismatch.String() {
		t.Errorf("the message: %s", got.raw)
	}
	if got := del(phone.email, otherCode(code)); got.body["error"] != admin.MsgWrongCode.String() {
		t.Errorf("the message: %s", got.raw)
	}
	if got := del(nil, code); got.body["error"] != admin.MsgEmailRequired.String() {
		t.Errorf("the message: %s", got.raw)
	}
	if !a.userExists(id) || len(a.queued("account_purge_images")) != 0 || len(a.adminAudit()) != before {
		t.Fatalf("after refusals: exists %v, jobs %d, audit %v", a.userExists(id), len(a.queued("account_purge_images")), a.actions())
	}

	// The right e-mail, in another case and with spaces, and the code that
	// the refusals left unused: deleted, as the user's own deletion does.
	a.is(del("  "+strings.ToUpper(phone.email)+" ", code), http.StatusOK, "")
	if a.userExists(id) {
		t.Error("the account is still there")
	}
	if jobs := a.queued("account_purge_images"); !slices.Equal(jobs, []string{`{"userId": "` + id + `"}`}) {
		t.Errorf("the purge jobs: %v", jobs)
	}
	if got := a.refreshMobile(phone.refreshToken); got.status != http.StatusUnauthorized {
		t.Errorf("a refresh after the deletion: %d %s", got.status, got.raw)
	}
	rows := a.adminAudit()
	if r := rows[len(rows)-1]; r.action != admin.ActionUserDeleted || r.target != phone.email || r.adminEmail != adminEmail {
		t.Errorf("the last audit entry: %+v", r)
	}
	wantError(t, a.adminCard(token, id), http.StatusNotFound, "NOT_FOUND", admin.MsgUserNotFound.String())
	wantError(t, del(phone.email, code), http.StatusNotFound, "NOT_FOUND", admin.MsgUserNotFound.String())

	// A code works once: the same code does not delete another account.
	second := a.mobileRegister(nil)
	got := a.adminAction(token, a.userID(second.email), "delete", map[string]any{"email": second.email, "code": code})
	wantError(t, got, http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgWrongCode.String())
	if !a.userExists(a.userID(second.email)) {
		t.Error("a used code deleted an account")
	}
	a.adminLater(30 * time.Second)
	a.is(a.adminAction(token, a.userID(second.email), "delete", map[string]any{"email": second.email, "code": authenticatorCode(t, key, a.adminNow())}), http.StatusOK, "")

	// An Admin cannot delete, even with the right e-mail.
	other := a.mobileRegister(nil)
	a.newAdminWithRole("helper@lookly.uz")
	helper, _ := a.adminFirstSignIn("helper@lookly.uz", adminPassword)
	wantError(t, a.adminAction(helper, a.userID(other.email), "delete", map[string]any{"email": other.email, "code": "123456"}), http.StatusForbidden, "FORBIDDEN", "")
	// Refused for the role before the body is looked at.
	wantError(t, a.adminAction(helper, a.userID(other.email), "delete", "not json"), http.StatusForbidden, "FORBIDDEN", "")
	if !a.userExists(a.userID(other.email)) {
		t.Error("an Admin deleted an account")
	}
	// An Admin blocks and unblocks.
	a.is(a.adminBlock(helper, a.userID(other.email), map[string]any{"reason": "spam"}), http.StatusOK, "")
	a.is(a.adminAction(helper, a.userID(other.email), "unblock", nil), http.StatusOK, "")
}

// Block, unblock and delete together: 30 an hour per admin. Every attempt
// that reaches the user counts, the refused ones (404, 409, a wrong e-mail)
// included; the gate's own refusals (a malformed request, an Admin on
// delete) do not. The 31st is refused with Retry-After and writes no audit
// entry; another admin still acts, and an hour later the first one does
// again.
func TestUserActionsAreLimitedPerAdmin(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	token := a.signedInAdmin()
	a.newAdminWithRole("helper@lookly.uz")
	helper, _ := a.adminFirstSignIn("helper@lookly.uz", adminPassword)
	id := a.userID(a.webLogin().email)

	// Not counted: refused by the gate.
	for range 5 {
		wantError(t, a.adminBlock(token, id, map[string]any{"reason": "boring"}), http.StatusBadRequest, "VALIDATION_ERROR", "")
		wantError(t, a.adminAction(helper, id, "delete", map[string]any{"email": "x@lookly.uz", "code": "123456"}), http.StatusForbidden, "FORBIDDEN", "")
	}
	// Counted: three refusals and 27 actions that succeed.
	wantError(t, a.adminBlock(token, "yoq-foydalanuvchi", map[string]any{"reason": "spam"}), http.StatusNotFound, "NOT_FOUND", "")
	wantError(t, a.adminAction(token, id, "unblock", nil), http.StatusConflict, "CONFLICT", "")
	wantError(t, a.adminAction(token, id, "delete", map[string]any{"email": "x@lookly.uz", "code": "123456"}), http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgEmailMismatch.String())
	for i := range 27 {
		var got answer
		if i%2 == 0 {
			got = a.adminBlock(token, id, map[string]any{"reason": "spam"})
		} else {
			got = a.adminAction(token, id, "unblock", nil)
		}
		if got.status != http.StatusOK {
			t.Fatalf("counted attempt %d: %d %s", i+4, got.status, got.raw)
		}
	}
	// Now blocked (27 actions, the last a block); the 31st attempt is refused.
	before := len(a.adminAudit())
	for _, got := range []answer{
		a.adminAction(token, id, "unblock", nil),
		a.adminBlock(token, id, map[string]any{"reason": "spam"}),
		a.adminAction(token, id, "delete", map[string]any{"email": "x@lookly.uz", "code": "123456"}),
	} {
		wantError(t, got, http.StatusTooManyRequests, "RATE_LIMITED", "")
		if got.header.Get("Retry-After") == "" {
			t.Errorf("no Retry-After: %v", got.header)
		}
	}
	if n := len(a.adminAudit()); n != before {
		t.Errorf("refused actions wrote %d audit entries", n-before)
	}
	// Reading is not limited; the other admin, whose refusals did not
	// count, still acts.
	a.is(a.adminCard(token, id), http.StatusOK, "")
	a.is(a.adminAction(helper, id, "unblock", nil), http.StatusOK, "")
	// The limiter counts on the database clock.
	dbtest.SetClock(t, a.pool, time.Now().Add(admin.UserActionsPerAdmin.Window+time.Minute))
	a.is(a.adminBlock(token, id, map[string]any{"reason": "spam"}), http.StatusOK, "")
}

// A deletion's code is checked with the acting admin's row locked, and the
// row must still be an enabled Super Admin's: after a demotion or a
// disabling that committed once the gate saw the session, the code check
// (in the deletion's transaction, so the deletion rolls back) answers 403
// and leaves the code unused. Called directly: through HTTP the gate,
// reading the row first, refuses before it.
func TestADeletionsCodeNeedsAnEnabledSuperAdminUnderTheLock(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.newAdmin(adminEmail, adminPassword)
	_, key := a.adminFirstSignIn(adminEmail, adminPassword)
	var adminID string
	if err := a.pool.QueryRow(context.Background(), `SELECT id FROM "AdminUser" WHERE email = $1`, adminEmail).Scan(&adminID); err != nil {
		t.Fatal(err)
	}
	a.adminLater(30 * time.Second)
	code := authenticatorCode(t, key, a.adminNow())
	useCode := func() (bool, error) {
		t.Helper()
		var ok bool
		err := pgx.BeginTxFunc(context.Background(), a.pool, pgx.TxOptions{}, func(tx pgx.Tx) error {
			var err error
			ok, err = a.admin.UseCodeTx(context.Background(), tx, adminID, code)
			return err
		})
		return ok, err
	}
	for name, change := range map[string]string{
		"demoted":  `UPDATE "AdminUser" SET role = 'admin' WHERE id = $1`,
		"disabled": `UPDATE "AdminUser" SET "disabledAt" = now() WHERE id = $1`,
	} {
		a.exec(change, adminID)
		ok, err := useCode()
		var refusal *apierr.Error
		if ok || !errors.As(err, &refusal) || refusal.Code != apierr.Forbidden {
			t.Errorf("%s: ok %v, err %v, want 403", name, ok, err)
		}
		a.exec(`UPDATE "AdminUser" SET role = 'super_admin', "disabledAt" = NULL WHERE id = $1`, adminID)
	}
	if ok, err := useCode(); !ok || err != nil {
		t.Errorf("the code after the refusals: ok %v, err %v, want it unused and accepted", ok, err)
	}
}
