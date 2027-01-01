// Package quota holds the daily limits of the AI features: how many calls
// of a feature a user may make in a day. The counters live in PostgreSQL
// (the "AiUsage" table, one row per user, feature and day), the rows the
// Next.js server counted on too (until B7.6).
//
// The day is the calendar day in Uzbekistan (UTC+5), on the database's
// clock. A caller charges before it asks a provider and refunds when the
// provider did not answer; an answer the server refused gives the unit back
// RefusedRefunds times a day (GiveBack).
package quota

import (
	"context"
	"fmt"
	"log/slog"
	"time"

	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/ai"
	"lookly/internal/platform"
	"lookly/internal/store"
)

// limits are a user's calls per day. The numbers are the owner's decision:
// lowered for the free app on 2026-12-19 (the stylist and the outfit choice
// from 50 and 30 to 10, the garment analysis from 50 to 30).
var limits = map[ai.Feature]int32{
	ai.StylistChat:      10,
	ai.ClothingAnalysis: 30,
	ai.ColorAnalysis:    10,
	// One call per generation of outfits.
	ai.OutfitExplanation: 10,
	// One unit per purchase check (its analysis and its verdict text), the
	// limit while payments are off (owner decision, 2026-12-24).
	ai.PurchaseCheck: 5,
}

// Limited are the features with a daily limit, in the order the admin
// panel lists the parts of the app (docs/plan/B8.md, "AI markazi").
func Limited() []ai.Feature {
	return []ai.Feature{ai.ClothingAnalysis, ai.OutfitExplanation, ai.StylistChat, ai.ColorAnalysis, ai.PurchaseCheck}
}

// Limit is a feature's calls per user and day; ok is false for a feature
// that has no limit, which is never charged.
func Limit(feature ai.Feature) (limit int, ok bool) {
	l, ok := limits[feature]
	return int(l), ok
}

// RefusedRefunds is how many units a user's day gives back, over all the AI
// features together, for answers the provider gave and the server refused
// (malformed, ungrounded after the correction, filtered). The provider was
// paid for them, so past this number the unit stays used: a user's paid
// calls a day are bounded by the features' limits and this.
const RefusedRefunds = 3

// refusedCounter is the "feature" of the row that counts them. It is no
// feature: it is never charged, and Limited does not name it.
const refusedCounter = "refused_answer"

// GiveBack gives the unit of a piece of work that ended without an answer
// back to the day it was taken from, inside the transaction that ends the
// work (q): so once, however often its job runs. refused: the provider
// answered and the server refused the answer; the unit then goes back only
// within RefusedRefunds. It says whether the unit went back.
func GiveBack(ctx context.Context, q *store.Queries, userID string, feature ai.Feature, day pgtype.Date, refused bool) (bool, error) {
	if !refused {
		err := q.RefundAIUsage(ctx, store.RefundAIUsageParams{UserId: userID, Feature: string(feature), Day: day})
		return err == nil, err
	}
	return q.RefundRefusedAIUsage(ctx, store.RefundRefusedAIUsageParams{
		ID: platform.NewID(), UserID: userID, Counter: refusedCounter, Day: day, MaxRefunds: RefusedRefunds, Feature: string(feature),
	})
}

// refundTimeout bounds a refund, which does not end with its request.
const refundTimeout = 5 * time.Second

// Recorder is told every quota decision (the monitoring's "ai.quota").
type Recorder interface {
	// action: charged, rejected, refunded or store_error.
	RecordQuota(ctx context.Context, feature ai.Feature, provider, action, reason string)
}

// Tiers is the user's daily limit of a feature by their tier (B11,
// subscriptions.Service): the free tier's or Premium's while payments are
// on; tiered is false while they are off, and the limits above hold.
type Tiers interface {
	DailyLimit(ctx context.Context, userID string, feature ai.Feature) (limit int, tiered bool, err error)
}

// Service charges and refunds.
type Service struct {
	pool    *pgxpool.Pool
	queries *store.Queries
	events  Recorder
	log     *slog.Logger
	tiers   Tiers
}

// Option configures a Service.
type Option func(*Service)

// WithTiers takes each user's limit from their tier; without it every user
// has the limits above.
func WithTiers(t Tiers) Option { return func(s *Service) { s.tiers = t } }

// New returns the service.
func New(pool *pgxpool.Pool, events Recorder, log *slog.Logger, opts ...Option) *Service {
	s := &Service{pool: pool, queries: store.New(pool), events: events, log: log}
	for _, o := range opts {
		o(s)
	}
	return s
}

// Charge is the answer to a charge. The zero value took nothing.
type Charge struct {
	// Allowed: the call was counted. Otherwise the day's limit is reached
	// and nothing was counted.
	Allowed bool
	// Used is the day's count, with this call when it was allowed.
	Used  int
	Limit int
	// RetryAfter is the time until the next day begins, when the counts
	// start again: at least a second.
	RetryAfter time.Duration

	userID   string
	feature  ai.Feature
	provider string
	day      pgtype.Date
}

// Charge counts one call of the feature for the user, or refuses when the
// user's limit for the day is reached. provider names who will be asked
// (for the monitoring).
func (s *Service) Charge(ctx context.Context, userID string, feature ai.Feature, provider string) (Charge, error) {
	if _, ok := limits[feature]; !ok {
		return Charge{}, fmt.Errorf("quota: no limit for feature %q", feature)
	}
	limit, err := s.dailyLimit(ctx, userID, feature)
	if err != nil {
		s.events.RecordQuota(ctx, feature, provider, "store_error", "tier_failed")
		return Charge{}, err
	}
	row, err := s.queries.ChargeAIUsage(ctx, store.ChargeAIUsageParams{ID: platform.NewID(), UserID: userID, Feature: string(feature), DayLimit: limit})
	if err != nil {
		s.events.RecordQuota(ctx, feature, provider, "store_error", "consume_failed")
		return Charge{}, fmt.Errorf("quota: charge %s: %w", feature, err)
	}
	charge := Charge{
		Allowed: row.Count > 0, Used: int(row.Count), Limit: int(limit), RetryAfter: time.Duration(row.SecondsUntilNextDay) * time.Second,
		userID: userID, feature: feature, provider: provider, day: row.Day,
	}
	if !charge.Allowed {
		charge.Used = charge.Limit
		s.events.RecordQuota(ctx, feature, provider, "rejected", "")
		return charge, nil
	}
	s.events.RecordQuota(ctx, feature, provider, "charged", "")
	return charge, nil
}

// Remaining is how many more calls of the feature the user can make today.
// It takes nothing: the answer is for showing, and Charge decides.
func (s *Service) Remaining(ctx context.Context, userID string, feature ai.Feature) (int, error) {
	if _, ok := limits[feature]; !ok {
		return 0, fmt.Errorf("quota: no limit for feature %q", feature)
	}
	limit, err := s.dailyLimit(ctx, userID, feature)
	if err != nil {
		return 0, err
	}
	used, err := s.queries.AIUsageToday(ctx, store.AIUsageTodayParams{UserId: userID, Feature: string(feature)})
	if err != nil {
		return 0, fmt.Errorf("quota: today's use of %s: %w", feature, err)
	}
	// A tier's limit can fall below what was used under the one before.
	return int(max(limit-used, 0)), nil
}

// dailyLimit is the user's limit of a feature that has one: their tier's
// while tiers hold.
func (s *Service) dailyLimit(ctx context.Context, userID string, feature ai.Feature) (int32, error) {
	if s.tiers != nil {
		tier, tiered, err := s.tiers.DailyLimit(ctx, userID, feature)
		if err != nil {
			return 0, fmt.Errorf("quota: the tier's limit of %s: %w", feature, err)
		}
		if tiered {
			return int32(tier), nil
		}
	}
	return limits[feature], nil
}

// Day is the day (in Uzbekistan) an allowed charge was taken from: kept
// with what holds the unit, to give it back to that day later.
func (c Charge) Day() pgtype.Date { return c.day }

// Refund gives an allowed charge back, to the day it was taken from; reason
// is a code for the monitoring. It never fails and does not end with the
// request: a unit that could not be given back is logged. A charge is
// refunded at most once by its caller; the count never goes below zero.
func (s *Service) Refund(ctx context.Context, charge Charge, reason string) {
	if !charge.Allowed {
		return
	}
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), refundTimeout)
	defer cancel()
	err := s.queries.RefundAIUsage(ctx, store.RefundAIUsageParams{UserId: charge.userID, Feature: string(charge.feature), Day: charge.day})
	if err != nil {
		s.log.ErrorContext(ctx, "ai quota refund failed", "feature", string(charge.feature), "err", err.Error())
		s.events.RecordQuota(ctx, charge.feature, charge.provider, "store_error", "refund_failed")
		return
	}
	s.events.RecordQuota(ctx, charge.feature, charge.provider, "refunded", reason)
}
