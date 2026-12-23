package httpapi

import (
	"lookly/internal/apierr"
	"lookly/internal/i18n"
	"lookly/internal/platform"
)

// The bodies of the phone operations (B9, docs/plan/B9.md). The number is
// read as people type it and passed on normalised ("+998" and 9 digits);
// the contract's descriptions carry these messages.
var (
	msgPhoneInvalid = i18n.T("Telefon raqami noto‘g‘ri. +998 bilan boshlanadigan O‘zbekiston raqamini kiriting.",
		"The phone number is not valid. Enter an Uzbek number starting with +998.",
		"Неверный номер телефона. Введите узбекистанский номер, начинающийся с +998.")
	msgCodeInvalid = i18n.T("Kod 6 ta raqamdan iborat bo‘lishi kerak.", "The code must be 6 digits.", "Код должен состоять из 6 цифр.")
)

const maxPhoneInput = 32

// phone reads the number member and returns it normalised.
func (v *validation) phone() string {
	var normalized string
	// One check, so a number that is wrong in several ways is reported once.
	v.text("phone", textRule{typeMessage: msgPhoneInvalid, checks: []check{func(s string) i18n.Text {
		if utf16Length(s) > maxPhoneInput {
			return msgPhoneInvalid
		}
		n, ok := platform.NormalizeUzPhone(s)
		if !ok {
			return msgPhoneInvalid
		}
		normalized = n
		return noIssue
	}}})
	return normalized
}

// sixDigitsRule is a code member: six digits (the SMS and e-mail codes).
func sixDigitsRule(optional bool) textRule {
	return textRule{optional: optional, typeMessage: msgCodeInvalid, checks: []check{func(s string) i18n.Text {
		if len(s) != 6 {
			return msgCodeInvalid
		}
		for _, r := range s {
			if r < '0' || r > '9' {
				return msgCodeInvalid
			}
		}
		return noIssue
	}}}
}

// code reads the six-digit code member.
func (v *validation) code() string {
	code, _ := v.text("code", sixDigitsRule(false))
	return code
}

// PhoneCodeBody is the body of POST /api/v1/auth/phone/code and POST
// /api/v1/profile/phone/code.
func PhoneCodeBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		Phone string `json:"phone"`
	}
	out.Phone = v.phone()
	return v.result(out)
}

// PhoneVerifyBody is the body of POST /api/v1/auth/phone/verify.
func PhoneVerifyBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		Phone      string  `json:"phone"`
		Code       string  `json:"code"`
		DeviceName *string `json:"deviceName,omitempty"`
		Language   *string `json:"language,omitempty"`
	}
	out.Phone = v.phone()
	out.Code = v.code()
	out.DeviceName = v.optionalText("deviceName", deviceNameRule)
	out.Language = v.language()
	return v.result(out)
}

// PhoneLinkVerifyBody is the body of POST /api/v1/profile/phone/verify.
func PhoneLinkVerifyBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		Phone string `json:"phone"`
		Code  string `json:"code"`
	}
	out.Phone = v.phone()
	out.Code = v.code()
	return v.result(out)
}
