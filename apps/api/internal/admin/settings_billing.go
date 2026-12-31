package admin

import (
	"context"
	"fmt"
	"slices"
	"strconv"
	"strings"

	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/i18n"
	"lookly/internal/platform"
	"lookly/internal/store"
)

// The refusals of the payments' rules (B11).
var (
	// MsgPricesFirst: payments are turned on only with both prices saved.
	MsgPricesFirst = i18n.T("To‘lovlarni yoqishdan oldin oylik va yillik narxlarni saqlang.",
		"Save the monthly and yearly prices before turning payments on.",
		"Прежде чем включать платежи, сохраните месячную и годовую цены.")
	// MsgNoPublicSales: payments for everyone never on staging.
	MsgNoPublicSales = i18n.T("Bu sinov serveri: bu yerda to‘lovlarni hamma uchun yoqib bo‘lmaydi. “Sinov hisoblari”ni tanlang.",
		"This is the test server: payments cannot be turned on for everyone here. Choose the test accounts.",
		"Это тестовый сервер: здесь нельзя включить платежи для всех. Выберите тестовые аккаунты.")
	// MsgNoSuchAccount: a test account's id that no user has.
	MsgNoSuchAccount = i18n.T("Bunday foydalanuvchi topilmadi. ID’ni tekshiring.",
		"There is no such user. Check the ID.",
		"Такой пользователь не найден. Проверьте ID.")
	// MsgDemoTestAccount: a test account that is a store reviewers' demo one.
	MsgDemoTestAccount = i18n.T("Bu do‘kon tekshiruvchilarining demo hisobi: unda to‘lovlar yoqilmaydi.",
		"This is a store reviewers' demo account: payments are never on for it.",
		"Это демо-аккаунт для проверяющих магазинов: платежи для него не включаются.")
	// msgPremiumBelowFree: a Premium limit is never below the free one.
	msgPremiumBelowFree = i18n.T("Premium chegarasi bepul chegaradan kam bo‘lmasin (kamida %d).",
		"The Premium limit must not be below the free one (at least %d).",
		"Лимит Premium не должен быть ниже бесплатного (не меньше %d).")
)

// limitMembers are the request's members of the AI kinds.
var limitMembers = map[string]string{
	appsettings.LimitStylistChat: "stylistChat", appsettings.LimitOutfitExplanation: "outfitExplanation",
	appsettings.LimitClothingAnalysis: "clothingAnalysis", appsettings.LimitColorAnalysis: "colorAnalysis",
	appsettings.LimitPurchaseCheck: "purchaseCheck",
}

// billingRefusal is the refusal of a save that breaks a rule of the
// payments' settings, checked against what is stored, under the settings'
// lock: turning payments on, for anybody, needs both prices, and for
// everyone a server that sells to everyone (publicSales); a save of the
// tiers' limits keeps each Premium limit at least the free one. stored are
// the policy's stored values (key → value).
func billingRefusal(stored map[string]string, values map[string]*string, publicSales bool) *apierr.Error {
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
	if v := values[appsettings.KeyPaymentsAudience]; v != nil {
		switch audience := appsettings.Audience(*v); {
		case audience == appsettings.AudienceEveryone && !publicSales:
			return apierr.Validation(MsgNoPublicSales, apierr.Detail{Path: "audience", Message: MsgNoPublicSales})
		case audience != appsettings.AudienceOff && (b.MonthlyTiyin == nil || b.YearlyTiyin == nil):
			return apierr.Validation(MsgPricesFirst, apierr.Detail{Path: "audience", Message: MsgPricesFirst})
		}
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
			details = append(details, apierr.Detail{Path: "premium." + limitMembers[kind], Message: msgPremiumBelowFree.Format(free)})
		}
	}
	if len(details) == 0 {
		return nil
	}
	return apierr.Validation(details[0].Message, details...)
}

// testAccountsRefusal refuses a demo account, and adding a test account that no user has:
// payments would never be on for it, and nobody would see why. An account
// already on the stored list may stay: the panel saves the whole list, and
// one deleted since must not keep the others from being taken off.
func testAccountsRefusal(ctx context.Context, q *store.Queries, stored map[string]string, values map[string]*string) (*apierr.Error, error) {
	v := values[appsettings.KeyPaymentsTestAccounts]
	if v == nil {
		return nil, nil
	}
	ids, _ := appsettings.TestAccountsFrom(*v) // valid: save checked it
	listed, _ := appsettings.TestAccountsFrom(stored[appsettings.KeyPaymentsTestAccounts])
	users, err := q.AdminTestAccounts(ctx, ids)
	if err != nil {
		return nil, fmt.Errorf("read the test accounts: %w", err)
	}
	var details []apierr.Detail
	for i, id := range ids {
		if !slices.Contains(listed, id) && !slices.ContainsFunc(users, func(u store.AdminTestAccountsRow) bool { return u.ID == id }) {
			details = append(details, apierr.Detail{Path: "userIds." + strconv.Itoa(i), Message: MsgNoSuchAccount})
		}
	}
	if len(details) > 0 {
		return apierr.Validation(MsgNoSuchAccount, details...), nil
	}
	// Payments are never on for a store reviewers' demo account.
	demos, err := q.DemoAccountsAmong(ctx, ids)
	if err != nil {
		return nil, fmt.Errorf("look for demo accounts: %w", err)
	}
	for i, id := range ids {
		if slices.Contains(demos, id) {
			details = append(details, apierr.Detail{Path: "userIds." + strconv.Itoa(i), Message: MsgDemoTestAccount})
		}
	}
	if len(details) > 0 {
		return apierr.Validation(MsgDemoTestAccount, details...), nil
	}
	return nil, nil
}

// TestAccount is one of the payments' test accounts as the panel shows it.
type TestAccount struct {
	ID string
	// Contact is the account's e-mail or phone, masked; nil when the
	// account no longer exists.
	Contact *string
}

// TestAccounts are the accounts of the ids, in their order.
func (s *SettingsService) TestAccounts(ctx context.Context, ids []string) ([]TestAccount, error) {
	out := make([]TestAccount, 0, len(ids))
	if len(ids) == 0 {
		return out, nil
	}
	users, err := store.New(s.service.pool).AdminTestAccounts(ctx, ids)
	if err != nil {
		return nil, fmt.Errorf("read the test accounts: %w", err)
	}
	contacts := make(map[string]string, len(users))
	for _, u := range users {
		switch {
		case u.Email != nil:
			contacts[u.ID] = platform.MaskEmail(*u.Email)
		case u.Phone != nil:
			contacts[u.ID] = platform.MaskPhone(*u.Phone)
		default:
			contacts[u.ID] = ""
		}
	}
	for _, id := range ids {
		a := TestAccount{ID: id}
		if c, ok := contacts[id]; ok {
			a.Contact = &c
		}
		out = append(out, a)
	}
	return out, nil
}
