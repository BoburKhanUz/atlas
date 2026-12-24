// Package wardrobestats is the statistics a user sees of their own
// wardrobe (docs/plan/G1.md): counts per category and per main colour, the
// current season's readiness, and the wardrobe balance — a score out of 100
// from the rules the owner was shown on 2026-12-09. Pure: the caller loads
// the items and the clock.
package wardrobestats

import (
	"slices"
	"time"

	"lookly/internal/catalog"
	"lookly/internal/platform"
)

// MinItems is the fewest items a wardrobe needs for a balance score.
const MinItems = 5

// The key kinds of clothes, in the order the tips name them.
const (
	KindTop       = "top"       // a shirt or a dress
	KindBottom    = "bottom"    // trousers or a dress
	KindShoes     = "shoes"     //
	KindOuterwear = "outerwear" //
)

// The tips' codes, in the order they are given.
const (
	TipAddKind        = "add_kind"         // Kinds: the one kind the wardrobe lacks
	TipSeasonGap      = "season_gap"       // Kinds: what the current season lacks
	TipFewBaseColors  = "few_base_colors"  //
	TipManyBaseColors = "many_base_colors" //
	TipManyTops       = "many_tops"        //
	TipManyBottoms    = "many_bottoms"     //
)

// maxTips is how many tips a balance gives.
const maxTips = 3

// baseColors are the colours a wardrobe is built on. A fixed list, not the
// outfit engine's "neutral" (by its saturation rule only white, black and
// gray are).
var baseColors = []string{"white", "black", "gray", "beige", "navy", "cream", "ivory", "tan", "khaki", "brown"}

// Item is what the statistics read of a wardrobe item: its category, its
// colours (the first is the main one) and its seasons (none: all seasons).
type Item struct {
	Category       string
	Colors, Season []string
}

// Stats is a wardrobe's statistics.
type Stats struct {
	ItemCount, SavedOutfitCount int
	// Categories lists every catalogue category in catalogue order.
	Categories []CategoryCount
	// Colors lists the main colours present, the most frequent first (a tie
	// in catalogue order). An item without a catalogue colour is in none.
	Colors []ColorCount
	Season SeasonStats
	// Balance is nil below MinItems items.
	Balance *Balance
}

// CategoryCount is how many items a category has.
type CategoryCount struct {
	Category string
	Items    int
}

// ColorCount is how many items have a colour as their main colour.
type ColorCount struct {
	Color string
	Items int
}

// SeasonStats is the current season: the items that fit it and the key
// kinds it lacks.
type SeasonStats struct {
	Current      string
	FittingItems int
	Missing      []string
}

// Balance is the score, its word, its parts and its tips.
type Balance struct {
	Score int
	// Level: excellent (80+), good (60+), fair (40+) or low.
	Level string
	Parts Parts
	Tips  []Tip
}

// Parts are the score's four parts (40 + 20 + 20 + 20).
type Parts struct {
	KeyKinds, Seasons, BaseColors, TopsAndBottoms int
}

// Tip is one thing to add or change; Kinds is empty for the colour and the
// proportion tips.
type Tip struct {
	Code  string
	Kinds []string
}

// SeasonOf is the season of the Tashkent date at t: March–May spring,
// June–August summer, September–November autumn, December–February winter.
func SeasonOf(t time.Time) string {
	switch platform.TashkentWall(t).Month() {
	case time.March, time.April, time.May:
		return "spring"
	case time.June, time.July, time.August:
		return "summer"
	case time.September, time.October, time.November:
		return "autumn"
	default:
		return "winter"
	}
}

// Compute is the statistics of items, with savedOutfits saved outfits, at now.
func Compute(items []Item, savedOutfits int, now time.Time) Stats {
	out := Stats{ItemCount: len(items), SavedOutfitCount: savedOutfits}

	perCategory := map[string]int{}
	perColor := map[string]int{}
	base := 0
	for _, item := range items {
		perCategory[item.Category]++
		if color, ok := mainColor(item); ok {
			perColor[color]++
			if slices.Contains(baseColors, color) {
				base++
			}
		}
	}
	out.Categories = make([]CategoryCount, 0, len(catalog.Categories))
	for _, c := range catalog.Categories {
		out.Categories = append(out.Categories, CategoryCount{Category: c, Items: perCategory[c]})
	}
	out.Colors = []ColorCount{}
	for _, c := range catalog.Colors {
		if n := perColor[c]; n > 0 {
			out.Colors = append(out.Colors, ColorCount{Color: c, Items: n})
		}
	}
	slices.SortStableFunc(out.Colors, func(a, b ColorCount) int { return b.Items - a.Items })

	current := SeasonOf(now)
	out.Season = SeasonStats{Current: current, Missing: missingFor(items, current)}
	for _, item := range items {
		if fits(item, current) {
			out.Season.FittingItems++
		}
	}

	if len(items) >= MinItems {
		out.Balance = balance(items, base, out.Season)
	}
	return out
}

func balance(items []Item, base int, season SeasonStats) *Balance {
	b := &Balance{Tips: []Tip{}}
	have := KindsOf(items)
	var lacking []string
	for _, kind := range []string{KindTop, KindBottom, KindShoes, KindOuterwear} {
		if have[kind] > 0 {
			b.Parts.KeyKinds += 10
		} else {
			lacking = append(lacking, kind)
			b.Tips = append(b.Tips, Tip{Code: TipAddKind, Kinds: []string{kind}})
		}
	}

	for _, s := range catalog.Seasons {
		if len(missingFor(items, s)) == 0 {
			b.Parts.Seasons += 5
		}
	}
	// The current season's gap: the kinds it lacks that have no tip of
	// their own (none left, no gap tip; the season card names them all).
	var gap []string
	for _, kind := range season.Missing {
		if !slices.Contains(lacking, kind) {
			gap = append(gap, kind)
		}
	}
	if len(gap) > 0 {
		b.Tips = append(b.Tips, Tip{Code: TipSeasonGap, Kinds: gap})
	}

	// The share of base colours, in whole percent bands: 40–80 → 20,
	// 25–40 or 80–90 → 10 (an edge takes the better band).
	n := len(items)
	switch {
	case base*100 >= 40*n && base*100 <= 80*n:
		b.Parts.BaseColors = 20
	case base*100 >= 25*n && base*100 <= 90*n:
		b.Parts.BaseColors = 10
	}
	switch {
	case base*100 < 40*n:
		b.Tips = append(b.Tips, Tip{Code: TipFewBaseColors, Kinds: []string{}})
	case base*100 > 80*n:
		b.Tips = append(b.Tips, Tip{Code: TipManyBaseColors, Kinds: []string{}})
	}

	// Tops per bottom: 1 to 3 → 20, 0.5 to 5 → 10 (an edge takes the
	// better band); none of either → 0, said by the missing kind's tip.
	tops, bottoms := have[KindTop], have[KindBottom]
	if tops > 0 && bottoms > 0 {
		switch {
		case tops >= bottoms && tops <= 3*bottoms:
			b.Parts.TopsAndBottoms = 20
		case 2*tops >= bottoms && tops <= 5*bottoms:
			b.Parts.TopsAndBottoms = 10
		}
		switch {
		case tops > 3*bottoms:
			b.Tips = append(b.Tips, Tip{Code: TipManyTops, Kinds: []string{}})
		case tops < bottoms:
			b.Tips = append(b.Tips, Tip{Code: TipManyBottoms, Kinds: []string{}})
		}
	}

	b.Score = b.Parts.KeyKinds + b.Parts.Seasons + b.Parts.BaseColors + b.Parts.TopsAndBottoms
	b.Level = levelOf(b.Score)
	if len(b.Tips) > maxTips {
		b.Tips = b.Tips[:maxTips]
	}
	return b
}

func levelOf(score int) string {
	switch {
	case score >= 80:
		return "excellent"
	case score >= 60:
		return "good"
	case score >= 40:
		return "fair"
	default:
		return "low"
	}
}

// KindsOf counts the key kinds of items; a dress is a top and a bottom.
func KindsOf(items []Item) map[string]int {
	have := map[string]int{}
	for _, item := range items {
		switch item.Category {
		case "shirt":
			have[KindTop]++
		case "pants":
			have[KindBottom]++
		case "dress":
			have[KindTop]++
			have[KindBottom]++
		case "shoes":
			have[KindShoes]++
		case "outerwear":
			have[KindOuterwear]++
		}
	}
	return have
}

// missingFor is the key kinds the items fitting season lack: a top, a
// bottom and shoes, and outerwear in autumn and winter.
func missingFor(items []Item, season string) []string {
	var fitting []Item
	for _, item := range items {
		if fits(item, season) {
			fitting = append(fitting, item)
		}
	}
	have := KindsOf(fitting)
	needed := []string{KindTop, KindBottom, KindShoes}
	if season == "autumn" || season == "winter" {
		needed = append(needed, KindOuterwear)
	}
	missing := []string{}
	for _, kind := range needed {
		if have[kind] == 0 {
			missing = append(missing, kind)
		}
	}
	return missing
}

// fits: an item without seasons fits every season.
func fits(item Item, season string) bool {
	return len(item.Season) == 0 || slices.Contains(item.Season, season)
}

// mainColor is the item's first colour when it is a catalogue colour.
func mainColor(item Item) (string, bool) {
	if len(item.Colors) == 0 || !slices.Contains(catalog.Colors, item.Colors[0]) {
		return "", false
	}
	return item.Colors[0], true
}
