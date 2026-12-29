package httpapi_test

import (
	"strings"
	"testing"

	"lookly/internal/apierr"
	"lookly/internal/httpapi"
	"lookly/internal/legal"
)

// The bodies of the e-mail code operations and the password change (B9,
// docs/plan/B9-email.md).

const (
	msgEmail        = "Email noto‘g‘ri"
	msgPasswordRule = "Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin."
	msgWrongNow     = "Hozirgi parol noto‘g‘ri."
)

func TestTheEmailCodeBodiesKeepOnlyTheirMembers(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		rule httpapi.BodyRule
		in   string
		want string
	}{
		{httpapi.RegisterCodeBody, `{"email":"Ali@Test.Local","extra":1}`, `{"email":"Ali@Test.Local"}`},
		{httpapi.PasswordCodeBody, `{"email":"ali@test.local","code":"123456"}`, `{"email":"ali@test.local"}`},
		{httpapi.PasswordResetCodeBody, `{"email":"ali@test.local","code":"012345","password":"yangi-parol-1","token":"x"}`,
			`{"email":"ali@test.local","code":"012345","password":"yangi-parol-1"}`},
		{httpapi.PasswordChangeBody, `{"currentPassword":"x","newPassword":"yangi-parol-1","password":"y"}`,
			`{"currentPassword":"x","newPassword":"yangi-parol-1"}`},
		// The present password is checked as at sign-in: no rule but its length.
		{httpapi.PasswordChangeBody, `{"currentPassword":"` + strings.Repeat("я", 200) + `","newPassword":"yangi-parol-1"}`,
			`{"currentPassword":"` + strings.Repeat("я", 200) + `","newPassword":"yangi-parol-1"}`},
		// Sign-in and linking by e-mail (AU).
		{httpapi.EmailCodeBody, `{"email":"Ali@Test.Local","code":"123456"}`, `{"email":"Ali@Test.Local"}`},
		{httpapi.EmailVerifyBody, `{"email":"ali@test.local","code":"012345","password":"x","phone":"+998901234567"}`, `{"email":"ali@test.local","code":"012345"}`},
		{httpapi.EmailVerifyBody, `{"email":"ali@test.local","code":"012345","deviceName":" Pixel 8 ","language":"ru"}`,
			`{"email":"ali@test.local","code":"012345","deviceName":"Pixel 8","language":"ru"}`},
		{httpapi.EmailLinkVerifyBody, `{"email":"ali@test.local","code":"999999","deviceName":"x","language":"ru"}`, `{"email":"ali@test.local","code":"999999"}`},
	} {
		got, err := c.rule([]byte(c.in))
		if err != nil || string(got) != c.want {
			t.Errorf("%s: got %s, %v; want %s", c.in, got, err, c.want)
		}
	}
}

func TestTheEmailCodeBodiesRefuseWhatIsNotValid(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		rule httpapi.BodyRule
		in   string
		path []string
		msgs []string
	}{
		// A missing or mistyped address gets the validator's own message, as
		// the reset link's request does.
		{httpapi.RegisterCodeBody, `{}`, []string{"email"}, []string{"Noto‘g‘ri kirish: kutilgan string, qabul qilingan undefined"}},
		{httpapi.RegisterCodeBody, `{"email":"not-an-address"}`, []string{"email"}, []string{msgEmail}},
		{httpapi.PasswordCodeBody, `{"email":42}`, []string{"email"}, []string{"Noto‘g‘ri kirish: kutilgan string, qabul qilingan raqam"}},
		{httpapi.PasswordResetCodeBody, `{"email":"ali@test.local","code":"12345","password":"yangi-parol-1"}`, []string{"code"}, []string{msgCode}},
		{httpapi.PasswordResetCodeBody, `{"email":"ali@test.local","code":"12345a","password":"parol"}`, []string{"code", "password"}, []string{msgCode, msgPasswordRule}},
		{httpapi.PasswordResetCodeBody, `{}`, []string{"email", "code", "password"}, []string{"Noto‘g‘ri kirish: kutilgan string, qabul qilingan undefined", msgCode, "Noto‘g‘ri kirish: kutilgan string, qabul qilingan undefined"}},
		{httpapi.PasswordChangeBody, `{"currentPassword":"","newPassword":"yangi-parol-1"}`, []string{"currentPassword"}, []string{msgWrongNow}},
		{httpapi.PasswordChangeBody, `{"currentPassword":"eski","newPassword":"faqatharflar"}`, []string{"newPassword"}, []string{msgPasswordRule}},
		{httpapi.PasswordChangeBody, `{"currentPassword":"` + strings.Repeat("a", 201) + `","newPassword":"12345678"}`,
			[]string{"currentPassword", "newPassword"}, []string{"Juda katta: kutilgan string <=200 belgi bo‘lishi kerak", msgPasswordRule}},
		{httpapi.EmailCodeBody, `{}`, []string{"email"}, []string{"Noto‘g‘ri kirish: kutilgan string, qabul qilingan undefined"}},
		{httpapi.EmailCodeBody, `{"email":"+998901234567"}`, []string{"email"}, []string{msgEmail}},
		{httpapi.EmailVerifyBody, `{"email":"ali@test.local","code":"12345"}`, []string{"code"}, []string{msgCode}},
		{httpapi.EmailVerifyBody, `{"email":"ali@test.local","code":"١٢٣٤٥٦"}`, []string{"code"}, []string{msgCode}},
		{httpapi.EmailVerifyBody, `{"email":"ali@test.local","code":123456}`, []string{"code"}, []string{msgCode}},
		{httpapi.EmailVerifyBody, `{"email":"x","code":"1"}`, []string{"email", "code"}, []string{msgEmail, msgCode}},
		{httpapi.EmailLinkVerifyBody, `{"email":"x","code":"1234567"}`, []string{"email", "code"}, []string{msgEmail, msgCode}},
	} {
		_, err := c.rule([]byte(c.in))
		if err == nil || err.Code != apierr.ValidationError || err.Message.String() != c.msgs[0] || len(err.Details) != len(c.path) {
			t.Errorf("%s: %+v", c.in, err)
			continue
		}
		for i, d := range err.Details {
			if d.Path != c.path[i] || d.Message.String() != c.msgs[i] {
				t.Errorf("%s: detail %d %+v", c.in, i, d)
			}
		}
	}
}

// Registration takes the e-mail code when it is sent, and judges its form
// whatever the switch says; whether it is needed is the service's rule.
func TestRegistrationTakesAnEmailCode(t *testing.T) {
	t.Parallel()
	body := func(extra string) string {
		return `{"email":"ali@test.local","password":"parol-1234","birthDate":"1990-05-17","acceptedLegalVersion":"` + legal.Version + `","ageConfirmed":true` + extra + `}`
	}
	got, err := httpapi.RegisterBody([]byte(body(`,"emailCode":"012345"`)))
	if err != nil || !strings.HasSuffix(string(got), `"emailCode":"012345"}`) {
		t.Errorf("with a code: %s, %v", got, err)
	}
	if got, err := httpapi.RegisterBody([]byte(body(""))); err != nil || strings.Contains(string(got), "emailCode") {
		t.Errorf("without a code: %s, %v", got, err)
	}
	for _, code := range []string{`"12345"`, `"1234567"`, `"abcdef"`, `123456`, `null`} {
		_, err := httpapi.RegisterBody([]byte(body(`,"emailCode":` + code)))
		if err == nil || err.Code != apierr.ValidationError || len(err.Details) != 1 || err.Details[0].Path != "emailCode" || err.Details[0].Message.String() != msgCode {
			t.Errorf("emailCode %s: %+v", code, err)
		}
	}
}

// The feature switches' body: the five switches are required, the e-mail
// code's may be left out (an admin page released before it).
func TestTheFeatureSwitchesBodyTakesTheEmailCodeSwitchWhenSent(t *testing.T) {
	t.Parallel()
	five := `"stylist":true,"colorProfile":true,"visionAi":false,"outfitAi":true,"smsSignIn":false`
	for in, want := range map[string]string{
		`{` + five + `}`: `{"colorProfile":true,"outfitAi":true,"smsSignIn":false,"stylist":true,"visionAi":false}`,
		`{` + five + `,"emailVerification":true}`:  `{"colorProfile":true,"emailVerification":true,"outfitAi":true,"smsSignIn":false,"stylist":true,"visionAi":false}`,
		`{` + five + `,"emailVerification":false}`: `{"colorProfile":true,"emailVerification":false,"outfitAi":true,"smsSignIn":false,"stylist":true,"visionAi":false}`,
		// The buying advisor's (BA2) likewise.
		`{` + five + `,"buyingAdvisor":true}`: `{"buyingAdvisor":true,"colorProfile":true,"outfitAi":true,"smsSignIn":false,"stylist":true,"visionAi":false}`,
	} {
		got, err := httpapi.AdminFeatureSettingsBody([]byte(in))
		if err != nil || string(got) != want {
			t.Errorf("%s: %s, %v", in, got, err)
		}
	}
	for _, in := range []string{`{` + five + `,"emailVerification":"yes"}`, `{` + five + `,"emailVerification":null}`} {
		_, err := httpapi.AdminFeatureSettingsBody([]byte(in))
		if err == nil || err.Code != apierr.ValidationError || len(err.Details) != 1 || err.Details[0].Path != "emailVerification" {
			t.Errorf("%s: %+v", in, err)
		}
	}
	if _, err := httpapi.AdminFeatureSettingsBody([]byte(`{` + five + `,"buyingAdvisor":1}`)); err == nil || len(err.Details) != 1 || err.Details[0].Path != "buyingAdvisor" {
		t.Errorf("buyingAdvisor 1: %+v", err)
	}
}
