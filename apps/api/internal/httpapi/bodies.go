package httpapi

import (
	"bytes"
	"encoding/json"
	"math"
	"strconv"
	"strings"
	"time"

	"lookly/internal/accounts"
	"lookly/internal/apierr"
	"lookly/internal/auth"
	"lookly/internal/catalog"
	"lookly/internal/i18n"
	"lookly/internal/legal"
	"lookly/internal/platform"
	"lookly/internal/session"
)

// Request bodies, judged as the Next.js API's schemas judge them
// (apps/web/src/server/schemas/requests.ts, validated with zod and its
// Uzbek messages): the same fields are reported, in the same order, with
// the same messages. testdata/golden/auth-validation.json and
// account-validation.json hold the Next.js answers and the tests reproduce
// them.
//
// One difference, on purpose: for a member of the wrong type zod also
// applies the string's length rules to arrays and to objects that have a
// "length" member, and reports those too. Here the wrong type is reported
// and nothing more about that member.
//
// The owner's decisions since then change some rules, and the tests restate
// the recorded answers they change (bodies_owner_test.go). Since 2026-12-03
// (docs/plan/README.md, B9) a new password needs a letter and a digit
// besides its 8 characters. Since 2026-12-28 (A1, ADR 0024) Lookly is for
// adults: a registration needs the birth date of someone 18 or older, and
// the profile cannot clear it; the consent box is ageConfirmed again ("I
// accept the texts and am 18 or older"), while guardianConsent, the box of
// the apps released in between, is still taken; and a registration and the
// consent step take the two AI consents, each on its own, never required.

// BodyRule judges a raw request body. It returns the body in canonical form
// (only the known members, normalised) for the generated decoder to read,
// or the error to answer with.
type BodyRule func(raw []byte) (canonical []byte, err *apierr.Error)

// Messages of the request schemas (the Uzbek ones are the Next.js API's).
var (
	msgInvalidJSON        = i18n.T("Yaroqsiz JSON", "Invalid JSON", "Некорректный JSON")
	msgInvalidCredentials = accounts.MsgInvalidCredentials
	msgInvalidEmail       = i18n.T("Email noto‘g‘ri", "Invalid email", "Неверный email")
	msgConsentOutdated    = i18n.T("Foydalanish shartlari yangilangan. Ularni qayta ko‘rib chiqing va tasdiqlang.",
		"The Terms of Use have been updated. Please review and accept them again.",
		"Условия использования обновлены. Ознакомьтесь с ними и подтвердите их снова.")
	msgConsentMissing = i18n.T("Ro‘yxatdan o‘tish uchun Foydalanish shartlari va Maxfiylik siyosatiga rozilik bering.",
		"To register, please accept the Terms of Use and the Privacy Policy.",
		"Для регистрации примите Условия использования и Политику конфиденциальности.")
	msgReconsentMissing = i18n.T("Davom etish uchun Foydalanish shartlari va Maxfiylik siyosatiga rozilik bering.",
		"To continue, please accept the Terms of Use and the Privacy Policy.",
		"Чтобы продолжить, примите Условия использования и Политику конфиденциальности.")

	// The owner's rules (B9, brought forward on 2026-12-03).
	msgNewPassword = i18n.T("Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.",
		"The password must be at least 8 characters long and contain a letter and a digit.",
		"Пароль должен содержать не менее 8 символов, включая букву и цифру.")

	// Lookly is for adults (A1, owner decision of 2026-12-28).
	msgAdultConsent = i18n.T("Ro‘yxatdan o‘tish uchun Foydalanish shartlari va Maxfiylik siyosatiga rozilik bering hamda 18 yoshga to‘lganingizni tasdiqlang.",
		"To register, please accept the Terms of Use and the Privacy Policy and confirm that you are 18 or older.",
		"Для регистрации примите Условия использования и Политику конфиденциальности и подтвердите, что вам исполнилось 18 лет.")
	msgAdultReconsent = i18n.T("Davom etish uchun Foydalanish shartlari va Maxfiylik siyosatiga rozilik bering hamda 18 yoshga to‘lganingizni tasdiqlang.",
		"To continue, please accept the Terms of Use and the Privacy Policy and confirm that you are 18 or older.",
		"Чтобы продолжить, примите Условия использования и Политику конфиденциальности и подтвердите, что вам исполнилось 18 лет.")
	msgBirthDateMissing = i18n.T("Tug‘ilgan sanangizni kiriting.", "Please enter your date of birth.", "Укажите дату рождения.")
	msgBirthDateInvalid = i18n.T("Tug‘ilgan sana noto‘g‘ri.", "The date of birth is not valid.", "Неверная дата рождения.")
	// msgBirthDateTooYoung: a real birth date of someone under legal.MinimumAge.
	msgBirthDateTooYoung = i18n.T("Lookly’dan 18 yoshdan boshlab foydalanish mumkin.",
		"Lookly can be used from the age of 18.", "Пользоваться Lookly можно с 18 лет.")
	// msgBirthDateDiffers: the consent step names another date than the
	// account's (the profile changes it).
	msgBirthDateDiffers = i18n.T("Hisobingizda boshqa tug‘ilgan sana saqlangan. Uni profilda o‘zgartirish mumkin.",
		"Your account has a different date of birth. You can change it in your profile.",
		"В вашем аккаунте указана другая дата рождения. Её можно изменить в профиле.")
)

// noIssue is what a check returns for a value it accepts.
var noIssue i18n.Text

// The validator's own messages (zod's Uzbek locale, and the same shape in
// English and Russian). A type is named by kindOf's word for it.
var (
	kindTexts = map[string]i18n.Text{
		"string":    i18n.T("string", "string", "строка"),
		"massiv":    i18n.T("massiv", "array", "массив"),
		"raqam":     i18n.T("raqam", "number", "число"),
		"boolean":   i18n.T("boolean", "boolean", "логическое значение"),
		"object":    i18n.T("object", "object", "объект"),
		"int":       i18n.T("int", "integer", "целое число"),
		"number":    i18n.T("number", "number", "число"),
		"null":      i18n.Same("null"),
		"undefined": i18n.Same("undefined"),
		"NaN":       i18n.Same("NaN"),
	}
	msgWrongTypeText = i18n.T("Noto‘g‘ri kirish: kutilgan %s, qabul qilingan %s",
		"Invalid input: expected %s, received %s", "Неверный ввод: ожидался тип «%s», получен тип «%s»")
	msgTooLongText = i18n.P("Juda katta: kutilgan string <=%d belgi bo‘lishi kerak",
		"Too long: expected a string of at most %d character", "Too long: expected a string of at most %d characters",
		"Слишком длинная строка: допускается не более %d символа", "Слишком длинная строка: допускается не более %d символов", "Слишком длинная строка: допускается не более %d символов")
	msgTooShortText = i18n.P("Juda kichik: kutilgan string >=%d belgi bo‘lishi kerak",
		"Too short: expected a string of at least %d character", "Too short: expected a string of at least %d characters",
		"Слишком короткая строка: нужно не менее %d символа", "Слишком короткая строка: нужно не менее %d символов", "Слишком короткая строка: нужно не менее %d символов")
	msgNotOneOfText = i18n.T("Noto‘g‘ri variant: quyidagilardan biri kutilgan %s",
		"Invalid option: expected one of %s", "Недопустимое значение: ожидается одно из %s")
	msgTooManyItemsText = i18n.P("Juda katta: kutilgan array <=%d element bo‘lishi kerak",
		"Too many: expected a list of at most %d item", "Too many: expected a list of at most %d items",
		"Слишком много элементов: допускается не более %d", "Слишком много элементов: допускается не более %d", "Слишком много элементов: допускается не более %d")
	msgTooFewItemsText = i18n.P("Juda kichik: kutilgan array >=%d element bo‘lishi kerak",
		"Too few: expected a list of at least %d item", "Too few: expected a list of at least %d items",
		"Слишком мало элементов: нужно не менее %d", "Слишком мало элементов: нужно не менее %d", "Слишком мало элементов: нужно не менее %d")
	msgTooSmallText = i18n.T("Juda kichik: kutilgan %s >=%d", "Too small: expected %s to be >=%d", "Слишком маленькое значение (%s): нужно >=%d")
	msgTooBigText   = i18n.T("Juda katta: kutilgan %s <=%d", "Too big: expected %s to be <=%d", "Слишком большое значение (%s): нужно <=%d")
)

// kindText is the name of a type in the messages; a word kindOf does not
// give is shown as it is.
func kindText(kind string) i18n.Text {
	if t, ok := kindTexts[kind]; ok {
		return t
	}
	return i18n.Same(kind)
}

func msgWrongType(expected, received string) i18n.Text {
	return msgWrongTypeText.Format(kindText(expected), kindText(received))
}

func msgTooLong(max int) i18n.Text { return msgTooLongText.N(max) }

func msgTooShort(min int) i18n.Text { return msgTooShortText.N(min) }

func msgNotOneOf(allowed []string) i18n.Text {
	return msgNotOneOfText.Format(`"` + strings.Join(allowed, `"|"`) + `"`)
}

func msgTooManyItems(max int) i18n.Text { return msgTooManyItemsText.N(max) }

func msgTooFewItems(min int) i18n.Text { return msgTooFewItemsText.N(min) }

// kind is "number" or "int", as the validator names the limit it checked.
func msgTooSmall(kind string, min int64) i18n.Text {
	return msgTooSmallText.Format(kindText(kind), min)
}

func msgTooBig(kind string, max int64) i18n.Text { return msgTooBigText.Format(kindText(kind), max) }

// LoginBody is the body of POST /api/v1/auth/login.
func LoginBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		Email      string  `json:"email"`
		Password   string  `json:"password"`
		DeviceName *string `json:"deviceName,omitempty"`
	}
	out.Email, _ = v.text("email", textRule{checks: []check{email(msgInvalidCredentials)}})
	out.Password, _ = v.text("password", textRule{checks: []check{minLength(1, msgInvalidCredentials), maxLength(200)}})
	out.DeviceName = v.optionalText("deviceName", deviceNameRule)
	return v.result(out)
}

// RegisterBody is the body of POST /api/v1/auth/register.
func RegisterBody(raw []byte) ([]byte, *apierr.Error) { return registerBody(raw, time.Now()) }

// registerBody judges a registration at the moment now (the birth date
// must not be after that day in Tashkent).
func registerBody(raw []byte, now time.Time) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		Email                string  `json:"email"`
		Password             string  `json:"password"`
		Name                 *string `json:"name,omitempty"`
		DeviceName           *string `json:"deviceName,omitempty"`
		AcceptedLegalVersion string  `json:"acceptedLegalVersion"`
		AgeConfirmed         bool    `json:"ageConfirmed,omitempty"`
		GuardianConsent      bool    `json:"guardianConsent,omitempty"`
		AIProcessingConsent  bool    `json:"aiProcessingConsent,omitempty"`
		CrossBorderConsent   bool    `json:"crossBorderConsent,omitempty"`
		BirthDate            string  `json:"birthDate"`
		EmailCode            *string `json:"emailCode,omitempty"`
		Language             *string `json:"language,omitempty"`
	}
	out.Email, _ = v.text("email", textRule{checks: []check{email(msgInvalidEmail)}})
	out.Password, _ = v.text("password", newPasswordRule)
	out.Name = v.optionalText("name", textRule{optional: true, checks: []check{minLength(1), maxLength(60)}})
	out.DeviceName = v.optionalText("deviceName", deviceNameRule)
	if _, present := v.members["birthDate"]; present {
		out.BirthDate, _ = v.text("birthDate", birthDateRule(now))
	} else {
		v.report("birthDate", msgBirthDateMissing)
	}
	out.AcceptedLegalVersion, out.AgeConfirmed, out.GuardianConsent = v.consent(msgConsentMissing, msgAdultConsent)
	out.AIProcessingConsent, out.CrossBorderConsent = v.flag("aiProcessingConsent"), v.flag("crossBorderConsent")
	// The e-mail code (B9): its form is judged whenever it is sent; whether
	// it is needed is the account service's rule (the owner's switch).
	out.EmailCode = v.optionalText("emailCode", sixDigitsRule(true))
	out.Language = v.language()
	return v.result(out)
}

// RefreshBody is the body of POST /api/v1/auth/refresh in mobile mode.
func RefreshBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		RefreshToken string `json:"refreshToken"`
	}
	out.RefreshToken, _ = v.text("refreshToken", refreshTokenRule(false))
	return v.result(out)
}

// LogoutBody is the body of POST /api/v1/auth/logout in mobile mode; the
// token is optional there (the access token's session can be ended instead).
func LogoutBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		RefreshToken *string `json:"refreshToken,omitempty"`
	}
	out.RefreshToken = v.optionalText("refreshToken", refreshTokenRule(true))
	return v.result(out)
}

// consent reads the consent members. The accepted version must be the
// current one; a missing or mistyped version asks for the consent itself
// (missing is that message). Then the box: ageConfirmed (the texts, and "I am
// 18 or older") must be a boolean when it is sent; guardianConsent (the box
// of the apps released from 2026-12-03 to 2026-12-28) must be true when it
// is sent; one of the two must be true, or the box is asked for (box is that
// message). Whichever box was ticked, the birth date holds the age.
func (v *validation) consent(missing, box i18n.Text) (version string, ageConfirmed, guardianConsent bool) {
	version, _ = v.text("acceptedLegalVersion", textRule{
		typeMessage: missing,
		checks: []check{maxLength(40, msgConsentOutdated), func(s string) i18n.Text {
			if s != legal.Version {
				return msgConsentOutdated
			}
			return noIssue
		}},
	})
	reported := false
	if raw, present := v.members["ageConfirmed"]; present {
		if kindOf(raw) != "boolean" {
			v.report("ageConfirmed", missing)
			reported = true
		} else {
			ageConfirmed = isTrue(raw)
		}
	}
	if raw, present := v.members["guardianConsent"]; present {
		if kindOf(raw) != "boolean" || !isTrue(raw) {
			v.report("guardianConsent", box)
			reported = true
		} else {
			guardianConsent = true
		}
	}
	if !reported && !ageConfirmed && !guardianConsent {
		v.report("ageConfirmed", box)
	}
	return version, ageConfirmed, guardianConsent
}

// flag reads an optional boolean, false when it is not sent; anything else
// is reported.
func (v *validation) flag(name string) bool {
	raw, present := v.members[name]
	if !present {
		return false
	}
	if kind := kindOf(raw); kind != "boolean" {
		v.report(name, msgWrongType("boolean", kind))
		return false
	}
	return isTrue(raw)
}

// isTrue reads a JSON boolean.
func isTrue(raw json.RawMessage) bool { return string(bytes.TrimSpace(raw)) == "true" }

// LegalConsentBody is the body of POST /api/v1/legal/consent.
func LegalConsentBody(raw []byte) ([]byte, *apierr.Error) { return legalConsentBody(raw, time.Now()) }

// legalConsentBody judges the consent step at the moment now. Whether the
// account needs the birth date is the consent service's rule.
func legalConsentBody(raw []byte, now time.Time) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		AcceptedLegalVersion string  `json:"acceptedLegalVersion"`
		AgeConfirmed         bool    `json:"ageConfirmed,omitempty"`
		GuardianConsent      bool    `json:"guardianConsent,omitempty"`
		BirthDate            *string `json:"birthDate,omitempty"`
		AIProcessingConsent  bool    `json:"aiProcessingConsent,omitempty"`
		CrossBorderConsent   bool    `json:"crossBorderConsent,omitempty"`
	}
	out.BirthDate = v.optionalText("birthDate", birthDateRule(now))
	out.AcceptedLegalVersion, out.AgeConfirmed, out.GuardianConsent = v.consent(msgReconsentMissing, msgAdultReconsent)
	out.AIProcessingConsent, out.CrossBorderConsent = v.flag("aiProcessingConsent"), v.flag("crossBorderConsent")
	return v.result(out)
}

// ConsentChangeBody is the body of PUT /api/v1/consents/{kind}: granted says
// what the user chose. A consent is given to the current texts, so giving
// one names their version; withdrawing one needs nothing more, and whatever
// version it carries is not read.
func ConsentChangeBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		Granted              bool    `json:"granted"`
		AcceptedLegalVersion *string `json:"acceptedLegalVersion,omitempty"`
	}
	if member, present := v.members["granted"]; !present || kindOf(member) != "boolean" {
		v.report("granted", msgWrongType("boolean", kindOf(member)))
		return v.result(out)
	}
	if out.Granted = v.flag("granted"); out.Granted {
		version, _ := v.text("acceptedLegalVersion", textRule{typeMessage: msgReconsentMissing, checks: []check{func(s string) i18n.Text {
			if s != legal.Version {
				return msgConsentOutdated
			}
			return noIssue
		}}})
		out.AcceptedLegalVersion = &version
	}
	return v.result(out)
}

// PasswordForgotBody is the body of POST /api/v1/auth/password/forgot.
func PasswordForgotBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		Email string `json:"email"`
	}
	out.Email, _ = v.text("email", textRule{checks: []check{email(msgInvalidEmail)}})
	return v.result(out)
}

// PasswordResetBody is the body of POST /api/v1/auth/password/reset.
func PasswordResetBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		Token    string `json:"token"`
		Password string `json:"password"`
	}
	out.Token, _ = v.text("token", textRule{checks: []check{minLength(1), maxLength(200)}})
	out.Password, _ = v.text("password", newPasswordRule)
	return v.result(out)
}

// RegisterCodeBody is the body of POST /api/v1/auth/register/code (B9):
// the address, judged as registration judges it.
func RegisterCodeBody(raw []byte) ([]byte, *apierr.Error) { return PasswordForgotBody(raw) }

// PasswordCodeBody is the body of POST /api/v1/auth/password/code (B9):
// the address, as the reset link's request.
func PasswordCodeBody(raw []byte) ([]byte, *apierr.Error) { return PasswordForgotBody(raw) }

// PasswordResetCodeBody is the body of POST
// /api/v1/auth/password/reset-code (B9).
func PasswordResetCodeBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		Email    string `json:"email"`
		Code     string `json:"code"`
		Password string `json:"password"`
	}
	out.Email, _ = v.text("email", textRule{checks: []check{email(msgInvalidEmail)}})
	out.Code = v.code()
	out.Password, _ = v.text("password", newPasswordRule)
	return v.result(out)
}

// EmailCodeBody is the body of POST /api/v1/auth/email/code and POST
// /api/v1/profile/email/code (AU): the address, judged as registration
// judges it.
func EmailCodeBody(raw []byte) ([]byte, *apierr.Error) { return PasswordForgotBody(raw) }

// EmailVerifyBody is the body of POST /api/v1/auth/email/verify (AU), as
// PhoneVerifyBody.
func EmailVerifyBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		Email      string  `json:"email"`
		Code       string  `json:"code"`
		DeviceName *string `json:"deviceName,omitempty"`
		Language   *string `json:"language,omitempty"`
	}
	out.Email, _ = v.text("email", textRule{checks: []check{email(msgInvalidEmail)}})
	out.Code = v.code()
	out.DeviceName = v.optionalText("deviceName", deviceNameRule)
	out.Language = v.language()
	return v.result(out)
}

// EmailLinkVerifyBody is the body of POST /api/v1/profile/email/verify (AU).
func EmailLinkVerifyBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		Email string `json:"email"`
		Code  string `json:"code"`
	}
	out.Email, _ = v.text("email", textRule{checks: []check{email(msgInvalidEmail)}})
	out.Code = v.code()
	return v.result(out)
}

// PasswordChangeBody is the body of POST /api/v1/profile/password (B9).
// The present password is only bounded, as at sign-in; the new one follows
// the new-password rule.
func PasswordChangeBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		CurrentPassword string `json:"currentPassword"`
		NewPassword     string `json:"newPassword"`
	}
	out.CurrentPassword, _ = v.text("currentPassword", textRule{checks: []check{minLength(1, accounts.MsgWrongCurrentPassword), maxLength(200)}})
	out.NewPassword, _ = v.text("newPassword", newPasswordRule)
	return v.result(out)
}

// The values of the profile's own choices (the schema's, not the catalog's).
// profileLanguages is preferences.language's list in the Next.js API's
// order (its message names them so); appLanguages is the Language schema's.
var (
	profileGenders   = []string{"male", "female", "other", "unisex"}
	profileLanguages = []string{"uz", "ru", "en"}
	appLanguages     = []string{"uz", "en", "ru"}
)

// msgLanguageConflict: a profile change that names two languages.
var msgLanguageConflict = i18n.T("language va preferences.language bir xil bo‘lishi kerak",
	"language and preferences.language must be the same", "language и preferences.language должны совпадать")

// language reads the optional member language (B10): one of the three.
func (v *validation) language() *string {
	raw, has := v.members["language"]
	if !has {
		return nil
	}
	value, ok := oneOf(raw, appLanguages)
	if !ok {
		v.report("language", msgNotOneOf(appLanguages))
		return nil
	}
	return &value
}

const (
	profileTextMax    = 60
	preferenceListMax = 20
	budgetMax         = 1_000_000_000
)

// ProfilePatchBody is the body of PATCH /api/v1/profile. Every member is
// optional; null clears a field of the profile section, and the canonical
// body keeps null and absent apart. The birth date can be changed, never
// cleared: every account has one (A1).
func ProfilePatchBody(raw []byte) ([]byte, *apierr.Error) { return judgeProfilePatch(raw, time.Now()) }

// judgeProfilePatch judges a profile change at the moment now (the birth
// date must not be after that day in Tashkent).
func judgeProfilePatch(raw []byte, now time.Time) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	if name, present := v.text("name", textRule{optional: true, trim: true, checks: []check{minLength(1), maxLength(profileTextMax)}}); present {
		out["name"] = name
	}
	if date, present := v.text("birthDate", birthDateRule(now)); present {
		out["birthDate"] = date
	}
	if p, present := v.section("profile"); present {
		section := map[string]any{}
		freeText := func(name string) { p.nullableText(section, name, profileTextMax) }
		p.choice(section, "gender", profileGenders, true)
		freeText("ageRange")
		p.number(section, "height", 50, 250, false)
		p.number(section, "weight", 20, 300, false)
		freeText("bodyShape")
		freeText("skinTone")
		freeText("skinUndertone")
		freeText("hairColor")
		freeText("eyeColor")
		freeText("clothingSize")
		p.choice(section, "preferredFit", catalog.Fits, true)
		p.number(section, "typicalBudget", 0, budgetMax, true)
		out["profile"] = section
	}
	if p, present := v.section("preferences"); present {
		section := map[string]any{}
		p.choices(section, "preferredStyles", catalog.Styles, preferenceListMax)
		p.choices(section, "dislikedStyles", catalog.Styles, preferenceListMax)
		p.choices(section, "favoriteColors", catalog.Colors, preferenceListMax)
		p.choices(section, "dislikedColors", catalog.Colors, preferenceListMax)
		p.choice(section, "language", profileLanguages, false)
		out["preferences"] = section
	}
	// The language (B10), also preferences.language: two that differ are
	// refused, as the change could not keep both.
	if language := v.language(); language != nil {
		out["language"] = *language
		if preferences, ok := out["preferences"].(map[string]any); ok {
			if other, named := preferences["language"]; named && other != *language {
				v.report("language", msgLanguageConflict)
			}
		}
	}
	return v.result(out)
}

// newPasswordRule is a password being set: at least 8 characters with a
// letter and a digit (auth.AcceptableNewPassword), at most 200. (The
// 72-byte limit of the hash is the account service's rule.) Sign-in never
// applies it: passwords set before the rule keep working.
var newPasswordRule = textRule{checks: []check{func(s string) i18n.Text {
	if !auth.AcceptableNewPassword(s) {
		return msgNewPassword
	}
	return noIssue
}, maxLength(200)}}

// birthDateEarliest is the earliest birth date taken.
const birthDateEarliest = "1900-01-01"

// birthDateRule is a birth date, when one is sent, judged at the moment now:
// a string of exactly YYYY-MM-DD (ASCII digits) that is a real calendar date,
// from 1900-01-01 to today in Tashkent; anything else, of whatever type, is
// the one message. Of someone under legal.MinimumAge today in Tashkent, it
// is refused with its own message. The date is not checked against a
// document, so the minimum holds only for the dates people give.
func birthDateRule(now time.Time) textRule {
	today := platform.TashkentWall(now).Format(time.DateOnly)
	return textRule{optional: true, typeMessage: msgBirthDateInvalid, checks: []check{func(s string) i18n.Text {
		if !ValidBirthDate(s, today) {
			return msgBirthDateInvalid
		}
		if !legal.OldEnough(s, today) {
			return msgBirthDateTooYoung
		}
		return noIssue
	}}}
}

// ValidBirthDate reports whether s is a birth date taken when today (in
// Tashkent, YYYY-MM-DD) is that day: exactly YYYY-MM-DD in ASCII digits, a
// real calendar date, from 1900-01-01 to today. Strings of this form
// compare as their dates do.
func ValidBirthDate(s, today string) bool {
	if len(s) != len(time.DateOnly) || s[4] != '-' || s[7] != '-' {
		return false
	}
	for i := 0; i < len(s); i++ {
		if i != 4 && i != 7 && (s[i] < '0' || s[i] > '9') {
			return false
		}
	}
	if _, err := time.Parse(time.DateOnly, s); err != nil {
		return false
	}
	return s >= birthDateEarliest && s <= today
}

// deviceNameRule: trimmed first, then at most the session protocol's limit.
var deviceNameRule = textRule{optional: true, trim: true, checks: []check{minLength(1), maxLength(session.DeviceNameMax)}}

// refreshTokenRule: at most the longest token the session protocol looks up.
func refreshTokenRule(optional bool) textRule {
	return textRule{optional: optional, checks: []check{minLength(1), maxLength(session.RefreshTokenMaxLength)}}
}

// validation collects what is wrong with an object body, in schema order.
// A section (a member that is itself an object) is a validation of its own
// that reports into the same list, under its path.
type validation struct {
	members map[string]json.RawMessage
	prefix  string           // "" for the body, "profile." for a section
	issues  *[]apierr.Detail // shared by the body and its sections
}

// readObject reads a body as a JSON object. An empty body is an empty
// object (the Next.js API reads it so); anything that is not JSON is
// BAD_REQUEST; JSON that is not an object is a validation error.
func readObject(raw []byte) (*validation, *apierr.Error) {
	v := &validation{issues: new([]apierr.Detail)}
	if len(raw) == 0 {
		return v, nil
	}
	if !json.Valid(raw) {
		return nil, &apierr.Error{Code: apierr.BadRequest, Message: msgInvalidJSON}
	}
	if kind := kindOf(raw); kind != "object" {
		message := msgWrongType("object", kind)
		return nil, apierr.Validation(message, apierr.Detail{Path: "", Message: message})
	}
	// Member names are matched exactly; of a repeated name the last counts.
	if err := json.Unmarshal(raw, &v.members); err != nil {
		return nil, &apierr.Error{Code: apierr.BadRequest, Message: msgInvalidJSON}
	}
	return v, nil
}

// report records a problem with the member name (or with one of its items:
// "name.3").
func (v *validation) report(name string, message i18n.Text) {
	*v.issues = append(*v.issues, apierr.Detail{Path: v.prefix + name, Message: message})
}

// result is the canonical body, or the validation error: its message is the
// first problem's, its details at most the first twenty.
func (v *validation) result(out any) ([]byte, *apierr.Error) {
	if issues := *v.issues; len(issues) > 0 {
		return nil, apierr.Validation(issues[0].Message, issues[:min(len(issues), 20)]...)
	}
	canonical, err := json.Marshal(out)
	if err != nil { // strings, booleans, finite numbers and lists of them always marshal
		return nil, apierr.New(apierr.Internal)
	}
	return canonical, nil
}

// section reads a member that is an object. Absent: not present; of another
// type: reported, and not present.
func (v *validation) section(name string) (*validation, bool) {
	raw, has := v.members[name]
	if !has {
		return nil, false
	}
	if kind := kindOf(raw); kind != "object" {
		v.report(name, msgWrongType("object", kind))
		return nil, false
	}
	s := &validation{prefix: v.prefix + name + ".", issues: v.issues}
	if err := json.Unmarshal(raw, &s.members); err != nil { // cannot happen: the body is valid JSON and this is an object
		v.report(name, msgWrongType("object", "object"))
		return nil, false
	}
	return s, true
}

// nullableText reads an optional member that is a string or null into out:
// without U+0000, trimmed, at most max characters (it may be empty).
func (v *validation) nullableText(out map[string]any, name string, max int) {
	if isNull(v.members[name]) {
		out[name] = nil
		return
	}
	if value, present := v.text(name, textRule{optional: true, dropNUL: true, trim: true, checks: []check{maxLength(max)}}); present {
		out[name] = value
	}
}

// choice reads an optional member that must be one of allowed (or null,
// when nullable) into out. Anything else, of whatever type, is "not one of".
func (v *validation) choice(out map[string]any, name string, allowed []string, nullable bool) {
	raw, has := v.members[name]
	switch {
	case !has:
	case nullable && isNull(raw):
		out[name] = nil
	default:
		if value, ok := oneOf(raw, allowed); ok {
			out[name] = value
		} else {
			v.report(name, msgNotOneOf(allowed))
		}
	}
}

// choices reads an optional member that is a list of at most max values of
// allowed into out. Each wrong item is reported under its index, then the
// list's length.
func (v *validation) choices(out map[string]any, name string, allowed []string, max int) {
	raw, has := v.members[name]
	if !has {
		return
	}
	if kind := kindOf(raw); kind != "massiv" {
		v.report(name, msgWrongType("massiv", kind))
		return
	}
	var items []json.RawMessage
	if err := json.Unmarshal(raw, &items); err != nil { // cannot happen: the body is valid JSON and this is an array
		v.report(name, msgWrongType("massiv", "massiv"))
		return
	}
	values := make([]string, 0, len(items))
	for i, item := range items {
		if value, ok := oneOf(item, allowed); ok {
			values = append(values, value)
		} else {
			v.report(name+"."+strconv.Itoa(i), msgNotOneOf(allowed))
		}
	}
	if len(items) > max {
		v.report(name, msgTooManyItems(max))
	}
	out[name] = values
}

// maxSafeInteger is the largest whole number a JavaScript number holds
// exactly: the validator's limit for a whole number.
const maxSafeInteger = 1<<53 - 1

// number reads an optional member that is a number from min to max (or
// null) into out, read as JavaScript reads it: as a double. whole: it must
// be a whole number, and is written as one.
func (v *validation) number(out map[string]any, name string, min, max int64, whole bool) {
	raw, has := v.members[name]
	if !has {
		return
	}
	kind := kindOf(raw)
	if kind == "null" {
		out[name] = nil
		return
	}
	if kind != "raqam" {
		v.report(name, msgWrongType("raqam", kind))
		return
	}
	// A JSON number is always in ParseFloat's syntax; past the largest
	// double it is an infinity, which is not a number to the validator.
	f, _ := strconv.ParseFloat(string(bytes.TrimSpace(raw)), 64)
	if math.IsInf(f, 0) || math.IsNaN(f) {
		v.report(name, msgWrongType("raqam", "raqam"))
		return
	}
	limit := "number"
	if whole {
		switch {
		case f != math.Trunc(f):
			v.report(name, msgWrongType("int", "raqam"))
			return
		case f > maxSafeInteger:
			v.report(name, msgTooBig("int", maxSafeInteger))
		case f < -maxSafeInteger:
			v.report(name, msgTooSmall("int", -maxSafeInteger))
		}
	}
	if f < float64(min) {
		v.report(name, msgTooSmall(limit, min))
	}
	if f > float64(max) {
		v.report(name, msgTooBig(limit, max))
	}
	if whole {
		if f >= float64(min) && f <= float64(max) {
			out[name] = int64(f)
		}
		return
	}
	out[name] = f
}

// oneOf reads raw as a string that is one of allowed.
func oneOf(raw json.RawMessage, allowed []string) (string, bool) {
	if kindOf(raw) != "string" {
		return "", false
	}
	var value string
	if err := json.Unmarshal(raw, &value); err != nil {
		return "", false
	}
	for _, a := range allowed {
		if value == a {
			return value, true
		}
	}
	return "", false
}

func isNull(raw json.RawMessage) bool { return raw != nil && kindOf(raw) == "null" }

// check returns what is wrong with a string, or noIssue.
type check func(s string) i18n.Text

type textRule struct {
	optional    bool
	typeMessage i18n.Text // for a missing or mistyped member; zero for the validator's own
	trim        bool
	// dropNUL removes U+0000, which PostgreSQL text cannot hold, before the
	// trim and the checks: for free text (a name, a note, a search).
	dropNUL bool
	checks  []check // all are applied, in order
}

// text reads a string member and applies its rule.
func (v *validation) text(name string, rule textRule) (value string, present bool) {
	raw, has := v.members[name]
	kind := "undefined"
	if has {
		kind = kindOf(raw)
	} else if rule.optional {
		return "", false
	}
	if kind != "string" {
		message := rule.typeMessage
		if message == noIssue {
			message = msgWrongType("string", kind)
		}
		v.report(name, message)
		return "", false
	}
	if err := json.Unmarshal(raw, &value); err != nil { // cannot happen: the body is valid JSON and this is a string
		v.report(name, msgWrongType("string", kind))
		return "", false
	}
	if rule.dropNUL {
		value = platform.StripNUL(value)
	}
	if rule.trim {
		value = strings.TrimFunc(value, isJSWhiteSpace)
	}
	for _, c := range rule.checks {
		if message := c(value); message != noIssue {
			v.report(name, message)
		}
	}
	return value, true
}

func (v *validation) optionalText(name string, rule textRule) *string {
	if value, present := v.text(name, rule); present {
		return &value
	}
	return nil
}

// msgIDCharacter is the refusal of an id (or a cursor, which is one) with
// a character no stored id has.
var msgIDCharacter = i18n.T("Identifikatorda ruxsat etilmagan belgi bor.",
	"The identifier contains a character that is not allowed.", "Идентификатор содержит недопустимый символ.")

// noNUL refuses U+0000 in an id: PostgreSQL text cannot hold it, so the
// lookup would fail (a 500) rather than find nothing. Free text loses the
// character instead (textRule.dropNUL, or the service that stores it).
func noNUL(s string) i18n.Text {
	if strings.ContainsRune(s, 0) {
		return msgIDCharacter
	}
	return noIssue
}

// minLength: at least n characters; the message, when given, replaces the
// validator's own.
func minLength(n int, message ...i18n.Text) check {
	m := msgTooShort(n)
	if len(message) > 0 {
		m = message[0]
	}
	return func(s string) i18n.Text {
		if utf16Length(s) < n {
			return m
		}
		return noIssue
	}
}

// maxLength: at most n characters; the message, when given, replaces the
// validator's own.
func maxLength(n int, message ...i18n.Text) check {
	m := msgTooLong(n)
	if len(message) > 0 {
		m = message[0]
	}
	return func(s string) i18n.Text {
		if utf16Length(s) > n {
			return m
		}
		return noIssue
	}
}

// The validator's email rule: the contract's pattern (platform.ValidEmail).
func email(message i18n.Text) check {
	return func(s string) i18n.Text {
		if !platform.ValidEmail(s) {
			return message
		}
		return noIssue
	}
}

// kindOf names the type of a JSON value as the validator's messages do.
func kindOf(raw json.RawMessage) string {
	switch first := bytes.TrimLeft(raw, " \t\r\n"); {
	case len(first) == 0:
		return "undefined"
	case first[0] == '"':
		return "string"
	case first[0] == '{':
		return "object"
	case first[0] == '[':
		return "massiv"
	case first[0] == 't' || first[0] == 'f':
		return "boolean"
	case first[0] == 'n':
		return "null"
	default:
		return "raqam"
	}
}

// utf16Length is a string's length as JavaScript counts it (the schemas'
// limits are in those units).
func utf16Length(s string) int { return platform.UTF16Length(s) }

// isJSWhiteSpace is what JavaScript's String.prototype.trim removes.
func isJSWhiteSpace(r rune) bool { return platform.IsJSWhiteSpace(r) }
