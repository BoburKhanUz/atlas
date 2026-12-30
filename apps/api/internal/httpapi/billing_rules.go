package httpapi

import (
	"bytes"
	"encoding/json"
	"maps"
	"math"
	"net/url"
	"slices"
	"strconv"

	"lookly/internal/admin"
	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/i18n"
	"lookly/internal/payments"
)

// The messages of the Premium bodies (B11).
var (
	msgPurchaseField = i18n.T("Xarid ma’lumotlari noto‘g‘ri.", "The purchase details are not valid.", "Неверные данные покупки.")
	msgPlatform      = i18n.T("Platformani tanlang: android yoki ios.", "Choose the platform: android or ios.", "Выберите платформу: android или ios.")
	msgPurchases     = i18n.T("1 tadan 10 tagacha xarid yuboring.", "Send from 1 to 10 purchases.", "Отправьте от 1 до 10 покупок.")
	msgAudience      = i18n.T("To‘lovlar kim uchun yoqilishini tanlang.", "Choose whom payments are on for.", "Выберите, для кого включены платежи.")
	msgTestAccounts  = i18n.T("Sinov hisoblari 20 tadan oshmasin.", "There can be at most 20 test accounts.", "Тестовых аккаунтов может быть не больше 20.")
	msgAccountID     = i18n.T("Foydalanuvchi ID’si noto‘g‘ri.", "The user ID is not valid.", "Неверный ID пользователя.")
	msgAccountTwice  = i18n.T("Bu hisob ro‘yxatda bor.", "This account is already on the list.", "Этот аккаунт уже есть в списке.")
	msgPlan          = i18n.T("Tarifni tanlang: oylik yoki yillik.", "Choose a plan: monthly or yearly.", "Выберите тариф: месячный или годовой.")
	msgProvider      = i18n.T("To‘lov usulini tanlang: Click, Payme yoki PayX.", "Choose a payment method: Click, Payme or PayX.", "Выберите способ оплаты: Click, Payme или PayX.")
	msgPrice         = i18n.T("Narx 1 000 dan 10 000 000 so‘mgacha butun so‘m bo‘lsin.",
		"The price must be a whole number of so‘m from 1 000 to 10 000 000.",
		"Цена должна быть целым числом сумов от 1 000 до 10 000 000.")
	msgTierLimit    = i18n.T("Limit 1 dan 1000 gacha butun son bo‘lsin.", "The limit must be a whole number from 1 to 1000.", "Лимит должен быть целым числом от 1 до 1000.")
	msgFreeWardrobe = i18n.T("Bepul garderob limiti 10 dan 1000 gacha butun son bo‘lsin.",
		"The free wardrobe limit must be a whole number from 10 to 1000.",
		"Лимит бесплатного гардероба должен быть целым числом от 10 до 1000.")
)

// RestoreBodyLimit bounds the restore's body: ten App Store transactions of
// up to 20 000 characters each.
const RestoreBodyLimit = 256 << 10

// requiredText reads a required string of min to max characters, as it is
// (a store's token is never trimmed).
func (v *validation) requiredText(out map[string]any, name string, min, max int, message i18n.Text) (string, bool) {
	before := len(*v.issues)
	value, present := v.text(name, textRule{typeMessage: message, checks: []check{minLength(min, message), maxLength(max, message)}})
	if present && len(*v.issues) == before {
		out[name] = value
	}
	return value, present
}

// requiredChoice reads a required member that is one of allowed.
func (v *validation) requiredChoice(out map[string]any, name string, allowed []string, message i18n.Text) {
	value, ok := oneOf(v.members[name], allowed)
	if !ok {
		v.report(name, message)
		return
	}
	out[name] = value
}

// requiredWhole reads a required whole number in [min, max] (a multiple of
// step) into out; every way it can be wrong gets the message.
func (v *validation) requiredWhole(out map[string]any, name string, min, max, step int64, message i18n.Text) {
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
	v.requiredChoice(out, "provider", payments.All, msgProvider)
	return v.result(out)
}

// AdminPaymentsAudienceBody is the body of PUT
// /api/admin/v1/payments/audience.
func AdminPaymentsAudienceBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	allowed := make([]string, 0, len(appsettings.Audiences))
	for _, a := range appsettings.Audiences {
		allowed = append(allowed, string(a))
	}
	v.requiredChoice(out, "audience", allowed, msgAudience)
	return v.result(out)
}

// AdminPaymentsTestAccountsBody is the body of PUT
// /api/admin/v1/payments/test-accounts: the whole list, each account once.
func AdminPaymentsTestAccountsBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	items, ok := v.list("userIds", false)
	if ok && len(items) > appsettings.MaxTestAccounts {
		v.report("userIds", msgTestAccounts)
		ok = false
	}
	if ok {
		ids := make([]string, 0, len(items))
		for i, item := range items {
			var id string
			name := "userIds." + strconv.Itoa(i)
			if json.Unmarshal(item, &id) != nil {
				id = ""
			}
			switch _, valid := appsettings.TestAccountsValue([]string{id}); {
			case !valid:
				v.report(name, msgAccountID)
			case slices.Contains(ids, id):
				v.report(name, msgAccountTwice)
			default:
				ids = append(ids, id)
			}
		}
		out["userIds"] = ids
	}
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

var limitMembers = []string{"stylistChat", "outfitExplanation", "clothingAnalysis", "colorAnalysis", "purchaseCheck"}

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
			// purchaseCheck may be left out (an admin tab opened before the
			// buying advisor's deploy); present, it is checked.
			if _, present := s.members[name]; name == "purchaseCheck" && !present {
				continue
			}
			s.requiredWhole(limits, name, appsettings.MinTierLimit, appsettings.MaxTierLimit, 1, msgTierLimit)
		}
		out[tier] = limits
	}
	v.requiredWhole(out, "freeWardrobeItems", appsettings.MinFreeWardrobe, appsettings.MaxFreeWardrobe, 1, msgFreeWardrobe)
	return v.result(out)
}

// AdminPaymentsFeaturesBody is the body of PUT
// /api/admin/v1/payments/features: the tier switches.
func AdminPaymentsFeaturesBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	for _, name := range appsettings.PremiumFeatureNames {
		// buyingAdvisor may be left out (an admin tab opened before its
		// deploy); present, it is checked.
		if _, present := v.members[name]; name == appsettings.PremiumBuyingAdvisor && !present {
			continue
		}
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
	v.choice(section, "source", []string{"trial", "click", "payme", "payx", "google_play", "app_store"}, false)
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

// paymentKeysBody is the body of a payment way's connection: the named
// members of the way's cabinet, those of optional only when they are given,
// and the authenticator's code. Whether they are right is the service's
// check.
func paymentKeysBody(raw []byte, message map[string]i18n.Text, optional ...string) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	for _, name := range slices.Sorted(maps.Keys(message)) {
		m := message[name]
		rule := textRule{optional: slices.Contains(optional, name), typeMessage: m, trim: true, checks: []check{minLength(1, m), maxLength(512, m)}}
		if value := v.optionalText(name, rule); value != nil {
			out[name] = *value
		}
	}
	out["code"], _ = v.text("code", adminCodeRule)
	return v.result(out)
}

// AdminClickKeysBody is the body of PUT /api/admin/v1/payments/keys/click.
func AdminClickKeysBody(raw []byte) ([]byte, *apierr.Error) {
	return paymentKeysBody(raw, map[string]i18n.Text{"serviceId": admin.MsgClickID, "merchantId": admin.MsgClickID, "secretKey": admin.MsgPaymentKey})
}

// AdminPaymeKeysBody is the body of PUT /api/admin/v1/payments/keys/payme.
func AdminPaymeKeysBody(raw []byte) ([]byte, *apierr.Error) {
	return paymentKeysBody(raw, map[string]i18n.Text{"merchantId": admin.MsgPaymeID, "key": admin.MsgPaymentKey})
}

// AdminPayXKeysBody is the body of PUT /api/admin/v1/payments/keys/payx.
func AdminPayXKeysBody(raw []byte) ([]byte, *apierr.Error) {
	return paymentKeysBody(raw, map[string]i18n.Text{"token": admin.MsgPaymentKey, "webhookSecret": admin.MsgPaymentKey}, "webhookSecret")
}

// AdminPaymentDisconnectBody is the body of POST
// /api/admin/v1/payments/keys/disconnect.
func AdminPaymentDisconnectBody(raw []byte) ([]byte, *apierr.Error) {
	v, err := readObject(raw)
	if err != nil {
		return nil, err
	}
	out := map[string]any{}
	v.requiredChoice(out, "provider", payments.All, msgProvider)
	out["code"], _ = v.text("code", adminCodeRule)
	return v.result(out)
}
