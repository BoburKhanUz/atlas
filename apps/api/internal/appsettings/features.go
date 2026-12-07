package appsettings

// The feature switches (P1.4, docs/plan/P1-admin-insights.md; owner
// decisions of 2026-12-07): four sections the owner can turn off in the
// admin panel, the same for every platform. Each is on unless its stored
// value is "false"; a value that is not valid is ignored (on) and named in
// Policy.Invalid.
const (
	KeyFeatureStylist      = "features.stylist"
	KeyFeatureColorProfile = "features.colorProfile"
	KeyFeatureVisionAI     = "features.visionAi"
	KeyFeatureOutfitAI     = "features.outfitAi"
)

// FeatureKeys are the switches' keys.
var FeatureKeys = []string{KeyFeatureStylist, KeyFeatureColorProfile, KeyFeatureVisionAI, KeyFeatureOutfitAI}

// Features say which sections are off. The zero value is every section on,
// so a policy that could not be read (apppolicy's fail-open) turns nothing
// off.
type Features struct {
	StylistOff, ColorProfileOff, VisionAIOff, OutfitAIOff bool
}

// featuresFrom reads the switches; off only when stored as "false".
func featuresFrom(text func(key string) *string) Features {
	off := func(key string) bool {
		v := text(key)
		return v != nil && *v == "false"
	}
	return Features{
		StylistOff: off(KeyFeatureStylist), ColorProfileOff: off(KeyFeatureColorProfile),
		VisionAIOff: off(KeyFeatureVisionAI), OutfitAIOff: off(KeyFeatureOutfitAI),
	}
}
