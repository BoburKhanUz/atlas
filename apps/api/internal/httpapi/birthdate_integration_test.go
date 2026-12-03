//go:build integration

// B9, brought forward on 2026-12-03 (docs/plan/README.md): the consent box
// that covers a minor's parent or guardian, the optional birth date at
// registration and in the profile, and the rule for a new password. Through
// the real router, gate and services on a real PostgreSQL; every response
// is checked against the contract (api.do).

package httpapi_test

import (
	"context"
	"net/http"
	"strings"
	"testing"
	"time"

	"lookly/internal/legal"
)

const (
	msgGuardianRegister = "Ro‘yxatdan o‘tish uchun Foydalanish shartlari va Maxfiylik siyosatiga rozilik bering. 18 yoshdan kichik bo‘lsangiz, ota-onangiz yoki vasiyingiz rozi bo‘lishi kerak."
	msgBirthDate        = "Tug‘ilgan sana noto‘g‘ri."
	msgTooYoung         = "Lookly’dan 13 yoshdan boshlab foydalanish mumkin."
	msgNewPassword      = "Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin."
)

// newConsent is what the app sends since 2026-12-03: the box, no age.
func newConsent(email string) map[string]any {
	return map[string]any{"email": email, "password": password, "acceptedLegalVersion": legal.Version, "guardianConsent": true}
}

// storedBirthDate is the user's stored birth date as YYYY-MM-DD, or "".
// yearsAgo is the date the given number of years before today in Tashkent
// (the server's clock is the real one here).
func (a *api) yearsAgo(years int) string {
	return time.Now().UTC().Add(5*time.Hour).AddDate(-years, 0, 0).Format(time.DateOnly)
}

func (a *api) storedBirthDate(userID string) string {
	a.t.Helper()
	var d *time.Time
	if err := a.pool.QueryRow(context.Background(), `SELECT "birthDate" FROM "User" WHERE "id" = $1`, userID).Scan(&d); err != nil {
		a.t.Fatal(err)
	}
	if d == nil {
		return ""
	}
	return d.Format(time.DateOnly)
}

// consentFlags are the stored ageConfirmed and guardianConsent of the
// user's consent to the current texts.
func (a *api) consentFlags(userID string) (age, guardian bool) {
	a.t.Helper()
	if err := a.pool.QueryRow(context.Background(), `SELECT "ageConfirmed", "guardianConsent" FROM "LegalConsent" WHERE "userId" = $1 AND "version" = $2`,
		userID, legal.Version).Scan(&age, &guardian); err != nil {
		a.t.Fatal(err)
	}
	return age, guardian
}

// refusedOn checks a VALIDATION_ERROR whose first detail is the field with
// the message.
func (a *api) refusedOn(got answer, field, message string) {
	a.t.Helper()
	a.is(got, http.StatusBadRequest, "VALIDATION_ERROR")
	details, _ := got.body["details"].([]any)
	first, _ := func() (map[string]any, bool) {
		if len(details) == 0 {
			return nil, false
		}
		m, ok := details[0].(map[string]any)
		return m, ok
	}()
	if got.text("error") != message || first["path"] != field || first["message"] != message {
		a.t.Errorf("want %s: %q; got %s", field, message, got.raw)
	}
}

func TestRegistrationWithTheConsentBoxAndABirthDate(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})

	// The new box and a minor's birth date (no minimum age): the consent is
	// a guardian's, not an "18 or older".
	minor := a.newEmail()
	body := newConsent(minor)
	body["birthDate"] = "2013-05-09"
	got := a.do(call{path: "/api/v1/auth/register", mobile: true, body: body})
	a.is(got, http.StatusCreated, "")
	id := a.userID(minor)
	if d := a.storedBirthDate(id); d != "2013-05-09" {
		t.Errorf("stored birth date %q", d)
	}
	if age, guardian := a.consentFlags(id); age || !guardian {
		t.Errorf("consent: ageConfirmed %v, guardianConsent %v; want false, true", age, guardian)
	}
	profile := a.do(call{method: http.MethodGet, path: "/api/v1/profile", mobile: true, bearer: got.text("accessToken")})
	a.is(profile, http.StatusOK, "")
	if profile.text("user", "birthDate") != "2013-05-09" {
		t.Errorf("profile: %s", profile.raw)
	}
	// The sign-in answer and "who am I" carry no birth date.
	if strings.Contains(string(got.raw), "2013-05-09") {
		t.Errorf("the registration's answer carries the birth date: %s", got.raw)
	}
	if me := a.me(call{bearer: got.text("accessToken")}); strings.Contains(string(me.raw), "birthDate") {
		t.Errorf("me: %s", me.raw)
	}

	// An installed app (ageConfirmed, no birth date): as before.
	old := a.mobileRegister(nil)
	oldID := a.userID(old.email)
	if d := a.storedBirthDate(oldID); d != "" {
		t.Errorf("an installed app's account has the birth date %q", d)
	}
	if age, guardian := a.consentFlags(oldID); !age || guardian {
		t.Errorf("an installed app's consent: ageConfirmed %v, guardianConsent %v; want true, false", age, guardian)
	}

	// Both sent: both recorded as sent.
	both := a.newEmail()
	body = newConsent(both)
	body["ageConfirmed"] = true
	a.is(a.do(call{path: "/api/v1/auth/register", body: body}), http.StatusCreated, "")
	if age, guardian := a.consentFlags(a.userID(both)); !age || !guardian {
		t.Errorf("both: ageConfirmed %v, guardianConsent %v", age, guardian)
	}

	// Refusals create nothing.
	users := query[int](a, `SELECT count(*) FROM "User"`)
	future := newConsent(a.newEmail())
	future["birthDate"] = "2999-01-01"
	a.refusedOn(a.do(call{path: "/api/v1/auth/register", body: future}), "birthDate", msgBirthDate)
	early := newConsent(a.newEmail())
	early["birthDate"] = "1899-12-31"
	a.refusedOn(a.do(call{path: "/api/v1/auth/register", body: early}), "birthDate", msgBirthDate)
	child := newConsent(a.newEmail())
	child["birthDate"] = a.yearsAgo(12)
	a.refusedOn(a.do(call{path: "/api/v1/auth/register", body: child}), "birthDate", msgTooYoung)
	unticked := newConsent(a.newEmail())
	unticked["guardianConsent"] = false
	a.refusedOn(a.do(call{path: "/api/v1/auth/register", body: unticked}), "guardianConsent", msgGuardianRegister)
	neither := newConsent(a.newEmail())
	delete(neither, "guardianConsent")
	a.refusedOn(a.do(call{path: "/api/v1/auth/register", body: neither}), "guardianConsent", msgGuardianRegister)
	if n := query[int](a, `SELECT count(*) FROM "User"`); n != users {
		t.Errorf("refused registrations made %d accounts", n-users)
	}

	// The birth date is never logged.
	if logs := a.logs(); strings.Contains(logs, "2013-05-09") || strings.Contains(logs, "2999-01-01") {
		t.Errorf("a birth date reached the log:\n%s", logs)
	}
}

func TestTheRenewedConsentWithTheConsentBox(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	user := a.userID(m.email)
	a.exec(`DELETE FROM "LegalConsent" WHERE "userId" = $1`, user)
	a.refusedOn(a.do(consent(m, map[string]any{"acceptedLegalVersion": legal.Version})), "guardianConsent",
		"Davom etish uchun Foydalanish shartlari va Maxfiylik siyosatiga rozilik bering. 18 yoshdan kichik bo‘lsangiz, ota-onangiz yoki vasiyingiz rozi bo‘lishi kerak.")
	if me := a.me(call{bearer: m.accessToken}); me.body["consentRequired"] != true {
		t.Fatalf("before: %s", me.raw)
	}
	a.is(a.do(consent(m, map[string]any{"acceptedLegalVersion": legal.Version, "guardianConsent": true})), http.StatusOK, "")
	if age, guardian := a.consentFlags(user); age || !guardian {
		t.Errorf("consent: ageConfirmed %v, guardianConsent %v; want false, true", age, guardian)
	}
	if me := a.me(call{bearer: m.accessToken}); me.body["consentRequired"] != false {
		t.Errorf("after: %s", me.raw)
	}
}

func TestTheBirthDateInTheProfile(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(map[string]any{"name": "Aziza"})
	other := a.mobileRegister(map[string]any{"birthDate": "1990-01-02"})
	id, otherID := a.userID(m.email), a.userID(other.email)

	set := a.do(patchProfile(m, map[string]any{"birthDate": "1987-03-21"}))
	a.is(set, http.StatusOK, "")
	if set.text("user", "birthDate") != "1987-03-21" || set.text("user", "name") != "Aziza" {
		t.Errorf("answer: %s", set.raw)
	}
	if d := a.storedBirthDate(id); d != "1987-03-21" {
		t.Errorf("stored %q", d)
	}
	if got := a.do(getProfile(m)); got.text("user", "birthDate") != "1987-03-21" {
		t.Errorf("read: %s", got.raw)
	}

	// Absent: kept, whatever else changes.
	kept := a.do(patchProfile(m, map[string]any{"name": "Aziza K.", "profile": map[string]any{"height": 165}}))
	a.is(kept, http.StatusOK, "")
	if kept.text("user", "birthDate") != "1987-03-21" || a.storedBirthDate(id) != "1987-03-21" {
		t.Errorf("a change without the birth date changed it: %s", kept.raw)
	}

	// Refused: nothing changes, the name in the same request neither.
	for _, bad := range []any{"2999-12-31", "1899-12-31", "2023-02-29", "21.03.1987", "", 1987} {
		a.refusedOn(a.do(patchProfile(m, map[string]any{"name": "Boshqa", "birthDate": bad})), "birthDate", msgBirthDate)
	}
	a.refusedOn(a.do(patchProfile(m, map[string]any{"name": "Boshqa", "birthDate": a.yearsAgo(12)})), "birthDate", msgTooYoung)
	if d, name := a.storedBirthDate(id), query[string](a, `SELECT "name" FROM "User" WHERE "id" = $1`, id); d != "1987-03-21" || name != "Aziza K." {
		t.Errorf("after refusals: %q, %q", d, name)
	}

	// null clears it.
	cleared := a.do(patchProfile(m, map[string]any{"birthDate": nil}))
	a.is(cleared, http.StatusOK, "")
	if user := object(t, cleared.body, "user"); user["birthDate"] != nil || a.storedBirthDate(id) != "" {
		t.Errorf("not cleared: %s", cleared.raw)
	}
	if got := a.do(getProfile(m)); object(t, got.body, "user")["birthDate"] != nil {
		t.Errorf("read after clearing: %s", got.raw)
	}

	// The other account is untouched; it registered with its date.
	if d := a.storedBirthDate(otherID); d != "1990-01-02" {
		t.Errorf("the other account's birth date %q", d)
	}
	if logs := a.logs(); strings.Contains(logs, "1987-03-21") || strings.Contains(logs, "1990-01-02") {
		t.Errorf("a birth date reached the log:\n%s", logs)
	}

	// Deleting the account deletes the date with its row.
	a.is(a.do(call{method: http.MethodDelete, path: "/api/v1/account", mobile: true, bearer: other.accessToken}), http.StatusOK, "")
	if n := query[int](a, `SELECT count(*) FROM "User" WHERE "birthDate" = '1990-01-02'`); n != 0 {
		t.Errorf("%d rows keep the deleted account's birth date", n)
	}
}

// A new password needs a letter and a digit; sign-in never asks for them,
// so a password set before the rule keeps working.
func TestTheNewPasswordRuleAndOldPasswords(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	for _, weak := range []string{"parolsiz", "12345678", "parol12"} {
		body := newConsent(a.newEmail())
		body["password"] = weak
		a.refusedOn(a.do(call{path: "/api/v1/auth/register", body: body}), "password", msgNewPassword)
	}
	body := newConsent(a.newEmail())
	body["password"] = "parolim1"
	a.is(a.do(call{path: "/api/v1/auth/register", body: body}), http.StatusCreated, "")

	// An account whose password has no digit (set before the rule).
	m := a.mobileRegister(nil)
	h := &quickHasher{}
	hash, err := h.Hash("eskiparolim")
	if err != nil {
		t.Fatal(err)
	}
	a.exec(`UPDATE "User" SET "passwordHash" = $2 WHERE "email" = $1`, m.email, hash)
	a.is(a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": m.email, "password": "eskiparolim"}}), http.StatusOK, "")
	a.is(a.do(call{path: "/api/v1/auth/login", mobile: true, body: map[string]any{"email": m.email, "password": "eskiparolim"}}), http.StatusOK, "")
}
