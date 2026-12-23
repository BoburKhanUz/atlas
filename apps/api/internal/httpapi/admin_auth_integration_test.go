//go:build integration

// The admin sign-in (B8.2, docs/plan/B8.md stories 2–5): the password, the
// authenticator, the admin session and its limits, through the real router
// and gate on a real PostgreSQL. Every response is checked against the
// contract. The authenticator codes are worked out here from the enrolment
// key, as an authenticator app does (RFC 6238), not by the server's code.

package httpapi_test

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha1"
	"encoding/base32"
	"encoding/binary"
	"encoding/json"
	"fmt"
	"log/slog"
	"net/http"
	"net/netip"
	"net/url"
	"os"
	"regexp"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"lookly/internal/admin"
	"lookly/internal/contracttest"
	"lookly/internal/httpapi"
)

const (
	adminEmail    = "boss@lookly.uz"
	adminPassword = "Admin-parol-2026"
)

// authenticatorCode is the code an authenticator app shows at a moment for a
// base32 key.
func authenticatorCode(t *testing.T, key string, at time.Time) string {
	t.Helper()
	secret, err := base32.StdEncoding.WithPadding(base32.NoPadding).DecodeString(key)
	if err != nil {
		t.Fatalf("the enrolment key %q is not base32: %v", key, err)
	}
	var counter [8]byte
	binary.BigEndian.PutUint64(counter[:], uint64(at.Unix()/30))
	mac := hmac.New(sha1.New, secret)
	mac.Write(counter[:])
	sum := mac.Sum(nil)
	offset := sum[19] & 0x0f
	value := binary.BigEndian.Uint32(sum[offset:offset+4]) & 0x7fffffff
	return fmt.Sprintf("%06d", value%1_000_000)
}

// adminHeaders name the admin's address (adminClient) as the proxy does.
func (a *api) adminHeaders() map[string]string {
	if a.adminClient == "" {
		return nil
	}
	return map[string]string{"X-Forwarded-For": a.adminClient}
}

// adminCookies is the request cookie for an admin token.
func adminCookies(token string) map[string]string {
	return map[string]string{httpapi.AdminCookie: token}
}

// newAdmin creates a Super Admin the way the server command does.
func (a *api) newAdmin(email, password string) string {
	a.t.Helper()
	id, err := a.admins.CreateSuperAdmin(context.Background(), email, "Bosh admin", password)
	if err != nil {
		a.t.Fatal(err)
	}
	return id
}

// adminLogin sends the e-mail and password.
func (a *api) adminLogin(email, password string) answer {
	a.t.Helper()
	return a.do(call{path: "/api/admin/v1/auth/login", body: map[string]any{"email": email, "password": password}, headers: a.adminHeaders()})
}

// adminCode sends a code with a sign-in token.
func (a *api) adminCode(token, code string) answer {
	a.t.Helper()
	return a.do(call{path: "/api/admin/v1/auth/code", body: map[string]any{"code": code}, cookies: adminCookies(token), headers: a.adminHeaders()})
}

// adminMe asks who is signed in.
func (a *api) adminMe(token string) answer {
	a.t.Helper()
	c := call{method: http.MethodGet, path: "/api/admin/v1/me", headers: a.adminHeaders()}
	if token != "" {
		c.cookies = adminCookies(token)
	}
	return a.do(c)
}

// adminFirstSignIn signs a new admin in, adding the authenticator; it
// returns the session token and the authenticator key.
func (a *api) adminFirstSignIn(email, password string) (token, key string) {
	a.t.Helper()
	login := a.adminLogin(email, password)
	if login.status != http.StatusOK || login.body["step"] != "enrol" {
		a.t.Fatalf("first sign-in: %d %s", login.status, login.raw)
	}
	key = login.body["enrolment"].(map[string]any)["key"].(string)
	code := a.adminCode(login.cookies[httpapi.AdminCookie].Value, authenticatorCode(a.t, key, a.adminNow()))
	if code.status != http.StatusOK {
		a.t.Fatalf("first code: %d %s", code.status, code.raw)
	}
	return code.cookies[httpapi.AdminCookie].Value, key
}

// adminSignIn signs an enrolled admin in with the code of the next time step
// (a code is used once, so the clock moves on first).
func (a *api) adminSignIn(email, password, key string) string {
	a.t.Helper()
	a.adminLater(30 * time.Second)
	login := a.adminLogin(email, password)
	if login.status != http.StatusOK || login.body["step"] != "code" {
		a.t.Fatalf("sign-in: %d %s", login.status, login.raw)
	}
	code := a.adminCode(login.cookies[httpapi.AdminCookie].Value, authenticatorCode(a.t, key, a.adminNow()))
	if code.status != http.StatusOK {
		a.t.Fatalf("code: %d %s", code.status, code.raw)
	}
	return code.cookies[httpapi.AdminCookie].Value
}

// auditRow is one line of the admin audit log, as text.
type auditRow struct {
	adminID, adminEmail, action, target, details, ip string
}

func (a *api) adminAudit() []auditRow {
	a.t.Helper()
	rows, err := a.pool.Query(context.Background(), `
SELECT coalesce("adminId", ''), "adminEmail", action, coalesce("targetLabel", ''), details::text, coalesce(ip, '')
FROM "AdminAuditLog" ORDER BY id`)
	if err != nil {
		a.t.Fatal(err)
	}
	defer rows.Close()
	var out []auditRow
	for rows.Next() {
		var r auditRow
		if err := rows.Scan(&r.adminID, &r.adminEmail, &r.action, &r.target, &r.details, &r.ip); err != nil {
			a.t.Fatal(err)
		}
		out = append(out, r)
	}
	if err := rows.Err(); err != nil {
		a.t.Fatal(err)
	}
	return out
}

func (a *api) actions() []string {
	var out []string
	for _, r := range a.adminAudit() {
		out = append(out, r.action)
	}
	return out
}

// otherCode is a six-digit code that is not the given one.
func otherCode(code string) string {
	if code == "000000" {
		return "111111"
	}
	return "000000"
}

func wantError(t *testing.T, got answer, status int, code, message string) {
	t.Helper()
	if got.status != status || got.body["code"] != code {
		t.Fatalf("got %d %s, want %d %s", got.status, got.raw, status, code)
	}
	if message != "" && got.body["error"] != message {
		t.Errorf("error %q, want %q", got.body["error"], message)
	}
}

func detailPaths(got answer) []string {
	var paths []string
	details, _ := got.body["details"].([]any)
	for _, d := range details {
		paths = append(paths, fmt.Sprint(d.(map[string]any)["path"]))
	}
	return paths
}

func TestAdminFirstSignInAddsTheAuthenticator(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{cookieSecure: true, trustProxy: true})
	a.adminClient = "203.0.113.9"
	id := a.newAdmin(adminEmail, adminPassword)

	// The e-mail is matched without regard to case.
	login := a.adminLogin("Boss@Lookly.UZ", adminPassword)
	if login.status != http.StatusOK || login.body["step"] != "enrol" {
		t.Fatalf("login: %d %s", login.status, login.raw)
	}
	enrolment := login.body["enrolment"].(map[string]any)
	key := enrolment["key"].(string)
	uri, err := url.Parse(enrolment["uri"].(string))
	if err != nil {
		t.Fatal(err)
	}
	if uri.Scheme != "otpauth" || uri.Host != "totp" || uri.Query().Get("secret") != key || uri.Query().Get("issuer") != "Lookly Admin" ||
		uri.Query().Get("digits") != "6" || uri.Query().Get("period") != "30" || uri.Query().Get("algorithm") != "SHA1" ||
		!strings.HasSuffix(uri.Path, ":"+adminEmail) {
		t.Errorf("enrolment URI %s", uri)
	}
	if len(key) != 32 {
		t.Errorf("key %q: want 160 bits in base32 (32 characters)", key)
	}
	signIn := login.cookies[httpapi.AdminCookie]
	if signIn == nil || signIn.Value == "" {
		t.Fatalf("login set no admin cookie: %v", login.header.Values("Set-Cookie"))
	}
	if !signIn.HttpOnly || !signIn.Secure || signIn.SameSite != http.SameSiteStrictMode || signIn.Path != "/api/admin" || signIn.MaxAge != 300 {
		t.Errorf("sign-in cookie %+v: want HttpOnly, Secure, SameSite=Strict, Path=/api/admin, Max-Age=300", signIn)
	}

	// Before the code the cookie opens nothing.
	wantError(t, a.adminMe(signIn.Value), http.StatusUnauthorized, "UNAUTHORIZED", "")

	// A wrong code is a validation error on "code".
	wrong := a.adminCode(signIn.Value, otherCode(authenticatorCode(t, key, a.adminNow())))
	wantError(t, wrong, http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgWrongCode.String())
	if paths := detailPaths(wrong); len(paths) != 1 || paths[0] != "code" {
		t.Errorf("details %v, want [code]", paths)
	}
	// The body rule refuses what is not six digits before the server looks.
	wantError(t, a.adminCode(signIn.Value, "12345"), http.StatusBadRequest, "VALIDATION_ERROR", "Kod 6 ta raqamdan iborat bo‘lsin")

	used := authenticatorCode(t, key, a.adminNow())
	code := a.adminCode(signIn.Value, used)
	if code.status != http.StatusOK {
		t.Fatalf("code: %d %s", code.status, code.raw)
	}
	profile := code.body["admin"].(map[string]any)
	if profile["id"] != id || profile["email"] != adminEmail || profile["name"] != "Bosh admin" || profile["role"] != "super_admin" || profile["twoFactor"] != true {
		t.Errorf("profile %v", profile)
	}
	session := code.cookies[httpapi.AdminCookie]
	if session == nil || session.Value == "" || session.Value == signIn.Value {
		t.Fatalf("the code must replace the sign-in token: %v", code.header.Values("Set-Cookie"))
	}
	if !session.HttpOnly || !session.Secure || session.SameSite != http.SameSiteStrictMode || session.Path != "/api/admin" || session.MaxAge != 12*60*60 {
		t.Errorf("session cookie %+v", session)
	}

	// The sign-in token is worth nothing after the code (no fixation).
	wantError(t, a.adminCode(signIn.Value, authenticatorCode(t, key, a.adminNow())), http.StatusUnauthorized, "UNAUTHORIZED", admin.MsgSignInExpired.String())
	wantError(t, a.adminMe(signIn.Value), http.StatusUnauthorized, "UNAUTHORIZED", "")

	me := a.adminMe(session.Value)
	if me.status != http.StatusOK || me.body["admin"].(map[string]any)["id"] != id {
		t.Fatalf("me: %d %s", me.status, me.raw)
	}

	// The next sign-in asks for a code, not a new authenticator, and the code
	// already used is refused (replay) until the next time step. The replay
	// sends the very code that was used: one worked out again from the real
	// clock belongs to the next step when a step starts in between.
	again := a.adminLogin(adminEmail, adminPassword)
	if again.status != http.StatusOK || again.body["step"] != "code" || again.body["enrolment"] != nil {
		t.Fatalf("second login: %d %s", again.status, again.raw)
	}
	wantError(t, a.adminCode(again.cookies[httpapi.AdminCookie].Value, used), http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgWrongCode.String())
	a.adminLater(30 * time.Second)
	if next := a.adminCode(again.cookies[httpapi.AdminCookie].Value, authenticatorCode(t, key, a.adminNow())); next.status != http.StatusOK {
		t.Fatalf("code of the next step: %d %s", next.status, next.raw)
	}

	// The secret and the tokens are not stored as they are.
	var sealed []byte
	var lastLogin *time.Time
	if err := a.pool.QueryRow(context.Background(), `SELECT "totpSecret", "lastLoginAt" FROM "AdminUser" WHERE id = $1`, id).Scan(&sealed, &lastLogin); err != nil {
		t.Fatal(err)
	}
	raw, _ := base32.StdEncoding.WithPadding(base32.NoPadding).DecodeString(key)
	if strings.Contains(string(sealed), string(raw)) || strings.Contains(string(sealed), key) || !strings.HasPrefix(string(sealed), "v1.") {
		t.Error("the authenticator secret is stored readable")
	}
	if lastLogin == nil {
		t.Error("lastLoginAt not recorded")
	}
	var plainTokens int
	if err := a.pool.QueryRow(context.Background(), `SELECT count(*) FROM "AdminSession" WHERE "tokenHash" IN ($1, $2)`,
		[]byte(signIn.Value), []byte(session.Value)).Scan(&plainTokens); err != nil {
		t.Fatal(err)
	}
	if plainTokens != 0 {
		t.Error("a session token is stored as it is")
	}

	want := []string{admin.ActionCreatedByCommand, admin.ActionTwoFactorSet, admin.ActionSignedIn, admin.ActionSignedIn}
	if got := a.actions(); strings.Join(got, ",") != strings.Join(want, ",") {
		t.Errorf("audit %v, want %v", got, want)
	}
	for _, r := range a.adminAudit()[1:] {
		if r.adminID != id || r.adminEmail != adminEmail || r.ip != "203.0.113.9" {
			t.Errorf("audit row %+v: want the admin and the request's address", r)
		}
	}
	a.noSecretsInTheAuditLog(adminPassword, key, signIn.Value, session.Value, used)
}

// noSecretsInTheAuditLog: no password, code, key or token in any entry.
func (a *api) noSecretsInTheAuditLog(secrets ...string) {
	a.t.Helper()
	for _, r := range a.adminAudit() {
		line := fmt.Sprintf("%+v", r)
		for _, s := range secrets {
			if s != "" && strings.Contains(line, s) {
				a.t.Errorf("the audit log holds a secret: %s", line)
			}
		}
	}
}

func TestAdminSignInRefusesUnknownWrongAndDisabledAlike(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	id := a.newAdmin(adminEmail, adminPassword)
	other := a.newAdmin("off@lookly.uz", adminPassword)
	if _, err := a.pool.Exec(context.Background(), `UPDATE "AdminUser" SET "disabledAt" = now() WHERE id = $1`, other); err != nil {
		t.Fatal(err)
	}
	invited := "invited@lookly.uz"
	if _, err := a.pool.Exec(context.Background(), `INSERT INTO "AdminUser" (id, email, name, role) VALUES ('invited-1', $1, 'Yangi', 'admin')`, invited); err != nil {
		t.Fatal(err)
	}

	cases := []struct{ name, email, password string }{
		{"wrong password", adminEmail, "Boshqa-parol-2026"},
		{"unknown e-mail", "nobody@lookly.uz", adminPassword},
		{"disabled admin", "off@lookly.uz", adminPassword},
		{"invite not accepted", invited, adminPassword},
	}
	for _, c := range cases {
		mark := a.hasher.comparisons()
		got := a.adminLogin(c.email, c.password)
		wantError(t, got, http.StatusUnauthorized, "UNAUTHORIZED", admin.MsgInvalidCredentials.String())
		if got.cookies[httpapi.AdminCookie] != nil {
			t.Errorf("%s: a refusal set the admin cookie", c.name)
		}
		if n := a.hasher.comparisons() - mark; n != 1 {
			t.Errorf("%s: %d password comparisons, want 1 (the same work either way)", c.name, n)
		}
	}
	// A user's account is not an admin's.
	user := a.webLogin()
	wantError(t, a.adminLogin(user.email, password), http.StatusUnauthorized, "UNAUTHORIZED", admin.MsgInvalidCredentials.String())

	rows := a.adminAudit()[2:] // after the two created by the command
	want := []auditRow{
		{adminID: id, adminEmail: adminEmail, action: admin.ActionSignInFailed, details: `{"reason": "password"}`},
		{adminEmail: "nobody@lookly.uz", action: admin.ActionSignInFailed, details: `{"reason": "unknown_or_disabled"}`},
		{adminID: other, adminEmail: "off@lookly.uz", action: admin.ActionSignInFailed, details: `{"reason": "unknown_or_disabled"}`},
		{adminID: "invited-1", adminEmail: invited, action: admin.ActionSignInFailed, details: `{"reason": "unknown_or_disabled"}`},
		{adminEmail: user.email, action: admin.ActionSignInFailed, details: `{"reason": "unknown_or_disabled"}`},
	}
	if fmt.Sprint(rows) != fmt.Sprint(want) {
		t.Errorf("audit\n got %v\nwant %v", rows, want)
	}
	a.noSecretsInTheAuditLog(adminPassword, "Boshqa-parol-2026", password)
}

func TestAdminSignInIsRateLimited(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.newAdmin(adminEmail, adminPassword)
	_, key := a.adminFirstSignIn(adminEmail, adminPassword)

	// Four failures, then a success (given back), then the fifth failure:
	// still answered. The sixth attempt is refused, even with the password.
	for i := 0; i < 4; i++ {
		wantError(t, a.adminLogin(adminEmail, "Boshqa-parol-2026"), http.StatusUnauthorized, "UNAUTHORIZED", "")
	}
	a.adminSignIn(adminEmail, adminPassword, key)
	wantError(t, a.adminLogin(adminEmail, "Boshqa-parol-2026"), http.StatusUnauthorized, "UNAUTHORIZED", "")
	limited := a.adminLogin(adminEmail, adminPassword)
	wantError(t, limited, http.StatusTooManyRequests, "RATE_LIMITED", "")
	if limited.header.Get("Retry-After") == "" {
		t.Error("429 without Retry-After")
	}
	// Another e-mail from the same address is still answered (20 per address).
	wantError(t, a.adminLogin("nobody@lookly.uz", adminPassword), http.StatusUnauthorized, "UNAUTHORIZED", "")
}

func TestAdminSignInIsRateLimitedPerAddress(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{trustProxy: true})
	a.adminClient = "203.0.113.9"
	a.newAdmin(adminEmail, adminPassword)
	// Twenty failures from one address over five e-mails (four each, under
	// the e-mail limit), then the address is refused, even the right password.
	for i := 0; i < 20; i++ {
		wantError(t, a.adminLogin(fmt.Sprintf("guess%d@lookly.uz", i%5), adminPassword), http.StatusUnauthorized, "UNAUTHORIZED", "")
	}
	wantError(t, a.adminLogin(adminEmail, adminPassword), http.StatusTooManyRequests, "RATE_LIMITED", "")
	// Another address is still answered.
	a.adminClient = "198.51.100.7"
	if got := a.adminLogin(adminEmail, adminPassword); got.status != http.StatusOK {
		t.Fatalf("another address: %d %s", got.status, got.raw)
	}
	rows := a.adminAudit()
	if last := rows[len(rows)-1]; last.ip != "203.0.113.9" {
		t.Errorf("the refusal's audit row %+v: want the client's address", last)
	}
}

func TestAdminSignInEndsAfterFiveWrongCodes(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.newAdmin(adminEmail, adminPassword)
	_, key := a.adminFirstSignIn(adminEmail, adminPassword)
	a.adminLater(30 * time.Second)
	login := a.adminLogin(adminEmail, adminPassword)
	token := login.cookies[httpapi.AdminCookie].Value
	right := authenticatorCode(t, key, a.adminNow())
	wrong := otherCode(right)
	for i := 1; i < admin.MaxCodeAttempts; i++ {
		wantError(t, a.adminCode(token, wrong), http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgWrongCode.String())
	}
	wantError(t, a.adminCode(token, wrong), http.StatusUnauthorized, "UNAUTHORIZED", admin.MsgTooManyCodes.String())
	// The sign-in is over; a code for it costs no attempt.
	for i := 0; i < 3; i++ {
		wantError(t, a.adminCode(token, right), http.StatusUnauthorized, "UNAUTHORIZED", admin.MsgSignInExpired.String())
	}
	rows := a.adminAudit()
	if last := rows[len(rows)-1]; last.action != admin.ActionSignInFailed || last.details != `{"reason": "codes"}` {
		t.Errorf("last audit row %+v", last)
	}
	a.noSecretsInTheAuditLog(right, wrong, token)

	// A new sign-in is refused too: knowing the password gives no more
	// guesses at the code.
	wantError(t, a.adminLogin(adminEmail, adminPassword), http.StatusTooManyRequests, "RATE_LIMITED", "")
}

func TestWrongCodesCountAgainstTheSignInLimit(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.newAdmin(adminEmail, adminPassword)
	_, key := a.adminFirstSignIn(adminEmail, adminPassword)
	// Two sign-ins with the right password (given back), three wrong codes
	// in the first and two in the second: the fifth failure is answered, the
	// sixth code is refused before it is looked at.
	a.adminLater(30 * time.Second)
	first := a.adminLogin(adminEmail, adminPassword).cookies[httpapi.AdminCookie].Value
	second := a.adminLogin(adminEmail, adminPassword).cookies[httpapi.AdminCookie].Value
	wrong := otherCode(authenticatorCode(t, key, a.adminNow()))
	for i := 0; i < 3; i++ {
		wantError(t, a.adminCode(first, wrong), http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgWrongCode.String())
	}
	for i := 0; i < 2; i++ {
		wantError(t, a.adminCode(second, wrong), http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgWrongCode.String())
	}
	limited := a.adminCode(second, authenticatorCode(t, key, a.adminNow()))
	wantError(t, limited, http.StatusTooManyRequests, "RATE_LIMITED", "")
	if limited.header.Get("Retry-After") == "" {
		t.Error("429 without Retry-After")
	}
}

func TestOneCodeSignsInOnceEvenAtTheSameMoment(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.newAdmin(adminEmail, adminPassword)
	_, key := a.adminFirstSignIn(adminEmail, adminPassword)
	a.adminLater(30 * time.Second)
	tokens := []string{
		a.adminLogin(adminEmail, adminPassword).cookies[httpapi.AdminCookie].Value,
		a.adminLogin(adminEmail, adminPassword).cookies[httpapi.AdminCookie].Value,
	}
	code := authenticatorCode(t, key, a.adminNow())
	statuses := make([]int, len(tokens))
	var wg sync.WaitGroup
	for i, token := range tokens {
		wg.Add(1)
		go func() {
			defer wg.Done()
			statuses[i] = a.adminCode(token, code).status
		}()
	}
	wg.Wait()
	slices.Sort(statuses)
	if statuses[0] != http.StatusOK || statuses[1] != http.StatusBadRequest {
		t.Errorf("statuses %v, want one 200 and one 400", statuses)
	}
}

func TestOnlyTheLastEnrolmentWorks(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.newAdmin(adminEmail, adminPassword)
	first := a.adminLogin(adminEmail, adminPassword)
	second := a.adminLogin(adminEmail, adminPassword)
	firstKey := first.body["enrolment"].(map[string]any)["key"].(string)
	secondKey := second.body["enrolment"].(map[string]any)["key"].(string)
	if firstKey == secondKey {
		t.Fatal("two enrolments showed the same key")
	}
	// The first QR code was replaced: its codes are wrong, in either sign-in.
	wantError(t, a.adminCode(first.cookies[httpapi.AdminCookie].Value, authenticatorCode(t, firstKey, a.adminNow())),
		http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgWrongCode.String())
	if got := a.adminCode(second.cookies[httpapi.AdminCookie].Value, authenticatorCode(t, secondKey, a.adminNow())); got.status != http.StatusOK {
		t.Fatalf("the last enrolment: %d %s", got.status, got.raw)
	}
	// Confirmed: the other sign-in cannot enrol over it.
	a.adminLater(30 * time.Second)
	wantError(t, a.adminCode(first.cookies[httpapi.AdminCookie].Value, authenticatorCode(t, secondKey, a.adminNow())),
		http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgWrongCode.String())
}

// rotated is the admin sign-in on the same database under other keys.
func (a *api) rotated(keys admin.Keys) *admin.Auth {
	return admin.NewAuth(admin.AuthConfig{Service: a.admins, Limiter: a.limiter, Keys: keys, Log: slog.New(slog.DiscardHandler)})
}

func TestTheAuthenticatorSecretFollowsAKeyRotation(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.newAdmin(adminEmail, adminPassword)
	_, key := a.adminFirstSignIn(adminEmail, adminPassword) // sealed under the harness's key
	ctx := context.Background()
	oldKey, newKey := harnessSessionKey, bytes.Repeat([]byte{9}, 32)
	signIn := func(auth *admin.Auth) error {
		a.adminLater(30 * time.Second)
		_, token, err := auth.SignIn(ctx, adminEmail, adminPassword, netip.Addr{}, false)
		if err != nil {
			return err
		}
		_, _, err = auth.ConfirmCode(ctx, token, authenticatorCode(t, key, a.adminNow()), netip.Addr{}, false)
		return err
	}
	// The old key is decrypt-only: the sign-in works and reseals the secret.
	if err := signIn(a.rotated(admin.Keys{Active: newKey, DecryptOnly: [][]byte{oldKey}})); err != nil {
		t.Fatalf("sign-in during the rotation: %v", err)
	}
	// Resealed: the new key alone opens it.
	if err := signIn(a.rotated(admin.Keys{Active: newKey})); err != nil {
		t.Fatalf("sign-in after the old key was retired: %v", err)
	}
	// The server still on the old key alone cannot open it: an internal
	// error (fail closed), logged with the way out, never "wrong code".
	a.adminLater(30 * time.Second)
	login := a.adminLogin(adminEmail, adminPassword)
	got := a.adminCode(login.cookies[httpapi.AdminCookie].Value, authenticatorCode(t, key, a.adminNow()))
	wantError(t, got, http.StatusInternalServerError, "INTERNAL", "")
	if !strings.Contains(a.logs(), "lookly admin reset") {
		t.Errorf("the log does not say how to recover:\n%s", a.logs())
	}
}

// newAdminWithRole adds an admin of the Admin role with a password, as an
// accepted invite leaves them.
func (a *api) newAdminWithRole(email string) {
	a.t.Helper()
	hash, err := a.hasher.Hash(adminPassword)
	if err != nil {
		a.t.Fatal(err)
	}
	a.exec(`INSERT INTO "AdminUser" (id, email, name, role, "passwordHash") VALUES ($1, $2, 'Yordamchi', 'admin', $3)`, "helper-"+email, email, hash)
}

// Every admin operation the contract secures answers 401 without an admin
// session (no cookie, a user's credentials, a sign-in still waiting for its
// code) and 403 for an Admin where it is for Super Admins only. The list
// comes from the contract, so a new operation is covered when it is added.
func TestEveryAdminOperationNeedsTheRightSession(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.newAdmin(adminEmail, adminPassword)
	a.newAdminWithRole("helper@lookly.uz")
	helper, _ := a.adminFirstSignIn("helper@lookly.uz", adminPassword)
	if me := a.adminMe(helper); me.body["admin"].(map[string]any)["role"] != "admin" {
		t.Errorf("an Admin's profile: %s", me.raw)
	}
	pending := a.adminLogin(adminEmail, adminPassword).cookies[httpapi.AdminCookie].Value
	user := a.webLogin()

	raw, err := os.ReadFile(contracttest.RepoPath("docs/api/openapi.json"))
	if err != nil {
		t.Fatal(err)
	}
	var doc struct {
		Paths map[string]map[string]struct {
			Security []map[string][]string `json:"security"`
			Role     string                `json:"x-admin-role"`
		} `json:"paths"`
	}
	if err := json.Unmarshal(raw, &doc); err != nil {
		t.Fatal(err)
	}
	param := regexp.MustCompile(`\{[^}]+\}`)
	checked := 0
	for path, item := range doc.Paths {
		for method, op := range item {
			if op.Role != "admin" && op.Role != "super_admin" {
				continue // the sign-in's own steps, and the app's operations
			}
			checked++
			concrete := param.ReplaceAllString(path, "x1")
			base := call{method: strings.ToUpper(method), path: concrete, contract: path}
			if base.method != http.MethodGet && base.method != http.MethodDelete {
				base.body = map[string]any{}
			}
			for name, c := range map[string]call{
				"no cookie":       base,
				"a user's bearer": {method: base.method, path: concrete, contract: path, body: base.body, bearer: user.at},
				"a user's cookies": {method: base.method, path: concrete, contract: path, body: base.body,
					cookies: map[string]string{httpapi.AccessCookie: user.at, httpapi.RefreshCookie: user.rt}},
				"a sign-in waiting for its code": {method: base.method, path: concrete, contract: path, body: base.body, cookies: adminCookies(pending)},
				"an admin token nobody issued":   {method: base.method, path: concrete, contract: path, body: base.body, cookies: adminCookies("bm90LWEtcmVhbC10b2tlbg")},
			} {
				if got := a.do(c); got.status != http.StatusUnauthorized || got.body["code"] != "UNAUTHORIZED" {
					t.Errorf("%s %s with %s: %d %s, want 401", base.method, path, name, got.status, got.raw)
				}
			}
			if op.Role == "super_admin" {
				c := base
				c.cookies = adminCookies(helper)
				if got := a.do(c); got.status != http.StatusForbidden || got.body["code"] != "FORBIDDEN" {
					t.Errorf("%s %s as an Admin: %d %s, want 403", base.method, path, got.status, got.raw)
				}
			}
		}
	}
	if checked < 2 {
		t.Fatalf("only %d admin operations found in the contract", checked)
	}
}

func TestAdminSignInWaitsFiveMinutesForTheCode(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.newAdmin(adminEmail, adminPassword)
	_, key := a.adminFirstSignIn(adminEmail, adminPassword)
	a.adminLater(30 * time.Second)
	token := a.adminLogin(adminEmail, adminPassword).cookies[httpapi.AdminCookie].Value
	a.adminLater(admin.SignInTTL)
	wantError(t, a.adminCode(token, authenticatorCode(t, key, a.adminNow())), http.StatusUnauthorized, "UNAUTHORIZED", admin.MsgSignInExpired.String())
	// No cookie at all: the same refusal.
	got := a.do(call{path: "/api/admin/v1/auth/code", body: map[string]any{"code": "123456"}})
	wantError(t, got, http.StatusUnauthorized, "UNAUTHORIZED", admin.MsgSignInExpired.String())
}

func TestAdminSessionEndsWhenIdleAndAfterTwelveHours(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.newAdmin(adminEmail, adminPassword)
	idle, key := a.adminFirstSignIn(adminEmail, adminPassword)
	long := a.adminSignIn(adminEmail, adminPassword, key)

	// Idle: 29 minutes is fine and counts as use; 30 minutes unused ends it.
	a.adminLater(29 * time.Minute)
	for _, token := range []string{idle, long} {
		if got := a.adminMe(token); got.status != http.StatusOK {
			t.Fatalf("after 29 minutes: %d %s", got.status, got.raw)
		}
	}
	a.adminLater(29 * time.Minute)
	if got := a.adminMe(long); got.status != http.StatusOK {
		t.Fatalf("29 minutes after the last use: %d %s", got.status, got.raw)
	}
	a.adminLater(time.Minute)
	wantError(t, a.adminMe(idle), http.StatusUnauthorized, "UNAUTHORIZED", "")

	// Absolute: used every 25 minutes, the session still ends 12 hours after
	// the sign-in (the clock is 59 minutes and 30 seconds past it now).
	signedIn := a.adminNow().Add(-59*time.Minute - 30*time.Second)
	for a.adminNow().Add(25 * time.Minute).Before(signedIn.Add(admin.SessionTTL)) {
		a.adminLater(25 * time.Minute)
		if got := a.adminMe(long); got.status != http.StatusOK {
			t.Fatalf("%s after the sign-in: %d %s", a.adminNow().Sub(signedIn), got.status, got.raw)
		}
	}
	a.adminLater(25 * time.Minute)
	wantError(t, a.adminMe(long), http.StatusUnauthorized, "UNAUTHORIZED", "")
}

func TestAdminSignOut(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.newAdmin(adminEmail, adminPassword)
	token, key := a.adminFirstSignIn(adminEmail, adminPassword)

	out := a.do(call{path: "/api/admin/v1/auth/logout", cookies: adminCookies(token)})
	if out.status != http.StatusOK || out.body["ok"] != true {
		t.Fatalf("logout: %d %s", out.status, out.raw)
	}
	cleared := out.cookies[httpapi.AdminCookie]
	if cleared == nil || cleared.Value != "" || cleared.MaxAge >= 0 || cleared.Path != "/api/admin" {
		t.Errorf("logout must clear the cookie: %v", out.header.Values("Set-Cookie"))
	}
	wantError(t, a.adminMe(token), http.StatusUnauthorized, "UNAUTHORIZED", "")
	// Again, and without a cookie: still fine, nothing more in the log.
	for _, c := range []call{{path: "/api/admin/v1/auth/logout", cookies: adminCookies(token)}, {path: "/api/admin/v1/auth/logout"}} {
		if got := a.do(c); got.status != http.StatusOK {
			t.Fatalf("logout again: %d %s", got.status, got.raw)
		}
	}
	// A sign-in waiting for its code can be abandoned too.
	a.adminLater(30 * time.Second)
	pending := a.adminLogin(adminEmail, adminPassword).cookies[httpapi.AdminCookie].Value
	a.do(call{path: "/api/admin/v1/auth/logout", cookies: adminCookies(pending)})
	wantError(t, a.adminCode(pending, authenticatorCode(t, key, a.adminNow())), http.StatusUnauthorized, "UNAUTHORIZED", admin.MsgSignInExpired.String())

	want := []string{admin.ActionCreatedByCommand, admin.ActionTwoFactorSet, admin.ActionSignedIn, admin.ActionSignedOut}
	if got := a.actions(); strings.Join(got, ",") != strings.Join(want, ",") {
		t.Errorf("audit %v, want %v", got, want)
	}
}

func TestAdminPasswordChangeEndsTheOtherSessions(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	id := a.newAdmin(adminEmail, adminPassword)
	here, key := a.adminFirstSignIn(adminEmail, adminPassword)
	there := a.adminSignIn(adminEmail, adminPassword, key)
	change := func(token, current, next, code string) answer {
		return a.do(call{path: "/api/admin/v1/me/password", cookies: adminCookies(token),
			body: map[string]any{"currentPassword": current, "newPassword": next, "code": code}})
	}
	const newPassword = "Yangi-parol-2027"

	// Every wrong part is named.
	a.adminLater(30 * time.Second)
	bad := change(here, "Boshqa-parol-2026", "qisqa", otherCode(authenticatorCode(t, key, a.adminNow())))
	wantError(t, bad, http.StatusBadRequest, "VALIDATION_ERROR", "")
	if got := strings.Join(detailPaths(bad), ","); got != "currentPassword,newPassword,code" {
		t.Errorf("details %s", got)
	}
	// The body rules refuse what is missing before the server looks.
	wantError(t, a.do(call{path: "/api/admin/v1/me/password", cookies: adminCookies(here), body: map[string]any{"currentPassword": adminPassword}}),
		http.StatusBadRequest, "VALIDATION_ERROR", "")
	// Without a session: 401.
	wantError(t, change("", adminPassword, newPassword, authenticatorCode(t, key, a.adminNow())), http.StatusUnauthorized, "UNAUTHORIZED", "")

	code := authenticatorCode(t, key, a.adminNow())
	if got := change(here, adminPassword, newPassword, code); got.status != http.StatusOK || got.body["ok"] != true {
		t.Fatalf("change: %d %s", got.status, got.raw)
	}
	if got := a.adminMe(here); got.status != http.StatusOK {
		t.Errorf("this session must stay: %d %s", got.status, got.raw)
	}
	wantError(t, a.adminMe(there), http.StatusUnauthorized, "UNAUTHORIZED", "")
	// The code was used; the same code does not change it again.
	wantError(t, change(here, newPassword, "Uchinchi-parol-2028", code), http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgWrongCode.String())

	wantError(t, a.adminLogin(adminEmail, adminPassword), http.StatusUnauthorized, "UNAUTHORIZED", "")
	a.adminSignIn(adminEmail, newPassword, key)

	var changed auditRow
	for _, r := range a.adminAudit() {
		if r.action == admin.ActionPasswordChanged {
			changed = r
		}
	}
	if changed.adminID != id || changed.target != adminEmail || changed.details != `{"sessionsEnded": 1}` {
		t.Errorf("password change audit %+v", changed)
	}
	a.noSecretsInTheAuditLog(adminPassword, newPassword, "Boshqa-parol-2026", code, here, there)

	// Five changes in 15 minutes, then 429.
	for i := 0; i < 2; i++ { // three attempts were counted above
		wantError(t, change(here, "Boshqa-parol-2026", newPassword, "000000"), http.StatusBadRequest, "VALIDATION_ERROR", "")
	}
	wantError(t, change(here, newPassword, "Uchinchi-parol-2028", authenticatorCode(t, key, a.adminNow())), http.StatusTooManyRequests, "RATE_LIMITED", "")
}

func TestAdminSessionEndsWhenTheAdminIsDisabledOrReset(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	id := a.newAdmin(adminEmail, adminPassword)
	token, key := a.adminFirstSignIn(adminEmail, adminPassword)

	if _, err := a.pool.Exec(context.Background(), `UPDATE "AdminUser" SET "disabledAt" = now() WHERE id = $1`, id); err != nil {
		t.Fatal(err)
	}
	wantError(t, a.adminMe(token), http.StatusUnauthorized, "UNAUTHORIZED", "")
	if _, err := a.pool.Exec(context.Background(), `UPDATE "AdminUser" SET "disabledAt" = NULL WHERE id = $1`, id); err != nil {
		t.Fatal(err)
	}
	token = a.adminSignIn(adminEmail, adminPassword, key)

	// The server command's reset ends the session and asks for a new
	// authenticator; the old one no longer signs in.
	if _, err := a.admins.ResetByCommand(context.Background(), adminEmail, "Tiklangan-parol-1"); err != nil {
		t.Fatal(err)
	}
	wantError(t, a.adminMe(token), http.StatusUnauthorized, "UNAUTHORIZED", "")
	login := a.adminLogin(adminEmail, "Tiklangan-parol-1")
	if login.status != http.StatusOK || login.body["step"] != "enrol" {
		t.Fatalf("after reset: %d %s", login.status, login.raw)
	}
	newKey := login.body["enrolment"].(map[string]any)["key"].(string)
	if newKey == key {
		t.Error("the reset kept the old authenticator")
	}
	a.adminLater(30 * time.Second)
	wantError(t, a.adminCode(login.cookies[httpapi.AdminCookie].Value, authenticatorCode(t, key, a.adminNow())), http.StatusBadRequest, "VALIDATION_ERROR", admin.MsgWrongCode.String())
}

func TestTheAdminAPINeedsAnAdminSession(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	a.newAdmin(adminEmail, adminPassword)
	user := a.webLogin()

	for _, c := range []call{
		{method: http.MethodGet, path: "/api/admin/v1/me"},
		{method: http.MethodGet, path: "/api/admin/v1/me", cookies: adminCookies("not-a-token")},
		// A user's session is not an admin's, in the header or the cookies.
		{method: http.MethodGet, path: "/api/admin/v1/me", bearer: user.at},
		{method: http.MethodGet, path: "/api/admin/v1/me", cookies: map[string]string{httpapi.AccessCookie: user.at, httpapi.RefreshCookie: user.rt}},
		{path: "/api/admin/v1/me/password", body: map[string]any{"currentPassword": "a", "newPassword": "b", "code": "123456"}},
	} {
		wantError(t, a.do(c), http.StatusUnauthorized, "UNAUTHORIZED", "")
	}
	// A cross-site page cannot sign an admin in.
	cross := a.do(call{path: "/api/admin/v1/auth/login", body: map[string]any{"email": adminEmail, "password": adminPassword},
		headers: map[string]string{"Origin": "https://evil.example"}})
	wantError(t, cross, http.StatusForbidden, "FORBIDDEN", "")
}
