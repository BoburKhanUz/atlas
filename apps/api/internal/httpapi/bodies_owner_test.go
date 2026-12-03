package httpapi_test

import (
	"encoding/json"
	"strings"
	"testing"
	"time"

	"lookly/internal/golden"
	"lookly/internal/httpapi"
	"lookly/internal/legal"
)

// The owner's decisions since the Next.js answers were recorded (docs/plan
// README, B9; brought forward on 2026-12-03): a new password needs a letter
// and a digit besides its 8 characters (decided 2026-11-28); the "I am 18 or
// older" box gave way to one consent box that also covers a minor's parent
// or guardian (guardianConsent), with ageConfirmed still taken from the
// installed apps; registration and the profile take an optional birth date.
// The recorded vectors stay as they were recorded; the ones these decisions
// change are restated here, each by name, and the new rules have vectors of
// their own. Expected texts are written out, not taken from the code.
const (
	wantNewPassword       = "Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin."
	wantGuardianRegister  = "Ro‘yxatdan o‘tish uchun Foydalanish shartlari va Maxfiylik siyosatiga rozilik bering. 18 yoshdan kichik bo‘lsangiz, ota-onangiz yoki vasiyingiz rozi bo‘lishi kerak."
	wantGuardianReconsent = "Davom etish uchun Foydalanish shartlari va Maxfiylik siyosatiga rozilik bering. 18 yoshdan kichik bo‘lsangiz, ota-onangiz yoki vasiyingiz rozi bo‘lishi kerak."
	wantBirthDate         = "Tug‘ilgan sana noto‘g‘ri."
	wantTooYoung          = "Lookly’dan 13 yoshdan boshlab foydalanish mumkin."

	// Unchanged texts the restated vectors also carry.
	wantConsentMissing   = "Ro‘yxatdan o‘tish uchun Foydalanish shartlari va Maxfiylik siyosatiga rozilik bering."
	wantReconsentMissing = "Davom etish uchun Foydalanish shartlari va Maxfiylik siyosatiga rozilik bering."
	wantConsentOutdated  = "Foydalanish shartlari yangilangan. Ularni qayta ko‘rib chiqing va tasdiqlang."
	wantMissingString    = "Noto‘g‘ri kirish: kutilgan string, qabul qilingan undefined"
	wantTooShort1        = "Juda kichik: kutilgan string >=1 belgi bo‘lishi kerak"
	wantTooLong200       = "Juda katta: kutilgan string <=200 belgi bo‘lishi kerak"
)

// detail is one entry of a refusal's details, as golden.ValidationCase
// holds them.
type detail = struct {
	Path    string `json:"path"`
	Message string `json:"message"`
}

// refused is a VALIDATION_ERROR vector with these details.
func refused(details ...detail) golden.ValidationCase {
	return golden.ValidationCase{Status: 400, Code: "VALIDATION_ERROR", Error: details[0].Message, Details: details}
}

// restated are the recorded vectors whose answer the owner's decisions
// changed: section → vector name → the answer now.
var restated = map[string]map[string]golden.ValidationCase{
	"register": {
		"an empty body":              refused(detail{"email", wantMissingString}, detail{"password", wantMissingString}, detail{"acceptedLegalVersion", wantConsentMissing}, detail{"guardianConsent", wantGuardianRegister}),
		"an empty object":            refused(detail{"email", wantMissingString}, detail{"password", wantMissingString}, detail{"acceptedLegalVersion", wantConsentMissing}, detail{"guardianConsent", wantGuardianRegister}),
		"a password of 7 characters": refused(detail{"password", wantNewPassword}),
		"a password of 8 characters": refused(detail{"password", wantNewPassword}), // eight letters, no digit
		"a password of 4 characters outside the basic plane (8 units)": refused(detail{"password", wantNewPassword}),
		"a password of 200 characters":                                 refused(detail{"password", wantNewPassword}),
		"a password of 201 characters":                                 refused(detail{"password", wantNewPassword}, detail{"password", wantTooLong200}),
		"an empty password":                                            refused(detail{"password", wantNewPassword}),
		"no age confirmation":                                          refused(detail{"guardianConsent", wantGuardianRegister}),
		"neither consent field":                                        refused(detail{"acceptedLegalVersion", wantConsentMissing}, detail{"guardianConsent", wantGuardianRegister}),
		"age not confirmed":                                            refused(detail{"guardianConsent", wantGuardianRegister}),
		"ageConfirmed is false":                                        refused(detail{"guardianConsent", wantGuardianRegister}),
		"an old version and age not confirmed":                         refused(detail{"acceptedLegalVersion", wantConsentOutdated}, detail{"guardianConsent", wantGuardianRegister}),
		"everything wrong": refused(detail{"email", "Email noto‘g‘ri"}, detail{"password", wantNewPassword}, detail{"name", wantTooShort1},
			detail{"deviceName", wantTooShort1}, detail{"acceptedLegalVersion", wantConsentOutdated}, detail{"guardianConsent", wantGuardianRegister}),
	},
	"reset": {
		"a password of 7 characters":                                   refused(detail{"password", wantNewPassword}),
		"a password of 8 characters":                                   refused(detail{"password", wantNewPassword}),
		"a password of 4 characters outside the basic plane (8 units)": refused(detail{"password", wantNewPassword}),
		"a password of 200 characters":                                 refused(detail{"password", wantNewPassword}),
		"a password of 201 characters":                                 refused(detail{"password", wantNewPassword}, detail{"password", wantTooLong200}),
		"an empty password":                                            refused(detail{"password", wantNewPassword}),
		"a password of 8 spaces (not trimmed)":                         refused(detail{"password", wantNewPassword}),
		"both wrong":                                                   refused(detail{"token", wantTooShort1}, detail{"password", wantNewPassword}),
	},
	"consent": {
		"an empty body":                        refused(detail{"acceptedLegalVersion", wantReconsentMissing}, detail{"guardianConsent", wantGuardianReconsent}),
		"an empty object":                      refused(detail{"acceptedLegalVersion", wantReconsentMissing}, detail{"guardianConsent", wantGuardianReconsent}),
		"no age confirmation":                  refused(detail{"guardianConsent", wantGuardianReconsent}),
		"age not confirmed":                    refused(detail{"guardianConsent", wantGuardianReconsent}),
		"an old version and age not confirmed": refused(detail{"acceptedLegalVersion", wantConsentOutdated}, detail{"guardianConsent", wantGuardianReconsent}),
	},
}

// withOwnerDecisions returns the recorded vectors of a section with the
// restated ones replaced (body and name kept). Every restated name must be
// found, so that a renamed vector cannot drop its restatement unnoticed.
func withOwnerDecisions(t *testing.T, section string, cases []golden.ValidationCase) []golden.ValidationCase {
	t.Helper()
	now := restated[section]
	found := map[string]bool{}
	out := make([]golden.ValidationCase, len(cases))
	for i, c := range cases {
		out[i] = c
		if r, ok := now[c.Name]; ok {
			found[c.Name] = true
			r.Name, r.Body = c.Name, c.Body
			out[i] = r
		}
	}
	for name := range now {
		if !found[name] {
			t.Errorf("%s: no recorded vector %q to restate", section, name)
		}
	}
	return out
}

// accepted is an accepted vector: its body and the canonical body it becomes.
func accepted(name, body, value string) golden.ValidationCase {
	return golden.ValidationCase{Name: name, Body: body, OK: true, Value: json.RawMessage(value)}
}

func no(name, body string, details ...detail) golden.ValidationCase {
	c := refused(details...)
	c.Name, c.Body = name, body
	return c
}

// registerWith is a registration body with the given members after email,
// password and the accepted version.
func registerWith(members string) string {
	body := `{"email":"aziza@example.uz","password":"parol1234","acceptedLegalVersion":"` + legal.Version + `"`
	if members != "" {
		body += "," + members
	}
	return body + "}"
}

// ownerClock is 20:30 UTC on 2026-12-03: already 01:30 on 2026-12-04 in
// Tashkent (UTC+5), whose calendar day decides "not after today".
var ownerClock = time.Date(2026, 12, 3, 20, 30, 0, 0, time.UTC)

func TestTheOwnersRulesForRegistration(t *testing.T) {
	t.Parallel()
	v := `"acceptedLegalVersion":"` + legal.Version + `"`
	base := `"email":"aziza@example.uz","password":"parol1234",` + v
	cases := []golden.ValidationCase{
		// The consent: guardianConsent (the new box) or ageConfirmed (installed apps).
		accepted("the new consent box alone", registerWith(`"guardianConsent":true`), `{`+base+`,"guardianConsent":true}`),
		accepted("an installed app's age confirmation alone", registerWith(`"ageConfirmed":true`), `{`+base+`,"ageConfirmed":true}`),
		accepted("both", registerWith(`"ageConfirmed":true,"guardianConsent":true`), `{`+base+`,"ageConfirmed":true,"guardianConsent":true}`),
		accepted("not 18 or older, with the guardian's consent", registerWith(`"ageConfirmed":false,"guardianConsent":true`), `{`+base+`,"guardianConsent":true}`),
		no("guardianConsent false", registerWith(`"guardianConsent":false`), detail{"guardianConsent", wantGuardianRegister}),
		no("guardianConsent false beside ageConfirmed true: when sent it must be true", registerWith(`"ageConfirmed":true,"guardianConsent":false`), detail{"guardianConsent", wantGuardianRegister}),
		no("guardianConsent null", registerWith(`"guardianConsent":null`), detail{"guardianConsent", wantGuardianRegister}),
		no(`guardianConsent "true"`, registerWith(`"guardianConsent":"true"`), detail{"guardianConsent", wantGuardianRegister}),
		no("guardianConsent 1", registerWith(`"guardianConsent":1`), detail{"guardianConsent", wantGuardianRegister}),
		no("both false", registerWith(`"ageConfirmed":false,"guardianConsent":false`), detail{"guardianConsent", wantGuardianRegister}),
		no("ageConfirmed of the wrong type beside the new box", registerWith(`"ageConfirmed":"yes","guardianConsent":true`), detail{"ageConfirmed", wantConsentMissing}),

		// The birth date: optional; a real date from 1900-01-01 to today in Tashkent.
		accepted("a birth date", registerWith(`"guardianConsent":true,"birthDate":"1995-07-14"`), `{`+base+`,"guardianConsent":true,"birthDate":"1995-07-14"}`),
		// 13 or older (owner decision, 2026-12-03): the clock is 4 December in Tashkent.
		accepted("13 today in Tashkent (still 12 by the UTC day)", registerWith(`"guardianConsent":true,"birthDate":"2013-12-04"`), `{`+base+`,"guardianConsent":true,"birthDate":"2013-12-04"}`),
		no("13 tomorrow", registerWith(`"guardianConsent":true,"birthDate":"2013-12-05"`), detail{"birthDate", wantTooYoung}),
		no("a child of 11", registerWith(`"guardianConsent":true,"birthDate":"2015-03-01"`), detail{"birthDate", wantTooYoung}),
		accepted("29 February of a leap year", registerWith(`"guardianConsent":true,"birthDate":"2000-02-29"`), `{`+base+`,"guardianConsent":true,"birthDate":"2000-02-29"}`),
		accepted("1900-01-01, the earliest", registerWith(`"guardianConsent":true,"birthDate":"1900-01-01"`), `{`+base+`,"guardianConsent":true,"birthDate":"1900-01-01"}`),
		no("today in Tashkent: a real date, too young", registerWith(`"guardianConsent":true,"birthDate":"2026-12-04"`), detail{"birthDate", wantTooYoung}),
		no("tomorrow in Tashkent: not a birth date at all", registerWith(`"guardianConsent":true,"birthDate":"2026-12-05"`), detail{"birthDate", wantBirthDate}),
		accepted("a birth date with an installed app's consent", registerWith(`"ageConfirmed":true,"birthDate":"1990-01-31"`), `{`+base+`,"ageConfirmed":true,"birthDate":"1990-01-31"}`),
	}
	for _, d := range []struct{ name, value string }{
		{"tomorrow in Tashkent", `"2026-12-05"`},
		{"the day before 1900-01-01", `"1899-12-31"`},
		{"29 February of a common year", `"2001-02-29"`},
		{"month 13", `"2000-13-01"`},
		{"month 0", `"2000-00-10"`},
		{"day 32", `"2000-01-32"`},
		{"day 0", `"2000-01-00"`},
		{"one-digit month and day", `"2000-1-5"`},
		{"a five-digit year", `"20000-01-01"`},
		{"slashes", `"2000/01/01"`},
		{"day first", `"31-01-2000"`},
		{"a date and time", `"2000-01-01T00:00:00Z"`},
		{"a space before", `" 2000-01-01"`},
		{"a space after", `"2000-01-01 "`},
		{"empty", `""`},
		{"Arabic-Indic digits", `"٢٠٠٠-٠١-٠١"`},
		{"null", `null`},
		{"a number", `20000101`},
		{"true", `true`},
		{"an array", `["2000-01-01"]`},
		{"an object", `{"y":2000}`},
	} {
		cases = append(cases, no("birthDate: "+d.name, registerWith(`"guardianConsent":true,"birthDate":`+d.value), detail{"birthDate", wantBirthDate}))
	}
	cases = append(cases,
		no("everything wrong, with the birth date and the consent box",
			`{"email":"nope","password":"short","name":"","deviceName":" ","birthDate":"2000-02-30","acceptedLegalVersion":"old","guardianConsent":false}`,
			detail{"email", "Email noto‘g‘ri"}, detail{"password", wantNewPassword}, detail{"name", wantTooShort1}, detail{"deviceName", wantTooShort1},
			detail{"birthDate", wantBirthDate}, detail{"acceptedLegalVersion", wantConsentOutdated}, detail{"guardianConsent", wantGuardianRegister}),

		// The password: 8 characters, a letter and a digit.
		accepted("a password of letters and digits", registerWith(`"guardianConsent":true`), `{`+base+`,"guardianConsent":true}`),
		accepted("a Cyrillic password with a digit", strings.Replace(registerWith(`"guardianConsent":true`), "parol1234", "парол1234", 1),
			`{"email":"aziza@example.uz","password":"парол1234",`+v+`,"guardianConsent":true}`),
		accepted("eight characters: seven letters and a digit", strings.Replace(registerWith(`"guardianConsent":true`), "parol1234", "parolim1", 1),
			`{"email":"aziza@example.uz","password":"parolim1",`+v+`,"guardianConsent":true}`),
		no("letters only", strings.Replace(registerWith(`"guardianConsent":true`), "parol1234", "parolimbor", 1), detail{"password", wantNewPassword}),
		no("digits only", strings.Replace(registerWith(`"guardianConsent":true`), "parol1234", "12345678", 1), detail{"password", wantNewPassword}),
		no("seven characters with a letter and a digit", strings.Replace(registerWith(`"guardianConsent":true`), "parol1234", "parol12", 1), detail{"password", wantNewPassword}),
	)
	judge(t, []goldenSection{{name: "register", rule: httpapi.RegisterBodyAt(ownerClock), cases: cases, exact: true}})
}

func TestTheOwnersRulesForTheRenewedConsent(t *testing.T) {
	t.Parallel()
	v := `"acceptedLegalVersion":"` + legal.Version + `"`
	judge(t, []goldenSection{{name: "consent", rule: httpapi.LegalConsentBody, exact: true, cases: []golden.ValidationCase{
		accepted("the new consent box", `{`+v+`,"guardianConsent":true}`, `{`+v+`,"guardianConsent":true}`),
		accepted("an installed app's age confirmation", `{`+v+`,"ageConfirmed":true}`, `{`+v+`,"ageConfirmed":true}`),
		accepted("not 18 or older, with the guardian's consent", `{`+v+`,"ageConfirmed":false,"guardianConsent":true}`, `{`+v+`,"guardianConsent":true}`),
		accepted("a birth date is not part of the consent: dropped", `{`+v+`,"guardianConsent":true,"birthDate":"2000-01-01"}`, `{`+v+`,"guardianConsent":true}`),
		no("guardianConsent false", `{`+v+`,"guardianConsent":false}`, detail{"guardianConsent", wantGuardianReconsent}),
		no("guardianConsent false beside ageConfirmed true", `{`+v+`,"ageConfirmed":true,"guardianConsent":false}`, detail{"guardianConsent", wantGuardianReconsent}),
		no("guardianConsent a string", `{`+v+`,"guardianConsent":"true"}`, detail{"guardianConsent", wantGuardianReconsent}),
		no("ageConfirmed false alone", `{`+v+`,"ageConfirmed":false}`, detail{"guardianConsent", wantGuardianReconsent}),
		no("an older version with the new box", `{"acceptedLegalVersion":"2026-10-17.2-draft","guardianConsent":true}`, detail{"acceptedLegalVersion", wantConsentOutdated}),
	}}})
}

func TestTheOwnersRulesForTheProfile(t *testing.T) {
	t.Parallel()
	cases := []golden.ValidationCase{
		accepted("a birth date", `{"birthDate":"1995-07-14"}`, `{"birthDate":"1995-07-14"}`),
		accepted("null clears the birth date", `{"birthDate":null}`, `{"birthDate":null}`),
		accepted("13 today in Tashkent", `{"birthDate":"2013-12-04"}`, `{"birthDate":"2013-12-04"}`),
		no("13 tomorrow", `{"birthDate":"2013-12-05"}`, detail{"birthDate", wantTooYoung}),
		no("today in Tashkent: too young", `{"birthDate":"2026-12-04"}`, detail{"birthDate", wantTooYoung}),
		accepted("with the name and a section", `{"name":"Aziza","birthDate":"2000-02-29","profile":{"height":170}}`, `{"name":"Aziza","birthDate":"2000-02-29","profile":{"height":170}}`),
		accepted("absent: untouched", `{"name":"Aziza"}`, `{"name":"Aziza"}`),
		no("tomorrow in Tashkent", `{"birthDate":"2026-12-05"}`, detail{"birthDate", wantBirthDate}),
		no("before 1900", `{"birthDate":"1899-12-31"}`, detail{"birthDate", wantBirthDate}),
		no("not a calendar date", `{"birthDate":"2023-02-29"}`, detail{"birthDate", wantBirthDate}),
		no("not YYYY-MM-DD", `{"birthDate":"14.07.1995"}`, detail{"birthDate", wantBirthDate}),
		no("empty", `{"birthDate":""}`, detail{"birthDate", wantBirthDate}),
		no("a number", `{"birthDate":1995}`, detail{"birthDate", wantBirthDate}),
		no("in the profile section it is not a member: dropped, and the date is checked where it belongs", `{"birthDate":"x","profile":{"birthDate":"1995-07-14"}}`, detail{"birthDate", wantBirthDate}),
		no("after the name, before the sections", `{"name":"","birthDate":"x","profile":{"height":1}}`,
			detail{"name", wantTooShort1}, detail{"birthDate", wantBirthDate}, detail{"profile.height", "Juda kichik: kutilgan number >=50"}),
	}
	judge(t, []goldenSection{{name: "profile", rule: httpapi.ProfilePatchBodyAt(ownerClock), cases: cases, exact: true}})
}

func TestTheOwnersRuleForTheResetPassword(t *testing.T) {
	t.Parallel()
	token := `"token":"ttttttttttttttttttttttttttttttttttttttttttt"`
	judge(t, []goldenSection{{name: "reset", rule: httpapi.PasswordResetBody, exact: true, cases: []golden.ValidationCase{
		accepted("letters and a digit", `{`+token+`,"password":"yangi-parol-5"}`, `{`+token+`,"password":"yangi-parol-5"}`),
		accepted("a Cyrillic letter and digits", `{`+token+`,"password":"ш1234567"}`, `{`+token+`,"password":"ш1234567"}`),
		no("letters only", `{`+token+`,"password":"yangiparol"}`, detail{"password", wantNewPassword}),
		no("digits only", `{`+token+`,"password":"20261203"}`, detail{"password", wantNewPassword}),
		no("seven characters", `{`+token+`,"password":"parol12"}`, detail{"password", wantNewPassword}),
	}}})
}

// The minimum age, 13, by the calendar (owner decision, 2026-12-03): a
// person is 13 on the day of the month and day they were born, 13 years on;
// someone born on 29 February is 13 on 1 March in a year without one.
// Worked out by hand.
func TestOldEnough(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		birth, today string
		want         bool
	}{
		{"2013-12-04", "2026-12-04", true},
		{"2013-12-05", "2026-12-04", false},
		{"2013-12-03", "2026-12-04", true},
		{"2014-01-01", "2026-12-31", false},
		{"2013-12-31", "2026-12-31", true},
		{"2013-01-01", "2026-01-01", true},
		{"2014-01-01", "2026-01-01", false},
		{"1900-01-01", "2026-12-04", true},
		{"2015-02-28", "2028-02-28", true},
		{"2015-03-01", "2028-02-29", false}, // 12 until 1 March
		{"2015-02-28", "2028-02-29", true},
		{"2016-02-29", "2029-02-28", false}, // born on 29 February: 13 on 1 March
		{"2016-02-29", "2029-03-01", true},
		{"2016-02-29", "2032-02-28", true}, // 15 by then
	} {
		if got := httpapi.OldEnough(c.birth, c.today); got != c.want {
			t.Errorf("OldEnough(%s, %s) = %v, want %v", c.birth, c.today, got, c.want)
		}
	}
}
