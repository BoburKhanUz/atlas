package admin

import (
	"context"
	"fmt"
	"slices"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/ai"
	"lookly/internal/quota"
	"lookly/internal/store"
)

// The dashboard (B8.5, docs/plan/B8.md: Boshqaruv paneli): counts computed
// on request for a period of Tashkent days, as the AI centre counts them.

// Count is a count of the period and of the period before.
type Count struct{ Current, Previous int }

// ActiveUsers are the users active in the period and in the period
// before. Previous is nil when it cannot be counted: sessions replaced
// more than 30 days ago are deleted, so the 30 days before 30 kun are gone.
type ActiveUsers struct {
	Current  int
	Previous *int
}

// DashboardUsers are the accounts: all now, the new ones, the active ones.
type DashboardUsers struct {
	Total  int
	New    Count
	Active ActiveUsers
}

// Bucket is an hour or a day of the series: its first instant, the
// accounts created in it and the AI calls per part (quota.Limited's order).
type Bucket struct {
	Start    time.Time
	NewUsers int
	AICalls  []PartCalls
}

// PartCalls are a part's AI calls in a bucket.
type PartCalls struct {
	Feature ai.Feature
	Calls   int
}

// Corrections are the items added in the period that were analysed and
// those of them the user corrected; Share is nil when none was analysed.
type Corrections struct {
	Analysed, Corrected int
	Share               *float64
}

// Activity is what users did in the period. SavedOutfits are the outfits
// stored in the period that are saved now (an outfit has no time of
// saving).
type Activity struct {
	ItemsAdded, CandidatesShown, SavedOutfits, StylistMessages int
}

// Dashboard is the dashboard of a period. Unit is "hour" (today) or "day".
type Dashboard struct {
	Period       string
	From, To     time.Time
	Users        DashboardUsers
	AI, Previous AIFigures
	Unit         string
	Series       []Bucket
	Budget       AIBudget
	Corrections  Corrections
	Activity     Activity
}

// DashboardService computes the dashboard.
type DashboardService struct {
	pool    *pgxpool.Pool
	budgets Budgets
}

// NewDashboard is a DashboardService.
func NewDashboard(pool *pgxpool.Pool, budgets Budgets) *DashboardService {
	return &DashboardService{pool: pool, budgets: budgets}
}

// activeHistoryDays is how far back sessions are kept for certain: the
// cleanup deletes sessions replaced more than 30 days ago.
const activeHistoryDays = 30

// Read is the dashboard of period (one of AIPeriodKeys), on the database
// clock, read in one snapshot. Today is shown per hour up to the current
// one; the other periods per day.
func (s *DashboardService) Read(ctx context.Context, period string) (Dashboard, error) {
	days, ok := periodDays(period)
	if !ok {
		return Dashboard{}, fmt.Errorf("dashboard: unknown period %q", period)
	}
	budget, err := s.budgets.MonthlyAIBudget(ctx)
	if err != nil {
		return Dashboard{}, err
	}
	out := Dashboard{Period: period}
	err = pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.RepeatableRead, AccessMode: pgx.ReadOnly}, func(tx pgx.Tx) error {
		q := store.New(tx)
		clock, err := q.AdminAiNow(ctx)
		if err != nil {
			return fmt.Errorf("read the clock: %w", err)
		}
		w := windowOf(clock.Time, days)
		out.From, out.To = w.from, w.now
		counts, err := q.AdminDashboardCounts(ctx, store.AdminDashboardCountsParams{
			FromAt: instant(w.from), ToAt: instant(w.end), PrevFromAt: instant(w.prevFrom), PrevToAt: instant(w.prevTo),
		})
		if err != nil {
			return fmt.Errorf("read the counts: %w", err)
		}
		out.Users = DashboardUsers{
			Total:  int(counts.UsersTotal),
			New:    Count{Current: int(counts.UsersNew), Previous: int(counts.UsersNewPrevious)},
			Active: ActiveUsers{Current: int(counts.UsersActive)},
		}
		if w.now.Sub(w.prevFrom) <= activeHistoryDays*24*time.Hour {
			previous := int(counts.UsersActivePrevious)
			out.Users.Active.Previous = &previous
		}
		out.Corrections = Corrections{Analysed: int(counts.ItemsAnalysed), Corrected: int(counts.ItemsCorrected)}
		if counts.ItemsAnalysed > 0 {
			share := float64(counts.ItemsCorrected) / float64(counts.ItemsAnalysed)
			out.Corrections.Share = &share
		}
		out.Activity = Activity{
			ItemsAdded: int(counts.ItemsAdded), CandidatesShown: int(counts.CandidatesShown),
			SavedOutfits: int(counts.SavedOutfits), StylistMessages: int(counts.StylistMessages),
		}
		current, err := figuresOf(ctx, q, w.from, w.end)
		if err != nil {
			return err
		}
		previous, err := figuresOf(ctx, q, w.prevFrom, w.prevTo)
		if err != nil {
			return err
		}
		out.AI, out.Previous = current.total, previous.total
		if out.Unit, out.Series, err = series(ctx, q, w, days); err != nil {
			return err
		}
		out.Budget, err = monthBudget(ctx, q, w.now.In(tashkent), budget)
		return err
	})
	if err != nil {
		return Dashboard{}, fmt.Errorf("dashboard: %w", err)
	}
	return out, nil
}

// series are the period's buckets, oldest first: today's hours up to the
// current one, or the period's days.
func series(ctx context.Context, q *store.Queries, w window, days int) (string, []Bucket, error) {
	unit, length, n := "day", 24*time.Hour, days
	if days == 1 {
		unit, length, n = "hour", time.Hour, w.now.In(tashkent).Hour()+1
	}
	buckets := make([]Bucket, n)
	parts := quota.Limited()
	for i := range buckets {
		buckets[i] = Bucket{Start: w.from.Add(time.Duration(i) * length), AICalls: make([]PartCalls, len(parts))}
		for j, f := range parts {
			buckets[i].AICalls[j] = PartCalls{Feature: f}
		}
	}
	seconds := int32(length / time.Second)
	users, err := q.AdminDashboardNewUsers(ctx, store.AdminDashboardNewUsersParams{FromAt: instant(w.from), ToAt: instant(w.end), BucketSeconds: seconds})
	if err != nil {
		return "", nil, fmt.Errorf("read the new users per %s: %w", unit, err)
	}
	for _, r := range users {
		// An account later than the clock (none is) has no bucket yet.
		if r.Bucket >= 0 && int(r.Bucket) < n {
			buckets[r.Bucket].NewUsers = int(r.Users)
		}
	}
	calls, err := q.AdminDashboardAiCalls(ctx, store.AdminDashboardAiCallsParams{FromAt: instant(w.from), ToAt: instant(w.end), BucketSeconds: seconds})
	if err != nil {
		return "", nil, fmt.Errorf("read the AI calls per %s: %w", unit, err)
	}
	for _, r := range calls {
		// A record later than the clock (none is) has no bucket yet.
		if r.Bucket < 0 || int(r.Bucket) >= n {
			continue
		}
		j := slices.Index(parts, ai.Feature(r.Feature))
		if j < 0 {
			// The KPIs count every part: the chart must not lose one.
			return "", nil, fmt.Errorf("an AI call record of the part %q, which the chart does not show", r.Feature)
		}
		buckets[r.Bucket].AICalls[j].Calls = int(r.Calls)
	}
	return unit, buckets, nil
}

// instant is t for a timestamptz parameter.
func instant(t time.Time) pgtype.Timestamptz {
	return pgtype.Timestamptz{Time: t.UTC(), Valid: true}
}
