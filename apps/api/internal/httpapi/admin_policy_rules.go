package httpapi

import (
	"bytes"
	"strconv"
	"time"

	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/appversion"
	"lookly/internal/i18n"
)

// Messages of the mobile app's settings (Tizim sozlamalari: Mobil ilova,
// Texnik tanaffus; docs/plan/P0-app-policy.md).
var (
	msgSettingVersion = i18n.T("Versiya 1.2.0 ko‘rinishida bo‘lsin (har bir qism 0–9999, build raqamisiz)",
		"The version must look like 1.2.0 (each part 0–9999, without the build number)",
		"Версия должна иметь вид 1.2.0 (каждая часть 0–9999, без номера сборки)")
	msgSettingBuild = i18n.T("Build raqami 1 dan 999 999 999 gacha butun son bo‘lsin",
		"The build number must be a whole number from 1 to 999 999 999", "Номер сборки должен быть целым числом от 1 до 999 999 999")
	msgSettingNotes = i18n.T("Yangilanish izohi 500 belgidan oshmasin",
		"The release notes must not exceed 500 characters", "Описание обновления не должно превышать 500 символов")
	msgSettingForce = i18n.T("Majburiy yangilash yoqilgan yoki o‘chirilgan bo‘lsin",
		"The forced update must be on or off", "Обязательное обновление должно быть включено или выключено")
	msgSettingMessage = i18n.T("Xabar 300 belgidan oshmasin", "The message must not exceed 300 characters", "Сообщение не должно превышать 300 символов")
	msgSettingEnabled = i18n.T("Tanaffus yoqilgan yoki o‘chirilgan bo‘lsin",
		"The maintenance mode must be on or off", "Режим технических работ должен быть включён или выключен")
	msgFeatureSwitch = i18n.T("Yoqilgan yoki o‘chirilgan bo‘lsin", "Must be on or off", "Должно быть включено или выключено")
	msgSettingTime   = i18n.T("Vaqt to‘liq sana va vaqt bo‘lsin (masalan, 2026-12-10T21:00:00Z)",
		"The time must be a full date and time (for example, 2026-12-10T21:00:00Z)",
		"Время должно быть полной датой и временем (например, 2026-12-10T21:00:00Z)")
)

// version reads a required member that is a version x.y.z or null (an
// empty text is null too) into out.
func (v *validation) version(out map[string]any, name string) {
	raw, has := v.members[name]
	if !has || isNull(raw) {
		if !has {
			v.report(name, msgSettingVersion)
		}
		out[name] = nil
		return
	}
	value, present := v.text(name, textRule{typeMessage: msgSettingVersion, trim: true, checks: []check{maxLength(14, msgSettingVersion)}})
	if !present || utf16Length(value) > 14 {
		return
	}
	if value == "" {
		out[name] = nil
		return
	}
	if _, err := appversion.ParseMinimum(value); err != nil {
		v.report(name, msgSettingVersion)
		return
	}
	out[name] = value
}

// settingText reads a required member that is a text of at most max
// characters or null (an empty text is null too) into out, trimmed, by the
// rule the setting is stored with.
func (v *validation) settingText(out map[string]any, name, key string, max int, message i18n.Text) {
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
	if !appsettings.Valid(key, value) {
		v.report(name, message)
		return
	}
	out[name] = value
}

// requiredBoolean reads a member that must be true or false into out.
func (v *validation) requiredBoolean(out map[string]any, name string, message i18n.Text) {
	raw, has := v.members[name]
	if !has || kindOf(raw) != "boolean" {
		v.report(name, message)
		return
	}
	out[name] = bytes.TrimSpace(raw)[0] == 't'
}

// instant reads a required member that is a date-time (RFC 3339, any
// offset) or null into out, as stored: in UTC, to the second.
func (v *validation) instant(out map[string]any, name string) {
	raw, has := v.members[name]
	if !has || isNull(raw) {
		if !has {
			v.report(name, msgSettingTime)
		}
		out[name] = nil
		return
	}
	value, present := v.text(name, textRule{typeMessage: msgSettingTime, trim: true, checks: []check{maxLength(40, msgSettingTime)}})
	if !present || utf16Length(value) > 40 {
		return
	}
	t, err := time.Parse(time.RFC3339, value)
	if err != nil || t.Year() < 2000 || t.Year() > 9999 {
		v.report(name, msgSettingTime)
		return
	}
	out[name] = appsettings.TimeValue(t)
}

// AdminMobileAppSettingsBody is the body of PUT
// /api/admin/v1/settings/mobile-app: the released version, its build number
// and the release notes, each required and nullable.
func AdminMobileAppSettingsBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	v.version(out, "latestVersion")
	member, has := v.members["latestBuild"]
	switch {
	case !has || kindOf(member) != "raqam" && !isNull(member):
		v.report("latestBuild", msgSettingBuild)
	case isNull(member):
		out["latestBuild"] = nil
	default:
		n, err := strconv.ParseInt(string(bytes.TrimSpace(member)), 10, 64)
		if err != nil || n < 1 || n > appsettings.MaxBuild {
			v.report("latestBuild", msgSettingBuild)
		} else {
			out["latestBuild"] = n
		}
	}
	v.settingText(out, "releaseNotes", appsettings.KeyReleaseNotes, appsettings.MaxReleaseNotes, msgSettingNotes)
	return v.result(out)
}

// AdminPlatformPolicyBody is the body of PUT
// /api/admin/v1/settings/mobile-app/{android,ios}: the minimum version (or
// null), force update and the release status.
func AdminPlatformPolicyBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	v.version(out, "minimumVersion")
	v.requiredBoolean(out, "forceUpdate", msgSettingForce)
	if _, has := v.members["status"]; has {
		v.choice(out, "status", appsettings.ReleaseStatuses, false)
	} else {
		v.report("status", msgNotOneOf(appsettings.ReleaseStatuses))
	}
	return v.result(out)
}

// AdminMaintenanceSettingsBody is the body of PUT
// /api/admin/v1/settings/maintenance: on or off, the message, and an
// optional start and end. The rules between them (a message while on, the
// end after the start and ahead) are the service's.
func AdminMaintenanceSettingsBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	v.requiredBoolean(out, "enabled", msgSettingEnabled)
	v.settingText(out, "message", appsettings.KeyMaintenanceMessage, appsettings.MaxMaintenanceMessage, msgSettingMessage)
	v.instant(out, "startsAt")
	v.instant(out, "endsAt")
	return v.result(out)
}

// AdminFeatureSettingsBody is the body of PUT /api/admin/v1/settings/features
// (P1.4, and SMS sign-in of B9): the five switches, each on or off, and the
// e-mail code's (B9), the buying advisor's (BA2) and the store reviewers'
// sign-in's (RV), which may be left out
// (an admin page released before them): then they are not changed.
func AdminFeatureSettingsBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	for _, name := range []string{"stylist", "colorProfile", "visionAi", "outfitAi", "smsSignIn"} {
		v.requiredBoolean(out, name, msgFeatureSwitch)
	}
	for _, name := range []string{"emailVerification", "buyingAdvisor", "demoSignIn"} {
		if _, present := v.members[name]; present {
			v.requiredBoolean(out, name, msgFeatureSwitch)
		}
	}
	return v.result(out)
}
