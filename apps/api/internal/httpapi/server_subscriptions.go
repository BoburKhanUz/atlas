package httpapi

import (
	"context"
	"errors"
	"net/http"
	"strconv"
	"time"

	"github.com/oapi-codegen/nullable"
	openapi_types "github.com/oapi-codegen/runtime/types"

	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/httpapi/contract"
	"lookly/internal/payments"
	"lookly/internal/ratelimit"
	"lookly/internal/session"
	"lookly/internal/stores"
	"lookly/internal/subscriptions"
)

// The limits of Premium's own requests (B11).
var (
	// StoreSubmissionsPerUser bounds the store purchases a user sends: each
	// asks a store.
	StoreSubmissionsPerUser = ratelimit.Rule{Name: "store-purchase:user", Limit: 30, Window: time.Hour}
	// CheckoutsPerUser bounds the website orders a user makes.
	CheckoutsPerUser = ratelimit.Rule{Name: "checkout:user", Limit: 10, Window: time.Hour}
)

// access is what the user may use now; with no subscriptions service (a
// test server without it) nothing is locked.
func (s *Server) access(ctx context.Context, userID string) (subscriptions.Access, error) {
	if s.s.Subscriptions == nil {
		return subscriptions.Access{}, nil
	}
	return s.s.Subscriptions.Access(ctx, userID)
}

// premiumOnly refuses a Premium-only feature to a user without Premium
// while payments are on.
func (s *Server) premiumOnly(ctx context.Context, userID, feature string) error {
	a, err := s.access(ctx, userID)
	if err != nil {
		return err
	}
	if a.Locked(feature) {
		return apierr.New(apierr.PremiumRequired)
	}
	return nil
}

// take counts one attempt under the rule; a refusal is RATE_LIMITED.
func (s *Server) take(ctx context.Context, hit ratelimit.Hit) error {
	if s.s.BillingLimiter == nil {
		return nil
	}
	d, err := s.s.BillingLimiter.Take(ctx, hit)
	if err != nil {
		return err
	}
	if !d.Allowed {
		return apierr.TooManyAttempts(d.RetryAfter)
	}
	return nil
}

// appSource is what gave the Premium as the app is told it: a website
// payment is "website", never its provider (the app sells only through its
// store and is not told of the website's payment ways).
func appSource(v subscriptions.Source) contract.EntitlementSource {
	switch v {
	case subscriptions.Click, subscriptions.Payme, subscriptions.PayX:
		return contract.EntitlementSourceWebsite
	}
	return contract.EntitlementSource(v)
}

func limitsBody(l subscriptions.Limits) contract.SubscriptionLimits {
	out := contract.SubscriptionLimits{
		StylistChat: l.StylistChat, OutfitExplanation: l.OutfitExplanation, ClothingAnalysis: l.ClothingAnalysis, ColorAnalysis: l.ColorAnalysis,
		PurchaseCheck: l.PurchaseCheck, WardrobeItems: nullable.NewNullNullable[int](),
	}
	if l.WardrobeItems != nil {
		out.WardrobeItems = nullable.NewNullableWithValue(*l.WardrobeItems)
	}
	return out
}

func featuresBody(names []string) []contract.PremiumFeature {
	out := make([]contract.PremiumFeature, 0, len(names))
	for _, n := range names {
		out = append(out, contract.PremiumFeature(n))
	}
	return out
}

func storeProducts() contract.StoreProducts {
	var p contract.StoreProducts
	p.GooglePlaySubscriptionId = stores.GoogleSubscriptionID
	p.GooglePlayBasePlans.Monthly, p.GooglePlayBasePlans.Yearly = stores.GoogleMonthlyPlan, stores.GoogleYearlyPlan
	p.AppStoreProductIds.Monthly, p.AppStoreProductIds.Yearly = stores.AppleMonthlyProduct, stores.AppleYearlyProduct
	return p
}

func nullableOf[T any, U any](v *U, f func(U) T) nullable.Nullable[T] {
	if v == nil {
		return nullable.NewNullNullable[T]()
	}
	return nullable.NewNullableWithValue(f(*v))
}

func entitlementBody(e subscriptions.Entitlement) (contract.SubscriptionEntitlement, error) {
	token := nullable.NewNullNullable[openapi_types.UUID]()
	if e.StoreToken != "" {
		u, err := uuidOf(e.StoreToken)
		if err != nil {
			return contract.SubscriptionEntitlement{}, err
		}
		token = nullable.NewNullableWithValue(u)
	}
	st := e.Status
	tier := contract.SubscriptionEntitlementTier("free")
	if st.Premium {
		tier = "premium"
	}
	body := contract.SubscriptionEntitlement{
		PaymentsEnabled: e.PaymentsEnabled, Tier: tier, State: contract.SubscriptionState(st.State),
		Source:    nullableOf(st.Source, appSource),
		Plan:      nullableOf(st.Plan, func(v subscriptions.Plan) contract.SubscriptionPlan { return contract.SubscriptionPlan(v) }),
		EndsAt:    nullableOf(st.EndsAt, func(v time.Time) time.Time { return v.UTC() }),
		AutoRenew: st.AutoRenew, TrialAvailable: e.TrialAvailable, TrialDays: subscriptions.TrialDays,
		Limits: limitsBody(e.Limits), PremiumLimits: nullable.NewNullNullable[contract.SubscriptionLimits](),
		LockedFeatures: featuresBody(e.LockedFeatures), PremiumFeatures: featuresBody(e.PremiumFeatures),
		StoreAccountToken: token, StoreProducts: storeProducts(),
	}
	if e.PremiumLimits != nil {
		body.PremiumLimits = nullable.NewNullableWithValue(limitsBody(*e.PremiumLimits))
	}
	return body, nil
}

func uuidOf(s string) (openapi_types.UUID, error) {
	var u openapi_types.UUID
	err := u.UnmarshalText([]byte(s))
	return u, err
}

func (s *Server) entitlement(ctx context.Context, userID string) (contract.SubscriptionEntitlement, error) {
	e, err := s.s.Subscriptions.Entitlement(ctx, userID)
	if err != nil {
		return contract.SubscriptionEntitlement{}, err
	}
	return entitlementBody(e)
}

// GetSubscription: the caller's Premium, limits and locked features.
func (s *Server) GetSubscription(ctx context.Context, _ contract.GetSubscriptionRequestObject) (contract.GetSubscriptionResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	body, err := s.entitlement(ctx, id.UserID)
	if err != nil {
		return nil, err
	}
	return contract.GetSubscription200JSONResponse{Subscription: body}, nil
}

// StartSubscriptionTrial: the 7-day trial, once per account.
func (s *Server) StartSubscriptionTrial(ctx context.Context, _ contract.StartSubscriptionTrialRequestObject) (contract.StartSubscriptionTrialResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	e, err := s.s.Subscriptions.StartTrial(ctx, id.UserID)
	if err != nil {
		return nil, err
	}
	body, err := entitlementBody(e)
	if err != nil {
		return nil, err
	}
	return contract.StartSubscriptionTrial201JSONResponse{Subscription: body}, nil
}

// storeError is the answer to a store purchase that was not recorded.
func storeError(err error) error {
	switch {
	case errors.Is(err, subscriptions.ErrPurchaseInUse):
		return apierr.New(apierr.PurchaseInUse)
	case errors.Is(err, stores.ErrInvalid):
		return apierr.New(apierr.PurchaseInvalid)
	case errors.Is(err, stores.ErrPaymentsOff):
		return apierr.New(apierr.FeatureDisabled)
	case errors.Is(err, stores.ErrUnavailable):
		return apierr.New(apierr.PaymentUnavailable)
	}
	return err
}

// takeStoreCall counts one store call against the user's limit.
func (s *Server) takeStoreCall(userID string) func(context.Context) error {
	return func(ctx context.Context) error { return s.take(ctx, StoreSubmissionsPerUser.For(userID)) }
}

// SubmitGooglePurchase: a Google Play purchase verified and recorded.
func (s *Server) SubmitGooglePurchase(ctx context.Context, request contract.SubmitGooglePurchaseRequestObject) (contract.SubmitGooglePurchaseResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if request.Body == nil {
		return nil, errors.New("google purchase: the gate's body rule left no body")
	}
	if err := s.takeStoreCall(id.UserID)(ctx); err != nil {
		return nil, err
	}
	if _, err := s.s.Stores.SubmitGoogle(ctx, id.UserID, request.Body.ProductId, request.Body.PurchaseToken, false); err != nil {
		return nil, storeError(err)
	}
	body, err := s.entitlement(ctx, id.UserID)
	if err != nil {
		return nil, err
	}
	return contract.SubmitGooglePurchase200JSONResponse{Subscription: body}, nil
}

// SubmitApplePurchase: an App Store transaction verified and recorded.
func (s *Server) SubmitApplePurchase(ctx context.Context, request contract.SubmitApplePurchaseRequestObject) (contract.SubmitApplePurchaseResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if request.Body == nil {
		return nil, errors.New("apple purchase: the gate's body rule left no body")
	}
	if err := s.takeStoreCall(id.UserID)(ctx); err != nil {
		return nil, err
	}
	if _, err := s.s.Stores.SubmitApple(ctx, id.UserID, request.Body.SignedTransaction, false); err != nil {
		return nil, storeError(err)
	}
	body, err := s.entitlement(ctx, id.UserID)
	if err != nil {
		return nil, err
	}
	return contract.SubmitApplePurchase200JSONResponse{Subscription: body}, nil
}

// RestorePurchases: the phone's store purchases, each verified and
// recorded on its own; each counts as one store submission.
func (s *Server) RestorePurchases(ctx context.Context, request contract.RestorePurchasesRequestObject) (contract.RestorePurchasesResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if request.Body == nil {
		return nil, errors.New("restore: the gate's body rule left no body")
	}
	// The gate's body rule checked each purchase carries the platform's
	// fields.
	text := func(p *string) string {
		if p == nil {
			return ""
		}
		return *p
	}
	items := make([]stores.RestoreItem, 0, len(request.Body.Purchases))
	for _, p := range request.Body.Purchases {
		items = append(items, stores.RestoreItem{ProductID: text(p.ProductId), PurchaseToken: text(p.PurchaseToken), SignedTransaction: text(p.SignedTransaction)})
	}
	applied, skipped, err := s.s.Stores.Restore(ctx, id.UserID, request.Body.Platform == "ios", items, s.takeStoreCall(id.UserID))
	if err != nil {
		return nil, storeError(err)
	}
	body, err := s.entitlement(ctx, id.UserID)
	if err != nil {
		return nil, err
	}
	return contract.RestorePurchases200JSONResponse{Subscription: body, Restored: applied, Skipped: skipped}, nil
}

// webOnly refuses the website's billing routes to the app (it sells only
// through its store) and to bearer tokens.
func webOnly(ctx context.Context) error {
	r := requestFrom(ctx)
	if r == nil {
		return apierr.New(apierr.Forbidden)
	}
	if _, via := Credential(r); ClientType(r) == session.Mobile || via != ViaCookie {
		return apierr.New(apierr.Forbidden)
	}
	return nil
}

// notApp refuses the website's public billing route to the app and to
// bearer tokens; a visitor with no credential is served.
func notApp(ctx context.Context) error {
	r := requestFrom(ctx)
	if r == nil {
		return apierr.New(apierr.Forbidden)
	}
	if _, via := Credential(r); ClientType(r) == session.Mobile || via == ViaBearer {
		return apierr.New(apierr.Forbidden)
	}
	return nil
}

// GetBillingPlans: what the website sells to the caller: to a test account
// signed in there also while payments are on for the test accounts only.
func (s *Server) GetBillingPlans(ctx context.Context, _ contract.GetBillingPlansRequestObject) (contract.GetBillingPlansResponseObject, error) {
	if err := notApp(ctx); err != nil {
		return nil, err
	}
	policy := s.s.Subscriptions.Policy(ctx)
	b := policy.Billing
	on := b.OnForEveryone()
	if id, ok := identityFrom(ctx); ok {
		var err error
		if on, err = s.s.Subscriptions.PaymentsEnabled(ctx, id.UserID); err != nil {
			return nil, err
		}
	}
	body := contract.BillingPlansResponse{
		Enabled: on, TrialDays: subscriptions.TrialDays,
		MonthlyTiyin: nullable.NewNullNullable[int](), YearlyTiyin: nullable.NewNullNullable[int](),
		PremiumFeatures: featuresBody(nil), PremiumLimits: nullable.NewNullNullable[contract.SubscriptionLimits](),
		Providers: []contract.BillingPlansResponseProviders{},
	}
	if on {
		ways, err := s.s.Payments.Providers(ctx)
		if err != nil {
			return nil, err
		}
		body.PremiumFeatures = featuresBody(subscriptions.PremiumFeatures(policy))
		body.MonthlyTiyin = nullable.NewNullableWithValue(int(*b.MonthlyTiyin))
		body.YearlyTiyin = nullable.NewNullableWithValue(int(*b.YearlyTiyin))
		body.PremiumLimits = nullable.NewNullableWithValue(limitsBody(subscriptions.PremiumLimits(b)))
		for _, p := range ways {
			body.Providers = append(body.Providers, contract.BillingPlansResponseProviders(p))
		}
	}
	return billingPlansResponse{body: body}, nil
}

// billingPlansResponse is never cached: a price the owner saves shows at
// once.
type billingPlansResponse struct{ body contract.BillingPlansResponse }

func (r billingPlansResponse) VisitGetBillingPlansResponse(w http.ResponseWriter) error {
	w.Header().Set("Cache-Control", "no-store")
	return writeJSON(w, http.StatusOK, r.body)
}

// orderBody is an order as the website shows it.
func orderBody(o payments.Order) contract.PaymentOrder {
	return contract.PaymentOrder{
		Id: o.ID, Plan: contract.PaymentOrderPlan(o.Plan), Provider: contract.PaymentOrderProvider(o.Provider), AmountTiyin: int(o.AmountTiyin),
		State: contract.PaymentOrderState(o.State), CreatedAt: o.CreatedAt,
		PaidAt:        nullableOf(o.PaidAt, func(v time.Time) time.Time { return v.UTC() }),
		PremiumEndsAt: nullableOf(o.PremiumEndsAt, func(v time.Time) time.Time { return v.UTC() }),
	}
}

// StartBillingCheckout: a website order and the provider's payment page.
func (s *Server) StartBillingCheckout(ctx context.Context, request contract.StartBillingCheckoutRequestObject) (contract.StartBillingCheckoutResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if err := webOnly(ctx); err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, errors.New("checkout: the gate's body rule left no body")
	}
	if err := s.take(ctx, CheckoutsPerUser.For(id.UserID)); err != nil {
		return nil, err
	}
	order, link, err := s.s.Payments.Checkout(ctx, id.UserID, string(request.Body.Plan), string(request.Body.Provider))
	if err != nil {
		return nil, err
	}
	return contract.StartBillingCheckout201JSONResponse{Order: orderBody(order), PaymentUrl: link}, nil
}

// GetBillingOrder: one of the caller's website orders.
func (s *Server) GetBillingOrder(ctx context.Context, request contract.GetBillingOrderRequestObject) (contract.GetBillingOrderResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if err := webOnly(ctx); err != nil {
		return nil, err
	}
	order, found, err := s.s.Payments.OrderOf(ctx, id.UserID, request.Id)
	if err != nil {
		return nil, err
	}
	if !found {
		return nil, apierr.New(apierr.NotFound)
	}
	return contract.GetBillingOrder200JSONResponse{Order: orderBody(order)}, nil
}

// adminPayments is the payments' settings as saved, the configured payment
// ways and the counts.
func (s *Server) adminPayments(ctx context.Context, all appsettings.Settings) (contract.AdminPayments, error) {
	counts, err := s.s.Subscriptions.AdminCounts(ctx)
	if err != nil {
		return contract.AdminPayments{}, err
	}
	b := all.Policy.Billing
	accounts, err := s.s.AdminSettings.TestAccounts(ctx, b.TestAccounts)
	if err != nil {
		return contract.AdminPayments{}, err
	}
	ways, err := s.s.Payments.Ways(ctx)
	if err != nil {
		return contract.AdminPayments{}, err
	}
	tier := func(t appsettings.Tier) contract.AdminTierLimits {
		return contract.AdminTierLimits{
			StylistChat: b.Limit(t, appsettings.LimitStylistChat), OutfitExplanation: b.Limit(t, appsettings.LimitOutfitExplanation),
			ClothingAnalysis: b.Limit(t, appsettings.LimitClothingAnalysis), ColorAnalysis: b.Limit(t, appsettings.LimitColorAnalysis),
			PurchaseCheck: b.Limit(t, appsettings.LimitPurchaseCheck),
		}
	}
	price := func(p *int64) nullable.Nullable[int] {
		return nullableOf(p, func(v int64) int { return int(v) })
	}
	out := contract.AdminPayments{
		Audience: contract.PaymentsAudience(b.Audience), AudienceStored: contract.PaymentsAudience(b.AudienceStored),
		TestAccounts: make([]contract.AdminPaymentsTestAccount, 0, len(accounts)), MonthlyTiyin: price(b.MonthlyTiyin), YearlyTiyin: price(b.YearlyTiyin),
		TrialDays: subscriptions.TrialDays, FreeWardrobeItems: b.FreeWardrobeItems,
		PremiumOnly: contract.AdminPremiumOnly{
			ColorProfile: b.IsPremiumOnly(appsettings.PremiumColorProfile), WardrobeInsights: b.IsPremiumOnly(appsettings.PremiumWardrobeInsights),
			UnlimitedWardrobe: b.IsPremiumOnly(appsettings.PremiumUnlimitedWardrobe), Calendar: b.IsPremiumOnly(appsettings.PremiumCalendar),
			BuyingAdvisor: b.IsPremiumOnly(appsettings.PremiumBuyingAdvisor),
		},
		Policy: contract.AdminPaymentsPolicy(s.appPolicy(ctx).State),
	}
	for _, a := range accounts {
		out.TestAccounts = append(out.TestAccounts, contract.AdminPaymentsTestAccount{Id: a.ID, Contact: nullableOf(a.Contact, func(v string) string { return v })})
	}
	out.Limits.Free, out.Limits.Premium = tier(appsettings.TierFree), tier(appsettings.TierPremium)
	out.Providers.Click, out.Providers.Payme, out.Providers.Payx = ways[payments.Click].Ready, ways[payments.Payme].Ready, ways[payments.PayX].Ready
	out.Keys.Click, out.Keys.Payme, out.Keys.Payx = paymentWayBody(ways[payments.Click]), paymentWayBody(ways[payments.Payme]), paymentWayBody(ways[payments.PayX])
	out.Providers.GooglePlay, out.Providers.AppStore = s.s.Stores.GoogleConfigured(), s.s.Stores.AppleConfigured()
	out.Counts.PremiumUsers, out.Counts.TrialUsers, out.Counts.Refunded = int(counts.PremiumUsers), int(counts.TrialUsers), int(counts.Refunded)
	return out, nil
}

// GetAdminPayments: Obuna va to‘lovlar's settings.
func (s *Server) GetAdminPayments(ctx context.Context, _ contract.GetAdminPaymentsRequestObject) (contract.GetAdminPaymentsResponseObject, error) {
	all, err := s.s.Settings.All(ctx)
	if err != nil {
		return nil, err
	}
	body, err := s.adminPayments(ctx, all)
	if err != nil {
		return nil, err
	}
	return contract.GetAdminPayments200JSONResponse{Payments: body}, nil
}

// savePayments saves payments' settings (audited by AdminSettings.Save).
func (s *Server) savePayments(ctx context.Context, values map[string]*string) (contract.AdminPaymentsResponse, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return contract.AdminPaymentsResponse{}, err
	}
	all, err := s.s.AdminSettings.Save(ctx, who, values)
	if err != nil {
		return contract.AdminPaymentsResponse{}, err
	}
	body, err := s.adminPayments(ctx, all)
	if err != nil {
		return contract.AdminPaymentsResponse{}, err
	}
	return contract.AdminPaymentsResponse{Payments: body}, nil
}

func text(v string) *string { return &v }

// PutAdminPaymentsAudience: whom payments are on for (anybody only with
// both prices saved, everyone never on staging: the settings' service
// checks both under its lock).
func (s *Server) PutAdminPaymentsAudience(ctx context.Context, request contract.PutAdminPaymentsAudienceRequestObject) (contract.PutAdminPaymentsAudienceResponseObject, error) {
	body, err := s.savePayments(ctx, map[string]*string{appsettings.KeyPaymentsAudience: text(string(request.Body.Audience))})
	if err != nil {
		return nil, err
	}
	return contract.PutAdminPaymentsAudience200JSONResponse(body), nil
}

// PutAdminPaymentsTestAccounts: the whole list of the test accounts; none
// clears it.
func (s *Server) PutAdminPaymentsTestAccounts(ctx context.Context, request contract.PutAdminPaymentsTestAccountsRequestObject) (contract.PutAdminPaymentsTestAccountsResponseObject, error) {
	var stored *string
	if ids := request.Body.UserIds; len(ids) > 0 {
		value, ok := appsettings.TestAccountsValue(ids)
		if !ok {
			return nil, errors.New("test accounts: the gate's body rule let a wrong list through")
		}
		stored = &value
	}
	body, err := s.savePayments(ctx, map[string]*string{appsettings.KeyPaymentsTestAccounts: stored})
	if err != nil {
		return nil, err
	}
	return contract.PutAdminPaymentsTestAccounts200JSONResponse(body), nil
}

// PutAdminPaymentsPrices: the website's prices.
func (s *Server) PutAdminPaymentsPrices(ctx context.Context, request contract.PutAdminPaymentsPricesRequestObject) (contract.PutAdminPaymentsPricesResponseObject, error) {
	body, err := s.savePayments(ctx, map[string]*string{
		appsettings.KeyPriceMonthly: text(strconv.Itoa(request.Body.MonthlyTiyin)),
		appsettings.KeyPriceYearly:  text(strconv.Itoa(request.Body.YearlyTiyin)),
	})
	if err != nil {
		return nil, err
	}
	return contract.PutAdminPaymentsPrices200JSONResponse(body), nil
}

// PutAdminPaymentsLimits: the limits per tier.
func (s *Server) PutAdminPaymentsLimits(ctx context.Context, request contract.PutAdminPaymentsLimitsRequestObject) (contract.PutAdminPaymentsLimitsResponseObject, error) {
	values := map[string]*string{appsettings.KeyFreeWardrobeItems: text(strconv.Itoa(request.Body.FreeWardrobeItems))}
	for t, l := range map[appsettings.Tier]contract.AdminTierLimitsRequest{appsettings.TierFree: request.Body.Free, appsettings.TierPremium: request.Body.Premium} {
		values[appsettings.KeyTierLimit(t, appsettings.LimitStylistChat)] = text(strconv.Itoa(l.StylistChat))
		values[appsettings.KeyTierLimit(t, appsettings.LimitOutfitExplanation)] = text(strconv.Itoa(l.OutfitExplanation))
		values[appsettings.KeyTierLimit(t, appsettings.LimitClothingAnalysis)] = text(strconv.Itoa(l.ClothingAnalysis))
		values[appsettings.KeyTierLimit(t, appsettings.LimitColorAnalysis)] = text(strconv.Itoa(l.ColorAnalysis))
		// Left out by an admin tab opened before the buying advisor's
		// deploy: the stored value is kept.
		if l.PurchaseCheck != nil {
			values[appsettings.KeyTierLimit(t, appsettings.LimitPurchaseCheck)] = text(strconv.Itoa(*l.PurchaseCheck))
		}
	}
	body, err := s.savePayments(ctx, values)
	if err != nil {
		return nil, err
	}
	return contract.PutAdminPaymentsLimits200JSONResponse(body), nil
}

// PutAdminPaymentsFeatures: which features are Premium-only.
func (s *Server) PutAdminPaymentsFeatures(ctx context.Context, request contract.PutAdminPaymentsFeaturesRequestObject) (contract.PutAdminPaymentsFeaturesResponseObject, error) {
	b := request.Body
	values := map[string]*string{
		appsettings.KeyPremiumOnly(appsettings.PremiumColorProfile):      text(strconv.FormatBool(b.ColorProfile)),
		appsettings.KeyPremiumOnly(appsettings.PremiumWardrobeInsights):  text(strconv.FormatBool(b.WardrobeInsights)),
		appsettings.KeyPremiumOnly(appsettings.PremiumUnlimitedWardrobe): text(strconv.FormatBool(b.UnlimitedWardrobe)),
		appsettings.KeyPremiumOnly(appsettings.PremiumCalendar):          text(strconv.FormatBool(b.Calendar)),
	}
	// Left out by an admin tab opened before the buying advisor's deploy:
	// the stored value is kept.
	if b.BuyingAdvisor != nil {
		values[appsettings.KeyPremiumOnly(appsettings.PremiumBuyingAdvisor)] = text(strconv.FormatBool(*b.BuyingAdvisor))
	}
	body, err := s.savePayments(ctx, values)
	if err != nil {
		return nil, err
	}
	return contract.PutAdminPaymentsFeatures200JSONResponse(body), nil
}

// ListAdminSubscriptions: the grants of Premium, 25 a page.
func (s *Server) ListAdminSubscriptions(ctx context.Context, request contract.ListAdminSubscriptionsRequestObject) (contract.ListAdminSubscriptionsResponseObject, error) {
	page := 1
	if request.Params.Page != nil {
		page = *request.Params.Page
	}
	var source, state *string
	if request.Params.Source != nil {
		source = text(string(*request.Params.Source))
	}
	if request.Params.State != nil {
		state = text(string(*request.Params.State))
	}
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	filters := map[string]any{"page": page, "source": nil, "state": nil}
	if source != nil {
		filters["source"] = *source
	}
	if state != nil {
		filters["state"] = *state
	}
	if err := s.s.Admin.Service.SubscriptionsListed(ctx, who, filters); err != nil {
		return nil, err
	}
	rows, total, err := s.s.Subscriptions.AdminList(ctx, source, state, page)
	if err != nil {
		return nil, err
	}
	out := contract.ListAdminSubscriptions200JSONResponse{Page: page, PageSize: subscriptions.AdminPageSize, Total: total, Subscriptions: make([]contract.AdminSubscriptionRow, 0, len(rows))}
	for _, r := range rows {
		out.Subscriptions = append(out.Subscriptions, contract.AdminSubscriptionRow{
			Id: r.ID, UserId: r.UserId, Source: contract.SubscriptionSource(r.Source), Plan: contract.SubscriptionPlan(r.Plan),
			State: contract.AdminSubscriptionState(r.ShownState), StartsAt: r.StartsAt.UTC(), EndsAt: r.EndsAt.UTC(), AutoRenew: r.AutoRenew,
			UpdatedAt: r.UpdatedAt.UTC(), Test: r.Environment == string(subscriptions.Sandbox),
			Email: nullableOf(r.Email, func(v string) string { return v }),
			Phone: nullableOf(r.Phone, func(v string) string { return v }),
		})
	}
	return out, nil
}

// GetAdminUserSubscription: the user card's Obuna section (audited).
func (s *Server) GetAdminUserSubscription(ctx context.Context, request contract.GetAdminUserSubscriptionRequestObject) (contract.GetAdminUserSubscriptionResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	if err := s.s.Admin.Service.UserSubscriptionViewed(ctx, who, request.Id); err != nil {
		return nil, err
	}
	body, err := s.adminUserSubscription(ctx, request.Id)
	if err != nil {
		return nil, err
	}
	return contract.GetAdminUserSubscription200JSONResponse{Subscription: body}, nil
}

// EndAdminUserPremium: a Super Admin ends the user's website-paid Premium.
func (s *Server) EndAdminUserPremium(ctx context.Context, request contract.EndAdminUserPremiumRequestObject) (contract.EndAdminUserPremiumResponseObject, error) {
	who, err := s.adminSignedIn(ctx)
	if err != nil {
		return nil, err
	}
	if request.Body == nil {
		return nil, errors.New("end premium: the gate's body rule left no body")
	}
	if err := s.s.AdminUsers.EndPremium(ctx, who, request.Id, request.Body.Reason); err != nil {
		return nil, err
	}
	body, err := s.adminUserSubscription(ctx, request.Id)
	if err != nil {
		return nil, err
	}
	return contract.EndAdminUserPremium200JSONResponse{Subscription: body}, nil
}

// adminUserSubscription is the user card's Obuna section.
func (s *Server) adminUserSubscription(ctx context.Context, userID string) (contract.AdminUserSubscription, error) {
	st, events, err := s.s.Subscriptions.AdminUser(ctx, userID)
	if errors.Is(err, subscriptions.ErrNoUser) {
		return contract.AdminUserSubscription{}, apierr.New(apierr.NotFound)
	}
	if err != nil {
		return contract.AdminUserSubscription{}, err
	}
	body := contract.AdminUserSubscription{
		Premium: st.Premium, State: contract.SubscriptionState(st.State), AutoRenew: st.AutoRenew, TrialUsed: st.TrialUsed, Test: st.Test,
		Source: nullableOf(st.Source, func(v subscriptions.Source) contract.SubscriptionSource { return contract.SubscriptionSource(v) }),
		Plan:   nullableOf(st.Plan, func(v subscriptions.Plan) contract.SubscriptionPlan { return contract.SubscriptionPlan(v) }),
		EndsAt: nullableOf(st.EndsAt, func(v time.Time) time.Time { return v.UTC() }),
		Events: make([]contract.AdminSubscriptionEvent, 0, len(events)),
	}
	for _, e := range events {
		body.Events = append(body.Events, contract.AdminSubscriptionEvent{
			Kind: contract.AdminSubscriptionEventKind(e.Kind), Source: contract.SubscriptionSource(e.Source), At: e.At.UTC(), Test: e.Test,
			EndsAt: nullableOf(e.EndsAt, func(v time.Time) time.Time { return v.UTC() }),
		})
	}
	return body, nil
}
