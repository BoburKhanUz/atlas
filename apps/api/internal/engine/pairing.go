package engine

import (
	"slices"
)

// The pairing mode (the buying advisor, docs/plan/BA2.md): a garment the
// user does not own yet is held in its slot and the user's own items fill
// the others, with the engine's composition and layering rules, its
// pre-ranking and its scoring, without weather and without occasion. An
// outfit is good when its score is at least the pairing threshold. For a
// bag or an accessory the outfits are the wardrobe's own good outfits that
// the garment complements (its accessory score at least AccessoryMinScore,
// without occasion or for an occasion it fits).
// Like the rest of the engine it is pure: the same input gives the same
// result.

// GarmentID is the id the checked garment carries inside the pairing mode;
// an item of the wardrobe with this id is left out.
const GarmentID = "checked-garment"

// The missing pieces' codes, in the order they are named.
const (
	MissingTop    = "top"
	MissingBottom = "bottom"
	MissingShoes  = "shoes"
)

// Occasions are the occasions in the order they are listed.
var occasions = []string{"work", "wedding", "date", "travel", "casual", "other"}

// Occasions are the engine's occasions, in the order they are listed.
func Occasions() []string { return slices.Clone(occasions) }

// PairingThreshold is the score from which an outfit with the checked
// garment is good.
func PairingThreshold() float64 { return tables.Pairing.Threshold }

// PairingCountCap is how many good outfits are counted exactly.
func PairingCountCap() int { return tables.Pairing.CountCap }

// PairingWorthOutfits is how many good outfits make a garment worth buying.
func PairingWorthOutfits() int { return tables.Pairing.WorthOutfits }

// PairInput is one pairing request.
type PairInput struct {
	// Wardrobe is the user's analysed items.
	Wardrobe []Item
	// Garment is the checked garment; its ID is replaced by GarmentID.
	Garment      Item
	Profile      *Profile
	ColorProfile *ColorProfile
}

// OccasionCount is how many good outfits an occasion the garment fits has.
type OccasionCount struct {
	Occasion string
	Good     int
}

// PairResult is the pairing's answer.
type PairResult struct {
	// Slot is the garment's slot ("" for a category that has none: then
	// nothing else is filled in).
	Slot Slot
	// Good is how many of the compositions scored are good.
	Good int
	// Outfits are the best good outfits (at most tables' Shown), the
	// garment in each; no wardrobe item is in more than MaxItemRepeat of
	// them while other good outfits are left.
	Outfits []Candidate
	// Occasions are, for each occasion whose formality and style the
	// garment fits, in the order of Occasions, its good outfits.
	Occasions []OccasionCount
	// Missing are the pieces the wardrobe lacks for any outfit with the
	// garment (MissingTop, MissingBottom, MissingShoes); empty when an
	// outfit can be composed.
	Missing []string
	// Evaluated is how many compositions were judged without occasion.
	Evaluated int
}

// Pair holds the garment in its slot and counts the good outfits the
// wardrobe makes with it.
func Pair(in PairInput) PairResult {
	garment := in.Garment
	garment.ID = GarmentID
	slot := SlotOf(garment.Category)
	out := PairResult{Slot: slot, Outfits: []Candidate{}, Occasions: []OccasionCount{}, Missing: []string{}}
	if slot == "" {
		return out
	}

	byItemID := map[string]Item{}
	for _, item := range in.Wardrobe {
		if item.ID != GarmentID {
			byItemID[item.ID] = item
		}
	}
	unique := make([]Item, 0, len(byItemID))
	for _, item := range byItemID {
		unique = append(unique, item)
	}
	slices.SortFunc(unique, byID)
	bySlot := map[Slot][]Item{}
	for _, item := range unique {
		if s := SlotOf(item.Category); s != "" {
			bySlot[s] = append(bySlot[s], item)
		}
	}
	if out.Missing = missingPieces(slot, bySlot); len(out.Missing) > 0 {
		return out
	}

	ctx := &context{profile: in.Profile, cp: profileOf(in.ColorProfile), outerwearAvailable: len(bySlot[Outerwear]) > 0 || slot == Outerwear}
	finalists := map[Slot][]Item{}
	for s, limit := range tables.SlotLimits {
		if s == slot {
			continue
		}
		finalists[s] = ranked(bySlot[s], s, ctx, limit)
	}
	compositions := pairCompositions(garment, slot, finalists)

	threshold := tables.Pairing.Threshold
	accessory := slot == Accessory
	// complements is judged before the score: it is cheaper.
	complements := func(pieces []Piece, ctx *context) bool {
		return !accessory || accessoryScore(garment, pieces, ctx) >= tables.AccessoryMinScore
	}
	var fitting []*context // the occasions the garment fits
	for _, occasion := range occasions {
		if fitsOccasion(garment, occasion) {
			c := *ctx
			c.occasion = occasion
			fitting = append(fitting, &c)
		}
	}
	// A bag or an accessory complements an outfit when its accessory score
	// reaches the minimum without occasion or for one of the occasions it
	// fits: the score rewards a bag or a watch only for an occasion (a tote
	// for work, a clutch for a wedding), so without one hardly any reaches
	// it (BA2.md, "The pairing threshold").
	complementsAny := func(pieces []Piece) bool {
		if complements(pieces, ctx) {
			return true
		}
		return slices.ContainsFunc(fitting, func(c *context) bool { return complements(pieces, c) })
	}

	var best []Candidate
	for _, pieces := range compositions {
		out.Evaluated++
		if !complementsAny(pieces) {
			continue
		}
		if scoreOf(pieces, ctx) >= threshold {
			best = append(best, scoreComposition(pieces, ctx))
		}
	}
	out.Good = len(best)
	slices.SortStableFunc(best, compareCandidates)
	for _, c := range varied(best, tables.Pairing.Shown) {
		if accessory {
			c.Items = append(slices.Clone(c.Items), Piece{Item: garment, Slot: Accessory, Role: legacyRole(Accessory)})
			c.Key = keyOf(c.Items)
			c.TempID = keyID(c.Key)
		}
		out.Outfits = append(out.Outfits, c)
	}

	for _, occasionCtx := range fitting {
		n := 0
		for _, pieces := range compositions {
			if complements(pieces, occasionCtx) && scoreOf(pieces, occasionCtx) >= threshold {
				n++
			}
		}
		out.Occasions = append(out.Occasions, OccasionCount{Occasion: occasionCtx.occasion, Good: n})
	}
	return out
}

// ranked are the best limit items of a slot by the engine's pre-ranking
// (ties by id).
func ranked(items []Item, slot Slot, ctx *context, limit int) []Item {
	type scored struct {
		item Item
		s    float64
	}
	list := make([]scored, len(items))
	for i, item := range items {
		list[i] = scored{item, itemRank(item, slot, ctx)}
	}
	slices.SortStableFunc(list, func(a, b scored) int {
		switch {
		case b.s < a.s:
			return -1
		case b.s > a.s:
			return 1
		}
		return byID(a.item, b.item)
	})
	out := make([]Item, 0, min(limit, len(list)))
	for _, r := range list[:min(limit, len(list))] {
		out = append(out, r.item)
	}
	return out
}

// missingPieces are the pieces the wardrobe lacks for any outfit with a
// garment of the slot: a top needs a bottom and shoes; a bottom, a top and
// shoes; a dress, shoes; shoes, a top and a bottom or a dress; outerwear, a
// bag or an accessory, a base outfit (shoes, and a top and a bottom or a
// dress).
func missingPieces(slot Slot, have map[Slot][]Item) []string {
	missing := []string{}
	has := func(s Slot) bool { return len(have[s]) > 0 }
	base := func() {
		if !has(Dress) {
			if !has(Top) {
				missing = append(missing, MissingTop)
			}
			if !has(Bottom) {
				missing = append(missing, MissingBottom)
			}
		}
	}
	switch slot {
	case Top:
		if !has(Bottom) {
			missing = append(missing, MissingBottom)
		}
	case Bottom:
		if !has(Top) {
			missing = append(missing, MissingTop)
		}
	case Footwear:
		base()
	case Outerwear, Accessory:
		base()
	}
	if slot != Footwear && !has(Footwear) {
		missing = append(missing, MissingShoes)
	}
	return missing
}

// pairCompositions are the compositions of the finalists with the garment
// in its slot (for a bag or an accessory: the wardrobe's own compositions,
// to which the garment is added afterwards). An outer layer is never worn
// over shorts or sandals.
func pairCompositions(garment Item, slot Slot, finalists map[Slot][]Item) [][]Piece {
	piece := func(item Item, s Slot) Piece { return Piece{Item: item, Slot: s, Role: legacyRole(s)} }
	pick := func(s Slot) []Item {
		if s == slot {
			return []Item{garment}
		}
		return finalists[s]
	}
	outers := []*Item{nil}
	for _, o := range pick(Outerwear) {
		outers = append(outers, &o)
	}
	var out [][]Piece
	add := func(main []Piece, bottom, shoes *Item) {
		for _, o := range outers {
			if o != nil && exposedWithOuterwear(bottom, shoes) {
				continue
			}
			if o == nil && slot == Outerwear {
				continue // the garment is the outer layer: always worn
			}
			pieces := slices.Clone(main)
			if o != nil {
				pieces = append(pieces, piece(*o, Outerwear))
			}
			if len(out) < tables.MaxCandidates {
				out = append(out, pieces)
			}
		}
	}
	shoes := pick(Footwear)
	if slot != Top && slot != Bottom {
		for _, d := range pick(Dress) {
			for _, f := range shoes {
				add([]Piece{piece(d, Dress), piece(f, Footwear)}, nil, &f)
			}
		}
	}
	if slot != Dress {
		for _, t := range pick(Top) {
			for _, b := range pick(Bottom) {
				for _, f := range shoes {
					add([]Piece{piece(t, Top), piece(b, Bottom), piece(f, Footwear)}, &b, &f)
				}
			}
		}
	}
	// The scoring reads the pieces in the engine's order: the main pieces,
	// then the outer layer, then the shoes.
	for i, pieces := range out {
		out[i] = inEngineOrder(pieces)
	}
	return out
}

// inEngineOrder puts the shoes after the outer layer, as the engine
// composes its outfits (the order its colour and style signals read).
func inEngineOrder(pieces []Piece) []Piece {
	ordered := make([]Piece, 0, len(pieces))
	var shoes *Piece
	for i := range pieces {
		if pieces[i].Slot == Footwear {
			shoes = &pieces[i]
			continue
		}
		ordered = append(ordered, pieces[i])
	}
	if shoes != nil {
		ordered = append(ordered, *shoes)
	}
	return ordered
}

// varied are up to n of the sorted candidates, preferring variety: no
// wardrobe item in more than MaxItemRepeat of them; repeats only fill the
// places that are left. The garment, in every candidate, is not counted.
func varied(sorted []Candidate, n int) []Candidate {
	var picked, skipped []Candidate
	uses := map[string]int{}
	for _, c := range sorted {
		if len(picked) >= n {
			break
		}
		if slices.ContainsFunc(c.Items, func(p Piece) bool { return p.Item.ID != GarmentID && uses[p.Item.ID] >= tables.MaxItemRepeat }) {
			skipped = append(skipped, c)
			continue
		}
		picked = append(picked, c)
		for _, p := range c.Items {
			uses[p.Item.ID]++
		}
	}
	for _, c := range skipped {
		if len(picked) < n {
			picked = append(picked, c)
		}
	}
	return picked
}

// fitsOccasion: the garment's formality is one the occasion takes (a
// garment of unknown formality fits every occasion), and its style is not
// one the occasion discourages.
func fitsOccasion(garment Item, occasion string) bool {
	if style := str(garment.Style); style != "" && tables.OffOccasionStyles[occasion][style] {
		return false
	}
	f, known := formalityOf(garment)
	if !known || f == "" {
		return true
	}
	return slices.Contains(tables.OccasionFormality[occasion], f)
}

// FaceSlot says whether a slot is worn near the face (the colour profile's
// fit is judged only there).
func FaceSlot(slot Slot) bool { return slot == Top || slot == Dress || slot == Outerwear }

// The colour fits of a colour for a colour profile.
const (
	FitRecommended = "recommended"
	FitNeutral     = "neutral"
	FitCaution     = "caution"
)

// ProfileColorFit is how a colour suits a colour profile, by the profile's
// lists (caution, recommended, neutral, then the secondary season's
// recommended colours) and, for a colour on none of them, by the undertone
// against the colour's temperature; ok is false when the engine would not
// use the profile (none, or not confident enough) or there is no colour.
func ProfileColorFit(color string, cp *ColorProfile) (fit string, ok bool) {
	p := profileOf(cp)
	if p == nil || color == "" {
		return "", false
	}
	switch {
	case p.caution[color]:
		return FitCaution, true
	case p.recommended[color]:
		return FitRecommended, true
	case p.neutral[color]:
		return FitNeutral, true
	case p.secondary[color]:
		return FitRecommended, true
	}
	if m, known := metaOf(color); known && p.undertone != "" && m.temperature != "neutral" {
		if m.temperature == p.undertone {
			return FitRecommended, true
		}
		return FitCaution, true
	}
	return FitNeutral, true
}

// SameStyleFamily says whether two styles are one or in one of the tables'
// style families.
func SameStyleFamily(a, b string) bool {
	if a == "" || b == "" {
		return false
	}
	return a == b || slices.ContainsFunc(tables.StyleFamilies, func(family set) bool { return family[a] && family[b] })
}
