package appsettings

import (
	"regexp"
	"slices"
	"strconv"
	"strings"

	"lookly/internal/ai"
	"lookly/internal/quota"
)

// Premium subscriptions (B11, docs/plan/B11.md; owner decisions of
// 2026-12-23): whom payments are on for, the website's prices, the limits
// of each tier and which features are Premium-only. They are read with the
// app's policy (apppolicy keeps them in memory with it) and saved by a
// Super Admin like every other setting (audited per value).
//
// Payments are off unless the audience is stored as "listed" or "everyone"
// with both prices valid (ADR 0023): for an account they are off for,
// nothing changes, so none of the other values is used. A value that is not
// valid is ignored (its default is used) and named in Policy.Invalid.
const (
	KeyPaymentsAudience     = "payments.audience"
	KeyPaymentsTestAccounts = "payments.testAccounts"
	KeyPriceMonthly         = "payments.price.monthly"
	KeyPriceYearly          = "payments.price.yearly"
)

// Audience is whom payments are on for.
type Audience string

const (
	// AudienceOff: nobody. The default, and what any value that is not
	// valid means.
	AudienceOff Audience = "off"
	// AudienceListed: the test accounts only.
	AudienceListed Audience = "listed"
	// AudienceEveryone: every account. Never on staging, which takes no
	// real money (owner decision, 2026-12-25).
	AudienceEveryone Audience = "everyone"
)

// Audiences are the values of KeyPaymentsAudience, in the panel's order.
var Audiences = []Audience{AudienceOff, AudienceListed, AudienceEveryone}

// MaxTestAccounts is how many test accounts there can be.
const MaxTestAccounts = 20

// accountID is a user's id as an id of the test accounts: letters and
// digits (platform.NewID's and the ids of the server before it).
var accountID = regexp.MustCompile(`^[A-Za-z0-9]{1,64}$`)

// TestAccountsValue is the test accounts as they are stored: the ids with a
// comma between them. ok is false for more than MaxTestAccounts, an id that
// cannot be one, or the same id twice; none is not a value (the key is
// cleared instead).
func TestAccountsValue(ids []string) (value string, ok bool) {
	if len(ids) == 0 || len(ids) > MaxTestAccounts {
		return "", false
	}
	seen := make(map[string]bool, len(ids))
	for _, id := range ids {
		if !accountID.MatchString(id) || seen[id] {
			return "", false
		}
		seen[id] = true
	}
	return strings.Join(ids, ","), true
}

// TestAccountsFrom reads the stored test accounts.
func TestAccountsFrom(value string) (ids []string, ok bool) {
	ids = strings.Split(value, ",")
	if _, ok := TestAccountsValue(ids); !ok {
		return nil, false
	}
	return ids, true
}

// Tier names a tier's limits in the settings' keys.
type Tier string

const (
	TierFree    Tier = "free"
	TierPremium Tier = "premium"
)

// The AI kinds with a daily limit per tier, as ai.Feature names them.
const (
	LimitStylistChat       = "stylist_chat"
	LimitClothingAnalysis  = "clothing_analysis"
	LimitColorAnalysis     = "color_analysis"
	LimitOutfitExplanation = "outfit_explanation"
	LimitPurchaseCheck     = "purchase_check"
)

// LimitKinds are the AI kinds with a limit per tier, in the admin panel's
// order (the AI centre's).
var LimitKinds = []string{LimitClothingAnalysis, LimitOutfitExplanation, LimitStylistChat, LimitColorAnalysis, LimitPurchaseCheck}

// KeyTierLimit is the key of a tier's daily limit of an AI kind.
func KeyTierLimit(t Tier, kind string) string { return "tier." + string(t) + "." + kind }

// KeyFreeWardrobeItems is how many items a free wardrobe holds while the
// unlimited wardrobe is Premium-only.
const KeyFreeWardrobeItems = "tier.free.wardrobeItems"

// The features a tier switch can make Premium-only.
const (
	PremiumColorProfile      = "colorProfile"
	PremiumWardrobeInsights  = "wardrobeInsights"
	PremiumUnlimitedWardrobe = "unlimitedWardrobe"
	PremiumCalendar          = "calendar"
	PremiumBuyingAdvisor     = "buyingAdvisor"
)

// PremiumFeatureNames are the features with a tier switch, in the panel's
// order.
var PremiumFeatureNames = []string{PremiumColorProfile, PremiumWardrobeInsights, PremiumUnlimitedWardrobe, PremiumCalendar, PremiumBuyingAdvisor}

// KeyPremiumOnly is the key of a feature's tier switch: "true" makes it
// Premium-only, "false" keeps it for everyone.
func KeyPremiumOnly(feature string) string { return "premium.only." + feature }

// The ranges of the values (docs/plan/B11.md).
const (
	// A price is a whole number of so‘m from 1 000 to 10 000 000, kept in
	// tiyin.
	MinPriceTiyin = 1_000 * 100
	MaxPriceTiyin = 10_000_000 * 100
	MinTierLimit  = 1
	MaxTierLimit  = 1000
	// The free wardrobe's limit: at most the wardrobe's own maximum (B4).
	MinFreeWardrobe = 10
	MaxFreeWardrobe = 1000
)

// The defaults, until the owner saves others: the free tier keeps the
// limits of today (owner decision 2026-12-19) and 10 items (2026-12-24);
// Premium gets the limits before the 2026-12-19 cut. The purchase check
// (2026-12-24): free 3, Premium 20 (5 while payments are off, quota's), and
// Premium-only.
var (
	defaultLimits = map[Tier]map[string]int{
		TierFree:    freeDefaults(),
		TierPremium: {LimitStylistChat: 50, LimitOutfitExplanation: 30, LimitClothingAnalysis: 50, LimitColorAnalysis: 10, LimitPurchaseCheck: 20},
	}
	defaultPremiumOnly = map[string]bool{
		PremiumColorProfile: true, PremiumWardrobeInsights: true, PremiumUnlimitedWardrobe: true, PremiumCalendar: false,
		PremiumBuyingAdvisor: true,
	}
)

// freeDefaults are the free tier's defaults: the server's own limits, but
// 3 purchase checks.
func freeDefaults() map[string]int {
	out := OwnLimits()
	out[LimitPurchaseCheck] = 3
	return out
}

// OwnLimits are the server's own daily limits (package quota's, which hold
// while payments are off), defined once there.
func OwnLimits() map[string]int {
	out := make(map[string]int, len(LimitKinds))
	for _, kind := range LimitKinds {
		out[kind], _ = quota.Limit(ai.Feature(kind))
	}
	return out
}

// DefaultFreeWardrobeItems is the free wardrobe's limit by default.
const DefaultFreeWardrobeItems = 10

// Billing is the payments' settings in force.
type Billing struct {
	// Audience is whom payments are on for now: AudienceOff until both
	// prices are valid, and where the stored audience cannot hold
	// (everyone on staging). Zero means off.
	Audience Audience
	// AudienceStored is the audience as saved (the panel shows when it
	// cannot take effect).
	AudienceStored Audience
	// TestAccounts are the ids of the accounts payments are on for while
	// the audience is listed, and the only ones whose test purchases (Apple's
	// Sandbox, Google's test purchases) are taken and count.
	TestAccounts []string
	// The website's prices in tiyin; nil when not set (or not valid).
	MonthlyTiyin, YearlyTiyin *int64
	// Limits is each tier's daily limit per AI kind.
	Limits map[Tier]map[string]int
	// FreeWardrobeItems is the free wardrobe's limit.
	FreeWardrobeItems int
	// PremiumOnly says which of PremiumFeatureNames are Premium-only.
	PremiumOnly map[string]bool
}

// OnFor says whether payments are on for the account.
func (b Billing) OnFor(userID string) bool {
	return b.OnForEveryone() || (b.Audience == AudienceListed && b.IsTestAccount(userID))
}

// OnForEveryone says whether payments are on for every account: what is
// shown to nobody in particular (the website's plans) depends on it.
func (b Billing) OnForEveryone() bool { return b.Audience == AudienceEveryone }

// IsTestAccount says whether the account is one of the test accounts.
func (b Billing) IsTestAccount(userID string) bool { return slices.Contains(b.TestAccounts, userID) }

// Limit is a tier's daily limit of an AI kind.
func (b Billing) Limit(t Tier, kind string) int {
	if l, ok := b.Limits[t][kind]; ok {
		return l
	}
	return defaultLimits[t][kind]
}

// IsPremiumOnly says whether a feature is Premium-only.
func (b Billing) IsPremiumOnly(feature string) bool {
	if v, ok := b.PremiumOnly[feature]; ok {
		return v
	}
	return defaultPremiumOnly[feature]
}

// BillingKeys are the keys Billing is read from, sorted.
func BillingKeys() []string {
	keys := []string{KeyPaymentsAudience, KeyPaymentsTestAccounts, KeyPriceMonthly, KeyPriceYearly, KeyFreeWardrobeItems}
	for _, t := range []Tier{TierFree, TierPremium} {
		for _, kind := range LimitKinds {
			keys = append(keys, KeyTierLimit(t, kind))
		}
	}
	for _, f := range PremiumFeatureNames {
		keys = append(keys, KeyPremiumOnly(f))
	}
	slices.Sort(keys)
	return keys
}

// wholeNumber is a number as stored: digits only, no sign or leading zero.
var wholeNumber = regexp.MustCompile(`^[1-9][0-9]{0,11}$`)

// numberIn reads a stored whole number in [lo, hi].
func numberIn(value string, lo, hi int64) (int64, bool) {
	if !wholeNumber.MatchString(value) {
		return 0, false
	}
	n, err := strconv.ParseInt(value, 10, 64)
	if err != nil || n < lo || n > hi {
		return 0, false
	}
	return n, true
}

// PriceFrom reads a stored price: tiyin of a whole number of so‘m in range.
func PriceFrom(value string) (int64, bool) {
	n, ok := numberIn(value, MinPriceTiyin, MaxPriceTiyin)
	return n, ok && n%100 == 0
}

// validBillingValue is Valid for the keys of this file; known is false for
// any other key.
func validBillingValue(key, value string) (valid, known bool) {
	switch key {
	case KeyPaymentsAudience:
		return slices.Contains(Audiences, Audience(value)), true
	case KeyPaymentsTestAccounts:
		_, ok := TestAccountsFrom(value)
		return ok, true
	case KeyPriceMonthly, KeyPriceYearly:
		_, ok := PriceFrom(value)
		return ok, true
	case KeyFreeWardrobeItems:
		_, ok := numberIn(value, MinFreeWardrobe, MaxFreeWardrobe)
		return ok, true
	}
	for _, t := range []Tier{TierFree, TierPremium} {
		for _, kind := range LimitKinds {
			if key == KeyTierLimit(t, kind) {
				_, ok := numberIn(value, MinTierLimit, MaxTierLimit)
				return ok, true
			}
		}
	}
	for _, f := range PremiumFeatureNames {
		if key == KeyPremiumOnly(f) {
			return value == "true" || value == "false", true
		}
	}
	return false, false
}

// billingFrom reads the payments' settings; text is the valid stored value
// of a key or nil (invalid ones are recorded by the caller).
func billingFrom(text func(key string) *string) Billing {
	b := Billing{Limits: map[Tier]map[string]int{TierFree: {}, TierPremium: {}}, FreeWardrobeItems: DefaultFreeWardrobeItems, PremiumOnly: map[string]bool{}}
	price := func(key string) *int64 {
		if v := text(key); v != nil {
			n, _ := PriceFrom(*v)
			return &n
		}
		return nil
	}
	b.MonthlyTiyin, b.YearlyTiyin = price(KeyPriceMonthly), price(KeyPriceYearly)
	b.Audience, b.AudienceStored = AudienceOff, AudienceOff
	if v := text(KeyPaymentsAudience); v != nil {
		b.AudienceStored = Audience(*v)
		if b.MonthlyTiyin != nil && b.YearlyTiyin != nil {
			b.Audience = b.AudienceStored
		}
	}
	if v := text(KeyPaymentsTestAccounts); v != nil {
		b.TestAccounts, _ = TestAccountsFrom(*v)
	}
	for _, t := range []Tier{TierFree, TierPremium} {
		for _, kind := range LimitKinds {
			b.Limits[t][kind] = defaultLimits[t][kind]
			if v := text(KeyTierLimit(t, kind)); v != nil {
				n, _ := numberIn(*v, MinTierLimit, MaxTierLimit)
				b.Limits[t][kind] = int(n)
			}
		}
	}
	if v := text(KeyFreeWardrobeItems); v != nil {
		n, _ := numberIn(*v, MinFreeWardrobe, MaxFreeWardrobe)
		b.FreeWardrobeItems = int(n)
	}
	for _, f := range PremiumFeatureNames {
		b.PremiumOnly[f] = defaultPremiumOnly[f]
		if v := text(KeyPremiumOnly(f)); v != nil {
			b.PremiumOnly[f] = *v == "true"
		}
	}
	return b
}
