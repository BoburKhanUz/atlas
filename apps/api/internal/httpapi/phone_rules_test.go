package httpapi_test

import (
	"testing"

	"lookly/internal/apierr"
	"lookly/internal/httpapi"
)

const (
	msgPhone = "Telefon raqami noto‘g‘ri. +998 bilan boshlanadigan O‘zbekiston raqamini kiriting."
	msgCode  = "Kod 6 ta raqamdan iborat bo‘lishi kerak."
)

// The phone bodies (B9) pass the number on normalised and keep only the
// known members.
func TestThePhoneBodiesNormaliseTheNumber(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		rule httpapi.BodyRule
		in   string
		want string
	}{
		{httpapi.PhoneCodeBody, `{"phone":"+998 (90) 123-45-67","extra":1}`, `{"phone":"+998901234567"}`},
		{httpapi.PhoneCodeBody, `{"phone":"90 123 45 67"}`, `{"phone":"+998901234567"}`},
		{httpapi.PhoneVerifyBody, `{"phone":"998901234567","code":"012345"}`, `{"phone":"+998901234567","code":"012345"}`},
		{httpapi.PhoneVerifyBody, `{"phone":"998901234567","code":"012345","deviceName":" Pixel 8 "}`, `{"phone":"+998901234567","code":"012345","deviceName":"Pixel 8"}`},
		{httpapi.PhoneLinkVerifyBody, `{"phone":"+998901234567","code":"999999","deviceName":"x"}`, `{"phone":"+998901234567","code":"999999"}`},
	} {
		got, err := c.rule([]byte(c.in))
		if err != nil || string(got) != c.want {
			t.Errorf("%s: got %s, %v; want %s", c.in, got, err, c.want)
		}
	}
}

func TestThePhoneBodiesRefuseWhatIsNotANumberOrACode(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		rule httpapi.BodyRule
		in   string
		path []string
		msgs []string
	}{
		{httpapi.PhoneCodeBody, `{}`, []string{"phone"}, []string{msgPhone}},
		{httpapi.PhoneCodeBody, `{"phone":901234567}`, []string{"phone"}, []string{msgPhone}},
		{httpapi.PhoneCodeBody, `{"phone":""}`, []string{"phone"}, []string{msgPhone}},
		{httpapi.PhoneCodeBody, `{"phone":"+7 916 123 45 67"}`, []string{"phone"}, []string{msgPhone}},
		{httpapi.PhoneCodeBody, `{"phone":"+998 90 123 45 67 00000000000000000000"}`, []string{"phone"}, []string{msgPhone}},
		{httpapi.PhoneVerifyBody, `{"phone":"+998901234567","code":"12345"}`, []string{"code"}, []string{msgCode}},
		{httpapi.PhoneVerifyBody, `{"phone":"+998901234567","code":"1234567"}`, []string{"code"}, []string{msgCode}},
		{httpapi.PhoneVerifyBody, `{"phone":"+998901234567","code":"12a456"}`, []string{"code"}, []string{msgCode}},
		{httpapi.PhoneVerifyBody, `{"phone":"+998901234567","code":"١٢٣٤٥٦"}`, []string{"code"}, []string{msgCode}},
		{httpapi.PhoneVerifyBody, `{"phone":"+998901234567","code":123456}`, []string{"code"}, []string{msgCode}},
		{httpapi.PhoneLinkVerifyBody, `{"phone":"x","code":"1"}`, []string{"phone", "code"}, []string{msgPhone, msgCode}},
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
