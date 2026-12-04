package httpapi

import (
	"lookly/internal/admin"
	"lookly/internal/apierr"
)

// The admin panel's request bodies (B8). Like the app's bodies, a member
// the contract does not name is ignored, and the canonical form the
// generated decoder reads holds the named ones only.

const msgAdminCode = "Kod 6 ta raqamdan iborat bo‘lsin"

// adminCodeCheck: exactly six ASCII digits.
func adminCodeCheck(s string) string {
	if len(s) != 6 {
		return msgAdminCode
	}
	for i := range len(s) {
		if s[i] < '0' || s[i] > '9' {
			return msgAdminCode
		}
	}
	return ""
}

var adminCodeRule = textRule{typeMessage: msgAdminCode, checks: []check{adminCodeCheck}}

// AdminLoginBody is the body of POST /api/admin/v1/auth/login. A malformed
// e-mail or an empty password is told apart from a wrong one by nothing but
// the status (400, not 401).
func AdminLoginBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		Email    string `json:"email"`
		Password string `json:"password"`
	}
	out.Email, _ = v.text("email", textRule{typeMessage: admin.MsgInvalidCredentials, checks: []check{email(admin.MsgInvalidCredentials), maxLength(254, admin.MsgInvalidCredentials)}})
	out.Password, _ = v.text("password", textRule{typeMessage: admin.MsgInvalidCredentials, checks: []check{minLength(1, admin.MsgInvalidCredentials), maxLength(200, admin.MsgInvalidCredentials)}})
	return v.result(out)
}

// AdminCodeBody is the body of POST /api/admin/v1/auth/code.
func AdminCodeBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		Code string `json:"code"`
	}
	out.Code, _ = v.text("code", adminCodeRule)
	return v.result(out)
}

// AdminPasswordBody is the body of POST /api/admin/v1/me/password. The new
// password's own rule (admin.AcceptablePassword) is the service's.
func AdminPasswordBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		CurrentPassword string `json:"currentPassword"`
		NewPassword     string `json:"newPassword"`
		Code            string `json:"code"`
	}
	out.CurrentPassword, _ = v.text("currentPassword", textRule{checks: []check{minLength(1, admin.MsgWrongPassword), maxLength(200, "")}})
	out.NewPassword, _ = v.text("newPassword", textRule{checks: []check{minLength(1, admin.MsgNewPassword), maxLength(200, admin.MsgNewPassword)}})
	out.Code, _ = v.text("code", adminCodeRule)
	return v.result(out)
}
