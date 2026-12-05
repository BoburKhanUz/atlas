package quota

import "testing"

// The admin card lists Limited with each one's limit: the list and the
// limits must name the same features.
func TestLimitedNamesEveryLimitedFeatureOnce(t *testing.T) {
	seen := map[string]bool{}
	for _, f := range Limited() {
		if seen[string(f)] {
			t.Errorf("%s is listed twice", f)
		}
		seen[string(f)] = true
		if limit, ok := Limit(f); !ok || limit < 1 {
			t.Errorf("%s is listed without a limit (%d, %v)", f, limit, ok)
		}
	}
	if len(seen) != len(limits) {
		t.Errorf("Limited lists %d features, the limits have %d", len(seen), len(limits))
	}
}
