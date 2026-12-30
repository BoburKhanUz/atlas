package httpapi

import (
	"bytes"
	"encoding/json"
	"math"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"time"

	"lookly/internal/admin"
	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/config"
	"lookly/internal/i18n"
)

// The admin panel's request bodies (B8). Like the app's bodies, a member
// the contract does not name is ignored, and the canonical form the
// generated decoder reads holds the named ones only.

var msgAdminCode = i18n.T("Kod 6 ta raqamdan iborat bo‘lsin", "The code must be 6 digits", "Код должен состоять из 6 цифр")

// adminCodeCheck: exactly six ASCII digits.
func adminCodeCheck(s string) i18n.Text {
	if len(s) != 6 {
		return msgAdminCode
	}
	for i := range len(s) {
		if s[i] < '0' || s[i] > '9' {
			return msgAdminCode
		}
	}
	return noIssue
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
	out.CurrentPassword, _ = v.text("currentPassword", textRule{checks: []check{minLength(1, admin.MsgWrongPassword), maxLength(200)}})
	out.NewPassword, _ = v.text("newPassword", textRule{checks: []check{minLength(1, admin.MsgNewPassword), maxLength(200, admin.MsgNewPassword)}})
	out.Code, _ = v.text("code", adminCodeRule)
	return v.result(out)
}

// AdminPeriodQuery is the query of the pages that show a period (GET
// /api/admin/v1/dashboard, /ai, /wardrobe and /outfits): the period, "7d"
// when absent.
func AdminPeriodQuery(query url.Values) (url.Values, *apierr.Error) {
	v := &validation{issues: new([]apierr.Detail), members: map[string]json.RawMessage{}}
	if values, ok := query["period"]; ok {
		encoded, _ := json.Marshal(values[0]) // a string always encodes
		v.members["period"] = encoded
	}
	section := map[string]any{}
	v.choice(section, "period", admin.AIPeriodKeys(), false)
	if issues := *v.issues; len(issues) > 0 {
		return nil, apierr.Validation(issues[0].Message, issues[:min(len(issues), 20)]...)
	}
	period, ok := section["period"].(string)
	if !ok {
		period = "7d"
	}
	return url.Values{"period": {period}}, nil
}

// msgAdminSearch: a search shorter than three characters would list
// almost everyone by a fragment of their address.
var msgAdminSearch = i18n.T("Qidirish uchun kamida 3 ta belgi kiriting", "Enter at least 3 characters to search", "Для поиска введите не менее 3 символов")

// AdminUsersQuery is the query of GET /api/admin/v1/users: the search
// (trimmed, at least 3 and at most 254 characters), the status, the sign-up
// period and the page; absent members take the contract's defaults.
func AdminUsersQuery(query url.Values) (url.Values, *apierr.Error) {
	v := &validation{issues: new([]apierr.Detail), members: map[string]json.RawMessage{}}
	for _, name := range []string{"search", "status", "joined"} {
		if values, ok := query[name]; ok {
			encoded, _ := json.Marshal(values[0]) // a string always encodes
			v.members[name] = encoded
		}
	}
	out := url.Values{}
	if search, present := v.text("search", textRule{optional: true, dropNUL: true, trim: true, checks: []check{minLength(3, msgAdminSearch), maxLength(254)}}); present {
		out.Set("search", search)
	}
	section := map[string]any{}
	v.choice(section, "status", []string{"all", "active", "blocked"}, false)
	v.choice(section, "joined", []string{"all", "7d", "30d", "90d"}, false)
	for _, name := range []string{"status", "joined"} {
		value, ok := section[name].(string)
		if !ok {
			value = "all"
		}
		out.Set(name, value)
	}
	page := 1
	if values, ok := query["page"]; ok {
		if n, ok := v.coercedInteger("page", values[0], 1, 10000); ok {
			page = n
		}
	}
	out.Set("page", strconv.Itoa(page))
	if issues := *v.issues; len(issues) > 0 {
		return nil, apierr.Validation(issues[0].Message, issues[:min(len(issues), 20)]...)
	}
	return out, nil
}

// The audit log's query messages.
var (
	msgAuditCustomDates = i18n.T("O‘z davri uchun boshlanish va tugash sanasini kiriting",
		"For a custom period, enter the start and end dates", "Для своего периода укажите даты начала и окончания")
	msgAuditDatesAlone = i18n.T("Sanalar faqat o‘z davri bilan beriladi",
		"Dates are given only with a custom period", "Даты указываются только для своего периода")
	msgAuditDate  = i18n.T("Sanani YYYY-MM-DD ko‘rinishida kiriting", "Enter the date as YYYY-MM-DD", "Укажите дату в формате YYYY-MM-DD")
	msgAuditRange = i18n.T("Tugash sanasi boshlanishidan oldin bo‘lmasin va undan 731 kundan oshmasin",
		"The end date must not be before the start date or more than 731 days after it",
		"Дата окончания не должна быть раньше даты начала или позже неё более чем на 731 день")
)

// auditMaxDays is how far a custom period's last day may be from its first:
// two years and a leap day, the log's whole retention.
const auditMaxDays = 731

// AdminAuditQuery is the query of GET /api/admin/v1/audit: the admin, the
// action, the period (a custom one with its two days, which no other period
// takes), the target's e-mail (trimmed and lowercased, matched whole) and
// the page; absent members take the contract's defaults.
func AdminAuditQuery(query url.Values) (url.Values, *apierr.Error) {
	v := &validation{issues: new([]apierr.Detail), members: map[string]json.RawMessage{}}
	for _, name := range []string{"admin", "action", "period", "from", "to", "target"} {
		if values, ok := query[name]; ok {
			encoded, _ := json.Marshal(values[0]) // a string always encodes
			v.members[name] = encoded
		}
	}
	out := url.Values{}
	if id, present := v.text("admin", textRule{optional: true, trim: true, checks: []check{minLength(1), maxLength(64), noNUL}}); present {
		out.Set("admin", id)
	}
	if target, present := v.text("target", textRule{optional: true, dropNUL: true, trim: true, checks: []check{minLength(3, msgAdminSearch), maxLength(254)}}); present {
		out.Set("target", strings.ToLower(target))
	}
	section := map[string]any{}
	v.choice(section, "action", admin.AuditActions(), false)
	v.choice(section, "period", []string{"all", "today", "7d", "30d", "custom"}, false)
	if action, ok := section["action"].(string); ok {
		out.Set("action", action)
	}
	period, ok := section["period"].(string)
	if !ok {
		period = "all"
	}
	out.Set("period", period)
	_, hasFrom := query["from"]
	_, hasTo := query["to"]
	switch {
	case period == "custom" && (!hasFrom || !hasTo):
		v.report("period", msgAuditCustomDates)
	case period != "custom" && (hasFrom || hasTo):
		v.report("period", msgAuditDatesAlone)
	case period == "custom":
		from, fromOK := auditDay(v, "from", query.Get("from"))
		to, toOK := auditDay(v, "to", query.Get("to"))
		if fromOK && toOK {
			if to.Before(from) || to.After(from.AddDate(0, 0, auditMaxDays)) {
				v.report("to", msgAuditRange)
			}
			out.Set("from", from.Format(time.DateOnly))
			out.Set("to", to.Format(time.DateOnly))
		}
	}
	page := 1
	if values, ok := query["page"]; ok {
		if n, ok := v.coercedInteger("page", values[0], 1, 10000); ok {
			page = n
		}
	}
	out.Set("page", strconv.Itoa(page))
	if issues := *v.issues; len(issues) > 0 {
		return nil, apierr.Validation(issues[0].Message, issues[:min(len(issues), 20)]...)
	}
	return out, nil
}

// auditDay reads a calendar day written YYYY-MM-DD; a day that does not
// exist (2026-02-30) is refused.
func auditDay(v *validation, name, raw string) (time.Time, bool) {
	day, err := time.Parse(time.DateOnly, raw)
	if err != nil || day.Format(time.DateOnly) != raw {
		v.report(name, msgAuditDate)
		return time.Time{}, false
	}
	return day, true
}

// AdminBlockBody is the body of POST /api/admin/v1/users/{id}/block: a
// reason (required, one of admin.BlockReasons) and an optional note, a
// string of at most admin.MaxBlockNote characters (trimmed) or null.
func AdminBlockBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	if _, has := v.members["reason"]; has {
		v.choice(out, "reason", admin.BlockReasons, false)
	} else {
		v.report("reason", msgNotOneOf(admin.BlockReasons))
	}
	v.nullableText(out, "note", admin.MaxBlockNote)
	return v.result(out)
}

// msgPremiumEndReason: the reason of an ended Premium is required.
var msgPremiumEndReason = i18n.T("Sababini yozing (500 belgigacha)", "Write the reason (up to 500 characters)", "Укажите причину (до 500 символов)")

// AdminEndPremiumBody is the body of POST
// /api/admin/v1/users/{id}/subscription/end: the reason, trimmed, 1 to
// admin.MaxPremiumEndReason characters.
func AdminEndPremiumBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	out["reason"], _ = v.text("reason", textRule{typeMessage: msgPremiumEndReason, trim: true, checks: []check{minLength(1, msgPremiumEndReason), maxLength(admin.MaxPremiumEndReason, msgPremiumEndReason)}})
	return v.result(out)
}

// AdminRoleBody is the body of POST /api/admin/v1/admins/{id}/role: the
// new role.
func AdminRoleBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	roles := []string{string(admin.SuperAdmin), string(admin.Admin)}
	if _, has := v.members["role"]; has {
		v.choice(out, "role", roles, false)
	} else {
		v.report("role", msgNotOneOf(roles))
	}
	return v.result(out)
}

// AdminAddBody is the body of POST /api/admin/v1/admins: the e-mail, the
// name (trimmed; the service drops NUL and checks it again) and the role.
func AdminAddBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	out["email"], _ = v.text("email", textRule{typeMessage: msgInvalidEmail, checks: []check{email(msgInvalidEmail), maxLength(254, msgInvalidEmail)}})
	out["name"], _ = v.text("name", textRule{typeMessage: admin.MsgAdminName, trim: true, checks: []check{minLength(1, admin.MsgAdminName), maxLength(admin.MaxNameLength, admin.MsgAdminName)}})
	roles := []string{string(admin.SuperAdmin), string(admin.Admin)}
	if _, has := v.members["role"]; has {
		v.choice(out, "role", roles, false)
	} else {
		v.report("role", msgNotOneOf(roles))
	}
	return v.result(out)
}

// AdminInviteBody is the body of POST /api/admin/v1/auth/invite. The new
// password's own rule (admin.AcceptablePassword) is the service's.
func AdminInviteBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		Token    string `json:"token"`
		Password string `json:"password"`
	}
	out.Token, _ = v.text("token", textRule{typeMessage: admin.MsgInviteInvalid, checks: []check{minLength(1, admin.MsgInviteInvalid), maxLength(200, admin.MsgInviteInvalid)}})
	out.Password, _ = v.text("password", textRule{typeMessage: admin.MsgNewPassword, checks: []check{minLength(1, admin.MsgNewPassword), maxLength(200, admin.MsgNewPassword)}})
	return v.result(out)
}

// AdminDeleteUserBody is the body of POST /api/admin/v1/users/{id}/delete:
// the e-mail the Super Admin typed to confirm and their authenticator's
// code (whether they are right is the service's check).
func AdminDeleteUserBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		Email string `json:"email"`
		Code  string `json:"code"`
	}
	out.Email, _ = v.text("email", textRule{typeMessage: admin.MsgEmailRequired, checks: []check{minLength(1, admin.MsgEmailRequired), maxLength(254, admin.MsgEmailMismatch)}})
	out.Code, _ = v.text("code", adminCodeRule)
	return v.result(out)
}

// telegramBotName is a bot's username as BotFather takes it, with or
// without the @.
var telegramBotName = regexp.MustCompile(`^@?[A-Za-z0-9_]{5,32}$`)

// AdminTelegramBody is the body of PUT /api/admin/v1/telegram: the bot's
// name (the @ dropped), its token and the authenticator's code. Whether the
// token is one is the service's check.
func AdminTelegramBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	var out struct {
		Username string `json:"username"`
		Token    string `json:"token"`
		Code     string `json:"code"`
	}
	out.Username, _ = v.text("username", textRule{typeMessage: admin.MsgTelegramUsername, trim: true, checks: []check{func(s string) i18n.Text {
		if !telegramBotName.MatchString(s) {
			return admin.MsgTelegramUsername
		}
		return noIssue
	}}})
	out.Username = strings.TrimPrefix(out.Username, "@")
	out.Token, _ = v.text("token", textRule{typeMessage: admin.MsgTelegramToken, trim: true, checks: []check{minLength(1, admin.MsgTelegramToken), maxLength(200, admin.MsgTelegramToken)}})
	out.Code, _ = v.text("code", adminCodeRule)
	return v.result(out)
}

// AdminSmsBody is the body of PUT /api/admin/v1/sms: the gateway's key (left
// out to keep the one there), the most SMS a day and the authenticator's
// code. Whether the key is one is the service's check.
func AdminSmsBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	if key := v.optionalText("key", textRule{optional: true, typeMessage: admin.MsgSMSKey, trim: true, checks: []check{minLength(1, admin.MsgSMSKey), maxLength(200, admin.MsgSMSKey)}}); key != nil {
		out["key"] = *key
	}
	v.requiredWhole(out, "perDay", 1, config.MaxSMSPerDay, 1, admin.MsgSMSPerDay)
	out["code"], _ = v.text("code", adminCodeRule)
	return v.result(out)
}

// AdminSmsTestBody is the body of POST /api/admin/v1/sms/test-message.
func AdminSmsTestBody(raw []byte) ([]byte, *apierr.Error) {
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

// AdminTelegramSignInBody is the body of PUT /api/admin/v1/telegram/sign-in.
func AdminTelegramSignInBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	for _, name := range []string{"enabled", "ios"} {
		v.requiredBoolean(out, name, msgFeatureSwitch)
	}
	return v.result(out)
}

// AdminTelegramNotificationsBody is the body of PUT
// /api/admin/v1/telegram/notifications.
func AdminTelegramNotificationsBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	v.requiredBoolean(out, "enabled", msgFeatureSwitch)
	kinds := map[string]any{}
	section, ok := v.section("kinds")
	if !ok && len(v.members["kinds"]) == 0 {
		v.report("kinds", msgFeatureSwitch)
	}
	if ok {
		for _, name := range []string{"newSignIn", "premium", "morningOutfit", "garmentAnalysis"} {
			section.requiredBoolean(kinds, name, msgFeatureSwitch)
		}
	}
	out["kinds"] = kinds
	return v.result(out)
}

// Messages of the settings' values (Tizim sozlamalari).
var (
	msgSettingEmail    = i18n.T("E-mail manzili noto‘g‘ri", "The e-mail address is not valid", "Неверный адрес e-mail")
	msgSettingTelegram = i18n.T("Telegram nomi 5–32 ta lotin harfi, raqam yoki _ dan iborat bo‘lsin",
		"The Telegram name must be 5–32 Latin letters, digits or _", "Имя в Telegram должно состоять из 5–32 латинских букв, цифр или _")
	msgSettingURL = i18n.T("Havola https:// bilan boshlanadigan to‘liq manzil bo‘lsin",
		"The link must be a full address starting with https://", "Ссылка должна быть полным адресом, начинающимся с https://")
	msgSettingGooglePlay = i18n.T("Faqat Google Play havolasi qabul qilinadi (https://play.google.com/...)",
		"Only a Google Play link is accepted (https://play.google.com/...)", "Принимается только ссылка на Google Play (https://play.google.com/...)")
	msgSettingAppStore = i18n.T("Faqat App Store havolasi qabul qilinadi (https://apps.apple.com/...)",
		"Only an App Store link is accepted (https://apps.apple.com/...)", "Принимается только ссылка на App Store (https://apps.apple.com/...)")
	msgSettingBudget = i18n.T("Byudjet 1 dan 100 000 gacha butun son (dollar) bo‘lsin",
		"The budget must be a whole number of dollars from 1 to 100 000", "Бюджет должен быть целым числом долларов от 1 до 100 000")
)

// setting reads a required member that is a string or null into out as
// the value to store under key: trimmed; empty or null clears it (nil);
// otherwise normalize (when given) and appsettings.Valid must take it.
func (v *validation) setting(out map[string]any, name, key string, max int, message i18n.Text, normalize func(string) string) {
	raw, has := v.members[name]
	if !has || isNull(raw) {
		if !has {
			v.report(name, message)
		}
		out[name] = nil
		return
	}
	value, present := v.text(name, textRule{typeMessage: message, trim: true, checks: []check{maxLength(max, message)}})
	if !present || utf16Length(value) > max {
		return
	}
	if value == "" {
		out[name] = nil
		return
	}
	if normalize != nil {
		value = normalize(value)
	}
	if !appsettings.Valid(key, value) {
		v.report(name, message)
		return
	}
	out[name] = value
}

// AdminSupportSettingsBody is the body of PUT
// /api/admin/v1/settings/support: the three contacts (a leading "@" of the
// Telegram username is dropped).
func AdminSupportSettingsBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	v.setting(out, "email", appsettings.KeySupportEmail, 254, msgSettingEmail, nil)
	v.setting(out, "telegram", appsettings.KeySupportTelegram, 33, msgSettingTelegram, func(s string) string { return strings.TrimPrefix(s, "@") })
	v.setting(out, "faqUrl", appsettings.KeySupportFAQURL, 2048, msgSettingURL, nil)
	return v.result(out)
}

// AdminStoreSettingsBody is the body of PUT /api/admin/v1/settings/stores:
// the two store links, each on its store's own host.
func AdminStoreSettingsBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	v.setting(out, "googlePlay", appsettings.KeyGooglePlayURL, 2048, msgSettingGooglePlay, nil)
	v.setting(out, "appStore", appsettings.KeyAppStoreURL, 2048, msgSettingAppStore, nil)
	// A link that changes must be Lookly's own page (V12): the service
	// checks it against the stored one.
	return v.result(out)
}

// AdminAIBudgetSettingsBody is the body of PUT
// /api/admin/v1/settings/ai-budget: a whole number of dollars, 1 to 100 000,
// or null.
func AdminAIBudgetSettingsBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	// Not validation.number: the member is required, and every way it can
	// be wrong gets the one message the panel shows.
	member, has := v.members["monthlyBudgetUsd"]
	switch {
	case !has:
		v.report("monthlyBudgetUsd", msgSettingBudget)
	case isNull(member):
		out["monthlyBudgetUsd"] = nil
	case kindOf(member) != "raqam":
		v.report("monthlyBudgetUsd", msgSettingBudget)
	default:
		// A JSON number is always in ParseFloat's syntax; past the largest
		// double it is an infinity, which the range refuses.
		f, _ := strconv.ParseFloat(string(bytes.TrimSpace(member)), 64)
		if f != math.Trunc(f) || f < appsettings.MinAIMonthlyBudget || f > appsettings.MaxAIMonthlyBudget {
			v.report("monthlyBudgetUsd", msgSettingBudget)
		} else {
			out["monthlyBudgetUsd"] = int(f)
		}
	}
	return v.result(out)
}
