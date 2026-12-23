package admin

import (
	"fmt"
	"slices"
	"strings"

	"lookly/internal/apierr"
	"lookly/internal/appsettings"
)

// The refusals of the payments' rules (B11).
const (
	// MsgPricesFirst: payments are turned on only with both prices saved.
	MsgPricesFirst = "To‘lovlarni yoqishdan oldin oylik va yillik narxlarni saqlang."
	// msgPremiumBelowFree: a Premium limit is never below the free one.
	msgPremiumBelowFree = "Premium chegarasi bepul chegaradan kam bo‘lmasin (kamida %d)."
)

// limitMembers are the request's members of the AI kinds.
var limitMembers = map[string]string{
	appsettings.LimitStylistChat: "stylistChat", appsettings.LimitOutfitExplanation: "outfitExplanation",
	appsettings.LimitClothingAnalysis: "clothingAnalysis", appsettings.LimitColorAnalysis: "colorAnalysis",
}

// billingRefusal is the refusal of a save that breaks a rule of the
// payments' settings, checked against what is stored, under the settings'
// lock: switching payments on needs both prices; a save of the tiers'
// limits keeps each Premium limit at least the free one. stored are the
// policy's stored values (key → value).
func billingRefusal(stored map[string]string, values map[string]*string) *apierr.Error {
	merged := make(map[string]string, len(stored)+len(values))
	for k, v := range stored {
		merged[k] = v
	}
	for k, v := range values {
		if v == nil {
			delete(merged, k)
		} else {
			merged[k] = *v
		}
	}
	b := appsettings.PolicyFrom(merged).Billing
	if v, ok := values[appsettings.KeyPaymentsEnabled]; ok && v != nil && *v == "true" && (b.MonthlyTiyin == nil || b.YearlyTiyin == nil) {
		return apierr.Validation(MsgPricesFirst, apierr.Detail{Path: "enabled", Message: MsgPricesFirst})
	}
	touchesLimits := false
	for key := range values {
		touchesLimits = touchesLimits || strings.HasPrefix(key, "tier.")
	}
	if !touchesLimits {
		return nil
	}
	var details []apierr.Detail
	kinds := slices.Clone(appsettings.LimitKinds)
	slices.Sort(kinds)
	for _, kind := range kinds {
		free, premium := b.Limit(appsettings.TierFree, kind), b.Limit(appsettings.TierPremium, kind)
		if premium < free {
			details = append(details, apierr.Detail{Path: "premium." + limitMembers[kind], Message: fmt.Sprintf(msgPremiumBelowFree, free)})
		}
	}
	if len(details) == 0 {
		return nil
	}
	return apierr.Validation(details[0].Message, details...)
}
