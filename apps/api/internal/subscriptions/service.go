package subscriptions

import (
	"cmp"
	"context"
	"crypto/rand"
	"errors"
	"fmt"
	"log/slog"
	"slices"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/ai"
	"lookly/internal/apierr"
	"lookly/internal/apppolicy"
	"lookly/internal/appsettings"
	"lookly/internal/i18n"
	"lookly/internal/platform"
	"lookly/internal/store"
)

// PolicySource is the app's policy in force (apppolicy.Cache): the
// payments' settings are read from it.
type PolicySource interface {
	Current(ctx context.Context) apppolicy.Snapshot
}

// Service reads and changes the users' Premium.
type Service struct {
	pool   *pgxpool.Pool
	q      *store.Queries
	policy PolicySource
	log    *slog.Logger
}

// New returns the service.
func New(pool *pgxpool.Pool, policy PolicySource, log *slog.Logger) *Service {
	return &Service{pool: pool, q: store.New(pool), policy: policy, log: log}
}

// Policy is the app's policy in force: the payments' settings and the
// feature switches.
func (s *Service) Policy(ctx context.Context) appsettings.Policy { return s.policy.Current(ctx).Policy }

// Billing is the payments' settings in force; while none could ever be
// read, payments are off (nothing is sold, nothing is locked).
func (s *Service) Billing(ctx context.Context) appsettings.Billing {
	return s.policy.Current(ctx).Policy.Billing
}

// MsgWardrobeLimit is the refusal of an upload to a full free wardrobe, for
// its limit (the codes' own messages are in apierr).
var MsgWardrobeLimit = i18n.P("Bepul garderobga %d tagacha kiyim qo‘shish mumkin. Ko‘proq kiyim qo‘shish uchun Premium’ga o‘ting yoki keraksizlarini o‘chiring.",
	"A free wardrobe holds up to %d item. To add more, upgrade to Premium or delete the ones you no longer need.",
	"A free wardrobe holds up to %d items. To add more, upgrade to Premium or delete the ones you no longer need.",
	"В бесплатный гардероб можно добавить до %d вещи. Чтобы добавить больше, перейдите на Premium или удалите ненужные.",
	"В бесплатный гардероб можно добавить до %d вещей. Чтобы добавить больше, перейдите на Premium или удалите ненужные.",
	"В бесплатный гардероб можно добавить до %d вещей. Чтобы добавить больше, перейдите на Premium или удалите ненужные.")

// Access is what a user may use now: their tier's limits and features.
type Access struct {
	// PaymentsOn: payments are on for the user.
	PaymentsOn bool
	// Premium: the user holds Premium now (paid, from a store, or the
	// trial). While payments are off it is kept to its end (owner decision,
	// 2026-12-23): no new Premium starts, the one held keeps its limits.
	Premium bool
	billing appsettings.Billing
}

// Access reads what the user may use now.
func (s *Service) Access(ctx context.Context, userID string) (Access, error) {
	b := s.Billing(ctx)
	premium, err := s.q.UserIsPremium(ctx, store.UserIsPremiumParams{UserID: userID, WithSandbox: b.IsTestAccount(userID)})
	if err != nil {
		return Access{}, fmt.Errorf("subscriptions: is premium: %w", err)
	}
	on, err := s.onFor(ctx, b, userID)
	if err != nil {
		return Access{}, err
	}
	return Access{PaymentsOn: on, Premium: premium, billing: b}, nil
}

// onFor says whether payments are on for the user: what the settings say,
// but never for a store reviewers' demo account (RV).
func (s *Service) onFor(ctx context.Context, b appsettings.Billing, userID string) (bool, error) {
	if !b.OnFor(userID) {
		return false, nil
	}
	demo, err := s.q.IsDemoAccount(ctx, userID)
	if err != nil {
		return false, fmt.Errorf("subscriptions: look for a demo account: %w", err)
	}
	return !demo, nil
}

// Tiered says whether the user's limits are a tier's rather than the
// server's own: while payments are on, and for a Premium kept while they
// are off.
func (a Access) Tiered() bool { return a.PaymentsOn || a.Premium }

// DailyLimit is the user's daily limit of an AI kind: the tier's while
// payments are on; while they are off, the server's own (the limits of
// quota, today's), or for a Premium kept to its end, Premium's but never
// below the server's own (which everyone else has then).
func (a Access) DailyLimit(kind string) int {
	own := appsettings.OwnLimits()[kind]
	switch {
	case a.Premium && a.PaymentsOn:
		return a.billing.Limit(appsettings.TierPremium, kind)
	case a.Premium:
		return max(a.billing.Limit(appsettings.TierPremium, kind), own)
	case a.PaymentsOn:
		return a.billing.Limit(appsettings.TierFree, kind)
	default:
		return own
	}
}

// Tiers gives package quota each user's limits (quota.Tiers).
type Tiers struct{ S *Service }

// DailyLimit is the user's limit of the AI feature; tiered is false when
// quota's own limits hold (payments off, no Premium kept).
func (t Tiers) DailyLimit(ctx context.Context, userID string, feature ai.Feature) (int, bool, error) {
	a, err := t.S.Access(ctx, userID)
	if err != nil || !a.Tiered() {
		return 0, false, err
	}
	return a.DailyLimit(string(feature)), true, nil
}

// WardrobeLimit is the user's wardrobe limit (wardrobe.TierLimits).
func (t Tiers) WardrobeLimit(ctx context.Context, userID string) (int, bool, error) {
	a, err := t.S.Access(ctx, userID)
	if err != nil {
		return 0, false, err
	}
	n, ok := a.WardrobeLimit()
	return n, ok, nil
}

// Locked says whether the user is refused a Premium-only feature.
func (a Access) Locked(feature string) bool {
	return a.PaymentsOn && !a.Premium && a.billing.IsPremiumOnly(feature)
}

// WardrobeLimit is the free wardrobe's limit when it holds for the user;
// ok is false when the user's wardrobe has no tier limit (the wardrobe's
// own maximum still holds).
func (a Access) WardrobeLimit() (limit int, ok bool) {
	if !a.Locked(appsettings.PremiumUnlimitedWardrobe) {
		return 0, false
	}
	return a.billing.FreeWardrobeItems, true
}

// Limits are the daily limits of the AI kinds and the wardrobe's tier
// limit (nil: none).
type Limits struct {
	StylistChat, OutfitExplanation, ClothingAnalysis, ColorAnalysis, PurchaseCheck int
	WardrobeItems                                                                  *int
}

func (a Access) limits() Limits {
	l := Limits{
		StylistChat: a.DailyLimit(appsettings.LimitStylistChat), OutfitExplanation: a.DailyLimit(appsettings.LimitOutfitExplanation),
		ClothingAnalysis: a.DailyLimit(appsettings.LimitClothingAnalysis), ColorAnalysis: a.DailyLimit(appsettings.LimitColorAnalysis),
		PurchaseCheck: a.DailyLimit(appsettings.LimitPurchaseCheck),
	}
	if n, ok := a.WardrobeLimit(); ok {
		l.WardrobeItems = &n
	}
	return l
}

// Entitlement is what the app reads: the user's state, limits and what
// Premium adds. It holds no price and no website link (store rules).
type Entitlement struct {
	PaymentsEnabled bool
	Status          Status
	TrialAvailable  bool
	Limits          Limits
	// PremiumLimits is what Premium gives; nil while payments are off.
	PremiumLimits   *Limits
	LockedFeatures  []string
	PremiumFeatures []string
	// StoreToken is "" while payments are off and the user has none.
	StoreToken string
}

// Entitlement reads the user's entitlement. The user's store token is made
// at the first read while payments are on (the app gives it to the store
// with a purchase); while they are off there is none to give.
func (s *Service) Entitlement(ctx context.Context, userID string) (Entitlement, error) {
	policy := s.policy.Current(ctx).Policy
	b := policy.Billing
	on, err := s.onFor(ctx, b, userID)
	if err != nil {
		return Entitlement{}, err
	}
	token, err := s.storeToken(ctx, userID, on)
	if err != nil {
		return Entitlement{}, err
	}
	status, err := s.status(ctx, s.q, userID, b.IsTestAccount(userID))
	if err != nil {
		return Entitlement{}, err
	}
	access := Access{PaymentsOn: on, Premium: status.Premium, billing: b}
	e := Entitlement{
		PaymentsEnabled: on, Status: status, Limits: access.limits(), StoreToken: token,
		LockedFeatures: []string{}, PremiumFeatures: []string{},
		TrialAvailable: on && !status.TrialUsed && !status.Premium,
	}
	if on {
		premium := Access{PaymentsOn: true, Premium: true, billing: b}.limits()
		e.PremiumLimits = &premium
		for _, f := range offered(policy.Features) {
			if b.IsPremiumOnly(f) {
				e.PremiumFeatures = append(e.PremiumFeatures, f)
			}
			if access.Locked(f) {
				e.LockedFeatures = append(e.LockedFeatures, f)
			}
		}
	}
	return e, nil
}

// offered are the Premium-only features that exist for users now: the
// buying advisor and the colour profile only while they are on (both ship
// off), so Premium never promises, and a free user is never told is locked,
// a feature nobody can use.
func offered(f appsettings.Features) []string {
	out := make([]string, 0, len(appsettings.PremiumFeatureNames))
	for _, name := range appsettings.PremiumFeatureNames {
		if name == appsettings.PremiumBuyingAdvisor && !f.BuyingAdvisorOn || name == appsettings.PremiumColorProfile && !f.ColorProfileOn {
			continue
		}
		out = append(out, name)
	}
	return out
}

// PremiumFeatures are the features only Premium has now (the website's
// plans, shown to somebody payments are on for).
func PremiumFeatures(p appsettings.Policy) []string {
	out := []string{}
	for _, f := range offered(p.Features) {
		if p.Billing.IsPremiumOnly(f) {
			out = append(out, f)
		}
	}
	return out
}

// PremiumLimits is what Premium gives while payments are on.
func PremiumLimits(b appsettings.Billing) Limits {
	return Access{PaymentsOn: true, Premium: true, billing: b}.limits()
}

func (s *Service) ensureStoreToken(ctx context.Context, userID string) error {
	var u [16]byte
	if _, err := rand.Read(u[:]); err != nil {
		return fmt.Errorf("subscriptions: store token: %w", err)
	}
	u[6] = (u[6] & 0x0f) | 0x40 // version 4
	u[8] = (u[8] & 0x3f) | 0x80 // RFC 4122 variant
	err := s.q.EnsureSubscriptionAccount(ctx, store.EnsureSubscriptionAccountParams{UserID: userID, StoreToken: pgtype.UUID{Bytes: u, Valid: true}})
	if err != nil {
		return fmt.Errorf("subscriptions: make the store token: %w", err)
	}
	return nil
}

// UserOfStoreToken is the user a store token names; ok is false for none.
func (s *Service) UserOfStoreToken(ctx context.Context, token string) (userID string, ok bool, err error) {
	var u pgtype.UUID
	if err := u.Scan(token); err != nil {
		return "", false, nil
	}
	userID, err = s.q.UserOfStoreToken(ctx, u)
	switch {
	case errors.Is(err, pgx.ErrNoRows):
		return "", false, nil
	case err != nil:
		return "", false, fmt.Errorf("subscriptions: user of a store token: %w", err)
	}
	return userID, true, nil
}

// StoreTokenOf is the user's store token (made when missing).
func (s *Service) StoreTokenOf(ctx context.Context, userID string) (string, error) {
	return s.storeToken(ctx, userID, true)
}

// storeToken is the user's store token; with create, one is made when the
// user has none (a write only then); without, "" when there is none.
func (s *Service) storeToken(ctx context.Context, userID string, create bool) (string, error) {
	token, err := s.q.StoreTokenOfUser(ctx, userID)
	switch {
	case err == nil:
		return uuidText(token), nil
	case !errors.Is(err, pgx.ErrNoRows):
		return "", fmt.Errorf("subscriptions: store token: %w", err)
	case !create:
		return "", nil
	}
	if err := s.ensureStoreToken(ctx, userID); err != nil {
		return "", err
	}
	if token, err = s.q.StoreTokenOfUser(ctx, userID); err != nil {
		return "", fmt.Errorf("subscriptions: store token: %w", err)
	}
	return uuidText(token), nil
}

func uuidText(u pgtype.UUID) string {
	b := u.Bytes
	return fmt.Sprintf("%x-%x-%x-%x-%x", b[0:4], b[4:6], b[6:8], b[8:10], b[10:16])
}

// status is the user's status now, on the database clock; withTest counts
// the grants of test purchases (for a test account only).
func (s *Service) status(ctx context.Context, q *store.Queries, userID string, withTest bool) (Status, error) {
	rows, err := q.SubscriptionsOfUser(ctx, store.SubscriptionsOfUserParams{UserID: userID, WithSandbox: withTest})
	if err != nil {
		return Status{}, fmt.Errorf("subscriptions: read the grants: %w", err)
	}
	now, err := dbNow(ctx, q)
	if err != nil {
		return Status{}, err
	}
	st := StatusOf(grantsOf(rows), now)
	// The rows are the latest 200: the trial may be older than those.
	if st.TrialUsed, err = q.UserHadTrial(ctx, userID); err != nil {
		return Status{}, fmt.Errorf("subscriptions: had a trial: %w", err)
	}
	return st, nil
}

// StatusOfUser is the user's status now.
func (s *Service) StatusOfUser(ctx context.Context, userID string) (Status, error) {
	return s.status(ctx, s.q, userID, s.TestAccount(ctx, userID))
}

func dbNow(ctx context.Context, q *store.Queries) (time.Time, error) {
	now, err := q.SubscriptionNow(ctx)
	if err != nil {
		return time.Time{}, fmt.Errorf("subscriptions: clock: %w", err)
	}
	return now.Time.UTC(), nil
}

func grantsOf(rows []store.Subscription) []Grant {
	out := make([]Grant, 0, len(rows))
	for _, r := range rows {
		out = append(out, Grant{
			ID: r.ID, Source: Source(r.Source), Plan: Plan(r.Plan), StartsAt: r.StartsAt.UTC(), EndsAt: r.EndsAt.UTC(),
			AutoRenew: r.AutoRenew, RevokedAt: r.RevokedAt, Test: r.Environment == string(Sandbox),
		})
	}
	return out
}

// StartTrial starts the user's 7-day trial: once per account, while
// payments are on for it, for an account that is not Premium now.
func (s *Service) StartTrial(ctx context.Context, userID string) (Entitlement, error) {
	b := s.Billing(ctx)
	on, err := s.onFor(ctx, b, userID)
	if err != nil {
		return Entitlement{}, err
	}
	if !on {
		return Entitlement{}, apierr.New(apierr.FeatureDisabled)
	}
	err = pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		// The user's subscription changes go one at a time.
		if _, err := q.LockUser(ctx, userID); err != nil {
			return fmt.Errorf("subscriptions: lock the user: %w", err)
		}
		st, err := s.status(ctx, q, userID, b.IsTestAccount(userID))
		switch {
		case err != nil:
			return err
		case st.Premium: // the trial running included: Premium is on already
			return apierr.New(apierr.SubscriptionActive)
		case st.TrialUsed:
			return apierr.New(apierr.TrialAlreadyUsed)
		}
		now, err := dbNow(ctx, q)
		if err != nil {
			return err
		}
		row, err := q.InsertSubscription(ctx, store.InsertSubscriptionParams{
			ID: platform.NewID(), UserID: userID, Source: string(Trial), Plan: string(PlanTrial), State: "active",
			StartsAt: now, EndsAt: now.AddDate(0, 0, TrialDays), Environment: string(Production),
		})
		if isUniqueViolation(err) {
			return apierr.New(apierr.TrialAlreadyUsed)
		}
		if err != nil {
			return fmt.Errorf("subscriptions: start the trial: %w", err)
		}
		return event(ctx, q, row, "trial_started")
	})
	if err != nil {
		return Entitlement{}, err
	}
	return s.Entitlement(ctx, userID)
}

func isUniqueViolation(err error) bool {
	var pgErr *pgconn.PgError
	return errors.As(err, &pgErr) && pgErr.Code == "23505"
}

// event records a change of a grant in the user's history.
func event(ctx context.Context, q *store.Queries, row store.Subscription, kind string) error {
	return paymentEvent(ctx, q, row, kind, "", false)
}

// paymentEvent is event with what is known of the payment: paid when one
// arrived with the change, and the store's id of its last charge.
func paymentEvent(ctx context.Context, q *store.Queries, row store.Subscription, kind, charge string, paid bool) error {
	endsAt := row.EndsAt
	params := store.InsertSubscriptionEventParams{
		ID: platform.NewID(), UserID: row.UserId, SubscriptionID: &row.ID, Kind: kind, Source: row.Source, EndsAt: &endsAt, Paid: paid,
	}
	if charge != "" {
		params.Charge = &charge
	}
	err := q.InsertSubscriptionEvent(ctx, params)
	if err != nil {
		return fmt.Errorf("subscriptions: record %s: %w", kind, err)
	}
	return nil
}

// GrantPaid gives the user a paid period for a website order, inside the
// caller's transaction (which holds the order). It starts now, or at the
// end of the Premium the user already has (a trial included), so no paid
// time is lost.
func GrantPaid(ctx context.Context, q *store.Queries, userID string, source Source, plan Plan, orderID string) (store.Subscription, error) {
	if _, err := q.LockUser(ctx, userID); err != nil {
		return store.Subscription{}, fmt.Errorf("subscriptions: lock the user: %w", err)
	}
	now, err := dbNow(ctx, q)
	if err != nil {
		return store.Subscription{}, err
	}
	start := now
	latest, err := q.LatestPremiumEnd(ctx, userID)
	if err != nil {
		return store.Subscription{}, fmt.Errorf("subscriptions: latest end: %w", err)
	}
	if latest.Valid && latest.Time.After(start) {
		start = latest.Time.UTC()
	}
	row, err := q.InsertSubscription(ctx, store.InsertSubscriptionParams{
		ID: platform.NewID(), UserID: userID, Source: string(source), Plan: string(plan), State: "active",
		StartsAt: start, EndsAt: PeriodEnd(plan, start), ExternalID: &orderID, Environment: string(Production),
	})
	if err != nil {
		return store.Subscription{}, fmt.Errorf("subscriptions: grant the order %s: %w", orderID, err)
	}
	return row, paymentEvent(ctx, q, row, "purchased", "", true)
}

// RevokePaid takes back the period a website order gave (a refund), inside
// the caller's transaction; nothing when there is none or it was taken
// back already.
func RevokePaid(ctx context.Context, q *store.Queries, source Source, orderID string) error {
	row, err := q.SubscriptionByExternal(ctx, store.SubscriptionByExternalParams{Source: string(source), Environment: string(Production), ExternalID: &orderID})
	switch {
	case errors.Is(err, pgx.ErrNoRows):
		return nil
	case err != nil:
		return fmt.Errorf("subscriptions: the order's grant: %w", err)
	}
	revoked, err := q.RevokeSubscription(ctx, row.ID)
	switch {
	case errors.Is(err, pgx.ErrNoRows):
		return nil // taken back before
	case err != nil:
		return fmt.Errorf("subscriptions: take back %s: %w", row.ID, err)
	}
	return event(ctx, q, revoked, "refunded")
}

// StoreWord is what a store said about one of its subscriptions.
type StoreWord struct {
	Source Source
	// Environment is the store's word for whether real money paid: a word
	// without one is recorded nowhere (the database refuses it).
	Environment Environment
	// ExternalID: the purchase token (Google Play) or the original
	// transaction id (App Store).
	ExternalID string
	ProductID  string
	Plan       Plan
	StartsAt   time.Time
	EndsAt     time.Time
	AutoRenew  bool
	// StoreState is the store's own word for the state (shown in logs).
	StoreState string
	// SignedAt is when the store said it: an older word (about the same
	// transaction) changes nothing.
	SignedAt time.Time
	// RevokedAt is set when the store took the purchase back (a refund,
	// a revocation).
	RevokedAt *time.Time
	// Lapsed: the store gives no access now although the period has not
	// ended (on hold, paused): the period is cut at SignedAt, unless the
	// word is a revocation (which already ends access and keeps its end).
	Lapsed bool
	// RefundReversed: the store took its refund back (Apple's
	// REFUND_REVERSED): the refunded grant gives Premium again, recorded
	// as "restored".
	RefundReversed bool
	// Charge is the store's id of the last charge that succeeded; "": the
	// store did not say.
	Charge string
	// InGrace: the last charge failed, and the store gives access while it
	// tries again.
	InGrace bool
	// PurchasedAt is when the transaction the word is about was bought
	// (Apple's: each renewal and change of plan is a transaction of its
	// own). A word about an older transaction than the recorded one changes
	// nothing, whenever it was signed. Zero: the word is about the whole
	// subscription (Google's). Later than SignedAt for a renewal Apple
	// charged before the period ended.
	PurchasedAt time.Time
	// Upgraded: another plan replaced the transaction at once, so it is
	// older than any other transaction, whatever its times say.
	Upgraded bool
	// NoRenewal: the word says nothing of the renewal or the grace period
	// (Apple's transaction alone).
	NoRenewal bool
}

// ErrPurchaseInUse: the purchase is another user's.
var ErrPurchaseInUse = errors.New("subscriptions: the purchase belongs to another account")

// ApplyStore records a store's word on a subscription for the user,
// creating the grant the first time. A purchase already recorded for
// another user is refused (ErrPurchaseInUse). restored marks the event of
// a first record as a restore.
func (s *Service) ApplyStore(ctx context.Context, userID string, w StoreWord, restored bool) (store.Subscription, error) {
	var out store.Subscription
	err := pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		if _, err := q.LockUser(ctx, userID); err != nil {
			return fmt.Errorf("subscriptions: lock the user: %w", err)
		}
		row, err := s.applyStore(ctx, q, userID, w, restored)
		out = row
		return err
	})
	return out, err
}

// PaymentsEnabled says whether payments are on for the user (the stores'
// service takes no purchase from an account they are off for). They are off
// when it cannot be read.
func (s *Service) PaymentsEnabled(ctx context.Context, userID string) bool {
	on, err := s.onFor(ctx, s.Billing(ctx), userID)
	if err != nil {
		s.log.WarnContext(ctx, "payments taken as off for the user", "err", err.Error())
	}
	return on
}

// TestAccount says whether the user is one of the test accounts: only
// their test purchases are taken, and count while they are on the list.
func (s *Service) TestAccount(ctx context.Context, userID string) bool {
	return s.Billing(ctx).IsTestAccount(userID)
}

// ApplyStoreWord is ApplyStore for the stores' service: a purchase of
// another user is ErrPurchaseInUse; premium says whether the recorded grant
// gives Premium now (on the database clock; a test purchase only to a test
// account).
func (s *Service) ApplyStoreWord(ctx context.Context, userID string, w StoreWord, restored bool) (premium bool, err error) {
	row, err := s.ApplyStore(ctx, userID, w, restored)
	if err != nil {
		return false, err
	}
	now, err := dbNow(ctx, s.q)
	if err != nil {
		return false, err
	}
	counts := row.Environment == string(Production) || s.TestAccount(ctx, userID)
	return counts && row.State == "active" && !now.Before(row.StartsAt) && now.Before(row.EndsAt), nil
}

// ApplyStoreToKnown records a store notification's word on a grant that
// exists; ok is false when no user has the purchase yet (the app sends it
// when it can).
func (s *Service) ApplyStoreToKnown(ctx context.Context, w StoreWord) (ok bool, err error) {
	err = pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		existing, err := q.SubscriptionByExternal(ctx, store.SubscriptionByExternalParams{Source: string(w.Source), Environment: string(w.Environment), ExternalID: &w.ExternalID})
		switch {
		case errors.Is(err, pgx.ErrNoRows):
			return nil
		case err != nil:
			return fmt.Errorf("subscriptions: find the purchase: %w", err)
		}
		ok = true
		_, err = s.applyStore(ctx, q, existing.UserId, w, false)
		return err
	})
	return ok, err
}

func (s *Service) applyStore(ctx context.Context, q *store.Queries, userID string, w StoreWord, restored bool) (store.Subscription, error) {
	start, end := w.StartsAt.UTC(), w.EndsAt.UTC()
	// A lapse ends access at the read; a revoked word keeps the purchase's
	// own end (the revocation already ends access), so that a later word
	// is compared with the refunded period, not with the time of the read.
	if w.Lapsed && w.RevokedAt == nil && w.SignedAt.Before(end) {
		end = w.SignedAt.UTC()
	}
	if !end.After(start) {
		end = start.Add(time.Second) // a period the store ended at its start: never Premium now
	}
	state := "active"
	if w.RevokedAt != nil {
		state = "revoked"
	}
	signed := w.SignedAt.UTC()
	var purchased, ordered, purchasedSigned *time.Time
	if !w.PurchasedAt.IsZero() {
		at := w.PurchasedAt.UTC().Truncate(time.Microsecond) // as the database keeps it
		first := earlier(at, signed)
		purchased, ordered, purchasedSigned = &at, &first, &signed
	}
	existing, err := q.SubscriptionByExternal(ctx, store.SubscriptionByExternalParams{Source: string(w.Source), Environment: string(w.Environment), ExternalID: &w.ExternalID})
	switch {
	case errors.Is(err, pgx.ErrNoRows):
		row, err := q.InsertSubscription(ctx, store.InsertSubscriptionParams{
			ID: platform.NewID(), UserID: userID, Source: string(w.Source), Plan: string(w.Plan), State: state,
			StartsAt: start, EndsAt: end, AutoRenew: w.AutoRenew && w.RevokedAt == nil, ExternalID: &w.ExternalID,
			ProductID: &w.ProductID, StoreState: &w.StoreState, StoreSignedAt: &signed, RevokedAt: w.RevokedAt, Environment: string(w.Environment),
			StorePurchasedAt: purchased, StoreOrderedAt: ordered, StorePurchasedSignedAt: purchasedSigned,
		})
		if isUniqueViolation(err) {
			return store.Subscription{}, ErrPurchaseInUse // another user's, recorded meanwhile
		}
		if err != nil {
			return store.Subscription{}, fmt.Errorf("subscriptions: record the purchase: %w", err)
		}
		kind := "purchased"
		switch {
		case w.RevokedAt != nil:
			kind = "revoked"
		case restored:
			kind = "restored"
		}
		return row, paymentEvent(ctx, q, row, kind, w.Charge, kind == "purchased" && !w.InGrace && !w.Lapsed)
	case err != nil:
		return store.Subscription{}, fmt.Errorf("subscriptions: find the purchase: %w", err)
	}
	if existing.UserId != userID {
		return store.Subscription{}, ErrPurchaseInUse
	}
	same, newer, err := transactionOrder(ctx, q, w, existing)
	if err != nil {
		return store.Subscription{}, err
	}
	if newer < 0 {
		// Also when it is the older transaction's refund: the newer one is
		// paid for on its own.
		if w.RevokedAt != nil {
			// Apple does not send it again: the log is its only trace (no
			// transaction id in it).
			s.log.InfoContext(ctx, "subscriptions: a refund of an older App Store transaction changed nothing: the recorded one is newer",
				"grant", existing.ID, "source", string(w.Source), "refundedAt", w.RevokedAt.UTC(),
				"refundedEndsAt", w.EndsAt.UTC(), "recordedEndsAt", existing.EndsAt.UTC())
		}
		return existing, nil
	}
	if same {
		// Signed again, it keeps its place in the order: what replaced it
		// was bought before the word that says so (its refund) was signed.
		if at := recordedOrder(existing); at != nil {
			first := earlier(*ordered, *at)
			ordered = &first
		}
	}
	if w.NoRenewal && same && w.RevokedAt == nil {
		// The recorded transaction itself again: the renewal and the grace
		// period, which it does not carry, stay as they are recorded.
		if existing.EndsAt.After(end) {
			end = existing.EndsAt
		}
		w.AutoRenew = existing.AutoRenew
	}
	var update store.UpdateStoreSubscriptionParams
	if newer == 0 && existing.StoreSignedAt != nil && signed.Before(existing.StoreSignedAt.UTC()) {
		if !lateGoogleRefund(w, existing) {
			if w.Source == GooglePlay && w.RevokedAt != nil && existing.State != "revoked" {
				// A refund read before a word about a later paid period
				// changes nothing, and Google does not send it again: the
				// log is its only trace (no purchase token in it).
				s.log.InfoContext(ctx, "subscriptions: a late Google refund changed nothing: the recorded word is about a later period",
					"grant", existing.ID, "source", string(w.Source), "refundedAt", w.RevokedAt.UTC(),
					"refundedEndsAt", w.EndsAt.UTC(), "recordedEndsAt", existing.EndsAt.UTC())
			}
			return existing, nil // an older word than the one recorded
		}
		// The refund is taken from the older word with Google's state then
		// and its period's end (the refunded period, which a later word is
		// compared with); the grant keeps the recorded word's stamp, so the
		// words older than that one still change nothing.
		refundedEnd := end
		if !googleEnded(w.StoreState, w.RevokedAt) && existing.EndsAt.After(end) {
			refundedEnd = existing.EndsAt // within the margin of the refunded period
		}
		update = store.UpdateStoreSubscriptionParams{
			ID: existing.ID, Plan: existing.Plan, State: "revoked", StartsAt: existing.StartsAt, EndsAt: refundedEnd,
			AutoRenew: false, ProductID: existing.ProductId, StoreState: &w.StoreState,
			StoreSignedAt: existing.StoreSignedAt, RevokedAt: w.RevokedAt,
			StorePurchasedAt: existing.StorePurchasedAt, StoreOrderedAt: existing.StoreOrderedAt, StorePurchasedSignedAt: existing.StorePurchasedSignedAt,
		}
	} else {
		revokedAt, autoRenew := w.RevokedAt, w.AutoRenew && w.RevokedAt == nil
		// A Google refund holds: a later word about the refunded period
		// (Google keeps a voided purchase's end in the future, and stamps
		// every word with the time it was read) gives nothing back, and the
		// grant keeps the refunded period. Only a new period, ending past
		// the refunded one (a renewal or a resubscription), clears it; the
		// database keeps microseconds, so a minute's margin is "past". A
		// refund of a purchase Google ended (EXPIRED) is never cleared: an
		// ended purchase does not renew (a new subscription is a new
		// purchase token), so a later word of it is a stale read; the grant
		// keeps Google's state at the refund, which says so. Not
		// Apple's: Apple signs each word when it is made, so a later word
		// without the revocation is Apple's own (REFUND_REVERSED gives the
		// grant back), and an older one is ignored above.
		storeState := &w.StoreState
		if w.Source == GooglePlay && existing.State == "revoked" && w.RevokedAt == nil &&
			(googleEnded(deref(existing.StoreState), existing.RevokedAt) || !end.After(existing.EndsAt.Add(time.Minute))) {
			state, revokedAt, autoRenew = "revoked", existing.RevokedAt, false
			start, end, storeState = existing.StartsAt, existing.EndsAt, existing.StoreState
		}
		update = store.UpdateStoreSubscriptionParams{
			ID: existing.ID, Plan: string(w.Plan), State: state, StartsAt: start, EndsAt: end,
			AutoRenew: autoRenew, ProductID: &w.ProductID, StoreState: storeState,
			StoreSignedAt: &signed, RevokedAt: revokedAt,
			StorePurchasedAt: purchased, StoreOrderedAt: ordered, StorePurchasedSignedAt: purchasedSigned,
		}
	}
	row, err := q.UpdateStoreSubscription(ctx, update)
	if err != nil {
		return store.Subscription{}, fmt.Errorf("subscriptions: update the purchase: %w", err)
	}
	// Another end of the period is a payment when the store charged for it:
	// the end also moves in the grace period, or as a gift.
	charged := false
	if w.Charge != "" && !w.InGrace {
		if charged, err = q.IsNewCharge(ctx, store.IsNewChargeParams{SubscriptionID: row.ID, Charge: w.Charge}); err != nil {
			return store.Subscription{}, fmt.Errorf("subscriptions: compare the charges: %w", err)
		}
	}
	for _, kind := range storeEvents(existing, row, w.RefundReversed) {
		if err := paymentEvent(ctx, q, row, kind, w.Charge, charged && kind == "renewed"); err != nil {
			return store.Subscription{}, err
		}
	}
	return row, nil
}

// shortestRenewal is the least a renewal moves a monthly period's end (into
// February), and no shorter than Apple's longest billing grace period.
const shortestRenewal = 28 * 24 * time.Hour

// transactionOrder says whether the word is about the transaction the grant
// was recorded from (same), and otherwise which is the newer: below 0 the
// recorded one, above 0 the word's. 0 and not the same: not known, or the
// store has no transactions (Google); the words then go by their signing.
//
// The order is that of buying, but Apple dates a renewal it charged early
// at the end of the period before, in the future: such a transaction
// counts as bought when Apple first signed a word about it, which is never
// later than the user's next change of plan (from then on Apple marks the
// replaced one, Upgraded). The grant keeps that time (storeOrderedAt), so a
// later word about the same transaction does not move it past what followed.
//
// The recorded times count only with the signing time it was recorded with:
// a server from before migration 00030 moves the grant and leaves them behind.
// Without them, a word is older when it is about another transaction, bought
// by the time of the recorded word, whose period ends before the recorded
// one: a transaction other than the last in the grant's history or, when
// the history does not say, one ending at least a renewal earlier.
func transactionOrder(ctx context.Context, q *store.Queries, w StoreWord, existing store.Subscription) (same bool, newer int, err error) {
	if w.PurchasedAt.IsZero() {
		return false, 0, nil
	}
	bought := w.PurchasedAt.UTC().Truncate(time.Microsecond)
	signed := w.SignedAt.UTC()
	if orderKnown(existing) {
		switch {
		case bought.Equal(*existing.StorePurchasedAt):
			return true, 0, nil
		case w.Upgraded:
			return false, -1, nil
		}
		return false, cmp.Or(earlier(bought, signed).Compare(*existing.StoreOrderedAt), signed.Compare(*existing.StoreSignedAt)), nil
	}
	last, err := q.LastChargeOfGrant(ctx, existing.ID)
	if err != nil && !errors.Is(err, pgx.ErrNoRows) {
		return false, 0, fmt.Errorf("subscriptions: read the grant's last charge: %w", err)
	}
	if last != "" && last == w.Charge {
		return true, 0, nil
	}
	ahead := existing.EndsAt.Sub(w.EndsAt)
	other := ahead >= shortestRenewal
	if last != "" && w.Charge != "" {
		if w.Upgraded {
			return false, -1, nil
		}
		other = ahead > 0
	}
	meanwhile := existing.StoreSignedAt == nil || !bought.After(*existing.StoreSignedAt)
	if other && (w.RevokedAt != nil || (existing.State == "active" && meanwhile)) {
		return false, -1, nil
	}
	return false, 0, nil
}

// orderKnown says whether the grant's transaction times are those of the word
// it was recorded from last.
func orderKnown(g store.Subscription) bool {
	return g.StorePurchasedAt != nil && g.StoreOrderedAt != nil && g.StorePurchasedSignedAt != nil && g.StoreSignedAt != nil &&
		g.StorePurchasedSignedAt.Equal(*g.StoreSignedAt)
}

// recordedOrder is the grant's place in the order: the one kept with it, or,
// when an older server recorded it, when the word it recorded was signed.
func recordedOrder(g store.Subscription) *time.Time {
	if orderKnown(g) {
		return g.StoreOrderedAt
	}
	return g.StoreSignedAt
}

// earlier is the earlier of two times.
func earlier(a, b time.Time) time.Time {
	if b.Before(a) {
		return b
	}
	return a
}

// lateGoogleRefund says whether an older Google word than the one recorded
// still takes the purchase back. Google stamps a word with the time the
// server read the purchase, so a refund (a voided purchase, a revocation)
// can be read before another word about the purchase (the app's
// submission or restore, another notification) and recorded after it; no
// later word repeats the refund, so dropping it as older would leave the
// refunded purchase giving Premium to its period's end. The refund is kept
// unless the recorded word is about a new period, ending past the refunded
// one: the rule a refund recorded first follows (a renewal, a recovery from
// hold), so the order the two words are recorded in gives the same result.
// A refund of a purchase Google ended (EXPIRED) is kept whatever the
// recorded word says: an ended purchase does not renew, so a word showing
// it running is a read from before the refund. Apple signs each word when
// it is made, so an older Apple word stays older.
func lateGoogleRefund(w StoreWord, existing store.Subscription) bool {
	if w.Source != GooglePlay || w.RevokedAt == nil || existing.State == "revoked" {
		return false
	}
	return googleEnded(w.StoreState, w.RevokedAt) || !existing.EndsAt.After(w.EndsAt.UTC().Add(time.Minute))
}

// GoogleStateExpired is Google Play's state of a subscription that has ended
// for good (SubscriptionPurchaseV2.subscriptionState): it never renews; a
// new subscription is a new purchase token.
const GoogleStateExpired = "SUBSCRIPTION_STATE_EXPIRED"

// googleEnded says whether a Google refund is of a purchase Google ended:
// its state at the refund is EXPIRED (a revocation ends it), not a refund of
// an order whose purchase runs on (active, cancelled, on hold, paused).
func googleEnded(storeState string, revokedAt *time.Time) bool {
	return revokedAt != nil && storeState == GoogleStateExpired
}

func deref(s *string) string {
	if s == nil {
		return ""
	}
	return *s
}

// storeEvents are the history entries a store's word makes: what changed.
// reversed: the word takes a refund back.
func storeEvents(before, after store.Subscription, reversed bool) []string {
	var kinds []string
	switch {
	case reversed && before.State == "revoked" && after.State == "active":
		kinds = append(kinds, "restored")
	case before.State == "active" && after.State == "revoked":
		kinds = append(kinds, "refunded")
	case after.State == "active" && after.EndsAt.After(before.EndsAt):
		kinds = append(kinds, "renewed")
	case after.State == "active" && after.EndsAt.Before(before.EndsAt):
		kinds = append(kinds, "expired")
	}
	if after.State == "active" && before.AutoRenew != after.AutoRenew && !slices.Contains(kinds, "refunded") {
		if after.AutoRenew {
			kinds = append(kinds, "renewal_on")
		} else {
			kinds = append(kinds, "renewal_off")
		}
	}
	return kinds
}

// Event is one entry of a user's history.
type Event struct {
	Kind   string
	Source Source
	EndsAt *time.Time
	At     time.Time
	// Test: of a test purchase.
	Test bool
}

// History is the user's latest events, newest first.
func (s *Service) History(ctx context.Context, userID string, limit int32) ([]Event, error) {
	rows, err := s.q.SubscriptionEventsOfUser(ctx, store.SubscriptionEventsOfUserParams{UserID: userID, RowLimit: limit})
	if err != nil {
		return nil, fmt.Errorf("subscriptions: history: %w", err)
	}
	out := make([]Event, 0, len(rows))
	for _, r := range rows {
		out = append(out, Event{Kind: r.Kind, Source: Source(r.Source), EndsAt: r.EndsAt, At: r.At, Test: r.Test})
	}
	return out, nil
}
