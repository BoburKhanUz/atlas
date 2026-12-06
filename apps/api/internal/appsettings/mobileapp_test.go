package appsettings_test

import (
	"slices"
	"strings"
	"testing"
	"time"

	"lookly/internal/appsettings"
	"lookly/internal/appversion"
)

// The mobile app's version policy and maintenance mode
// (docs/plan/P0-app-policy.md): each key's own rule, the policy as read,
// what the gate enforces, and the rules between values.

const (
	playLink  = "https://play.google.com/store/apps/details?id=uz.lookly.app"
	storeLink = "https://apps.apple.com/uz/app/lookly/id6740000000"
)

func TestEachPolicyKeyHasItsOwnRule(t *testing.T) {
	t.Parallel()
	long := func(n int) string { return strings.Repeat("a", n) }
	for _, c := range []struct {
		key, value string
		valid      bool
	}{
		{appsettings.KeyLatestVersion, "1.2.0", true},
		{appsettings.KeyLatestVersion, "0.0.0", true},
		{appsettings.KeyLatestVersion, "9999.9999.9999", true},
		{appsettings.KeyLatestVersion, "1.2.0+15", false},
		{appsettings.KeyLatestVersion, "1.2", false},
		{appsettings.KeyLatestVersion, "01.2.0", false},
		{appsettings.KeyLatestVersion, "10000.0.0", false},
		{appsettings.KeyLatestBuild, "1", true},
		{appsettings.KeyLatestBuild, "999999999", true},
		{appsettings.KeyLatestBuild, "1000000000", false},
		{appsettings.KeyLatestBuild, "0", false},
		{appsettings.KeyLatestBuild, "015", false},
		{appsettings.KeyLatestBuild, "-1", false},
		{appsettings.KeyReleaseNotes, "Yangi obraz tavsiyalari.", true},
		{appsettings.KeyReleaseNotes, "Birinchi qator\nIkkinchi qator: o‘zgarishlar", true},
		{appsettings.KeyReleaseNotes, long(500), true},
		{appsettings.KeyReleaseNotes, long(501), false},
		{appsettings.KeyReleaseNotes, strings.Repeat("😀", 250), true}, // 500 UTF-16 units
		{appsettings.KeyReleaseNotes, strings.Repeat("😀", 251), false},
		{appsettings.KeyReleaseNotes, "   ", false},
		{appsettings.KeyReleaseNotes, "", false},
		{appsettings.KeyReleaseNotes, "tab\there", false},
		{appsettings.KeyReleaseNotes, "bad \xff byte", false},
		{appsettings.KeyMinimumVersion(appsettings.Android), "1.0.0", true},
		{appsettings.KeyMinimumVersion(appsettings.IOS), "1.0", false},
		{appsettings.KeyForceUpdate(appsettings.Android), "true", true},
		{appsettings.KeyForceUpdate(appsettings.IOS), "false", true},
		{appsettings.KeyForceUpdate(appsettings.IOS), "yes", false},
		{appsettings.KeyReleaseStatus(appsettings.Android), "released", true},
		{appsettings.KeyReleaseStatus(appsettings.IOS), "rolling_out", true},
		{appsettings.KeyReleaseStatus(appsettings.IOS), "in_review", true},
		{appsettings.KeyReleaseStatus(appsettings.IOS), "not_released", true},
		{appsettings.KeyReleaseStatus(appsettings.IOS), "live", false},
		{appsettings.KeyMaintenanceEnabled, "true", true},
		{appsettings.KeyMaintenanceEnabled, "1", false},
		{appsettings.KeyMaintenanceMessage, "Texnik ishlar.", true},
		{appsettings.KeyMaintenanceMessage, long(300), true},
		{appsettings.KeyMaintenanceMessage, long(301), false},
		{appsettings.KeyMaintenanceStartsAt, "2026-12-10T21:00:00Z", true},
		{appsettings.KeyMaintenanceEndsAt, "2026-12-10T21:00:00Z", true},
		{appsettings.KeyMaintenanceEndsAt, "2026-12-11T02:00:00+05:00", false}, // stored in UTC only
		{appsettings.KeyMaintenanceEndsAt, "2026-12-10T21:00:00.5Z", false},    // to the second
		{appsettings.KeyMaintenanceEndsAt, "tomorrow", false},
		{"app.windows.forceUpdate", "true", false},
	} {
		if got := appsettings.Valid(c.key, c.value); got != c.valid {
			t.Errorf("Valid(%s, %q) = %v, want %v", c.key, c.value, got, c.valid)
		}
	}
	for _, key := range appsettings.PolicyKeys() {
		if !appsettings.Known(key) {
			t.Errorf("%s is not a known setting", key)
		}
	}
	if appsettings.Known("app.windows.forceUpdate") || appsettings.Known("maintenance.reason") {
		t.Error("an unknown key is known")
	}
}

func TestAStoreLinkIsLooklysOwnPageOnlyWithItsAppID(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		platform appsettings.Platform
		link     string
		matches  bool
	}{
		{appsettings.Android, playLink, true},
		{appsettings.Android, playLink + "&hl=uz", true},
		{appsettings.Android, "https://play.google.com/store/apps/details?id=uz.lookly", false},
		{appsettings.Android, "https://play.google.com/store/apps/details?id=uz.lookly.app&id=other", false},
		{appsettings.Android, "https://play.google.com/store/apps/details?id=x", false},
		{appsettings.Android, "https://play.google.com/x", false},
		{appsettings.Android, storeLink, false},
		{appsettings.IOS, storeLink, true},
		{appsettings.IOS, "https://apps.apple.com/app/id1", true},
		{appsettings.IOS, "https://apps.apple.com/uz/app/lookly", false},
		{appsettings.IOS, "https://apps.apple.com/uz/app/idea", false},
		{appsettings.IOS, playLink, false},
	} {
		if got := appsettings.StoreLinkMatchesApp(c.platform, c.link); got != c.matches {
			t.Errorf("%s %s: %v, want %v", c.platform, c.link, got, c.matches)
		}
	}
}

// released is a complete, valid policy with force update on for Android:
// what a Super Admin saves before raising the minimum.
func released() map[string]string {
	return map[string]string{
		appsettings.KeyLatestVersion:                       "1.2.0",
		appsettings.KeyLatestBuild:                         "15",
		appsettings.KeyReleaseNotes:                        "Yangi obraz tavsiyalari.",
		appsettings.KeyGooglePlayURL:                       playLink,
		appsettings.KeyMinimumVersion(appsettings.Android): "1.1.0",
		appsettings.KeyForceUpdate(appsettings.Android):    "true",
		appsettings.KeyReleaseStatus(appsettings.Android):  "released",
		appsettings.KeyReleaseStatus(appsettings.IOS):      "in_review",
		appsettings.KeyMinimumVersion(appsettings.IOS):     "1.0.0",
		appsettings.KeyForceUpdate(appsettings.IOS):        "false",
		appsettings.KeyMaintenanceEnabled:                  "false",
	}
}

func with(values map[string]string, changes ...string) map[string]string {
	out := map[string]string{}
	for k, v := range values {
		out[k] = v
	}
	for i := 0; i+1 < len(changes); i += 2 {
		if changes[i+1] == "<unset>" {
			delete(out, changes[i])
		} else {
			out[changes[i]] = changes[i+1]
		}
	}
	return out
}

func text(v *appversion.Version) string {
	if v == nil {
		return "<none>"
	}
	return v.String()
}

func TestTheGateEnforcesAPlatformsMinimumOnlyWhileItsForceUpdateHolds(t *testing.T) {
	t.Parallel()
	android, ios := appsettings.Android, appsettings.IOS
	for _, c := range []struct {
		name         string
		values       map[string]string
		android, ios string // the enforced minimums; "<none>" for none
		invalid      []string
	}{
		{"nothing stored", map[string]string{}, "<none>", "<none>", nil},
		{"a complete policy: Android only", released(), "1.1.0", "<none>", nil},
		{"force update off", with(released(), appsettings.KeyForceUpdate(android), "false"), "<none>", "<none>", nil},
		{"no minimum", with(released(), appsettings.KeyMinimumVersion(android), "<unset>"), "<none>", "<none>", []string{appsettings.KeyForceUpdate(android)}},
		{"not released", with(released(), appsettings.KeyReleaseStatus(android), "rolling_out"), "<none>", "<none>", []string{appsettings.KeyForceUpdate(android)}},
		{"no store link", with(released(), appsettings.KeyGooglePlayURL, "<unset>"), "<none>", "<none>", []string{appsettings.KeyForceUpdate(android)}},
		{"a store link that is not Lookly's page", with(released(), appsettings.KeyGooglePlayURL, "https://play.google.com/x"), "<none>", "<none>", []string{appsettings.KeyForceUpdate(android)}},
		{"no released version", with(released(), appsettings.KeyLatestVersion, "<unset>"), "<none>", "<none>", []string{appsettings.KeyForceUpdate(android)}},
		{"the minimum above the released version", with(released(), appsettings.KeyMinimumVersion(android), "1.3.0"), "<none>", "<none>", []string{appsettings.KeyForceUpdate(android)}},
		{"a minimum not valid as stored", with(released(), appsettings.KeyMinimumVersion(android), "1.1"), "<none>", "<none>", []string{appsettings.KeyForceUpdate(android), appsettings.KeyMinimumVersion(android)}},
		{"iOS on, its own values", with(released(),
			appsettings.KeyAppStoreURL, storeLink, appsettings.KeyReleaseStatus(ios), "released", appsettings.KeyForceUpdate(ios), "true",
			appsettings.KeyForceUpdate(android), "false"), "<none>", "1.0.0", nil},
		{"both on", with(released(),
			appsettings.KeyAppStoreURL, storeLink, appsettings.KeyReleaseStatus(ios), "released", appsettings.KeyForceUpdate(ios), "true"), "1.1.0", "1.0.0", nil},
	} {
		p := appsettings.PolicyFrom(c.values)
		if got := text(p.EnforcedMinimum(android)); got != c.android {
			t.Errorf("%s: Android %s, want %s", c.name, got, c.android)
		}
		if got := text(p.EnforcedMinimum(ios)); got != c.ios {
			t.Errorf("%s: iOS %s, want %s", c.name, got, c.ios)
		}
		if !slices.Equal(p.Invalid, c.invalid) {
			t.Errorf("%s: invalid %v, want %v", c.name, p.Invalid, c.invalid)
		}
	}
}

func TestThePolicyAsRead(t *testing.T) {
	t.Parallel()
	p := appsettings.PolicyFrom(released())
	if text(p.LatestVersion) != "1.2.0" || p.LatestBuild == nil || *p.LatestBuild != 15 || p.ReleaseNotes == nil || *p.ReleaseNotes != "Yangi obraz tavsiyalari." {
		t.Errorf("common: %v %v %v", p.LatestVersion, p.LatestBuild, p.ReleaseNotes)
	}
	if text(p.Offered(appsettings.Android)) != "1.2.0" || p.Offered(appsettings.IOS) != nil {
		t.Errorf("offered: Android %v, iOS %v; want 1.2.0 and none (in review)", p.Offered(appsettings.Android), p.Offered(appsettings.IOS))
	}
	if p.Android.StoreURL == nil || *p.Android.StoreURL != playLink || p.IOS.StoreURL != nil {
		t.Errorf("store links: %v %v", p.Android.StoreURL, p.IOS.StoreURL)
	}
	empty := appsettings.PolicyFrom(map[string]string{})
	if empty.Android.Status != appsettings.StatusNotReleased || empty.IOS.Status != appsettings.StatusNotReleased || empty.Android.ForceUpdate || empty.Maintenance.Enabled {
		t.Errorf("nothing stored: %+v", empty)
	}
}

func TestTheMaintenanceStateAtAMoment(t *testing.T) {
	t.Parallel()
	at := func(s string) *time.Time {
		v, err := time.Parse(time.RFC3339, s)
		if err != nil {
			t.Fatal(err)
		}
		return &v
	}
	now := *at("2026-12-10T21:00:00Z")
	for _, c := range []struct {
		name string
		m    appsettings.Maintenance
		want appsettings.MaintenanceState
	}{
		{"not enabled", appsettings.Maintenance{StartsAt: at("2026-12-10T20:00:00Z")}, appsettings.MaintenanceOff},
		{"enabled, no times", appsettings.Maintenance{Enabled: true}, appsettings.MaintenanceActive},
		{"start ahead", appsettings.Maintenance{Enabled: true, StartsAt: at("2026-12-10T21:00:01Z")}, appsettings.MaintenanceScheduled},
		{"start reached", appsettings.Maintenance{Enabled: true, StartsAt: at("2026-12-10T21:00:00Z")}, appsettings.MaintenanceActive},
		{"end ahead", appsettings.Maintenance{Enabled: true, EndsAt: at("2026-12-10T21:00:01Z")}, appsettings.MaintenanceActive},
		{"end reached", appsettings.Maintenance{Enabled: true, EndsAt: at("2026-12-10T21:00:00Z")}, appsettings.MaintenanceEnded},
		{"no end: it lasts", appsettings.Maintenance{Enabled: true, StartsAt: at("2020-01-01T00:00:00Z")}, appsettings.MaintenanceActive},
	} {
		if got := c.m.State(now); got != c.want {
			t.Errorf("%s: %s, want %s", c.name, got, c.want)
		}
	}
	// Enabled without its message: ignored (nothing to show), and named.
	p := appsettings.PolicyFrom(map[string]string{appsettings.KeyMaintenanceEnabled: "true"})
	if p.Maintenance.Enabled || !slices.Equal(p.Invalid, []string{appsettings.KeyMaintenanceEnabled}) {
		t.Errorf("enabled without a message: %+v %v", p.Maintenance, p.Invalid)
	}
}

func TestTheRulesBetweenValues(t *testing.T) {
	t.Parallel()
	now := time.Date(2026, 12, 10, 21, 0, 0, 0, time.UTC)
	android := appsettings.Android
	for _, c := range []struct {
		name   string
		values map[string]string
		want   []string
	}{
		{"a complete policy", released(), nil},
		{"V5: force without a minimum", with(released(), appsettings.KeyMinimumVersion(android), "<unset>"), []string{"V5-minimum(android)"}},
		{"V5: force without a store link", with(released(), appsettings.KeyGooglePlayURL, "<unset>"), []string{"V5-store(android)"}},
		{"V5: force while rolling out", with(released(), appsettings.KeyReleaseStatus(android), "rolling_out"), []string{"V5-status(android)"}},
		{"V5: force without a released version (and V6)", with(released(), appsettings.KeyLatestVersion, "<unset>"), []string{"V5-latest(android)", "V6(android)", "V6(ios)"}},
		{"V6: a minimum above the released version", with(released(), appsettings.KeyForceUpdate(android), "false", appsettings.KeyMinimumVersion(android), "1.2.1"), []string{"V6(android)"}},
		{"V6: equal is allowed", with(released(), appsettings.KeyMinimumVersion(android), "1.2.0"), nil},
		{"V9: enabled without a message", map[string]string{appsettings.KeyMaintenanceEnabled: "true"}, []string{"V9"}},
		{"V9: off without a message is fine", map[string]string{appsettings.KeyMaintenanceEnabled: "false"}, nil},
		{"V10: the end before the start", map[string]string{appsettings.KeyMaintenanceStartsAt: "2026-12-11T10:00:00Z", appsettings.KeyMaintenanceEndsAt: "2026-12-11T09:00:00Z"}, []string{"V10-order"}},
		{"V10: the end equal to the start", map[string]string{appsettings.KeyMaintenanceStartsAt: "2026-12-11T10:00:00Z", appsettings.KeyMaintenanceEndsAt: "2026-12-11T10:00:00Z"}, []string{"V10-order"}},
		{"V10: the end past", map[string]string{appsettings.KeyMaintenanceEndsAt: "2026-12-10T21:00:00Z"}, []string{"V10-future[2026-12-10T21:00:00Z]"}},
		{"V10: the end ahead", map[string]string{appsettings.KeyMaintenanceEndsAt: "2026-12-10T21:00:01Z"}, nil},
	} {
		var got []string
		for _, v := range appsettings.Violations(c.values, now) {
			got = append(got, v.String())
		}
		if !slices.Equal(got, c.want) {
			t.Errorf("%s: %v, want %v", c.name, got, c.want)
		}
	}
}

func TestAStoredTimeIsUTCToTheSecond(t *testing.T) {
	t.Parallel()
	local := time.Date(2026, 12, 11, 2, 0, 0, 900_000_000, time.FixedZone("Tashkent", 5*3600))
	if got := appsettings.TimeValue(local); got != "2026-12-10T21:00:00Z" {
		t.Errorf("TimeValue %s", got)
	}
	if got, ok := appsettings.TimeFrom("2026-12-10T21:00:00Z"); !ok || !got.Equal(time.Date(2026, 12, 10, 21, 0, 0, 0, time.UTC)) {
		t.Errorf("TimeFrom %v %v", got, ok)
	}
}
