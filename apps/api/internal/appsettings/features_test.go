package appsettings_test

import (
	"slices"
	"testing"

	"lookly/internal/appsettings"
)

// Each switch is on unless stored as "false"; a value that is not valid is
// ignored (on) and named (P1.4).
func TestTheFeatureSwitchesAreOnUnlessTurnedOff(t *testing.T) {
	t.Parallel()
	if got := appsettings.PolicyFrom(nil).Features; got != (appsettings.Features{}) {
		t.Errorf("nothing stored: %+v", got)
	}
	p := appsettings.PolicyFrom(map[string]string{
		appsettings.KeyFeatureStylist: "false", appsettings.KeyFeatureColorProfile: "true",
		appsettings.KeyFeatureVisionAI: "false", appsettings.KeyFeatureOutfitAI: "off",
	})
	if want := (appsettings.Features{StylistOff: true, VisionAIOff: true}); p.Features != want {
		t.Errorf("features %+v, want %+v", p.Features, want)
	}
	if !slices.Contains(p.Invalid, appsettings.KeyFeatureOutfitAI) {
		t.Errorf("invalid %v", p.Invalid)
	}
	for _, key := range appsettings.FeatureKeys {
		if !appsettings.Known(key) || !appsettings.Valid(key, "true") || !appsettings.Valid(key, "false") || appsettings.Valid(key, "yes") {
			t.Errorf("%s: known/valid", key)
		}
		if !slices.Contains(appsettings.PolicyKeys(), key) {
			t.Errorf("%s is not read with the policy", key)
		}
	}
}
