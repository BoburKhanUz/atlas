package admin

import (
	"context"
	"fmt"
	"math"
	"slices"
	"strconv"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/ai"
	"lookly/internal/appsettings"
	"lookly/internal/config"
	"lookly/internal/platform"
	"lookly/internal/quota"
	"lookly/internal/store"
)

// The AI centre (B8.4, docs/plan/B8.md: AI markazi, AI figures from the
// records): figures computed on request from the AI call records, in
// periods of Tashkent days.

// tashkent is the calendar the periods and the budget's month count in.
var tashkent = time.FixedZone("UTC+5", int(platform.TashkentOffset/time.Second))

// aiPeriods are the AI centre's periods, in AIPeriodKeys' order, with
// their days, today included.
var aiPeriods = []aiPeriod{{"today", 1}, {"7d", 7}, {"30d", 30}}

type aiPeriod struct {
	key  string
	days int
}

// window is a period on the clock now: [from, end) is the period, from
// the first of its Tashkent days to the end of today (no record is later
// than the clock); [prevFrom, prevTo) is the period before, as many days
// back and as long as the period so far (today until now: yesterday until
// the same time).
type window struct {
	now, from, end, prevFrom, prevTo time.Time
}

func windowOf(clock time.Time, days int) window {
	now := clock.UTC()
	local := now.In(tashkent)
	today := time.Date(local.Year(), local.Month(), local.Day(), 0, 0, 0, 0, tashkent)
	from := today.AddDate(0, 0, 1-days).UTC()
	prevFrom := from.AddDate(0, 0, -days)
	return window{
		now: now, from: from, end: today.AddDate(0, 0, 1).UTC(),
		prevFrom: prevFrom, prevTo: prevFrom.Add(now.Sub(from)),
	}
}

// periodDays are the days of period (one of AIPeriodKeys).
func periodDays(period string) (int, bool) {
	i := slices.IndexFunc(aiPeriods, func(p aiPeriod) bool { return p.key == period })
	if i < 0 {
		return 0, false
	}
	return aiPeriods[i].days, true
}

// AIPeriodKeys are the periods of the AI centre and the dashboard.
func AIPeriodKeys() []string {
	keys := make([]string, 0, len(aiPeriods))
	for _, p := range aiPeriods {
		keys = append(keys, p.key)
	}
	return keys
}

// AIFigures are the records of a period. FailureShare and AvgLatencyMs are
// nil with no call left to count; CostUSD is nil when the cost is unknown
// (a successful call of a real provider without a cost: no prices, or no
// token counts reported), never 0 then.
type AIFigures struct {
	Calls, Failures           int
	FailureShare              *float64
	AvgLatencyMs              *int
	InputTokens, OutputTokens int64
	CostUSD                   *float64
}

// AIPart is the figures of one part of the app.
type AIPart struct {
	Feature ai.Feature
	Figures AIFigures
}

// AIModel is the figures of one provider and model.
type AIModel struct {
	Provider, Model string
	Figures         AIFigures
}

// AIFailure is a failed call: no user, no text.
type AIFailure struct {
	At                                           time.Time
	Feature, Provider, Model, Outcome, ErrorCode string
	LatencyMs                                    int
}

// AIBudget is the Tashkent month's cost against the monthly budget. Share
// is nil when the cost is unknown or no budget is set.
type AIBudget struct {
	Month     string // YYYY-MM
	CostUSD   *float64
	BudgetUSD *int
	Share     *float64
}

// AIRoute is the provider and model a part asks.
type AIRoute struct {
	Feature         ai.Feature
	Provider, Model string
}

// AIKey says whether a real provider's key is configured (never the key).
type AIKey struct {
	Provider string
	Set      bool
}

// PromptVersions are the versions of the prompts and analyses the AI
// centre shows.
type PromptVersions struct {
	Stylist, ClothingAnalysis, OutfitRanking, OutfitEngine, ColorAnalysis string
}

// AILimit is a part's calls per user and Tashkent day.
type AILimit struct {
	Feature ai.Feature
	// Limit is the server's own limit, or while payments are on the free
	// tier's; Premium is Premium's then (nil while payments are off).
	Limit   int
	Premium *int
}

// AISettings are the server's AI settings as the AI centre shows them.
type AISettings struct {
	Routes      []AIRoute
	Keys        []AIKey
	Prompts     PromptVersions
	DailyLimits []AILimit
}

// NewAISettings are the settings of cfg; color is the colour analysis's
// provider and model (the app's own analysis, no model asked).
func NewAISettings(cfg config.AI, color AIRoute, prompts PromptVersions) AISettings {
	out := AISettings{
		Routes: []AIRoute{
			{Feature: ai.ClothingAnalysis, Provider: cfg.Vision.Provider, Model: cfg.Vision.Model},
			{Feature: ai.OutfitExplanation, Provider: cfg.Outfit.Provider, Model: cfg.Outfit.Model},
			{Feature: ai.StylistChat, Provider: cfg.Stylist.Provider, Model: cfg.Stylist.Model},
		},
		Keys: []AIKey{}, Prompts: prompts, DailyLimits: []AILimit{},
	}
	color.Feature = ai.ColorAnalysis
	out.Routes = append(out.Routes, color)
	// The buying advisor's check (BA2) is analysed by the vision's
	// provider and model (its verdict text, from BA2.5, by the same).
	out.Routes = append(out.Routes, AIRoute{Feature: ai.PurchaseCheck, Provider: cfg.Vision.Provider, Model: cfg.Vision.Model})
	// Each provider a part may be switched to says whether its key is set.
	for _, provider := range cfg.Approved {
		out.Keys = append(out.Keys, AIKey{Provider: provider, Set: cfg.KeySet[provider]})
	}
	for _, f := range quota.Limited() {
		if limit, ok := quota.Limit(f); ok {
			out.DailyLimits = append(out.DailyLimits, AILimit{Feature: f, Limit: limit})
		}
	}
	return out
}

// AILatency is the latency of a part's successful calls (P1.2): their
// number, median and 95th percentile (nil without a call).
type AILatency struct {
	Feature  ai.Feature
	Calls    int
	P50, P95 *int
}

// AIErrorCode is the failed calls of a part with one outcome and error code.
type AIErrorCode struct {
	Feature, Outcome, ErrorCode string
	Calls                       int
}

// AICentre is the AI centre of a period.
type AICentre struct {
	Period         string
	From, To       time.Time
	Totals         AIFigures
	Previous       AIFigures
	Parts          []AIPart
	Models         []AIModel
	RecentFailures []AIFailure
	Latency        []AILatency
	ErrorCodes     []AIErrorCode
	Budget         AIBudget
	Settings       AISettings
}

// Budgets reads the monthly AI budget (*appsettings.Service).
type Budgets interface {
	MonthlyAIBudget(ctx context.Context) (*int, error)
	// Policy is the app's policy as stored: its Billing gives the tiers'
	// limits while payments are on (B11).
	Policy(ctx context.Context) (appsettings.Policy, error)
}

// AICentreService computes the AI centre.
type AICentreService struct {
	pool     *pgxpool.Pool
	budgets  Budgets
	settings AISettings
}

// NewAICentre is an AICentreService.
func NewAICentre(pool *pgxpool.Pool, budgets Budgets, settings AISettings) *AICentreService {
	return &AICentreService{pool: pool, budgets: budgets, settings: settings}
}

// figureLevels are the levels of store.AdminAiFigures' rows.
const (
	levelPart  = 3
	levelModel = 4
	levelTotal = 7
)

// Read is the AI centre of period (one of AIPeriodKeys), on the database
// clock that stamped the records, read in one snapshot. The period before
// starts as many days earlier and is as long as the period so far (today
// until now: yesterday until the same time).
func (s *AICentreService) Read(ctx context.Context, period string) (AICentre, error) {
	days, ok := periodDays(period)
	if !ok {
		return AICentre{}, fmt.Errorf("ai centre: unknown period %q", period)
	}
	budget, err := s.budgets.MonthlyAIBudget(ctx)
	if err != nil {
		return AICentre{}, err
	}
	out := AICentre{Period: period, Settings: s.settings}
	policy, err := s.budgets.Policy(ctx)
	if err != nil {
		return AICentre{}, err
	}
	if b := policy.Billing; b.OnForEveryone() {
		// The tiers' limits hold for everyone while payments are on for
		// everyone (B11); while they are on for the test accounts only,
		// the users' limits are the server's own.
		limits := make([]AILimit, 0, len(s.settings.DailyLimits))
		for _, l := range s.settings.DailyLimits {
			premium := b.Limit(appsettings.TierPremium, string(l.Feature))
			limits = append(limits, AILimit{Feature: l.Feature, Limit: b.Limit(appsettings.TierFree, string(l.Feature)), Premium: &premium})
		}
		out.Settings.DailyLimits = limits
	}
	err = snapshot(ctx, s.pool, func(q *store.Queries, now time.Time) error {
		w := windowOf(now, days)
		out.From, out.To = w.from, w.now
		current, err := figuresOf(ctx, q, w.from, w.end)
		if err != nil {
			return err
		}
		previous, err := figuresOf(ctx, q, w.prevFrom, w.prevTo)
		if err != nil {
			return err
		}
		if out.Budget, err = monthBudget(ctx, q, w.now.In(tashkent), budget); err != nil {
			return err
		}
		out.Totals, out.Previous = current.total, previous.total
		out.Models = current.models
		out.Parts = []AIPart{}
		for _, f := range quota.Limited() {
			out.Parts = append(out.Parts, AIPart{Feature: f, Figures: current.parts[f]})
		}
		if out.Latency, err = latencyOf(ctx, q, w); err != nil {
			return err
		}
		codes, err := q.AdminAiErrorCodes(ctx, store.AdminAiErrorCodesParams{FromAt: instant(w.from), ToAt: instant(w.end)})
		if err != nil {
			return fmt.Errorf("read the error codes: %w", err)
		}
		out.ErrorCodes = []AIErrorCode{}
		for _, r := range codes {
			out.ErrorCodes = append(out.ErrorCodes, AIErrorCode{Feature: r.Feature, Outcome: r.Outcome, ErrorCode: r.ErrorCode, Calls: int(r.Calls)})
		}
		failures, err := q.AdminAiRecentFailures(ctx)
		if err != nil {
			return fmt.Errorf("read the last failures: %w", err)
		}
		out.RecentFailures = []AIFailure{}
		for _, r := range failures {
			out.RecentFailures = append(out.RecentFailures, AIFailure{
				At: r.At.UTC(), Feature: r.Feature, Provider: r.Provider, Model: r.Model, Outcome: r.Outcome, ErrorCode: r.ErrorCode, LatencyMs: int(r.LatencyMs),
			})
		}
		return nil
	})
	if err != nil {
		return AICentre{}, fmt.Errorf("ai centre: %w", err)
	}
	return out, nil
}

// latencyOf is each part's latency of successful calls in w, in the order
// of the parts.
func latencyOf(ctx context.Context, q *store.Queries, w window) ([]AILatency, error) {
	rows, err := q.AdminAiLatency(ctx, store.AdminAiLatencyParams{FromAt: instant(w.from), ToAt: instant(w.end)})
	if err != nil {
		return nil, fmt.Errorf("read the latency: %w", err)
	}
	byPart := map[string]store.AdminAiLatencyRow{}
	for _, r := range rows {
		byPart[r.Feature] = r
	}
	out := []AILatency{}
	for _, f := range quota.Limited() {
		l := AILatency{Feature: f}
		if r, ok := byPart[string(f)]; ok && r.Calls > 0 {
			p50, p95 := int(r.P50Ms), int(r.P95Ms)
			l.Calls, l.P50, l.P95 = int(r.Calls), &p50, &p95
		}
		out = append(out, l)
	}
	return out, nil
}

// MonthBudget is this Tashkent month's cost against the monthly budget, on
// the database clock.
func (s *AICentreService) MonthBudget(ctx context.Context) (AIBudget, error) {
	budget, err := s.budgets.MonthlyAIBudget(ctx)
	if err != nil {
		return AIBudget{}, err
	}
	var out AIBudget
	err = snapshot(ctx, s.pool, func(q *store.Queries, now time.Time) error {
		var err error
		out, err = monthBudget(ctx, q, now.In(tashkent), budget)
		return err
	})
	if err != nil {
		return AIBudget{}, fmt.Errorf("ai budget: %w", err)
	}
	return out, nil
}

// snapshot runs f in one read-only snapshot of the database, with now on
// the database clock: every page's figures are read at one instant.
func snapshot(ctx context.Context, pool *pgxpool.Pool, f func(q *store.Queries, now time.Time) error) error {
	return pgx.BeginTxFunc(ctx, pool, pgx.TxOptions{IsoLevel: pgx.RepeatableRead, AccessMode: pgx.ReadOnly}, func(tx pgx.Tx) error {
		q := store.New(tx)
		clock, err := q.AdminAiNow(ctx)
		if err != nil {
			return fmt.Errorf("read the clock: %w", err)
		}
		return f(q, clock.Time)
	})
}

// monthBudget is the cost of the month of local (a Tashkent time) against
// budget (nil: not set).
func monthBudget(ctx context.Context, q *store.Queries, local time.Time, budget *int) (AIBudget, error) {
	monthStart := time.Date(local.Year(), local.Month(), 1, 0, 0, 0, 0, tashkent)
	month, err := figuresOf(ctx, q, monthStart, monthStart.AddDate(0, 1, 0))
	if err != nil {
		return AIBudget{}, err
	}
	out := AIBudget{Month: monthStart.Format("2006-01"), CostUSD: month.total.CostUSD, BudgetUSD: budget}
	if month.total.CostUSD != nil && budget != nil {
		share := *month.total.CostUSD / float64(*budget)
		out.Share = &share
	}
	return out, nil
}

// periodFigures are a period's figures in all, per part and per model (the
// most calls first).
type periodFigures struct {
	total  AIFigures
	parts  map[ai.Feature]AIFigures
	models []AIModel
}

// noCalls are the figures of no call: nothing spent, nothing to average.
func noCalls() AIFigures { return AIFigures{CostUSD: new(float64)} }

func figuresOf(ctx context.Context, q *store.Queries, from, to time.Time) (periodFigures, error) {
	rows, err := q.AdminAiFigures(ctx, store.AdminAiFiguresParams{
		FromAt: instant(from), ToAt: instant(to),
	})
	if err != nil {
		return periodFigures{}, fmt.Errorf("read the AI figures: %w", err)
	}
	out := periodFigures{total: noCalls(), parts: map[ai.Feature]AIFigures{}, models: []AIModel{}}
	for _, f := range quota.Limited() {
		out.parts[f] = noCalls()
	}
	for _, r := range rows {
		figures, err := figuresFrom(r)
		if err != nil {
			return periodFigures{}, err
		}
		switch r.Level {
		case levelTotal:
			out.total = figures
		case levelPart:
			out.parts[ai.Feature(r.Feature)] = figures
		case levelModel:
			out.models = append(out.models, AIModel{Provider: r.Provider, Model: r.Model, Figures: figures})
		}
	}
	return out, nil
}

// figuresFrom are a row's figures: the share and the average over the
// calls not cancelled; the cost unknown while any call is unpriced.
func figuresFrom(r store.AdminAiFiguresRow) (AIFigures, error) {
	f := AIFigures{Calls: int(r.Calls), Failures: int(r.Failures), InputTokens: r.InputTokens, OutputTokens: r.OutputTokens}
	if counted := r.Calls - r.Cancelled; counted > 0 {
		share := float64(r.Failures) / float64(counted)
		avg := int(math.Round(float64(r.LatencyMsSum) / float64(counted)))
		f.FailureShare, f.AvgLatencyMs = &share, &avg
	}
	if r.Unpriced == 0 {
		cost, err := strconv.ParseFloat(r.CostUsd, 64)
		if err != nil {
			return AIFigures{}, fmt.Errorf("read the AI cost %q: %w", r.CostUsd, err)
		}
		f.CostUSD = &cost
	}
	return f, nil
}
