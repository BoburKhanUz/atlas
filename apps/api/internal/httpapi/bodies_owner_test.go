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
// and a digit besides its 8 characters (decided 2026-11-28). Since 2026-12-28
// (A1, ADR 0024) Lookly is for adults: a registration needs the birth date of
// someone 18 or older, which the profile cannot clear; the box is
// ageConfirmed, with guardianConsent still taken from the apps released in
// between; and the two AI consents are optional booleans of their own.
// The recorded vectors stay as they were recorded; the ones these decisions
// change are restated here, each by name, and the new rules have vectors of
// their own. Expected texts are written out, not taken from the code.
const (
	wantNewPassword      = "Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin."
	wantAdultRegister    = "Ro‘yxatdan o‘tish uchun Foydalanish shartlari va Maxfiylik siyosatiga rozilik bering hamda 18 yoshga to‘lganingizni tasdiqlang."
	wantAdultReconsent   = "Davom etish uchun Foydalanish shartlari va Maxfiylik siyosatiga rozilik bering hamda 18 yoshga to‘lganingizni tasdiqlang."
	wantBirthDateMissing = "Tug‘ilgan sanangizni kiriting."
	wantNotBoolean       = "Noto‘g‘ri kirish: kutilgan boolean, qabul qilingan "
	wantBirthDate        = "Tug‘ilgan sana noto‘g‘ri."
	wantTooYoung         = "Lookly’dan 18 yoshdan boshlab foydalanish mumkin."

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
		"an empty body":              refused(detail{"email", wantMissingString}, detail{"password", wantMissingString}, detail{"birthDate", wantBirthDateMissing}, detail{"acceptedLegalVersion", wantConsentMissing}, detail{"ageConfirmed", wantAdultRegister}),
		"an empty object":            refused(detail{"email", wantMissingString}, detail{"password", wantMissingString}, detail{"birthDate", wantBirthDateMissing}, detail{"acceptedLegalVersion", wantConsentMissing}, detail{"ageConfirmed", wantAdultRegister}),
		"a password of 7 characters": refused(detail{"password", wantNewPassword}),
		"a password of 8 characters": refused(detail{"password", wantNewPassword}), // eight letters, no digit
		"a password of 4 characters outside the basic plane (8 units)": refused(detail{"password", wantNewPassword}),
		"a password of 200 characters":                                 refused(detail{"password", wantNewPassword}),
		"a password of 201 characters":                                 refused(detail{"password", wantNewPassword}, detail{"password", wantTooLong200}),
		"an empty password":                                            refused(detail{"password", wantNewPassword}),
		"no age confirmation":                                          refused(detail{"ageConfirmed", wantAdultRegister}),
		"neither consent field":                                        refused(detail{"acceptedLegalVersion", wantConsentMissing}, detail{"ageConfirmed", wantAdultRegister}),
		"age not confirmed":                                            refused(detail{"ageConfirmed", wantAdultRegister}),
		"ageConfirmed is false":                                        refused(detail{"ageConfirmed", wantAdultRegister}),
		"an old version and age not confirmed":                         refused(detail{"acceptedLegalVersion", wantConsentOutdated}, detail{"ageConfirmed", wantAdultRegister}),
		"everything wrong": refused(detail{"email", "Email noto‘g‘ri"}, detail{"password", wantNewPassword}, detail{"name", wantTooShort1},
			detail{"deviceName", wantTooShort1}, detail{"acceptedLegalVersion", wantConsentOutdated}, detail{"ageConfirmed", wantAdultRegister}),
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
		"an empty body":                        refused(detail{"acceptedLegalVersion", wantReconsentMissing}, detail{"ageConfirmed", wantAdultReconsent}),
		"an empty object":                      refused(detail{"acceptedLegalVersion", wantReconsentMissing}, detail{"ageConfirmed", wantAdultReconsent}),
		"no age confirmation":                  refused(detail{"ageConfirmed", wantAdultReconsent}),
		"age not confirmed":                    refused(detail{"ageConfirmed", wantAdultReconsent}),
		"an old version and age not confirmed": refused(detail{"acceptedLegalVersion", wantConsentOutdated}, detail{"ageConfirmed", wantAdultReconsent}),
	},
}

// adultBirthDate is the birth date the recorded registrations are given now
// that every one needs it: they were recorded before it was a member.
const adultBirthDate = "1990-05-17"

// withBirthDate gives a recorded registration the birth date: in its body,
// unless that is empty or no object, and in the value of an accepted one.
func withBirthDate(t *testing.T, c golden.ValidationCase) golden.ValidationCase {
	t.Helper()
	member := `{"birthDate":"` + adultBirthDate + `",`
	if rest, ok := strings.CutPrefix(c.Body, `{"`); ok {
		c.Body = member + `"` + rest
	}
	if c.OK {
		rest, ok := strings.CutPrefix(strings.TrimSpace(string(c.Value)), "{")
		if !ok {
			t.Fatalf("%s: the recorded value is no object: %s", c.Name, c.Value)
		}
		c.Value = json.RawMessage(member + rest)
	}
	return c
}

// withOwnerDecisions returns the recorded vectors of a section with the
// restated ones replaced (body and name kept), and a registration's given a
// birth date. Every restated name must be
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
		if section == "register" {
			out[i] = withBirthDate(t, out[i])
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
// password and the accepted version, and an adult's birth date unless the
// members hold one.
func registerWith(members string) string {
	body := `{"email":"aziza@example.uz","password":"parol1234","acceptedLegalVersion":"` + legal.Version + `"`
	if !strings.Contains(members, `"birthDate"`) {
		body += `,"birthDate":"` + adultBirthDate + `"`
	}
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
	born := `"birthDate":"` + adultBirthDate + `"`
	who := `"email":"aziza@example.uz","password":"parol1234",` + v
	base := who + `,` + born
	cases := []golden.ValidationCase{
		// The consent: ageConfirmed, or guardianConsent from the apps
		// released from 2026-12-03 to 2026-12-28.
		accepted("the consent box", registerWith(`"ageConfirmed":true`), `{`+base+`,"ageConfirmed":true}`),
		accepted("the earlier box alone", registerWith(`"guardianConsent":true`), `{`+base+`,"guardianConsent":true}`),
		accepted("both", registerWith(`"ageConfirmed":true,"guardianConsent":true`), `{`+base+`,"ageConfirmed":true,"guardianConsent":true}`),
		no("guardianConsent false", registerWith(`"guardianConsent":false`), detail{"guardianConsent", wantAdultRegister}),
		no("guardianConsent false beside ageConfirmed true: when sent it must be true", registerWith(`"ageConfirmed":true,"guardianConsent":false`), detail{"guardianConsent", wantAdultRegister}),
		no("guardianConsent null", registerWith(`"guardianConsent":null`), detail{"guardianConsent", wantAdultRegister}),
		no(`guardianConsent "true"`, registerWith(`"guardianConsent":"true"`), detail{"guardianConsent", wantAdultRegister}),
		no("guardianConsent 1", registerWith(`"guardianConsent":1`), detail{"guardianConsent", wantAdultRegister}),
		no("both false", registerWith(`"ageConfirmed":false,"guardianConsent":false`), detail{"guardianConsent", wantAdultRegister}),
		no("no box", registerWith(""), detail{"ageConfirmed", wantAdultRegister}),
		no("ageConfirmed of the wrong type beside the earlier box", registerWith(`"ageConfirmed":"yes","guardianConsent":true`), detail{"ageConfirmed", wantConsentMissing}),

		// The birth date: required; a real date from 1900-01-01 to today in
		// Tashkent, of someone 18 or older. The clock is 4 December there.
		no("no birth date", `{`+who+`,"ageConfirmed":true}`, detail{"birthDate", wantBirthDateMissing}),
		accepted("18 today in Tashkent (still 17 by the UTC day)", registerWith(`"ageConfirmed":true,"birthDate":"2008-12-04"`), `{`+who+`,"ageConfirmed":true,"birthDate":"2008-12-04"}`),
		no("18 tomorrow", registerWith(`"ageConfirmed":true,"birthDate":"2008-12-05"`), detail{"birthDate", wantTooYoung}),
		no("a guardian's agreement opens nothing for a minor", registerWith(`"guardianConsent":true,"birthDate":"2010-03-01"`), detail{"birthDate", wantTooYoung}),
		accepted("29 February of a leap year", registerWith(`"ageConfirmed":true,"birthDate":"2000-02-29"`), `{`+who+`,"ageConfirmed":true,"birthDate":"2000-02-29"}`),
		accepted("1900-01-01, the earliest", registerWith(`"ageConfirmed":true,"birthDate":"1900-01-01"`), `{`+who+`,"ageConfirmed":true,"birthDate":"1900-01-01"}`),
		no("today in Tashkent: a real date, too young", registerWith(`"ageConfirmed":true,"birthDate":"2026-12-04"`), detail{"birthDate", wantTooYoung}),
		no("tomorrow in Tashkent: not a birth date at all", registerWith(`"ageConfirmed":true,"birthDate":"2026-12-05"`), detail{"birthDate", wantBirthDate}),

		// The AI consents: each on its own, never required.
		accepted("one AI consent", registerWith(`"ageConfirmed":true,"aiProcessingConsent":true`), `{`+base+`,"ageConfirmed":true,"aiProcessingConsent":true}`),
		accepted("the other", registerWith(`"ageConfirmed":true,"crossBorderConsent":true,"aiProcessingConsent":false`), `{`+base+`,"ageConfirmed":true,"crossBorderConsent":true}`),
		accepted("both AI consents", registerWith(`"ageConfirmed":true,"aiProcessingConsent":true,"crossBorderConsent":true`), `{`+base+`,"ageConfirmed":true,"aiProcessingConsent":true,"crossBorderConsent":true}`),
		no("AI consents that are no booleans", registerWith(`"ageConfirmed":true,"aiProcessingConsent":"true","crossBorderConsent":null`),
			detail{"aiProcessingConsent", wantNotBoolean + "string"}, detail{"crossBorderConsent", wantNotBoolean + "null"}),
		no("an AI consent is not the box", registerWith(`"aiProcessingConsent":true,"crossBorderConsent":true`), detail{"ageConfirmed", wantAdultRegister}),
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
		cases = append(cases, no("birthDate: "+d.name, registerWith(`"ageConfirmed":true,"birthDate":`+d.value), detail{"birthDate", wantBirthDate}))
	}
	cases = append(cases,
		no("everything wrong, with the birth date and the consent box",
			`{"email":"nope","password":"short","name":"","deviceName":" ","birthDate":"2000-02-30","acceptedLegalVersion":"old","guardianConsent":false}`,
			detail{"email", "Email noto‘g‘ri"}, detail{"password", wantNewPassword}, detail{"name", wantTooShort1}, detail{"deviceName", wantTooShort1},
			detail{"birthDate", wantBirthDate}, detail{"acceptedLegalVersion", wantConsentOutdated}, detail{"guardianConsent", wantAdultRegister}),

		// The password: 8 characters, a letter and a digit.
		accepted("a password of letters and digits", registerWith(`"guardianConsent":true`), `{`+base+`,"guardianConsent":true}`),
		accepted("a Cyrillic password with a digit", strings.Replace(registerWith(`"guardianConsent":true`), "parol1234", "парол1234", 1),
			`{"email":"aziza@example.uz","password":"парол1234",`+v+`,`+born+`,"guardianConsent":true}`),
		accepted("eight characters: seven letters and a digit", strings.Replace(registerWith(`"guardianConsent":true`), "parol1234", "parolim1", 1),
			`{"email":"aziza@example.uz","password":"parolim1",`+v+`,`+born+`,"guardianConsent":true}`),
		no("letters only", strings.Replace(registerWith(`"guardianConsent":true`), "parol1234", "parolimbor", 1), detail{"password", wantNewPassword}),
		no("digits only", strings.Replace(registerWith(`"guardianConsent":true`), "parol1234", "12345678", 1), detail{"password", wantNewPassword}),
		no("seven characters with a letter and a digit", strings.Replace(registerWith(`"guardianConsent":true`), "parol1234", "parol12", 1), detail{"password", wantNewPassword}),
	)
	judge(t, []goldenSection{{name: "register", rule: httpapi.RegisterBodyAt(ownerClock), cases: cases, exact: true}})
}

func TestTheOwnersRulesForTheRenewedConsent(t *testing.T) {
	t.Parallel()
	v := `"acceptedLegalVersion":"` + legal.Version + `"`
	judge(t, []goldenSection{{name: "consent", rule: httpapi.LegalConsentBodyAt(ownerClock), exact: true, cases: []golden.ValidationCase{
		accepted("the consent box", `{`+v+`,"ageConfirmed":true}`, `{`+v+`,"ageConfirmed":true}`),
		accepted("the earlier box", `{`+v+`,"guardianConsent":true}`, `{`+v+`,"guardianConsent":true}`),
		accepted("with an adult's birth date", `{`+v+`,"ageConfirmed":true,"birthDate":"2008-12-04"}`, `{`+v+`,"ageConfirmed":true,"birthDate":"2008-12-04"}`),
		accepted("with the AI consents", `{`+v+`,"ageConfirmed":true,"aiProcessingConsent":true,"crossBorderConsent":true}`, `{`+v+`,"ageConfirmed":true,"aiProcessingConsent":true,"crossBorderConsent":true}`),
		no("a minor's birth date", `{`+v+`,"ageConfirmed":true,"birthDate":"2008-12-05"}`, detail{"birthDate", wantTooYoung}),
		no("no birth date at all: null", `{`+v+`,"ageConfirmed":true,"birthDate":null}`, detail{"birthDate", wantBirthDate}),
		no("AI consents that are no booleans", `{`+v+`,"ageConfirmed":true,"aiProcessingConsent":1,"crossBorderConsent":[]}`,
			detail{"aiProcessingConsent", wantNotBoolean + "raqam"}, detail{"crossBorderConsent", wantNotBoolean + "massiv"}),
		no("guardianConsent false", `{`+v+`,"guardianConsent":false}`, detail{"guardianConsent", wantAdultReconsent}),
		no("guardianConsent false beside ageConfirmed true", `{`+v+`,"ageConfirmed":true,"guardianConsent":false}`, detail{"guardianConsent", wantAdultReconsent}),
		no("guardianConsent a string", `{`+v+`,"guardianConsent":"true"}`, detail{"guardianConsent", wantAdultReconsent}),
		no("ageConfirmed false alone", `{`+v+`,"ageConfirmed":false}`, detail{"ageConfirmed", wantAdultReconsent}),
		no("an older version", `{"acceptedLegalVersion":"2026-10-17.2-draft","ageConfirmed":true}`, detail{"acceptedLegalVersion", wantConsentOutdated}),
	}}})
}

// PUT /api/v1/consents/{kind}: giving a consent names the current texts;
// withdrawing one needs nothing more, so nothing can stand in its way.
func TestTheConsentChangeBody(t *testing.T) {
	t.Parallel()
	v := `"acceptedLegalVersion":"` + legal.Version + `"`
	judge(t, []goldenSection{{name: "consent change", rule: httpapi.ConsentChangeBody, exact: true, cases: []golden.ValidationCase{
		accepted("given", `{"granted":true,`+v+`}`, `{"granted":true,`+v+`}`),
		accepted("withdrawn", `{"granted":false}`, `{"granted":false}`),
		accepted("withdrawn, whatever version it names", `{"granted":false,"acceptedLegalVersion":"old"}`, `{"granted":false}`),
		no("given to no texts", `{"granted":true}`, detail{"acceptedLegalVersion", wantReconsentMissing}),
		no("given to older texts", `{"granted":true,"acceptedLegalVersion":"2026-10-17.2-draft"}`, detail{"acceptedLegalVersion", wantConsentOutdated}),
		no("given to texts of the wrong type", `{"granted":true,"acceptedLegalVersion":1}`, detail{"acceptedLegalVersion", wantReconsentMissing}),
		no("neither", `{}`, detail{"granted", wantNotBoolean + "undefined"}),
		no("null", `{"granted":null}`, detail{"granted", wantNotBoolean + "null"}),
		no("a string", `{"granted":"true",`+v+`}`, detail{"granted", wantNotBoolean + "string"}),
	}}})
}

func TestTheOwnersRulesForTheProfile(t *testing.T) {
	t.Parallel()
	cases := []golden.ValidationCase{
		accepted("a birth date", `{"birthDate":"1995-07-14"}`, `{"birthDate":"1995-07-14"}`),
		no("null: it cannot be cleared", `{"birthDate":null}`, detail{"birthDate", wantBirthDate}),
		accepted("18 today in Tashkent", `{"birthDate":"2008-12-04"}`, `{"birthDate":"2008-12-04"}`),
		no("18 tomorrow", `{"birthDate":"2008-12-05"}`, detail{"birthDate", wantTooYoung}),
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
