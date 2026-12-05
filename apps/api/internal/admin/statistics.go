package admin

import (
	"cmp"
	"context"
	"fmt"
	"slices"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/catalog"
	"lookly/internal/store"
)

// The wardrobe and outfit statistics (B8.5, docs/plan/B8.md: Garderob
// statistikasi, Obrazlar statistikasi): counts computed on request for a
// period of Tashkent days, as the dashboard counts them.

// topColors is how many main colours the colour card names; the rest are
// Boshqa.
const topColors = 7

// CategoryItems are a category's items and their share of all items (nil
// when there is none).
type CategoryItems struct {
	Category string
	Items    int
	Share    *float64
}

// ColorItems are the items whose main colour is Color (empty: Boshqa) and
// their share of the items with a colour (nil when none has one).
type ColorItems struct {
	Color string
	Items int
	Share *float64
}

// Colors are the main colours of all items: the most frequent ones and the
// rest.
type Colors struct {
	ItemsWithColor int
	Top            []ColorItems
	Other          ColorItems
}

// CategoryCorrections are Corrections of a category's items.
type CategoryCorrections struct {
	Category string
	Corrections
}

// WardrobeBucket is an hour or a day of the series and the items added in
// it.
type WardrobeBucket struct {
	Start      time.Time
	ItemsAdded int
}

// WardrobeStatistics are the wardrobe statistics of a period. The totals,
// categories and colours are all wardrobes now; the added items, the
// corrections and the series are the period's.
type WardrobeStatistics struct {
	Period          string
	From, To        time.Time
	Total, Owners   int
	AveragePerOwner *float64
	Added           Count
	Categories      []CategoryItems
	Colors          Colors
	Corrections     []CategoryCorrections
	Unit            string
	Series          []WardrobeBucket
}

// Feedback counts the outfits that got each kind of feedback.
type Feedback struct{ Liked, Disliked, Saved, Rejected int }

// OccasionCandidates are the candidates of generations asked for an
// occasion.
type OccasionCandidates struct {
	Occasion   string
	Candidates int
}

// OutfitBucket is an hour or a day of the series: the candidates of its
// generations and the outfits last saved in it.
type OutfitBucket struct {
	Start        time.Time
	Candidates   int
	SavedOutfits int
}

// OutfitStatistics are the outfit statistics of a period.
type OutfitStatistics struct {
	Period                 string
	From, To               time.Time
	Candidates, Saved      Count
	SavedShare, LikedShare *float64
	Feedback               Feedback
	Occasions              []OccasionCandidates
	WithoutOccasion        int
	Unit                   string
	Series                 []OutfitBucket
}

// StatisticsService computes the wardrobe and outfit statistics.
type StatisticsService struct{ pool *pgxpool.Pool }

// NewStatistics is a StatisticsService.
func NewStatistics(pool *pgxpool.Pool) *StatisticsService { return &StatisticsService{pool: pool} }

// read runs f in one read-only snapshot with the period's window on the
// database clock.
func (s *StatisticsService) read(ctx context.Context, period string, f func(q *store.Queries, w window, days int) error) error {
	days, ok := periodDays(period)
	if !ok {
		return fmt.Errorf("unknown period %q", period)
	}
	return pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.RepeatableRead, AccessMode: pgx.ReadOnly}, func(tx pgx.Tx) error {
		q := store.New(tx)
		clock, err := q.AdminAiNow(ctx)
		if err != nil {
			return fmt.Errorf("read the clock: %w", err)
		}
		return f(q, windowOf(clock.Time, days), days)
	})
}

// Wardrobe is the wardrobe statistics of period (one of AIPeriodKeys).
func (s *StatisticsService) Wardrobe(ctx context.Context, period string) (WardrobeStatistics, error) {
	out := WardrobeStatistics{Period: period}
	err := s.read(ctx, period, func(q *store.Queries, w window, days int) error {
		out.From, out.To = w.from, w.now
		counts, err := q.AdminWardrobeCounts(ctx, store.AdminWardrobeCountsParams{
			FromAt: instant(w.from), ToAt: instant(w.end), PrevFromAt: instant(w.prevFrom), PrevToAt: instant(w.prevTo),
		})
		if err != nil {
			return fmt.Errorf("read the counts: %w", err)
		}
		out.Total, out.Owners = int(counts.ItemsTotal), int(counts.Owners)
		out.AveragePerOwner = ratio(out.Total, out.Owners)
		out.Added = Count{Current: int(counts.Added), Previous: int(counts.AddedPrevious)}

		categories, err := q.AdminWardrobeCategories(ctx)
		if err != nil {
			return fmt.Errorf("read the categories: %w", err)
		}
		perCategory := map[string]int{}
		for _, r := range categories {
			perCategory[r.Category] = int(r.Items)
		}
		if err := inCatalog(perCategory, catalog.Categories, "category"); err != nil {
			return err
		}
		for _, c := range catalog.Categories {
			out.Categories = append(out.Categories, CategoryItems{Category: c, Items: perCategory[c], Share: ratio(perCategory[c], out.Total)})
		}

		colors, err := q.AdminWardrobeMainColors(ctx)
		if err != nil {
			return fmt.Errorf("read the colours: %w", err)
		}
		out.Colors = mainColors(colors)

		corrections, err := q.AdminWardrobeCorrections(ctx, store.AdminWardrobeCorrectionsParams{FromAt: instant(w.from), ToAt: instant(w.end)})
		if err != nil {
			return fmt.Errorf("read the corrections: %w", err)
		}
		// Every category is in the catalog: the categories above say so,
		// in the same snapshot.
		perCategoryCorrections := map[string]Corrections{}
		for _, r := range corrections {
			perCategoryCorrections[r.Category] = Corrections{Analysed: int(r.Analysed), Corrected: int(r.Corrected)}
		}
		for _, c := range catalog.Categories {
			k := perCategoryCorrections[c]
			k.Share = ratio(k.Corrected, k.Analysed)
			out.Corrections = append(out.Corrections, CategoryCorrections{Category: c, Corrections: k})
		}

		unit, length, n := layout(w, days)
		out.Unit, out.Series = unit, make([]WardrobeBucket, n)
		for i := range out.Series {
			out.Series[i].Start = w.from.Add(time.Duration(i) * length)
		}
		added, err := q.AdminWardrobeAdded(ctx, store.AdminWardrobeAddedParams{FromAt: instant(w.from), ToAt: instant(w.end), BucketSeconds: int32(length / time.Second)})
		if err != nil {
			return fmt.Errorf("read the items added per %s: %w", unit, err)
		}
		for _, r := range added {
			// An item later than the clock (none is) has no bucket yet.
			if r.Bucket >= 0 && int(r.Bucket) < n {
				out.Series[r.Bucket].ItemsAdded = int(r.Items)
			}
		}
		return nil
	})
	if err != nil {
		return WardrobeStatistics{}, fmt.Errorf("wardrobe statistics: %w", err)
	}
	return out, nil
}

// mainColors are the topColors most frequent catalog colours (equal counts
// in the catalog's order) and the rest, a colour outside the catalog
// included, as Boshqa. Items without a colour are left out.
func mainColors(rows []store.AdminWardrobeMainColorsRow) Colors {
	out := Colors{Top: []ColorItems{}}
	var known []ColorItems
	for _, r := range rows {
		if r.Color == "" {
			continue
		}
		out.ItemsWithColor += int(r.Items)
		if slices.Contains(catalog.Colors, r.Color) {
			known = append(known, ColorItems{Color: r.Color, Items: int(r.Items)})
		} else {
			out.Other.Items += int(r.Items)
		}
	}
	slices.SortFunc(known, func(a, b ColorItems) int {
		return cmp.Or(cmp.Compare(b.Items, a.Items), cmp.Compare(slices.Index(catalog.Colors, a.Color), slices.Index(catalog.Colors, b.Color)))
	})
	for i, c := range known {
		if i < topColors {
			c.Share = ratio(c.Items, out.ItemsWithColor)
			out.Top = append(out.Top, c)
		} else {
			out.Other.Items += c.Items
		}
	}
	out.Other.Share = ratio(out.Other.Items, out.ItemsWithColor)
	return out
}

// Outfits is the outfit statistics of period (one of AIPeriodKeys).
func (s *StatisticsService) Outfits(ctx context.Context, period string) (OutfitStatistics, error) {
	out := OutfitStatistics{Period: period}
	err := s.read(ctx, period, func(q *store.Queries, w window, days int) error {
		out.From, out.To = w.from, w.now
		counts, err := q.AdminOutfitCounts(ctx, store.AdminOutfitCountsParams{
			FromAt: instant(w.from), ToAt: instant(w.end), PrevFromAt: instant(w.prevFrom), PrevToAt: instant(w.prevTo),
		})
		if err != nil {
			return fmt.Errorf("read the counts: %w", err)
		}
		out.Candidates = Count{Current: int(counts.Candidates), Previous: int(counts.CandidatesPrevious)}
		out.Saved = Count{Current: int(counts.Saved), Previous: int(counts.SavedPrevious)}
		out.SavedShare = ratio(out.Saved.Current, out.Candidates.Current)
		out.Feedback = Feedback{Liked: int(counts.Liked), Disliked: int(counts.Disliked), Saved: int(counts.SavedFeedback), Rejected: int(counts.Rejected)}
		out.LikedShare = ratio(out.Feedback.Liked, out.Feedback.Liked+out.Feedback.Disliked)

		occasions, err := q.AdminOutfitOccasions(ctx, store.AdminOutfitOccasionsParams{FromAt: instant(w.from), ToAt: instant(w.end)})
		if err != nil {
			return fmt.Errorf("read the occasions: %w", err)
		}
		perOccasion := map[string]int{}
		for _, r := range occasions {
			if r.Occasion == nil {
				out.WithoutOccasion = int(r.Candidates)
				continue
			}
			perOccasion[*r.Occasion] = int(r.Candidates)
		}
		if err := inCatalog(perOccasion, catalog.Occasions, "occasion"); err != nil {
			return err
		}
		for _, o := range catalog.Occasions {
			out.Occasions = append(out.Occasions, OccasionCandidates{Occasion: o, Candidates: perOccasion[o]})
		}

		unit, length, n := layout(w, days)
		out.Unit, out.Series = unit, make([]OutfitBucket, n)
		for i := range out.Series {
			out.Series[i].Start = w.from.Add(time.Duration(i) * length)
		}
		seconds := int32(length / time.Second)
		candidates, err := q.AdminOutfitCandidates(ctx, store.AdminOutfitCandidatesParams{FromAt: instant(w.from), ToAt: instant(w.end), BucketSeconds: seconds})
		if err != nil {
			return fmt.Errorf("read the candidates per %s: %w", unit, err)
		}
		for _, r := range candidates {
			// A record later than the clock (none is) has no bucket yet.
			if r.Bucket >= 0 && int(r.Bucket) < n {
				out.Series[r.Bucket].Candidates = int(r.Candidates)
			}
		}
		saved, err := q.AdminOutfitSaved(ctx, store.AdminOutfitSavedParams{FromAt: instant(w.from), ToAt: instant(w.end), BucketSeconds: seconds})
		if err != nil {
			return fmt.Errorf("read the saved outfits per %s: %w", unit, err)
		}
		for _, r := range saved {
			// An outfit saved later than the clock (none is) has no bucket yet.
			if r.Bucket >= 0 && int(r.Bucket) < n {
				out.Series[r.Bucket].SavedOutfits = int(r.Outfits)
			}
		}
		return nil
	})
	if err != nil {
		return OutfitStatistics{}, fmt.Errorf("outfit statistics: %w", err)
	}
	return out, nil
}

// inCatalog fails when a counted value is not one of the catalog's: it
// would have no row, and the card would not add up.
func inCatalog(counted map[string]int, known []string, what string) error {
	for v, n := range counted {
		if n > 0 && !slices.Contains(known, v) {
			return fmt.Errorf("records of the %s %q, which is not in the catalog", what, v)
		}
	}
	return nil
}

// ratio is n / of, nil when of is 0.
func ratio(n, of int) *float64 {
	if of == 0 {
		return nil
	}
	r := float64(n) / float64(of)
	return &r
}
