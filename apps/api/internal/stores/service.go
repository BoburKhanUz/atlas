package stores

import (
	"context"
	"crypto/subtle"
	"encoding/base64"
	"encoding/json"
	"errors"
	"log/slog"
	"strconv"
	"time"

	"lookly/internal/subscriptions"
)

// The products the apps sell Premium as. The owner creates them with these
// ids in Google Play Console (one subscription with two base plans) and App
// Store Connect (two auto-renewable subscriptions in one group).
const (
	GoogleSubscriptionID = "premium"
	GoogleMonthlyPlan    = "monthly"
	GoogleYearlyPlan     = "yearly"
	AppleMonthlyProduct  = "uz.lookly.premium.monthly"
	AppleYearlyProduct   = "uz.lookly.premium.yearly"
)

// appleRefundReversed is the App Store Server Notification V2 type of a
// refund Apple took back.
const appleRefundReversed = "REFUND_REVERSED"

// Keeper records the stores' words (subscriptions.Service).
type Keeper interface {
	ApplyStoreWord(ctx context.Context, userID string, w subscriptions.StoreWord, restored bool) (premium bool, err error)
	ApplyStoreToKnown(ctx context.Context, w subscriptions.StoreWord) (bool, error)
	StoreTokenOf(ctx context.Context, userID string) (string, error)
	UserOfStoreToken(ctx context.Context, token string) (string, bool, error)
	// PaymentsEnabled says whether payments are on for the user.
	PaymentsEnabled(ctx context.Context, userID string) (bool, error)
	// TestAccount says whether the user is one of the test accounts.
	TestAccount(ctx context.Context, userID string) bool
}

// Service verifies the stores' purchases and notifications and records them.
type Service struct {
	keeper Keeper
	google *GooglePlay    // nil: Google Play is not configured
	push   *PushVerifier  // nil with google
	apple  *AppleVerifier // nil: the App Store is not configured
	now    func() time.Time
	log    *slog.Logger
}

// NewService returns the service; a nil google or apple is a store that is
// not configured (its calls are ErrUnavailable).
func NewService(keeper Keeper, google *GooglePlay, push *PushVerifier, apple *AppleVerifier, now func() time.Time, log *slog.Logger) *Service {
	return &Service{keeper: keeper, google: google, push: push, apple: apple, now: now, log: log}
}

// GoogleConfigured and AppleConfigured say whether a store is configured.
func (s *Service) GoogleConfigured() bool { return s.google != nil }
func (s *Service) AppleConfigured() bool  { return s.apple != nil }

// SubmitGoogle verifies a Google Play purchase the app made for the user,
// acknowledges it and records it; premium says whether it gives Premium
// now.
func (s *Service) SubmitGoogle(ctx context.Context, userID, productID, purchaseToken string, restored bool) (premium bool, err error) {
	if err := s.takes(ctx, userID, s.google != nil); err != nil {
		return false, err
	}
	if productID != GoogleSubscriptionID {
		return false, invalid("product %q is not Premium", productID)
	}
	sub, err := s.google.Subscription(ctx, purchaseToken)
	if err != nil {
		return false, err
	}
	now := s.now()
	word, err := googleWord(sub, purchaseToken, now, nil)
	if err != nil {
		return false, err
	}
	if err := s.takesTest(ctx, userID, word); err != nil {
		return false, err
	}
	if err := s.ownedBy(ctx, userID, googleAccount(sub)); err != nil {
		return false, err
	}
	premium, err = s.keeper.ApplyStoreWord(ctx, userID, word, restored)
	if err != nil {
		return false, err
	}
	// The purchase is recorded: a failed acknowledgement is not the user's
	// failure. The next notification or restore acknowledges it (Google
	// refunds a purchase left unacknowledged for three days).
	if err := s.acknowledge(ctx, sub, purchaseToken); err != nil {
		s.log.WarnContext(ctx, "google play: acknowledge failed after the purchase was recorded", "error", err)
	}
	return premium, nil
}

// acknowledge acknowledges a paid purchase Google waits for; an error is
// the caller's to keep (a notification answers it, so that Google sends the
// notification again).
func (s *Service) acknowledge(ctx context.Context, sub GoogleSubscription, purchaseToken string) error {
	if sub.AcknowledgementState != googleAckPending || (sub.SubscriptionState != googleActive && sub.SubscriptionState != googleInGrace) {
		return nil
	}
	if err := s.google.Acknowledge(ctx, GoogleSubscriptionID, purchaseToken); err != nil {
		if errors.Is(err, ErrInvalid) {
			s.log.WarnContext(ctx, "google play: acknowledge refused", "error", err)
			return nil
		}
		return err
	}
	return nil
}

// takes refuses a purchase the server does not take now: ErrPaymentsOff
// while payments are off for the user, ErrUnavailable when the store is not
// configured.
func (s *Service) takes(ctx context.Context, userID string, configured bool) error {
	if on, err := s.keeper.PaymentsEnabled(ctx, userID); err != nil {
		return err
	} else if !on {
		return ErrPaymentsOff
	}
	if !configured {
		return ErrUnavailable
	}
	return nil
}

// takesTest refuses a store's test purchase unless a test account sends it
// (ADR 0023): the store marks it, never the app, and nobody else may get
// Premium that no money paid for.
func (s *Service) takesTest(ctx context.Context, userID string, w subscriptions.StoreWord) error {
	if w.Environment == subscriptions.Sandbox && !s.keeper.TestAccount(ctx, userID) {
		return invalid("a test purchase from an account that is not a test account")
	}
	return nil
}

// RestoreItem is one purchase the app sends to restore: Google's product
// and token, or Apple's signed transaction.
type RestoreItem struct {
	ProductID, PurchaseToken, SignedTransaction string
}

// Restore verifies and records each purchase on its own (B11): applied
// counts the purchases that give or extend Premium; skipped counts the rest
// (not valid, another account's, or recorded but giving no Premium, such as
// a refunded or ended one). take is called before each store call, since each counts against
// the user's limit; its error, and a store that cannot be reached, end the
// restore with what was applied so far kept.
func (s *Service) Restore(ctx context.Context, userID string, ios bool, items []RestoreItem, take func(context.Context) error) (applied, skipped int, err error) {
	if err := s.takes(ctx, userID, (ios && s.apple != nil) || (!ios && s.google != nil)); err != nil {
		return 0, 0, err
	}
	for _, it := range items {
		if err := take(ctx); err != nil {
			return applied, skipped, err
		}
		var (
			premium bool
			err     error
		)
		if ios {
			premium, err = s.SubmitApple(ctx, userID, it.SignedTransaction, true)
		} else {
			premium, err = s.SubmitGoogle(ctx, userID, it.ProductID, it.PurchaseToken, true)
		}
		switch {
		case err == nil && premium:
			applied++
		case err == nil:
			skipped++ // recorded, but it gives no Premium now
		case errors.Is(err, ErrInvalid), errors.Is(err, subscriptions.ErrPurchaseInUse):
			skipped++
			s.log.InfoContext(ctx, "stores: a restored purchase skipped", "error", err)
		default:
			return applied, skipped, err
		}
	}
	return applied, skipped, nil
}

func googleAccount(sub GoogleSubscription) string {
	if sub.ExternalAccountIdentifiers == nil {
		return ""
	}
	return sub.ExternalAccountIdentifiers.ObfuscatedExternalAccountID
}

// ownedBy checks that the purchase was made with the user's store token: one
// made with another user's is PURCHASE_IN_USE, one with none or an unknown
// token is not ours to give.
func (s *Service) ownedBy(ctx context.Context, userID, token string) error {
	mine, err := s.keeper.StoreTokenOf(ctx, userID)
	if err != nil {
		return err
	}
	if token != "" && subtle.ConstantTimeCompare([]byte(token), []byte(mine)) == 1 {
		return nil
	}
	if token == "" {
		return invalid("the purchase carries no account token")
	}
	if _, known, err := s.keeper.UserOfStoreToken(ctx, token); err != nil {
		return err
	} else if known {
		return subscriptions.ErrPurchaseInUse
	}
	return invalid("the purchase carries an unknown account token")
}

// googleWord turns a SubscriptionPurchaseV2 into a store's word; revokedAt
// is set for a revoked (refunded) purchase.
func googleWord(sub GoogleSubscription, purchaseToken string, now time.Time, revokedAt *time.Time) (subscriptions.StoreWord, error) {
	switch sub.SubscriptionState {
	case googlePending, googlePendingCanceled, "":
		return subscriptions.StoreWord{}, invalid("the purchase is not paid (%s)", sub.SubscriptionState)
	}
	if len(sub.LineItems) != 1 || sub.LineItems[0].ProductID != GoogleSubscriptionID || sub.LineItems[0].OfferDetails == nil {
		return subscriptions.StoreWord{}, invalid("the purchase is not of Premium")
	}
	item := sub.LineItems[0]
	var plan subscriptions.Plan
	switch item.OfferDetails.BasePlanID {
	case GoogleMonthlyPlan:
		plan = subscriptions.PlanMonthly
	case GoogleYearlyPlan:
		plan = subscriptions.PlanYearly
	default:
		return subscriptions.StoreWord{}, invalid("base plan %q is not Premium's", item.OfferDetails.BasePlanID)
	}
	if sub.StartTime.IsZero() || item.ExpiryTime.IsZero() || len(purchaseToken) > 512 {
		return subscriptions.StoreWord{}, invalid("the purchase misses its times")
	}
	w := subscriptions.StoreWord{
		Source: subscriptions.GooglePlay, ExternalID: purchaseToken, ProductID: GoogleSubscriptionID + ":" + item.OfferDetails.BasePlanID,
		Plan: plan, StartsAt: sub.StartTime, EndsAt: item.ExpiryTime, StoreState: sub.SubscriptionState, SignedAt: now,
		AutoRenew: item.AutoRenewingPlan != nil && item.AutoRenewingPlan.AutoRenewEnabled && sub.SubscriptionState == googleActive,
		RevokedAt: revokedAt, Environment: subscriptions.Production,
		Charge: item.LatestSuccessfulOrderID, InGrace: sub.SubscriptionState == googleInGrace,
	}
	if sub.TestPurchase != nil {
		w.Environment = subscriptions.Sandbox
	}
	switch sub.SubscriptionState {
	case googleOnHold, googlePaused:
		w.Lapsed = true // no access until the payment is fixed or the pause ends
	case googleExpired:
		if item.ExpiryTime.After(now) {
			w.Lapsed = true
		}
	}
	return w, nil
}

// SubmitApple verifies an App Store transaction the app sends for the user
// and records it; premium says whether it gives Premium now. A transaction
// an upgrade ended is not recorded: the new plan's own says what the user
// has.
func (s *Service) SubmitApple(ctx context.Context, userID, signedTransaction string, restored bool) (premium bool, err error) {
	if err := s.takes(ctx, userID, s.apple != nil); err != nil {
		return false, err
	}
	t, err := s.apple.Transaction(signedTransaction)
	if err != nil {
		return false, err
	}
	word, err := appleWord(t, nil)
	if err != nil {
		return false, err
	}
	if err := s.takesTest(ctx, userID, word); err != nil {
		return false, err
	}
	if err := s.ownedBy(ctx, userID, t.AppAccountToken); err != nil {
		return false, err
	}
	if t.IsUpgraded {
		return false, nil // a real purchase that gives nothing any more
	}
	return s.keeper.ApplyStoreWord(ctx, userID, word, restored)
}

// appleWord turns a transaction (and the renewal information when a
// notification carries it) into a store's word.
func appleWord(t AppleTransaction, renewal *AppleRenewal) (subscriptions.StoreWord, error) {
	var plan subscriptions.Plan
	switch t.ProductID {
	case AppleMonthlyProduct:
		plan = subscriptions.PlanMonthly
	case AppleYearlyProduct:
		plan = subscriptions.PlanYearly
	default:
		return subscriptions.StoreWord{}, invalid("product %q is not Premium", t.ProductID)
	}
	start := t.PurchaseDate
	if t.OriginalPurchaseDate > 0 && t.OriginalPurchaseDate < start {
		start = t.OriginalPurchaseDate
	}
	w := subscriptions.StoreWord{
		Source: subscriptions.AppStore, ExternalID: t.OriginalTransactionID, ProductID: t.ProductID, Plan: plan,
		StartsAt: time.UnixMilli(start).UTC(), EndsAt: time.UnixMilli(t.ExpiresDate).UTC(),
		StoreState: "transaction", SignedAt: time.UnixMilli(t.SignedDate).UTC(),
		Environment: subscriptions.Production, Charge: t.TransactionID,
		PurchasedAt: time.UnixMilli(t.PurchaseDate).UTC(), NoRenewal: true, Upgraded: t.IsUpgraded,
	}
	if t.Environment == appleSandbox {
		w.Environment = subscriptions.Sandbox
	}
	if renewal != nil && renewal.OriginalTransactionID == t.OriginalTransactionID {
		w.AutoRenew, w.NoRenewal = renewal.AutoRenewStatus == 1, false
		w.StoreState = "renewal:" + strconv.Itoa(renewal.AutoRenewStatus)
		if renewal.SignedDate > t.SignedDate {
			w.SignedAt = time.UnixMilli(renewal.SignedDate).UTC()
		}
		// In the billing grace period Apple still gives access.
		if renewal.GracePeriodExpiresDate > t.ExpiresDate {
			w.EndsAt = time.UnixMilli(renewal.GracePeriodExpiresDate).UTC()
			w.InGrace = true
		}
	}
	if t.RevocationDate > 0 {
		r := time.UnixMilli(t.RevocationDate).UTC()
		w.RevokedAt = &r
	}
	return w, nil
}

// HandleAppleNotification verifies and applies an App Store Server
// Notification V2. A notification of another app or environment, of a
// transaction an upgrade ended (its refund aside), or of a purchase no user
// has, changes nothing and is not an error (Apple would retry it).
// ErrInvalid: not signed by Apple.
func (s *Service) HandleAppleNotification(ctx context.Context, signedPayload string) error {
	if s.apple == nil {
		return ErrUnavailable
	}
	n, ours, err := s.apple.Notification(signedPayload)
	if err != nil || !ours || n.Data == nil || n.Data.SignedTransactionInfo == "" {
		return err
	}
	t, err := s.apple.Transaction(n.Data.SignedTransactionInfo)
	if err != nil {
		return err
	}
	var renewal *AppleRenewal
	if n.Data.SignedRenewalInfo != "" {
		r, err := s.apple.Renewal(n.Data.SignedRenewalInfo)
		if err != nil {
			return err
		}
		renewal = &r
	}
	// One notification is of one environment: Apple never mixes them.
	if t.Environment != n.Data.Environment || (renewal != nil && renewal.Environment != n.Data.Environment) {
		return invalid("the notification's parts are of different environments")
	}
	word, err := appleWord(t, renewal)
	if errors.Is(err, ErrInvalid) {
		s.log.InfoContext(ctx, "app store: a notification of another product", "type", n.NotificationType)
		return nil
	}
	if err != nil {
		return err
	}
	if t.IsUpgraded {
		if word.RevokedAt != nil {
			// Its money went back: it gives nothing more when it is still
			// the one recorded (the new plan's transaction has not come).
			_, err = s.keeper.ApplyStoreToKnown(ctx, word)
			return err
		}
		return nil // the new plan's own transaction says what the user has
	}
	if n.NotificationType == appleRefundReversed && word.RevokedAt == nil {
		// Apple took its refund back: the grant comes back.
		word.RefundReversed = true
		word.StoreState = "refund_reversed"
	}
	_, err = s.applyNotified(ctx, word, t.AppAccountToken, n.NotificationType)
	return err
}

// applyNotified applies a notification's word to the grant that has the
// purchase, or to the user the purchase's account token names; applied is
// false when no user has the purchase. A real purchase counts also while
// payments are off (the store took the money, B11); a new test purchase
// only while they are on for the test account it names.
func (s *Service) applyNotified(ctx context.Context, word subscriptions.StoreWord, token, kind string) (applied bool, err error) {
	known, err := s.keeper.ApplyStoreToKnown(ctx, word)
	if err != nil || known {
		return known, err
	}
	userID, ok, err := s.keeper.UserOfStoreToken(ctx, token)
	if err != nil {
		return false, err
	}
	if !ok {
		s.log.InfoContext(ctx, "stores: a notification of a purchase no user has", "source", word.Source, "type", kind)
		return false, nil
	}
	if word.Environment == subscriptions.Sandbox {
		on, err := s.keeper.PaymentsEnabled(ctx, userID)
		if err != nil {
			return false, err // the store sends the notification again
		}
		if !on || !s.keeper.TestAccount(ctx, userID) {
			s.log.InfoContext(ctx, "stores: a notification of a test purchase not taken", "source", word.Source, "type", kind)
			return false, nil
		}
	}
	_, err = s.keeper.ApplyStoreWord(ctx, userID, word, false)
	if errors.Is(err, subscriptions.ErrPurchaseInUse) {
		return false, nil // recorded for another user meanwhile: that grant decides
	}
	return err == nil, err
}

// The notification types of Google Play's RTDN that the server reads
// specially (every other type is applied by reading the purchase's state).
const googleRevoked = 12

// HandleGoogleNotification verifies a Pub/Sub push and applies the Google
// Play notification it carries. ErrPushUnauthorized: not Google's token for
// us; ErrInvalid: not a notification.
func (s *Service) HandleGoogleNotification(ctx context.Context, authorization string, body []byte) error {
	if s.google == nil || s.push == nil {
		return ErrUnavailable
	}
	if err := s.push.Verify(ctx, authorization); err != nil {
		return err
	}
	var push struct {
		Message struct {
			Data string `json:"data"`
		} `json:"message"`
	}
	if json.Unmarshal(body, &push) != nil || push.Message.Data == "" {
		return invalid("not a Pub/Sub push")
	}
	raw, err := base64.StdEncoding.DecodeString(push.Message.Data)
	if err != nil {
		return invalid("the message is not base64")
	}
	var n struct {
		PackageName              string `json:"packageName"`
		EventTimeMillis          string `json:"eventTimeMillis"`
		SubscriptionNotification *struct {
			NotificationType int    `json:"notificationType"`
			PurchaseToken    string `json:"purchaseToken"`
			SubscriptionID   string `json:"subscriptionId"`
		} `json:"subscriptionNotification"`
		VoidedPurchaseNotification *struct {
			PurchaseToken string `json:"purchaseToken"`
			ProductType   int    `json:"productType"`
		} `json:"voidedPurchaseNotification"`
	}
	if json.Unmarshal(raw, &n) != nil {
		return invalid("the message is not a notification")
	}
	if n.PackageName != s.google.pkg {
		return nil // another app's (or a test notification)
	}
	eventMillis, _ := strconv.ParseInt(n.EventTimeMillis, 10, 64)
	eventAt := s.now().UTC()
	if eventMillis > 0 {
		eventAt = time.UnixMilli(eventMillis).UTC()
	}
	var token string
	var revokedAt *time.Time
	switch {
	case n.SubscriptionNotification != nil:
		if n.SubscriptionNotification.SubscriptionID != GoogleSubscriptionID {
			return nil
		}
		token = n.SubscriptionNotification.PurchaseToken
		if n.SubscriptionNotification.NotificationType == googleRevoked {
			revokedAt = &eventAt
		}
	case n.VoidedPurchaseNotification != nil && n.VoidedPurchaseNotification.ProductType == 1: // a subscription refunded
		token, revokedAt = n.VoidedPurchaseNotification.PurchaseToken, &eventAt
	default:
		return nil
	}
	if token == "" {
		return invalid("the notification has no purchase token")
	}
	sub, err := s.google.Subscription(ctx, token)
	if errors.Is(err, ErrInvalid) {
		s.log.InfoContext(ctx, "google play: a notification of a purchase not taken here", "error", err)
		return nil
	}
	if err != nil {
		return err
	}
	word, err := googleWord(sub, token, s.now(), revokedAt)
	if errors.Is(err, ErrInvalid) {
		return nil // pending or not Premium: nothing to keep
	}
	if err != nil {
		return err
	}
	kind := "voided"
	if n.SubscriptionNotification != nil {
		kind = strconv.Itoa(n.SubscriptionNotification.NotificationType)
	}
	applied, err := s.applyNotified(ctx, word, googleAccount(sub), kind)
	if err != nil || !applied || revokedAt != nil {
		// A purchase no user has stays unacknowledged: Google refunds it
		// unless the app sends it within three days.
		return err
	}
	return s.acknowledge(ctx, sub, token)
}
