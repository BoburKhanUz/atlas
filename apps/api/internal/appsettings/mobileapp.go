package appsettings

import (
	"fmt"
	"net/url"
	"regexp"
	"slices"
	"strings"
	"time"
	"unicode"
	"unicode/utf16"
	"unicode/utf8"

	"lookly/internal/appversion"
)

// The mobile app's version policy and maintenance mode (docs/plan/P0-app-policy.md):
// the released version is common to both platforms; the minimum version, the
// force-update switch and the release status are each platform's own.
const (
	KeyLatestVersion = "app.latestVersion"
	KeyLatestBuild   = "app.latestBuild"
	KeyReleaseNotes  = "app.releaseNotes"

	KeyMaintenanceEnabled  = "maintenance.enabled"
	KeyMaintenanceMessage  = "maintenance.message"
	KeyMaintenanceStartsAt = "maintenance.startsAt"
	KeyMaintenanceEndsAt   = "maintenance.endsAt"
)

// Platform is a mobile platform with a policy of its own.
type Platform string

const (
	Android Platform = "android"
	IOS     Platform = "ios"
)

// Platforms are the platforms, in the order the panel shows them.
var Platforms = []Platform{Android, IOS}

// KeyMinimumVersion, KeyForceUpdate and KeyReleaseStatus are a platform's keys.
func KeyMinimumVersion(p Platform) string { return "app." + string(p) + ".minimumVersion" }
func KeyForceUpdate(p Platform) string    { return "app." + string(p) + ".forceUpdate" }
func KeyReleaseStatus(p Platform) string  { return "app." + string(p) + ".status" }

// StoreKey is the key of the platform's store link (the landing page's).
func StoreKey(p Platform) string {
	if p == IOS {
		return KeyAppStoreURL
	}
	return KeyGooglePlayURL
}

// The release states of latestVersion on a platform.
const (
	StatusNotReleased = "not_released"
	StatusInReview    = "in_review"
	StatusRollingOut  = "rolling_out"
	StatusReleased    = "released"
)

// ReleaseStatuses are the release states, in the panel's order.
var ReleaseStatuses = []string{StatusNotReleased, StatusInReview, StatusRollingOut, StatusReleased}

// AndroidApplicationID is the app's id on Google Play (apps/mobile's
// applicationId; the app's own fallback link names it too).
const AndroidApplicationID = "uz.lookly.app"

// The limits of the texts.
const (
	MaxReleaseNotes       = 500
	MaxMaintenanceMessage = 300
	// MaxBuild is the largest build number (nine digits, as the app's
	// version header carries it).
	MaxBuild = 999_999_999
)

var (
	buildNumber  = regexp.MustCompile(`^[1-9][0-9]{0,8}$`)
	appStoreID   = regexp.MustCompile(`^id[0-9]{1,15}$`)
	mobileAppKey = regexp.MustCompile(`^app\.(latestVersion|latestBuild|releaseNotes|(android|ios)\.(minimumVersion|forceUpdate|status))$`)
)

// PolicyKeys are every key the version policy, the maintenance mode and the
// feature switches (P1.4) are read from, the store links included, sorted.
func PolicyKeys() []string {
	keys := []string{KeyLatestVersion, KeyLatestBuild, KeyReleaseNotes,
		KeyMaintenanceEnabled, KeyMaintenanceMessage, KeyMaintenanceStartsAt, KeyMaintenanceEndsAt,
		KeyGooglePlayURL, KeyAppStoreURL}
	keys = append(keys, FeatureKeys...)
	keys = append(keys, BillingKeys()...)
	for _, p := range Platforms {
		keys = append(keys, KeyMinimumVersion(p), KeyForceUpdate(p), KeyReleaseStatus(p))
	}
	slices.Sort(keys)
	return keys
}

// validPolicyValue is Valid for the keys of this file; known is false for
// any other key.
func validPolicyValue(key, value string) (valid, known bool) {
	if valid, known := validBillingValue(key, value); known {
		return valid, true
	}
	switch key {
	case KeyLatestBuild:
		return buildNumber.MatchString(value), true
	case KeyReleaseNotes:
		return validText(value, MaxReleaseNotes), true
	case KeyMaintenanceEnabled, KeyFeatureStylist, KeyFeatureColorProfile, KeyFeatureVisionAI, KeyFeatureOutfitAI, KeyFeatureSMSSignIn, KeyFeatureEmailCode, KeyFeatureBuyingAdvisor, KeyFeatureTelegramSignIn, KeyFeatureTelegramSignInIOS:
		return value == "true" || value == "false", true
	case KeyMaintenanceMessage:
		return validText(value, MaxMaintenanceMessage), true
	case KeyMaintenanceStartsAt, KeyMaintenanceEndsAt:
		_, ok := TimeFrom(value)
		return ok, true
	}
	m := mobileAppKey.FindStringSubmatch(key)
	if m == nil {
		return false, false
	}
	switch {
	case key == KeyLatestVersion || m[3] == "minimumVersion":
		_, err := appversion.ParseMinimum(value)
		return err == nil, true
	case m[3] == "forceUpdate":
		return value == "true" || value == "false", true
	default: // status
		return slices.Contains(ReleaseStatuses, value), true
	}
}

// validText: 1 to max UTF-16 units (as the contract's maxLength counts),
// not only spaces, valid UTF-8, no control character but the line break.
func validText(s string, max int) bool {
	if strings.TrimSpace(s) == "" || len(utf16.Encode([]rune(s))) > max || !utf8.ValidString(s) {
		return false
	}
	for _, r := range s {
		if r != '\n' && unicode.IsControl(r) {
			return false
		}
	}
	return true
}

// TimeValue is a time as stored: RFC 3339 in UTC, to the second.
func TimeValue(t time.Time) string { return t.UTC().Truncate(time.Second).Format(time.RFC3339) }

// TimeFrom reads a stored time; ok is false for anything TimeValue would
// not write.
func TimeFrom(value string) (time.Time, bool) {
	t, err := time.Parse(time.RFC3339, value)
	if err != nil || TimeValue(t) != value {
		return time.Time{}, false
	}
	return t, true
}

// StoreLinkMatchesApp reports whether a valid store link is Lookly's own
// page: on Google Play the app's id, on the App Store an app id in the path
// (V12). The read side does not require it; a save of the link does.
func StoreLinkMatchesApp(p Platform, link string) bool {
	if !Valid(StoreKey(p), link) {
		return false
	}
	u, err := url.Parse(link)
	if err != nil {
		return false
	}
	if p == Android {
		return u.Path == "/store/apps/details" && u.Query().Get("id") == AndroidApplicationID && len(u.Query()["id"]) == 1
	}
	return slices.ContainsFunc(strings.Split(u.Path, "/"), appStoreID.MatchString)
}

// PlatformPolicy is one platform's policy as stored (each value checked).
type PlatformPolicy struct {
	MinimumVersion *appversion.Version
	ForceUpdate    bool
	Status         string // a ReleaseStatuses value; not_released when not set
	StoreURL       *string
}

// Maintenance is the maintenance mode as stored.
type Maintenance struct {
	Enabled          bool
	Message          *string
	StartsAt, EndsAt *time.Time
}

// MaintenanceState is the maintenance mode at a moment.
type MaintenanceState string

const (
	MaintenanceOff       MaintenanceState = "off"
	MaintenanceScheduled MaintenanceState = "scheduled"
	MaintenanceActive    MaintenanceState = "active"
	MaintenanceEnded     MaintenanceState = "ended"
)

// State is the mode at now: off when not enabled; scheduled before its
// start; ended from its end on; active otherwise. Without an end it never
// ends by itself.
func (m Maintenance) State(now time.Time) MaintenanceState {
	switch {
	case !m.Enabled:
		return MaintenanceOff
	case m.StartsAt != nil && now.Before(*m.StartsAt):
		return MaintenanceScheduled
	case m.EndsAt != nil && !now.Before(*m.EndsAt):
		return MaintenanceEnded
	}
	return MaintenanceActive
}

// Policy is the mobile app's policy as stored: what the panel shows and the
// gate applies. Invalid names the keys whose stored value is not valid
// (ignored, as not set) and the platforms whose force update cannot hold
// (V5; its key is named, and the platform refuses nothing).
type Policy struct {
	LatestVersion *appversion.Version
	LatestBuild   *int
	ReleaseNotes  *string
	Android, IOS  PlatformPolicy
	Maintenance   Maintenance
	Features      Features
	// Billing is the payments' settings (B11).
	Billing Billing
	Invalid []string
}

// Platform is the policy of p.
func (p Policy) Platform(platform Platform) PlatformPolicy {
	if platform == IOS {
		return p.IOS
	}
	return p.Android
}

// EnforcedMinimum is the minimum the gate refuses below on the platform:
// set only while force update is on and the policy holds (V5, V6).
func (p Policy) EnforcedMinimum(platform Platform) *appversion.Version {
	pp := p.Platform(platform)
	if !pp.ForceUpdate || violatesForce(p, platform) != "" || minimumAboveLatest(p, platform) {
		return nil
	}
	return pp.MinimumVersion
}

// Offered is the released version offered on the platform: set only when
// the platform's status is released.
func (p Policy) Offered(platform Platform) *appversion.Version {
	if p.Platform(platform).Status != StatusReleased {
		return nil
	}
	return p.LatestVersion
}

// PolicyFrom reads the policy from stored values (key → value); a value
// that is not valid is ignored and its key named in Invalid.
func PolicyFrom(values map[string]string) Policy {
	var invalid []string
	text := func(key string) *string { return validOf(values, key, &invalid) }
	version := func(key string) *appversion.Version {
		if v := text(key); v != nil {
			parsed, _ := appversion.ParseMinimum(*v)
			return &parsed
		}
		return nil
	}
	flag := func(key string) bool {
		v := text(key)
		return v != nil && *v == "true"
	}
	instant := func(key string) *time.Time {
		if v := text(key); v != nil {
			t, _ := TimeFrom(*v)
			return &t
		}
		return nil
	}
	platform := func(p Platform) PlatformPolicy {
		status := StatusNotReleased
		if v := text(KeyReleaseStatus(p)); v != nil {
			status = *v
		}
		return PlatformPolicy{MinimumVersion: version(KeyMinimumVersion(p)), ForceUpdate: flag(KeyForceUpdate(p)), Status: status, StoreURL: text(StoreKey(p))}
	}
	out := Policy{
		LatestVersion: version(KeyLatestVersion),
		ReleaseNotes:  text(KeyReleaseNotes),
		Android:       platform(Android),
		IOS:           platform(IOS),
		Maintenance: Maintenance{
			Enabled: flag(KeyMaintenanceEnabled), Message: text(KeyMaintenanceMessage),
			StartsAt: instant(KeyMaintenanceStartsAt), EndsAt: instant(KeyMaintenanceEndsAt),
		},
		Features: featuresFrom(text),
		Billing:  billingFrom(text),
	}
	if v := text(KeyLatestBuild); v != nil {
		n := 0
		for _, d := range *v {
			n = n*10 + int(d-'0')
		}
		out.LatestBuild = &n
	}
	for _, p := range Platforms {
		if out.Platform(p).ForceUpdate && (violatesForce(out, p) != "" || minimumAboveLatest(out, p)) {
			invalid = append(invalid, KeyForceUpdate(p))
		}
	}
	// A maintenance mode without its message cannot be shown (V9): it is
	// ignored rather than shown empty.
	if out.Maintenance.Enabled && out.Maintenance.Message == nil {
		out.Maintenance.Enabled = false
		invalid = append(invalid, KeyMaintenanceEnabled)
	}
	out.Invalid = sorted(slices.Compact(sorted(invalid)))
	return out
}

// violatesForce names what force update on the platform lacks (V5): "" when
// nothing.
func violatesForce(p Policy, platform Platform) string {
	pp := p.Platform(platform)
	switch {
	case pp.MinimumVersion == nil:
		return RuleForceNeedsMinimum
	case pp.StoreURL == nil || !StoreLinkMatchesApp(platform, *pp.StoreURL):
		return RuleForceNeedsStore
	case pp.Status != StatusReleased:
		return RuleForceNeedsReleased
	case p.LatestVersion == nil:
		return RuleForceNeedsLatest
	}
	return ""
}

func minimumAboveLatest(p Policy, platform Platform) bool {
	min := p.Platform(platform).MinimumVersion
	return min != nil && (p.LatestVersion == nil || p.LatestVersion.OlderThan(*min))
}

// The rules between values (docs/plan/P0-app-policy.md, Validation).
const (
	RuleForceNeedsMinimum   = "V5-minimum"
	RuleForceNeedsStore     = "V5-store"
	RuleForceNeedsReleased  = "V5-status"
	RuleForceNeedsLatest    = "V5-latest"
	RuleMinimumAboveLatest  = "V6"
	RuleMaintenanceMessage  = "V9"
	RuleMaintenanceOrder    = "V10-order"
	RuleMaintenanceEndAhead = "V10-future"
)

// Violation is a rule between values that stored values break; Platform is
// set for the platform rules.
type Violation struct {
	Rule     string
	Platform Platform
	// Value is the value at fault where the rule is about one (the end of
	// V10-future): a save of another value breaking the rule is a new
	// violation, a save keeping the stored one is not.
	Value string
}

func (v Violation) String() string {
	switch {
	case v.Value != "":
		return fmt.Sprintf("%s[%s]", v.Rule, v.Value)
	case v.Platform == "":
		return v.Rule
	}
	return fmt.Sprintf("%s(%s)", v.Rule, v.Platform)
}

// Violations are the rules between values that values (key → value, each
// valid for its key) break, the time rule V10-future at now included; nil
// when none.
func Violations(values map[string]string, now time.Time) []Violation {
	p := PolicyFrom(values)
	var out []Violation
	for _, platform := range Platforms {
		if p.Platform(platform).ForceUpdate {
			if rule := violatesForce(p, platform); rule != "" {
				out = append(out, Violation{Rule: rule, Platform: platform})
			}
		}
		if p.Platform(platform).MinimumVersion != nil && minimumAboveLatest(p, platform) {
			out = append(out, Violation{Rule: RuleMinimumAboveLatest, Platform: platform})
		}
	}
	m := p.Maintenance
	if values[KeyMaintenanceEnabled] == "true" && m.Message == nil {
		out = append(out, Violation{Rule: RuleMaintenanceMessage})
	}
	if m.StartsAt != nil && m.EndsAt != nil && !m.StartsAt.Before(*m.EndsAt) {
		out = append(out, Violation{Rule: RuleMaintenanceOrder})
	}
	if m.EndsAt != nil && !now.Before(*m.EndsAt) {
		out = append(out, Violation{Rule: RuleMaintenanceEndAhead, Value: TimeValue(*m.EndsAt)})
	}
	return out
}
