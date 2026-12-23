package httpapi

import (
	"bytes"
	"encoding/json"
	"math"
	"net/url"
	"strconv"

	"lookly/internal/apierr"
	"lookly/internal/appsettings"
)

// The messages of the Premium bodies (B11).
const (
	msgPurchaseField = "Xarid ma’lumotlari noto‘g‘ri."
	msgPlatform      = "Platformani tanlang: android yoki ios."
	msgPurchases     = "1 tadan 10 tagacha xarid yuboring."
	msgPlan          = "Tarifni tanlang: oylik yoki yillik."
	msgProvider      = "To‘lov usulini tanlang: Click yoki Payme."
	msgPrice         = "Narx 1 000 dan 10 000 000 so‘mgacha butun so‘m bo‘lsin."
	msgTierLimit     = "Limit 1 dan 1000 gacha butun son bo‘lsin."
	msgFreeWardrobe  = "Bepul garderob limiti 10 dan 1000 gacha butun son bo‘lsin."
)

// RestoreBodyLimit bounds the restore's body: ten App Store transactions of
// up to 20 000 characters each.
const RestoreBodyLimit = 256 << 10

// requiredText reads a required string of min to max characters, as it is
// (a store's token is never trimmed).
func (v *validation) requiredText(out map[string]any, name string, min, max int, message string) (string, bool) {
	before := len(*v.issues)
	value, present := v.text(name, textRule{typeMessage: message, checks: []check{minLength(min, message), maxLength(max, message)}})
	if present && len(*v.issues) == before {
		out[name] = value
	}
	return value, present
}

// requiredChoice reads a required member that is one of allowed.
func (v *validation) requiredChoice(out map[string]any, name string, allowed []string, message string) {
	value, ok := oneOf(v.members[name], allowed)
	if !ok {
		v.report(name, message)
		return
	}
	out[name] = value
}

// requiredWhole reads a required whole number in [min, max] (a multiple of
// step) into out; every way it can be wrong gets the message.
func (v *validation) requiredWhole(out map[string]any, name string, min, max, step int64, message string) {
	raw, has := v.members[name]
	if !has || kindOf(raw) != "raqam" {
		v.report(name, message)
		return
	}
	f, _ := strconv.ParseFloat(string(bytes.TrimSpace(raw)), 64)
	if f != math.Trunc(f) || f < float64(min) || f > float64(max) || int64(f)%step != 0 {
		v.report(name, message)
		return
	}
	out[name] = int64(f)
}

// GooglePurchaseBody is the body of POST /api/v1/subscription/google.
func GooglePurchaseBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	v.requiredText(out, "productId", 1, 100, msgPurchaseField)
	v.requiredText(out, "purchaseToken", 1, 512, msgPurchaseField)
	return v.result(out)
}

// ApplePurchaseBody is the body of POST /api/v1/subscription/apple.
func ApplePurchaseBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	v.requiredText(out, "signedTransaction", 1, 20000, msgPurchaseField)
	return v.result(out)
}

// RestorePurchasesBody is the body of POST /api/v1/subscription/restore:
// the platform and 1 to 10 purchases of it.
func RestorePurchasesBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	v.requiredChoice(out, "platform", []string{"android", "ios"}, msgPlatform)
	items, ok := v.list("purchases", false)
	if ok && (len(items) == 0 || len(items) > 10) {
		v.report("purchases", msgPurchases)
		ok = false
	}
	if ok {
		list := make([]map[string]any, 0, len(items))
		for i, item := range items {
			e, ok := v.element("purchases", i, item)
			if !ok {
				continue
			}
			p := map[string]any{}
			if out["platform"] == "ios" {
				e.requiredText(p, "signedTransaction", 1, 20000, msgPurchaseField)
			} else {
				e.requiredText(p, "productId", 1, 100, msgPurchaseField)
				e.requiredText(p, "purchaseToken", 1, 512, msgPurchaseField)
			}
			list = append(list, p)
		}
		out["purchases"] = list
	}
	return v.result(out)
}

// CheckoutBody is the body of POST /api/v1/billing/checkout.
func CheckoutBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	v.requiredChoice(out, "plan", []string{"monthly", "yearly"}, msgPlan)
	v.requiredChoice(out, "provider", []string{"click", "payme"}, msgProvider)
	return v.result(out)
}

// AdminPaymentsSwitchBody is the body of PUT /api/admin/v1/payments/switch.
func AdminPaymentsSwitchBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	v.requiredBoolean(out, "enabled", msgFeatureSwitch)
	return v.result(out)
}

// AdminPaymentsPricesBody is the body of PUT /api/admin/v1/payments/prices.
func AdminPaymentsPricesBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	for _, name := range []string{"monthlyTiyin", "yearlyTiyin"} {
		v.requiredWhole(out, name, appsettings.MinPriceTiyin, appsettings.MaxPriceTiyin, 100, msgPrice)
	}
	return v.result(out)
}

var limitMembers = []string{"stylistChat", "outfitExplanation", "clothingAnalysis", "colorAnalysis"}

// AdminPaymentsLimitsBody is the body of PUT /api/admin/v1/payments/limits.
func AdminPaymentsLimitsBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	for _, tier := range []string{"free", "premium"} {
		s, ok := v.section(tier)
		if !ok {
			if _, has := v.members[tier]; !has {
				v.report(tier, msgTierLimit)
			}
			continue
		}
		limits := map[string]any{}
		for _, name := range limitMembers {
			s.requiredWhole(limits, name, appsettings.MinTierLimit, appsettings.MaxTierLimit, 1, msgTierLimit)
		}
		out[tier] = limits
	}
	v.requiredWhole(out, "freeWardrobeItems", appsettings.MinFreeWardrobe, appsettings.MaxFreeWardrobe, 1, msgFreeWardrobe)
	return v.result(out)
}

// AdminPaymentsFeaturesBody is the body of PUT
// /api/admin/v1/payments/features: the four tier switches.
func AdminPaymentsFeaturesBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	for _, name := range appsettings.PremiumFeatureNames {
		v.requiredBoolean(out, name, msgFeatureSwitch)
	}
	return v.result(out)
}

// AdminSubscriptionsQuery is the query of GET /api/admin/v1/subscriptions:
// the state and the source (every one when absent) and the page (1 to
// 10000).
func AdminSubscriptionsQuery(query url.Values) (url.Values, *apierr.Error) {
	v := &validation{issues: new([]apierr.Detail), members: map[string]json.RawMessage{}}
	for _, name := range []string{"state", "source"} {
		if values, ok := query[name]; ok {
			encoded, _ := json.Marshal(values[0]) // a string always encodes
			v.members[name] = encoded
		}
	}
	section := map[string]any{}
	v.choice(section, "state", []string{"trial", "active", "expired", "refunded"}, false)
	v.choice(section, "source", []string{"trial", "click", "payme", "google_play", "app_store"}, false)
	out := url.Values{}
	for _, name := range []string{"state", "source"} {
		if value, ok := section[name].(string); ok {
			out.Set(name, value)
		}
	}
	page := 1
	if values, ok := query["page"]; ok {
		if n, ok := v.coercedInteger("page", values[0], 1, 10000); ok {
			page = n
		}
	}
	out.Set("page", strconv.Itoa(page))
	if issues := *v.issues; len(issues) > 0 {
		return nil, apierr.Validation(issues[0].Message, issues[:min(len(issues), 20)]...)
	}
	return out, nil
}
