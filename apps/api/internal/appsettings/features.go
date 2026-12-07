package appsettings

// The feature switches (P1.4, docs/plan/P1-admin-insights.md; owner
// decisions of 2026-12-07): four sections the owner can turn off in the
// admin panel, the same for every platform. Each is on unless its stored
// value is "false"; a value that is not valid is ignored (on) and named in
// Policy.Invalid.
//
// The fifth switch, SMS sign-in (B9, docs/plan/B9.md; owner decision of
// 2026-12-07), is off by default: it is on only when stored as "true", so a
// missing or invalid value, or a policy that could not be read, leaves the
// phone endpoints closed (each SMS costs money).
const (
	KeyFeatureStylist      = "features.stylist"
	KeyFeatureColorProfile = "features.colorProfile"
	KeyFeatureVisionAI     = "features.visionAi"
	KeyFeatureOutfitAI     = "features.outfitAi"
	KeyFeatureSMSSignIn    = "features.smsSignIn"
)

// FeatureKeys are the switches' keys.
var FeatureKeys = []string{KeyFeatureStylist, KeyFeatureColorProfile, KeyFeatureVisionAI, KeyFeatureOutfitAI, KeyFeatureSMSSignIn}

// Features say which sections are off, and whether SMS sign-in is on. The
// zero value is every section on and SMS sign-in off, so a policy that
// could not be read (apppolicy's fail-open) turns no section off and opens
// no SMS sending.
type Features struct {
	StylistOff, ColorProfileOff, VisionAIOff, OutfitAIOff bool
	SMSSignInOn                                           bool
}

// featuresFrom reads the switches: a section is off only when stored as
// "false", SMS sign-in on only when stored as "true".
func featuresFrom(text func(key string) *string) Features {
	is := func(key, want string) bool {
		v := text(key)
		return v != nil && *v == want
	}
	return Features{
		StylistOff: is(KeyFeatureStylist, "false"), ColorProfileOff: is(KeyFeatureColorProfile, "false"),
		VisionAIOff: is(KeyFeatureVisionAI, "false"), OutfitAIOff: is(KeyFeatureOutfitAI, "false"),
		SMSSignInOn: is(KeyFeatureSMSSignIn, "true"),
	}
}
