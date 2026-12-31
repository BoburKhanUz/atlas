// Package advisor is the buying advisor's rules (docs/plan/BA2.md): from a
// checked garment's attributes and the user's own wardrobe it works out the
// outfits the garment makes (the outfit engine's pairing mode), the similar
// items, the colour fit, the style notes, the gaps and the balance before
// and after, the pieces still missing, and the verdict by the fixed table
// the owner approved on 2026-12-24, with its fixed text. Pure: the caller
// loads the wardrobe, the profile and the clock; the same input gives the
// same result.
package advisor

import (
	"slices"
	"time"

	"lookly/internal/catalog"
	"lookly/internal/engine"
	"lookly/internal/wardrobestats"
)

// MinWardrobe is the fewest analysed items a wardrobe needs before a check
// (owner decision 9).
const MinWardrobe = 3

// MaxSimilar is how many similar items a result shows.
const MaxSimilar = 3

// The verdict's levels.
const (
	WorthIt = "worth_it" // Olsa arziydi
	Think   = "think"    // O‘ylab ko‘ring
	Skip    = "skip"     // Shart emas
)

// Levels are the levels in the order they are listed.
var Levels = []string{WorthIt, Think, Skip}

// The reasons a level is given, in the order they are listed.
const (
	ReasonNearDuplicate = "near_duplicate"
	ReasonManyOutfits   = "many_outfits"
	ReasonFillsGap      = "fills_gap"
	ReasonMissingPieces = "missing_pieces"
	ReasonNoOutfits     = "no_outfits"
	ReasonFewOutfits    = "few_outfits"
	ReasonColorCaution  = "color_caution"
	ReasonDislikedColor = "disliked_color"
	ReasonDislikedStyle = "disliked_style"
)

// Reasons are the reasons in the order they are listed.
var Reasons = []string{
	ReasonNearDuplicate, ReasonManyOutfits, ReasonFillsGap, ReasonMissingPieces, ReasonNoOutfits,
	ReasonFewOutfits, ReasonColorCaution, ReasonDislikedColor, ReasonDislikedStyle,
}

// The similarity of a wardrobe item to the garment.
const (
	NearDuplicate = "near_duplicate" // Deyarli bir xil
	Similar       = "similar"        // O‘xshash
)

// The gaps a garment can fill.
const (
	GapKind   = "missing_kind" // a key kind the wardrobe has none of
	GapSeason = "season"       // a key kind the current season lacks
)

// Input is one check's facts.
type Input struct {
	// Garment is the checked garment's attributes (its id is not used).
	Garment engine.Item
	// Wardrobe is the user's analysed items.
	Wardrobe []engine.Item
	Profile  *engine.Profile
	// ColorProfile is the user's colour profile (nil: none).
	ColorProfile *engine.ColorProfile
	// ColorProfileLocked: the colour profile is Premium-only for the user
	// (B11); then it is used nowhere in the result.
	ColorProfileLocked bool
	// BalanceLocked: the wardrobe's balance is Premium-only for the user.
	BalanceLocked bool
	Now           time.Time
}

// SimilarItem is a wardrobe item like the garment.
type SimilarItem struct {
	ItemID string
	Level  string // NearDuplicate or Similar
}

// ColorFit is the garment's colour against the colour profile.
type ColorFit struct {
	// Fit is engine.FitRecommended, FitNeutral or FitCaution; "" when it
	// is not judged (locked, no profile, a weak one, a slot away from the
	// face, no colour).
	Fit string
	// Locked: the colour profile is Premium-only for the user.
	Locked bool
	// HasProfile: the user has a colour profile.
	HasProfile bool
}

// Style is the style notes.
type Style struct {
	DislikedStyle, DislikedColor bool
	// Matches: the garment's style is a preferred style or the wardrobe's
	// most common one, or in one family with it; never with a disliked
	// style.
	Matches bool
	// MatchedStyle is the wardrobe's most common style, when the garment
	// matches it and no other style is as common: only then does the user
	// wear that style more than any other. Empty for a match with a
	// preferred style alone.
	MatchedStyle string
}

// Gap is a gap the garment fills: its kind and the key kinds.
type Gap struct {
	Kind  string
	Kinds []string
}

// BalanceChange is the wardrobe's balance score before and after.
type BalanceChange struct {
	Before, After int
}

// Result is a check's result.
type Result struct {
	Level   string
	Reasons []string
	// Slot is the garment's slot in the outfits ("" for none).
	Slot engine.Slot
	// Outfits is how many good outfits the garment makes; Capped says it
	// is more than OutfitCap (the count is shown as OutfitCap+).
	Outfits   int
	Capped    bool
	OutfitCap int
	// Best are the best good outfits, the garment in each.
	Best      []engine.Candidate
	Occasions []engine.OccasionCount
	// Missing are the pieces (engine.MissingTop, MissingBottom,
	// MissingShoes) the wardrobe lacks for any outfit.
	Missing []string
	// Similar are up to MaxSimilar items like the garment, near-duplicates
	// first; SameKind is how many items are of its subcategory (of its
	// category when the subcategory is not known).
	Similar  []SimilarItem
	SameKind int
	Color    ColorFit
	Style    Style
	Gaps     []Gap
	// Balance is nil below wardrobestats.MinItems items or when locked.
	Balance *BalanceChange
}

// Check works out a check's result.
func Check(in Input) Result {
	garment := in.Garment
	garment.ID = engine.GarmentID
	cp := in.ColorProfile
	if in.ColorProfileLocked {
		cp = nil
	}
	pair := engine.Pair(engine.PairInput{Wardrobe: in.Wardrobe, Garment: garment, Profile: in.Profile, ColorProfile: cp})
	out := Result{
		Slot: pair.Slot, Outfits: pair.Good, OutfitCap: engine.PairingCountCap(), Best: pair.Outfits,
		Occasions: pair.Occasions, Missing: pair.Missing,
	}
	out.Capped = out.Outfits > out.OutfitCap
	out.Similar, out.SameKind = similar(garment, in.Wardrobe)
	out.Color = colorFit(garment, pair.Slot, in)
	out.Style = styleOf(garment, in.Wardrobe, in.Profile)
	out.Gaps, out.Balance = gaps(garment, in)
	out.Level, out.Reasons = verdict(out)
	return out
}

// verdict is the fixed table (BA2.md, "The verdict level"), applied in
// order: the first row that holds decides.
func verdict(r Result) (string, []string) {
	var warnings []string
	if r.Color.Fit == engine.FitCaution {
		warnings = append(warnings, ReasonColorCaution)
	}
	if r.Style.DislikedColor {
		warnings = append(warnings, ReasonDislikedColor)
	}
	if r.Style.DislikedStyle {
		warnings = append(warnings, ReasonDislikedStyle)
	}
	nearDuplicate := len(r.Similar) > 0 && r.Similar[0].Level == NearDuplicate
	fillsGap := len(r.Gaps) > 0
	switch {
	case nearDuplicate: // 1
		return Skip, []string{ReasonNearDuplicate}
	case r.Outfits >= engine.PairingWorthOutfits() && len(warnings) == 0: // 2
		if fillsGap {
			return WorthIt, []string{ReasonManyOutfits, ReasonFillsGap}
		}
		return WorthIt, []string{ReasonManyOutfits}
	case fillsGap && r.Outfits >= 1 && len(warnings) == 0: // 3
		return WorthIt, []string{ReasonFillsGap}
	case r.Outfits == 0 && len(r.Missing) > 0: // 4
		return Think, []string{ReasonMissingPieces}
	case r.Outfits == 0: // 5
		return Skip, []string{ReasonNoOutfits}
	}
	// 6: one or two outfits, or a warning.
	reasons := warnings
	if r.Outfits < engine.PairingWorthOutfits() {
		reasons = append(reasons, ReasonFewOutfits)
	}
	return Think, reasons
}

// closeColors are the pairs of close colours (BA2.md); black, gray, navy,
// pink and purple are close only to themselves.
var closeColors = map[[2]string]bool{}

func init() {
	for _, group := range [][]string{
		{"white", "ivory", "cream"}, {"beige", "tan", "khaki"}, {"tan", "brown"}, {"olive", "khaki"},
		{"blue", "light_blue"}, {"red", "burgundy"}, {"orange", "rust"}, {"yellow", "mustard"}, {"green", "teal"},
	} {
		for _, a := range group {
			for _, b := range group {
				if !slices.Contains(catalog.Colors, a) || !slices.Contains(catalog.Colors, b) {
					panic("advisor: a close colour that is not in the catalog: " + a + ", " + b)
				}
				closeColors[[2]string{a, b}] = true
			}
		}
	}
}

// CloseColors says whether two colours are the same or close.
func CloseColors(a, b string) bool {
	return a != "" && (a == b || closeColors[[2]string{a, b}])
}

func mainColor(item engine.Item) string {
	if len(item.Colors) == 0 {
		return ""
	}
	return item.Colors[0]
}

func str(s *string) string {
	if s == nil {
		return ""
	}
	return *s
}

// patternOf is the item's pattern; an unknown one counts as solid.
func patternOf(item engine.Item) string {
	if p := str(item.Pattern); p != "" {
		return p
	}
	return "solid"
}

// SimilarityOf is how alike a wardrobe item is to the garment: a
// near-duplicate (the same category; the same subcategory, or both unknown
// and the same style; the same or close main colours; the same pattern), a
// similar item (the same category and subcategory, the same or close main
// colours, any pattern), or "".
func SimilarityOf(garment, item engine.Item) string {
	if garment.Category != item.Category || !CloseColors(mainColor(garment), mainColor(item)) {
		return ""
	}
	gs, is := str(garment.Subcategory), str(item.Subcategory)
	sameSub := gs != "" && gs == is
	sameKind := sameSub || gs == "" && is == "" && str(garment.Style) != "" && str(garment.Style) == str(item.Style)
	switch {
	case sameKind && patternOf(garment) == patternOf(item):
		return NearDuplicate
	case sameSub:
		return Similar
	}
	return ""
}

// similar are up to MaxSimilar items like the garment, near-duplicates
// first, each group by id; and the count of items of the garment's
// subcategory (of its category when its subcategory is not known).
func similar(garment engine.Item, wardrobe []engine.Item) ([]SimilarItem, int) {
	items := slices.Clone(wardrobe)
	slices.SortStableFunc(items, func(a, b engine.Item) int {
		switch {
		case a.ID < b.ID:
			return -1
		case a.ID > b.ID:
			return 1
		}
		return 0
	})
	var near, like []SimilarItem
	sameKind := 0
	for _, item := range items {
		if item.ID == engine.GarmentID {
			continue
		}
		switch SimilarityOf(garment, item) {
		case NearDuplicate:
			near = append(near, SimilarItem{ItemID: item.ID, Level: NearDuplicate})
		case Similar:
			like = append(like, SimilarItem{ItemID: item.ID, Level: Similar})
		}
		if sub := str(garment.Subcategory); item.Category == garment.Category && (sub == "" || str(item.Subcategory) == sub) {
			sameKind++
		}
	}
	list := append(near, like...)
	if len(list) > MaxSimilar {
		list = list[:MaxSimilar]
	}
	if list == nil {
		list = []SimilarItem{}
	}
	return list, sameKind
}

// colorFit judges the garment's main colour against the colour profile:
// only near the face, only when the engine uses the profile and the user
// may see it.
func colorFit(garment engine.Item, slot engine.Slot, in Input) ColorFit {
	out := ColorFit{Locked: in.ColorProfileLocked, HasProfile: in.ColorProfile != nil}
	if out.Locked || !engine.FaceSlot(slot) {
		return out
	}
	if fit, ok := engine.ProfileColorFit(mainColor(garment), in.ColorProfile); ok {
		out.Fit = fit
	}
	return out
}

// styleOf is the style notes: the user's disliked styles and colours, and
// whether the style is the user's (a preferred style or the wardrobe's most
// common one, or in one family with either).
func styleOf(garment engine.Item, wardrobe []engine.Item, profile *engine.Profile) Style {
	var out Style
	style, color := str(garment.Style), mainColor(garment)
	var preferred []string
	if profile != nil {
		out.DislikedStyle = style != "" && slices.Contains(profile.DislikedStyles, style)
		out.DislikedColor = color != "" && slices.Contains(profile.DislikedColors, color)
		preferred = profile.PreferredStyles
	}
	if style == "" || out.DislikedStyle {
		return out
	}
	common, alone := mostCommonStyle(wardrobe)
	if engine.SameStyleFamily(style, common) {
		out.Matches = true
		if alone {
			out.MatchedStyle = common
		}
		return out
	}
	out.Matches = slices.ContainsFunc(preferred, func(p string) bool { return engine.SameStyleFamily(style, p) })
	return out
}

// mostCommonStyle is the style most items have (a tie: the catalog's
// first), and whether no other is as common; "" when no item has a style.
func mostCommonStyle(wardrobe []engine.Item) (style string, alone bool) {
	count := map[string]int{}
	for _, item := range wardrobe {
		if s := str(item.Style); s != "" {
			count[s]++
		}
	}
	most := 0
	for _, s := range catalog.Styles {
		switch {
		case count[s] > most:
			style, most, alone = s, count[s], true
		case count[s] == most:
			alone = false
		}
	}
	return style, alone && style != ""
}

func statsItem(item engine.Item) wardrobestats.Item {
	return wardrobestats.Item{Category: item.Category, Colors: item.Colors, Season: item.Season}
}

// gaps are the key kinds the garment adds that the wardrobe has none of,
// and those the current season lacks that it fills (G1's rules: a kind
// the wardrobe has none of is not named again for the season); and the
// balance before and after.
func gaps(garment engine.Item, in Input) ([]Gap, *BalanceChange) {
	before := make([]wardrobestats.Item, 0, len(in.Wardrobe)+1)
	for _, item := range in.Wardrobe {
		before = append(before, statsItem(item))
	}
	after := append(slices.Clone(before), statsItem(garment))
	statsBefore := wardrobestats.Compute(before, 0, in.Now)
	statsAfter := wardrobestats.Compute(after, 0, in.Now)

	out := []Gap{}
	had, has := wardrobestats.KindsOf(before), wardrobestats.KindsOf(after)
	var added []string
	for _, kind := range []string{wardrobestats.KindTop, wardrobestats.KindBottom, wardrobestats.KindShoes, wardrobestats.KindOuterwear} {
		if had[kind] == 0 && has[kind] > 0 {
			added = append(added, kind)
		}
	}
	if len(added) > 0 {
		out = append(out, Gap{Kind: GapKind, Kinds: added})
	}
	var season []string
	for _, kind := range statsBefore.Season.Missing {
		if !slices.Contains(statsAfter.Season.Missing, kind) && !slices.Contains(added, kind) {
			season = append(season, kind)
		}
	}
	if len(season) > 0 {
		out = append(out, Gap{Kind: GapSeason, Kinds: season})
	}

	var balance *BalanceChange
	if !in.BalanceLocked && statsBefore.Balance != nil && statsAfter.Balance != nil {
		balance = &BalanceChange{Before: statsBefore.Balance.Score, After: statsAfter.Balance.Score}
	}
	return out, balance
}
