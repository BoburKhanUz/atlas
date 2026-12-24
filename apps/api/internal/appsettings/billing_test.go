package appsettings_test

import (
	"testing"

	"lookly/internal/ai"
	"lookly/internal/appsettings"
	"lookly/internal/quota"
)

// The free tier's default limits are the server's own (quota's): one
// definition, so a change to quota's limits changes both. The purchase
// check is the one exception (owner decision 2 of 2026-12-24): 5 while
// payments are off, 3 for the free tier, 20 for Premium.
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
		if kind == appsettings.LimitPurchaseCheck {
			if own != 5 || appsettings.OwnLimits()[kind] != 5 {
				t.Errorf("the purchase check's own limit %d, want 5", own)
			}
			own = 3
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

// The purchase check's defaults (owner decisions of 2026-12-24): free 3,
// Premium 20, Premium-only.
func TestThePurchaseChecksDefaults(t *testing.T) {
	t.Parallel()
	b := appsettings.PolicyFrom(nil).Billing
	if free, premium := b.Limit(appsettings.TierFree, appsettings.LimitPurchaseCheck), b.Limit(appsettings.TierPremium, appsettings.LimitPurchaseCheck); free != 3 || premium != 20 {
		t.Errorf("free %d, Premium %d", free, premium)
	}
	if !b.IsPremiumOnly(appsettings.PremiumBuyingAdvisor) {
		t.Error("the buying advisor is not Premium-only by default")
	}
	stored := appsettings.PolicyFrom(map[string]string{
		appsettings.KeyTierLimit(appsettings.TierFree, appsettings.LimitPurchaseCheck): "7",
		appsettings.KeyPremiumOnly(appsettings.PremiumBuyingAdvisor):                   "false",
	}).Billing
	if stored.Limit(appsettings.TierFree, appsettings.LimitPurchaseCheck) != 7 || stored.IsPremiumOnly(appsettings.PremiumBuyingAdvisor) {
		t.Errorf("stored values not read: %+v", stored)
	}
}
