//go:build integration

// Lookly is for adults (docs/plan/A1-adults-and-consents.md, ADR 0024): the
// birth date a registration needs, the consent step that takes it from an
// account without one, the profile where it is changed and never cleared;
// and the rule for a new password. Through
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
	msgAdultRegister    = "Ro‘yxatdan o‘tish uchun Foydalanish shartlari va Maxfiylik siyosatiga rozilik bering hamda 18 yoshga to‘lganingizni tasdiqlang."
	msgAdultReconsent   = "Davom etish uchun Foydalanish shartlari va Maxfiylik siyosatiga rozilik bering hamda 18 yoshga to‘lganingizni tasdiqlang."
	msgBirthDateMissing = "Tug‘ilgan sanangizni kiriting."
	msgBirthDateDiffers = "Hisobingizda boshqa tug‘ilgan sana saqlangan. Uni profilda o‘zgartirish mumkin."
	msgBirthDate        = "Tug‘ilgan sana noto‘g‘ri."
	msgTooYoung         = "Lookly’dan 18 yoshdan boshlab foydalanish mumkin."
	msgNewPassword      = "Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin."
)

// newConsent is the least a registration needs: the box and an adult's
// birth date, no AI consent.
func newConsent(email string) map[string]any {
	return map[string]any{"email": email, "password": password, "acceptedLegalVersion": legal.Version, "ageConfirmed": true, "birthDate": "1990-05-17"}
}

// yearsAgo is the date the given number of years before today in Tashkent
// (the server's clock is the real one here).
func (a *api) yearsAgo(years int) string {
	return time.Now().UTC().Add(5*time.Hour).AddDate(-years, 0, 0).Format(time.DateOnly)
}

// storedBirthDate is the user's stored birth date as YYYY-MM-DD, or "".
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

func TestRegistrationIsForAdults(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})

	// 18 today.
	adult, today := a.newEmail(), a.yearsAgo(18)
	body := newConsent(adult)
	body["birthDate"] = today
	got := a.do(call{path: "/api/v1/auth/register", mobile: true, body: body})
	a.is(got, http.StatusCreated, "")
	id := a.userID(adult)
	if d := a.storedBirthDate(id); d != today {
		t.Errorf("stored birth date %q, want %q", d, today)
	}
	if age, guardian := a.consentFlags(id); !age || guardian {
		t.Errorf("consent: ageConfirmed %v, guardianConsent %v; want true, false", age, guardian)
	}
	profile := a.do(call{method: http.MethodGet, path: "/api/v1/profile", mobile: true, bearer: got.text("accessToken")})
	a.is(profile, http.StatusOK, "")
	if profile.text("user", "birthDate") != today {
		t.Errorf("profile: %s", profile.raw)
	}
	// The sign-in answer and "who am I" carry no birth date; the latter
	// says only that the age is settled.
	if strings.Contains(string(got.raw), today) {
		t.Errorf("the registration's answer carries the birth date: %s", got.raw)
	}
	if me := a.me(call{bearer: got.text("accessToken")}); strings.Contains(string(me.raw), "birthDate") || strings.Contains(string(me.raw), today) || me.body["ageStatus"] != "ok" || me.body["consentRequired"] != false {
		t.Errorf("me: %s", me.raw)
	}
	// No AI consent was given: none is recorded.
	if n := query[int](a, `SELECT count(*) FROM "UserConsent"`); n != 0 {
		t.Errorf("%d AI consents recorded without the user's word", n)
	}

	// The box of the apps released before, with the birth date.
	earlier := a.newEmail()
	body = newConsent(earlier)
	delete(body, "ageConfirmed")
	body["guardianConsent"] = true
	a.is(a.do(call{path: "/api/v1/auth/register", body: body}), http.StatusCreated, "")
	if age, guardian := a.consentFlags(a.userID(earlier)); age || !guardian {
		t.Errorf("the earlier box: ageConfirmed %v, guardianConsent %v; want false, true", age, guardian)
	}

	// Refusals create nothing.
	users := query[int](a, `SELECT count(*) FROM "User"`)
	refused := func(field, message string, change func(map[string]any)) {
		t.Helper()
		body := newConsent(a.newEmail())
		change(body)
		a.refusedOn(a.do(call{path: "/api/v1/auth/register", body: body}), field, message)
	}
	refused("birthDate", msgBirthDateMissing, func(b map[string]any) { delete(b, "birthDate") })
	refused("birthDate", msgBirthDate, func(b map[string]any) { b["birthDate"] = nil })
	refused("birthDate", msgBirthDate, func(b map[string]any) { b["birthDate"] = "2999-01-01" })
	refused("birthDate", msgBirthDate, func(b map[string]any) { b["birthDate"] = "1899-12-31" })
	refused("birthDate", msgTooYoung, func(b map[string]any) { b["birthDate"] = a.yearsAgo(17) })
	refused("birthDate", msgTooYoung, func(b map[string]any) {
		b["guardianConsent"], b["birthDate"] = true, a.yearsAgo(14)
	})
	refused("ageConfirmed", msgAdultRegister, func(b map[string]any) { delete(b, "ageConfirmed") })
	refused("guardianConsent", msgAdultRegister, func(b map[string]any) {
		delete(b, "ageConfirmed")
		b["guardianConsent"] = false
	})
	if n := query[int](a, `SELECT count(*) FROM "User"`); n != users {
		t.Errorf("refused registrations made %d accounts", n-users)
	}

	// The birth date is never logged.
	if logs := a.logs(); strings.Contains(logs, today) || strings.Contains(logs, "2999-01-01") {
		t.Errorf("a birth date reached the log:\n%s", logs)
	}
}

// An account made before Lookly asked for the birth date is held at the
// consent step, whatever it accepted, until it gives an adult's.
func TestAnAccountWithoutABirthDateIsHeldAtTheConsentStep(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	user := a.userID(m.email)
	a.exec(`UPDATE "User" SET "birthDate" = NULL WHERE "id" = $1`, user)
	held := func(age string) {
		t.Helper()
		if me := a.me(call{bearer: m.accessToken}); me.body["consentRequired"] != true || me.body["ageStatus"] != age {
			t.Errorf("me: %s, want held with %s", me.raw, age)
		}
		a.is(a.do(getProfile(m)), http.StatusForbidden, "CONSENT_REQUIRED")
	}
	held("missing")

	step := func(change map[string]any) answer {
		body := map[string]any{"acceptedLegalVersion": legal.Version, "ageConfirmed": true}
		for k, v := range change {
			body[k] = v
		}
		return a.do(consent(m, body))
	}
	a.refusedOn(step(nil), "birthDate", msgBirthDateMissing)
	a.refusedOn(step(map[string]any{"birthDate": a.yearsAgo(17)}), "birthDate", msgTooYoung)
	a.refusedOn(step(map[string]any{"birthDate": "2023-02-29"}), "birthDate", msgBirthDate)
	if d := a.storedBirthDate(user); d != "" {
		t.Errorf("a refused step stored %q", d)
	}
	held("missing")

	a.is(step(map[string]any{"birthDate": "1987-03-21"}), http.StatusOK, "")
	if d := a.storedBirthDate(user); d != "1987-03-21" {
		t.Errorf("stored %q", d)
	}
	if me := a.me(call{bearer: m.accessToken}); me.body["consentRequired"] != false || me.body["ageStatus"] != "ok" {
		t.Errorf("after: %s", me.raw)
	}
	a.is(a.do(getProfile(m)), http.StatusOK, "")

	// The step is no way around the profile: another date is refused, the
	// same one is a repeat.
	a.refusedOn(step(map[string]any{"birthDate": "1987-03-22"}), "birthDate", msgBirthDateDiffers)
	a.is(step(map[string]any{"birthDate": "1987-03-21"}), http.StatusOK, "")

	// A minor's account (its date given when 13 was the limit): held, and
	// no date opens it.
	a.exec(`UPDATE "User" SET "birthDate" = $2::date WHERE "id" = $1`, user, a.yearsAgo(15))
	held("under_age")
	a.refusedOn(step(nil), "birthDate", msgTooYoung)
	a.refusedOn(step(map[string]any{"birthDate": "1987-03-21"}), "birthDate", msgTooYoung)
	held("under_age")
	a.is(a.do(patchProfile(m, map[string]any{"birthDate": "1987-03-21"})), http.StatusForbidden, "CONSENT_REQUIRED")
	if logs := a.logs(); strings.Contains(logs, "1987-03-21") {
		t.Errorf("a birth date reached the log:\n%s", logs)
	}
	// What is left to them: deleting the account.
	a.is(a.do(call{method: http.MethodDelete, path: "/api/v1/account", mobile: true, bearer: m.accessToken}), http.StatusOK, "")
}

func TestTheRenewedConsentWithTheConsentBox(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	user := a.userID(m.email)
	a.exec(`DELETE FROM "LegalConsent" WHERE "userId" = $1`, user)
	a.refusedOn(a.do(consent(m, map[string]any{"acceptedLegalVersion": legal.Version})), "ageConfirmed", msgAdultReconsent)
	if me := a.me(call{bearer: m.accessToken}); me.body["consentRequired"] != true || me.body["ageStatus"] != "ok" {
		t.Fatalf("before: %s", me.raw)
	}
	// The box of the apps released before.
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
	// null among them: it is changed, never cleared.
	for _, bad := range []any{"2999-12-31", "1899-12-31", "2023-02-29", "21.03.1987", "", 1987, nil} {
		a.refusedOn(a.do(patchProfile(m, map[string]any{"name": "Boshqa", "birthDate": bad})), "birthDate", msgBirthDate)
	}
	a.refusedOn(a.do(patchProfile(m, map[string]any{"name": "Boshqa", "birthDate": a.yearsAgo(17)})), "birthDate", msgTooYoung)
	if d, name := a.storedBirthDate(id), query[string](a, `SELECT "name" FROM "User" WHERE "id" = $1`, id); d != "1987-03-21" || name != "Aziza K." {
		t.Errorf("after refusals: %q, %q", d, name)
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
