package appsettings_test

import (
	"slices"
	"strconv"
	"strings"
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

// prices are both prices as stored: payments can be on.
func prices(more map[string]string) map[string]string {
	out := map[string]string{appsettings.KeyPriceMonthly: "4900000", appsettings.KeyPriceYearly: "49000000"}
	for k, v := range more {
		out[k] = v
	}
	return out
}

// Payments are on for nobody, the listed test accounts or everyone (ADR
// 0023); whatever is not valid means nobody.
func TestThePaymentsAudience(t *testing.T) {
	t.Parallel()
	const listed, other = "cuser1", "cuser2"
	for name, c := range map[string]struct {
		values                            map[string]string
		forListed, forOther, forEverybody bool
		stored                            appsettings.Audience
		invalid                           string
	}{
		"nothing stored":   {values: nil, stored: "off"},
		"off":              {values: prices(map[string]string{"payments.audience": "off", "payments.testAccounts": listed}), stored: "off"},
		"listed":           {values: prices(map[string]string{"payments.audience": "listed", "payments.testAccounts": listed + ",cuser3"}), forListed: true, stored: "listed"},
		"listed, no list":  {values: prices(map[string]string{"payments.audience": "listed"}), stored: "listed"},
		"everyone":         {values: prices(map[string]string{"payments.audience": "everyone"}), forListed: true, forOther: true, forEverybody: true, stored: "everyone"},
		"without prices":   {values: map[string]string{"payments.audience": "everyone", "payments.testAccounts": listed}, stored: "everyone"},
		"without a yearly": {values: map[string]string{"payments.audience": "listed", "payments.testAccounts": listed, "payments.price.monthly": "4900000"}, stored: "listed"},
		"an unknown word":  {values: prices(map[string]string{"payments.audience": "all", "payments.testAccounts": listed}), stored: "off", invalid: "payments.audience"},
		"the old switch":   {values: prices(map[string]string{"payments.enabled": "true", "payments.testAccounts": listed}), stored: "off"},
		"a list not valid": {values: prices(map[string]string{"payments.audience": "listed", "payments.testAccounts": listed + ", " + other}), stored: "listed", invalid: "payments.testAccounts"},
	} {
		p := appsettings.PolicyFrom(c.values)
		b := p.Billing
		if b.OnFor(listed) != c.forListed || b.OnFor(other) != c.forOther || b.OnFor("") != c.forEverybody || b.OnForEveryone() != c.forEverybody {
			t.Errorf("%s: on for the listed %v, another %v, nobody %v, everyone %v", name, b.OnFor(listed), b.OnFor(other), b.OnFor(""), b.OnForEveryone())
		}
		if b.AudienceStored != c.stored {
			t.Errorf("%s: stored %q, want %q", name, b.AudienceStored, c.stored)
		}
		if got := strings.Join(p.Invalid, ","); got != c.invalid {
			t.Errorf("%s: invalid %q, want %q", name, got, c.invalid)
		}
	}
	// The zero settings (nothing could ever be read): off.
	if zero := (appsettings.Billing{}); zero.OnFor(listed) || zero.OnForEveryone() {
		t.Error("the zero settings have payments on")
	}
}

// The list holds 1 to 20 different ids.
func TestTheTestAccountsValue(t *testing.T) {
	t.Parallel()
	ids := make([]string, 21)
	for i := range ids {
		ids[i] = "cuser" + strconv.Itoa(i)
	}
	value, ok := appsettings.TestAccountsValue(ids[:20])
	if !ok || !appsettings.Valid(appsettings.KeyPaymentsTestAccounts, value) {
		t.Fatalf("20 accounts: %q %v", value, ok)
	}
	if back, ok := appsettings.TestAccountsFrom(value); !ok || !slices.Equal(back, ids[:20]) {
		t.Errorf("read back: %v %v", back, ok)
	}
	for name, bad := range map[string][]string{
		"none": nil, "21": ids, "twice": {"cuser1", "cuser2", "cuser1"}, "an empty id": {"cuser1", ""},
		"a comma inside": {"cuser1,cuser2"}, "a space": {" cuser1"}, "65 characters": {strings.Repeat("a", 65)},
	} {
		if v, ok := appsettings.TestAccountsValue(bad); ok {
			t.Errorf("%s: taken as %q", name, v)
		}
	}
	for _, bad := range []string{"", ",", "cuser1,", "cuser1,cuser1", strings.Join(ids, ",")} {
		if appsettings.Valid(appsettings.KeyPaymentsTestAccounts, bad) {
			t.Errorf("the stored value %q is valid", bad)
		}
	}
}
