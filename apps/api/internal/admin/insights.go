package admin

import (
	"context"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/store"
)

// The admin insights (P1, docs/plan/P1-admin-insights.md): the user
// analytics and the client error statistics, computed on request in one
// read-only snapshot on the database clock. Counts and shares only.

const (
	// analyticsDays are the Tashkent days of the analytics, today included.
	analyticsDays = 30
	// cohorts is the number of weekly sign-up cohorts.
	cohorts = 8
	// purchaseCheckDays are the Tashkent days of the buying advisor's
	// counts, today included: a purchase check is kept 7 days
	// (wardrobe.ChecksKept), and the 7 days from the first one's midnight
	// all lie within the last 7×24 hours.
	purchaseCheckDays = 7
)

// retentionDays are the days after the sign-up day the retention counts.
var retentionDays = [3]int{1, 7, 30}

// FunnelSteps are the funnel's steps, in order.
var FunnelSteps = []string{"registered", "profile", "wardrobe", "outfit", "saved", "stylist"}

// ActiveUsers are the users active today, in 7 and in 30 days; Stickiness is
// the average daily active users of the 30 days over Month (nil when Month
// is 0).
type ActiveUsers struct {
	Today, Week, Month int
	Stickiness         *float64
}

// AnalyticsDay is a Tashkent day's active users and new accounts.
type AnalyticsDay struct {
	Day              time.Time // the day's midnight in Tashkent
	Active, NewUsers int
}

// RetentionDay is how many of a cohort were active exactly N days after
// their sign-up day; Users is nil until day N has ended for every member.
type RetentionDay struct {
	Users *int
	Share *float64
}

// Cohort is a week of sign-ups and how many came back.
type Cohort struct {
	From, To time.Time // the first and the last sign-up day (Tashkent midnights)
	Size     int
	Days     [3]RetentionDay // after 1, 7 and 30 days
}

// FunnelStep is how many of the new accounts took a step.
type FunnelStep struct {
	Step  string
	Users int
	Share *float64
}

// PurchaseCheckDay is a Tashkent day's purchase checks, how many of them
// were analysed, and how many were added to the wardrobe since.
type PurchaseCheckDay struct {
	Day                  time.Time // the day's midnight in Tashkent
	Checks, Ready, Added int
}

// PurchaseChecks are the buying advisor's checks of the last 7 days (BA2):
// made, analysed (Ready) and added with "Sotib oldim"; AddedShare is Added
// over Ready (nil when Ready is 0). A check its user deleted is gone, and
// not counted.
type PurchaseChecks struct {
	Days                 []PurchaseCheckDay
	Checks, Ready, Added int
	AddedShare           *float64
}

// Analytics is the user analytics.
type Analytics struct {
	From      time.Time // the first day (Tashkent midnight)
	To        time.Time // now
	Active    ActiveUsers
	Days      []AnalyticsDay
	Retention []Cohort // newest first
	Web       int
	Mobile    int
	Funnel    []FunnelStep
	// PurchaseChecks are of the last 7 days only.
	PurchaseChecks PurchaseChecks
}

// InsightsService computes the user analytics and the client error
// statistics.
type InsightsService struct{ pool *pgxpool.Pool }

// NewInsights is an InsightsService.
func NewInsights(pool *pgxpool.Pool) *InsightsService { return &InsightsService{pool: pool} }

// tashkentDay is the Tashkent midnight of t's day.
func tashkentDay(t time.Time) time.Time {
	local := t.In(tashkent)
	return time.Date(local.Year(), local.Month(), local.Day(), 0, 0, 0, 0, tashkent)
}

// date is a Tashkent midnight as a date parameter.
func date(day time.Time) pgtype.Date {
	return pgtype.Date{Time: time.Date(day.Year(), day.Month(), day.Day(), 0, 0, 0, 0, time.UTC), Valid: true}
}

// dayOf is a date result as its Tashkent midnight.
func dayOf(d pgtype.Date) time.Time {
	return time.Date(d.Time.Year(), d.Time.Month(), d.Time.Day(), 0, 0, 0, 0, tashkent)
}

// Analytics is the user analytics of the 30 days ending today.
func (s *InsightsService) Analytics(ctx context.Context) (Analytics, error) {
	var out Analytics
	err := snapshot(ctx, s.pool, func(q *store.Queries, now time.Time) error {
		today := tashkentDay(now)
		from := today.AddDate(0, 0, 1-analyticsDays)
		out.From, out.To = from, now.UTC()

		active, err := q.AdminAnalyticsActive(ctx, date(today))
		if err != nil {
			return fmt.Errorf("read the active users: %w", err)
		}
		out.Active = ActiveUsers{Today: int(active.Today), Week: int(active.Week), Month: int(active.Month)}
		if active.Month > 0 {
			v := float64(active.ActiveDays) / analyticsDays / float64(active.Month)
			out.Active.Stickiness = &v
		}

		out.Days = make([]AnalyticsDay, analyticsDays)
		for i := range out.Days {
			out.Days[i].Day = from.AddDate(0, 0, i)
		}
		// index is a day's place in the series (its offset from the first
		// day), when it is in it.
		index := func(d pgtype.Date) (int, bool) {
			i := int(dayOf(d).Sub(from) / (24 * time.Hour))
			return i, i >= 0 && i < analyticsDays
		}
		days, err := q.AdminAnalyticsActiveDays(ctx, store.AdminAnalyticsActiveDaysParams{FromDay: date(from), Today: date(today)})
		if err != nil {
			return fmt.Errorf("read the active users per day: %w", err)
		}
		for _, r := range days {
			if i, ok := index(r.Day); ok {
				out.Days[i].Active = int(r.Users)
			}
		}
		created, err := q.AdminAnalyticsNewUsers(ctx, store.AdminAnalyticsNewUsersParams{FromDay: date(from), Today: date(today)})
		if err != nil {
			return fmt.Errorf("read the new accounts per day: %w", err)
		}
		for _, r := range created {
			if i, ok := index(r.Day); ok {
				out.Days[i].NewUsers = int(r.Users)
			}
		}

		if out.Retention, err = retention(ctx, q, today); err != nil {
			return err
		}

		clients, err := q.AdminAnalyticsClients(ctx, instant(from))
		if err != nil {
			return fmt.Errorf("read the clients: %w", err)
		}
		out.Web, out.Mobile = int(clients.Web), int(clients.Mobile)

		f, err := q.AdminAnalyticsFunnel(ctx, date(from))
		if err != nil {
			return fmt.Errorf("read the funnel: %w", err)
		}
		counts := []int32{f.Registered, f.Profile, f.Wardrobe, f.Outfit, f.Saved, f.Stylist}
		out.Funnel = make([]FunnelStep, len(FunnelSteps))
		for i, step := range FunnelSteps {
			out.Funnel[i] = FunnelStep{Step: step, Users: int(counts[i]), Share: ratio(int(counts[i]), int(f.Registered))}
		}

		out.PurchaseChecks, err = purchaseChecks(ctx, q, today)
		return err
	})
	if err != nil {
		return Analytics{}, fmt.Errorf("analytics: %w", err)
	}
	return out, nil
}

// purchaseChecks are the buying advisor's checks of the purchaseCheckDays
// ending today.
func purchaseChecks(ctx context.Context, q *store.Queries, today time.Time) (PurchaseChecks, error) {
	from := today.AddDate(0, 0, 1-purchaseCheckDays)
	rows, err := q.AdminAnalyticsPurchaseChecks(ctx, store.AdminAnalyticsPurchaseChecksParams{FromDay: date(from), Today: date(today)})
	if err != nil {
		return PurchaseChecks{}, fmt.Errorf("read the purchase checks: %w", err)
	}
	out := PurchaseChecks{Days: make([]PurchaseCheckDay, purchaseCheckDays)}
	for i := range out.Days {
		out.Days[i].Day = from.AddDate(0, 0, i)
	}
	for _, r := range rows {
		i := int(dayOf(r.Day).Sub(from) / (24 * time.Hour))
		if i < 0 || i >= purchaseCheckDays {
			continue
		}
		out.Days[i].Checks, out.Days[i].Ready, out.Days[i].Added = int(r.Checks), int(r.Ready), int(r.Added)
		out.Checks += int(r.Checks)
		out.Ready += int(r.Ready)
		out.Added += int(r.Added)
	}
	out.AddedShare = ratio(out.Added, out.Ready)
	return out, nil
}

// retention is the weekly sign-up cohorts of the cohorts weeks ending
// yesterday, newest first.
func retention(ctx context.Context, q *store.Queries, today time.Time) ([]Cohort, error) {
	yesterday := today.AddDate(0, 0, -1)
	first := yesterday.AddDate(0, 0, 1-7*cohorts)
	rows, err := q.AdminAnalyticsRetention(ctx, store.AdminAnalyticsRetentionParams{FirstDay: date(first), LastDay: date(yesterday)})
	if err != nil {
		return nil, fmt.Errorf("read the retention: %w", err)
	}
	byCohort := map[int32]store.AdminAnalyticsRetentionRow{}
	for _, r := range rows {
		byCohort[r.Cohort] = r
	}
	out := make([]Cohort, 0, cohorts)
	for n := cohorts - 1; n >= 0; n-- {
		r := byCohort[int32(n)]
		c := Cohort{From: first.AddDate(0, 0, 7*n), To: first.AddDate(0, 0, 7*n+6), Size: int(r.Size)}
		came := [3]int32{r.Day1, r.Day7, r.Day30}
		for i, after := range retentionDays {
			// Day N has ended for every member when the last sign-up
			// day's day N is yesterday or earlier.
			if c.To.AddDate(0, 0, after).After(yesterday) {
				continue
			}
			users := int(came[i])
			c.Days[i] = RetentionDay{Users: &users, Share: ratio(users, c.Size)}
		}
		out = append(out, c)
	}
	return out, nil
}

// PlatformReports are a platform's reports.
type PlatformReports struct {
	Platform string
	Reports  int
}

// VersionReports are an app version's reports.
type VersionReports struct {
	AppVersion string
	Reports    int
}

// ErrorBucket is an hour or a day of the series and its reports.
type ErrorBucket struct {
	Start   time.Time
	Reports int
}

// ErrorGroup is the reports with the same platform, kind, error type and
// message start.
type ErrorGroup struct {
	Platform, Kind, ErrorType, Message string
	Reports, Fatal                     int
	LastAt                             time.Time
	AppVersion                         string
}

// ClientErrorStatistics are the client error statistics of a period.
type ClientErrorStatistics struct {
	Period      string
	From, To    time.Time
	Reports     Count
	Fatal       int
	Platforms   []PlatformReports
	AppVersions []VersionReports
	Unit        string
	Series      []ErrorBucket
	Groups      []ErrorGroup
}

// ClientErrorPlatforms are the platforms of the statistics, in order.
var ClientErrorPlatforms = []string{"android", "ios", "web"}

// ClientErrors is the client error statistics of period (one of
// AIPeriodKeys).
func (s *InsightsService) ClientErrors(ctx context.Context, period string) (ClientErrorStatistics, error) {
	days, ok := periodDays(period)
	if !ok {
		return ClientErrorStatistics{}, fmt.Errorf("client errors: unknown period %q", period)
	}
	out := ClientErrorStatistics{Period: period}
	err := snapshot(ctx, s.pool, func(q *store.Queries, now time.Time) error {
		w := windowOf(now, days)
		out.From, out.To = w.from, w.now
		counts, err := q.AdminClientErrorCounts(ctx, store.AdminClientErrorCountsParams{
			FromAt: instant(w.from), ToAt: instant(w.end), PrevFromAt: instant(w.prevFrom), PrevToAt: instant(w.prevTo),
		})
		if err != nil {
			return fmt.Errorf("read the counts: %w", err)
		}
		out.Reports = Count{Current: int(counts.Reports), Previous: int(counts.ReportsPrevious)}
		out.Fatal = int(counts.Fatal)

		platforms, err := q.AdminClientErrorPlatforms(ctx, store.AdminClientErrorPlatformsParams{FromAt: instant(w.from), ToAt: instant(w.end)})
		if err != nil {
			return fmt.Errorf("read the platforms: %w", err)
		}
		perPlatform := map[string]int{}
		for _, r := range platforms {
			perPlatform[r.Platform] = int(r.Reports)
		}
		for _, p := range ClientErrorPlatforms {
			out.Platforms = append(out.Platforms, PlatformReports{Platform: p, Reports: perPlatform[p]})
		}

		versions, err := q.AdminClientErrorAppVersions(ctx, store.AdminClientErrorAppVersionsParams{FromAt: instant(w.from), ToAt: instant(w.end)})
		if err != nil {
			return fmt.Errorf("read the app versions: %w", err)
		}
		out.AppVersions = []VersionReports{}
		for _, r := range versions {
			out.AppVersions = append(out.AppVersions, VersionReports{AppVersion: r.AppVersion, Reports: int(r.Reports)})
		}

		unit, length, n := layout(w, days)
		out.Unit, out.Series = unit, make([]ErrorBucket, n)
		for i := range out.Series {
			out.Series[i].Start = w.from.Add(time.Duration(i) * length)
		}
		buckets, err := q.AdminClientErrorBuckets(ctx, store.AdminClientErrorBucketsParams{FromAt: instant(w.from), ToAt: instant(w.end), BucketSeconds: int32(length / time.Second)})
		if err != nil {
			return fmt.Errorf("read the reports per %s: %w", unit, err)
		}
		for _, r := range buckets {
			if inSeries(r.Bucket, n) {
				out.Series[r.Bucket].Reports = int(r.Reports)
			}
		}

		groups, err := q.AdminClientErrorGroups(ctx, store.AdminClientErrorGroupsParams{FromAt: instant(w.from), ToAt: instant(w.end)})
		if err != nil {
			return fmt.Errorf("read the groups: %w", err)
		}
		out.Groups = []ErrorGroup{}
		for _, r := range groups {
			out.Groups = append(out.Groups, ErrorGroup{
				Platform: r.Platform, Kind: r.Kind, ErrorType: r.ErrorType, Message: r.Message,
				Reports: int(r.Reports), Fatal: int(r.Fatal), LastAt: r.LastAt.UTC(), AppVersion: r.AppVersion,
			})
		}
		return nil
	})
	if err != nil {
		return ClientErrorStatistics{}, fmt.Errorf("client errors: %w", err)
	}
	return out, nil
}
