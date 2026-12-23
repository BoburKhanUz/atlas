package appsettings_test

import (
	"testing"

	"lookly/internal/ai"
	"lookly/internal/appsettings"
	"lookly/internal/quota"
)

// The free tier's default limits are the server's own (quota's): one
// definition, so a change to quota's limits changes both.
func TestTheFreeTiersDefaultsAreTheServersOwnLimits(t *testing.T) {
	t.Parallel()
	limited := map[string]bool{}
	for _, f := range quota.Limited() {
		limited[string(f)] = true
	}
	if len(limited) != len(appsettings.LimitKinds) {
		t.Fatalf("quota limits %v, the tiers %v", quota.Limited(), appsettings.LimitKinds)
	}
	for _, kind := range appsettings.LimitKinds {
		own, ok := quota.Limit(ai.Feature(kind))
		if !ok || !limited[kind] {
			t.Errorf("%s has no limit of its own", kind)
		}
		if got := (appsettings.Billing{}).Limit(appsettings.TierFree, kind); got != own {
			t.Errorf("the free tier's default %s: %d, want quota's %d", kind, got, own)
		}
		if got := appsettings.PolicyFrom(nil).Billing.Limit(appsettings.TierFree, kind); got != own {
			t.Errorf("nothing stored, the free tier's %s: %d, want %d", kind, got, own)
		}
		if premium := (appsettings.Billing{}).Limit(appsettings.TierPremium, kind); premium < own {
			t.Errorf("Premium's default %s (%d) is below the free tier's (%d)", kind, premium, own)
		}
	}
}
