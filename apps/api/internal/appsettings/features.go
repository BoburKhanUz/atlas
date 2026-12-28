package appsettings

// The feature switches (P1.4, docs/plan/P1-admin-insights.md; owner
// decisions of 2026-12-07): three sections the owner can turn off in the
// admin panel, the same for every platform. Each is on unless its stored
// value is "false"; a value that is not valid is ignored (on) and named in
// Policy.Invalid.
//
// The colour profile is off by default (owner decision of 2026-12-28): it is
// on only when stored as "true", and then only on a server whose own flag
// allows it (config.Config.ColorProfile, applied by apppolicy).
//
// SMS sign-in (B9, docs/plan/B9.md; owner decision of
// 2026-12-07), is off by default: it is on only when stored as "true", so a
// missing or invalid value, or a policy that could not be read, leaves the
// phone endpoints closed (each SMS costs money).
//
// The e-mail code at registration (B9, docs/plan/B9-email.md),
// is off by default too: on only when stored as "true", so older apps,
// which send no code, keep registering until the owner turns it on.
//
// The buying advisor (Xarid maslahati, docs/plan/BA2.md; owner
// decision 3 of 2026-12-24), is off by default as well: the owner turns it
// on after the live check on a phone.
const (
	KeyFeatureStylist       = "features.stylist"
	KeyFeatureColorProfile  = "features.colorProfile"
	KeyFeatureVisionAI      = "features.visionAi"
	KeyFeatureOutfitAI      = "features.outfitAi"
	KeyFeatureSMSSignIn     = "features.smsSignIn"
	KeyFeatureEmailCode     = "features.emailVerification"
	KeyFeatureBuyingAdvisor = "features.buyingAdvisor"
)

// FeatureKeys are the switches' keys.
var FeatureKeys = []string{KeyFeatureStylist, KeyFeatureColorProfile, KeyFeatureVisionAI, KeyFeatureOutfitAI, KeyFeatureSMSSignIn, KeyFeatureEmailCode, KeyFeatureBuyingAdvisor}

// Features say which sections are off, and whether the colour profile, SMS
// sign-in, the e-mail code and the buying advisor are on. The zero value is
// every section on and those four off, so a policy that could not be read
// (apppolicy's fail-open) turns no section off, uses no colour profile,
// opens no SMS sending, asks no registration for a code and takes no
// purchase check.
type Features struct {
	StylistOff, VisionAIOff, OutfitAIOff bool
	ColorProfileOn                       bool
	SMSSignInOn                          bool
	EmailCodeOn                          bool
	BuyingAdvisorOn                      bool
}

// featuresFrom reads the switches: a section is off only when stored as
// "false"; the colour profile, SMS sign-in, the e-mail code and the buying
// advisor are on only when stored as "true".
func featuresFrom(text func(key string) *string) Features {
	is := func(key, want string) bool {
		v := text(key)
		return v != nil && *v == want
	}
	return Features{
		StylistOff: is(KeyFeatureStylist, "false"), VisionAIOff: is(KeyFeatureVisionAI, "false"), OutfitAIOff: is(KeyFeatureOutfitAI, "false"),
		ColorProfileOn: is(KeyFeatureColorProfile, "true"),
		SMSSignInOn:    is(KeyFeatureSMSSignIn, "true"), EmailCodeOn: is(KeyFeatureEmailCode, "true"),
		BuyingAdvisorOn: is(KeyFeatureBuyingAdvisor, "true"),
	}
}
