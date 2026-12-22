package httpapi

import (
	"bytes"
	"strconv"
	"time"

	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/appversion"
)

// Messages of the mobile app's settings (Tizim sozlamalari: Mobil ilova,
// Texnik tanaffus; docs/plan/P0-app-policy.md).
const (
	msgSettingVersion = "Versiya 1.2.0 ko‘rinishida bo‘lsin (har bir qism 0–9999, build raqamisiz)"
	msgSettingBuild   = "Build raqami 1 dan 999 999 999 gacha butun son bo‘lsin"
	msgSettingNotes   = "Yangilanish izohi 500 belgidan oshmasin"
	msgSettingForce   = "Majburiy yangilash yoqilgan yoki o‘chirilgan bo‘lsin"
	msgSettingMessage = "Xabar 300 belgidan oshmasin"
	msgSettingEnabled = "Tanaffus yoqilgan yoki o‘chirilgan bo‘lsin"
	msgFeatureSwitch  = "Yoqilgan yoki o‘chirilgan bo‘lsin"
	msgSettingTime    = "Vaqt to‘liq sana va vaqt bo‘lsin (masalan, 2026-12-10T21:00:00Z)"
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
func (v *validation) settingText(out map[string]any, name, key string, max int, message string) {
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
func (v *validation) requiredBoolean(out map[string]any, name, message string) {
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
// e-mail code's (B9), which may be left out (an admin page released before
// it): then it is not changed.
func AdminFeatureSettingsBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	for _, name := range []string{"stylist", "colorProfile", "visionAi", "outfitAi", "smsSignIn"} {
		v.requiredBoolean(out, name, msgFeatureSwitch)
	}
	if _, present := v.members["emailVerification"]; present {
		v.requiredBoolean(out, "emailVerification", msgFeatureSwitch)
	}
	return v.result(out)
}
