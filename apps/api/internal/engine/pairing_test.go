package engine

import (
	"encoding/json"
	"flag"
	"math"
	"os"
	"path/filepath"
	"reflect"
	"slices"
	"sort"
	"testing"

	"lookly/internal/catalog"
)

func sp(s string) *string { return &s }

// goldenWardrobes are the golden cases' inputs (the engine's own test
// wardrobes), each case once.
func goldenWardrobes(t *testing.T) []goldenInput {
	t.Helper()
	g := loadGolden(t)
	out := make([]goldenInput, 0, len(g.Cases))
	for _, c := range g.Cases {
		var in goldenInput
		if err := json.Unmarshal(c.Input, &in); err != nil {
			t.Fatalf("%s: %v", c.Name, err)
		}
		out = append(out, in)
	}
	return out
}

// The pairing threshold, checked as BA2.md says: the engine's own top-three
// outfits over its golden wardrobes. If more than half of them scored below
// the threshold, the threshold would be their 25th percentile instead; the
// result is recorded in docs/plan/BA2.md ("The pairing threshold").
func TestThePairingThresholdHoldsOverTheGoldenWardrobes(t *testing.T) {
	t.Parallel()
	var scores []float64
	for _, in := range goldenWardrobes(t) {
		for _, c := range Generate(in.input()).Outfits {
			scores = append(scores, c.Score)
		}
	}
	sort.Float64s(scores)
	below := 0
	for _, s := range scores {
		if s < PairingThreshold() {
			below++
		}
	}
	// The 25th percentile by the nearest rank.
	p25 := scores[int(math.Ceil(0.25*float64(len(scores))))-1]
	t.Logf("top-three outfits: %d, below %v: %d (%.1f%%), 25th percentile %v, lowest %v, median %v",
		len(scores), PairingThreshold(), below, 100*float64(below)/float64(len(scores)), p25, scores[0], scores[len(scores)/2])
	if len(scores) < 300 {
		t.Fatalf("only %d top-three outfits in the golden wardrobes", len(scores))
	}
	if 2*below > len(scores) {
		t.Errorf("%d of %d top-three outfits score below the threshold %v: by BA2.md's rule it would be %v", below, len(scores), PairingThreshold(), p25)
	}
	// The numbers BA2.md records (worked out once by this test; a change of
	// the engine that moves them must be seen).
	if len(scores) != 364 || below != 5 || p25 != 84 {
		t.Errorf("the recorded check changed: %d outfits, %d below, 25th percentile %v (BA2.md says 364, 5, 84)", len(scores), below, p25)
	}
}

// composition is a set of item ids by slot.
type composition map[Slot]string

// scoreAlone scores one composition through Generate itself: a wardrobe of
// exactly its items (an accessory item added) and nothing else known, for
// the occasion ("" for none); the outfit with its key is among Generate's
// answers. complemented says whether Generate added the accessory to it.
func scoreAlone(t *testing.T, items map[string]Item, c composition, extra *Item, occasion string, profile *Profile, cp *ColorProfile) (score float64, complemented bool) {
	t.Helper()
	var wardrobe []Item
	var keys []KeyPiece
	for _, slot := range []Slot{Top, Bottom, Dress, Outerwear, Footwear} {
		if id, ok := c[slot]; ok {
			wardrobe = append(wardrobe, items[id])
			keys = append(keys, KeyPiece{id, slot})
		}
	}
	if extra != nil {
		wardrobe = append(wardrobe, *extra)
	}
	five := 5.0
	result := Generate(Input{Wardrobe: wardrobe, Occasion: occasion, Profile: profile, ColorProfile: cp, TopN: &five})
	want := Key(keys)
	for _, o := range result.Outfits {
		if o.MainKey == want {
			return o.Score, len(o.Items) > len(keys)
		}
	}
	t.Fatalf("Generate does not give the composition %s for %q: %v", want, occasion, result.Outfits)
	return 0, false
}

// brute counts the good outfits of a garment by the composition rules
// alone (ValidateComposition over every choice of one item per slot), each
// scored by Generate: an implementation apart from Pair's enumeration.
func brute(t *testing.T, wardrobe []Item, garment Item, profile *Profile, cp *ColorProfile) int {
	t.Helper()
	garment.ID = GarmentID
	items := map[string]Item{GarmentID: garment}
	bySlot := map[Slot][]string{}
	for _, item := range wardrobe {
		items[item.ID] = item
		if s := SlotOf(item.Category); s != "" && s != Accessory {
			bySlot[s] = append(bySlot[s], item.ID)
		}
	}
	gslot := SlotOf(garment.Category)
	if gslot != Accessory {
		bySlot[gslot] = []string{GarmentID}
	}
	choices := func(s Slot, optional bool) []string {
		list := slices.Clone(bySlot[s])
		if optional || len(list) == 0 {
			list = append(list, "")
		}
		return list
	}
	good := 0
	for _, top := range choices(Top, true) {
		for _, bottom := range choices(Bottom, true) {
			for _, dress := range choices(Dress, true) {
				for _, outer := range choices(Outerwear, gslot != Outerwear) {
					for _, shoes := range choices(Footwear, false) {
						c := composition{}
						var check []CompositionItem
						for slot, id := range map[Slot]string{Top: top, Bottom: bottom, Dress: dress, Outerwear: outer, Footwear: shoes} {
							if id != "" {
								c[slot] = id
								check = append(check, CompositionItem{id, items[id].Category})
							}
						}
						if ValidateComposition(check) != "" {
							continue
						}
						if gslot != Accessory && c[gslot] != GarmentID {
							continue
						}
						if outer != "" && (str(items[bottom].Subcategory) == "shorts" || str(items[shoes].Subcategory) == "sandals") {
							continue // never an outer layer over shorts or sandals
						}
						var extra *Item
						if gslot == Accessory {
							extra = &garment
						}
						score, complemented := scoreAlone(t, items, c, extra, "", profile, cp)
						// A bag or an accessory: complemented without occasion
						// or for one of the occasions it fits.
						for _, o := range Occasions() {
							if gslot == Accessory && !complemented && fitsOccasion(garment, o) {
								_, complemented = scoreAlone(t, items, c, extra, o, profile, cp)
							}
						}
						if score >= PairingThreshold() && (gslot != Accessory || complemented) {
							good++
						}
					}
				}
			}
		}
	}
	return good
}

func item(id, category string, sub string, colors []string, style string) Item {
	i := Item{ID: id, Category: category, Colors: colors}
	if sub != "" {
		i.Subcategory = sp(sub)
	}
	if style != "" {
		i.Style = sp(style)
	}
	return i
}

// smallWardrobe is within every slot's limit of finalists.
func smallWardrobe() []Item {
	return []Item{
		item("t1", "shirt", "oxford_shirt", []string{"white"}, "classic"),
		item("t2", "shirt", "tshirt", []string{"black"}, "casual"),
		item("t3", "shirt", "polo", []string{"red"}, "sporty"),
		item("b1", "pants", "jeans", []string{"blue"}, "casual"),
		item("b2", "pants", "trousers", []string{"gray"}, "formal"),
		item("b3", "pants", "shorts", []string{"khaki"}, "casual"),
		item("d1", "dress", "midi_dress", []string{"burgundy"}, "classic"),
		item("o1", "outerwear", "blazer", []string{"navy"}, "formal"),
		item("o2", "outerwear", "jacket", []string{"olive"}, "streetwear"),
		item("s1", "shoes", "sneakers", []string{"white"}, "casual"),
		item("s2", "shoes", "oxford_shoes", []string{"black"}, "formal"),
		item("s3", "shoes", "sandals", []string{"tan"}, "casual"),
		item("a1", "accessory", "watch", []string{"black"}, "classic"),
	}
}

// Pair counts what the composition rules and Generate's own scoring count,
// for a garment of every slot, with and without preferences and a colour
// profile.
func TestPairCountsWhatTheCompositionRulesAndTheEngineCount(t *testing.T) {
	t.Parallel()
	conf := 0.9
	profiles := []struct {
		name    string
		profile *Profile
		cp      *ColorProfile
	}{
		{"nothing known", nil, nil},
		{"preferences and a colour profile", &Profile{PreferredStyles: []string{"classic"}, DislikedStyles: []string{"sporty"}, DislikedColors: []string{"red"}},
			&ColorProfile{Season: sp("autumn"), Undertone: sp("warm"), Confidence: &conf, UndertoneConfidence: &conf,
				RecommendedColors: tables.SeasonalPalettes["autumn"].Recommended, NeutralColors: tables.SeasonalPalettes["autumn"].Neutral, CautionColors: tables.SeasonalPalettes["autumn"].Caution}},
	}
	garments := []Item{
		item("x", "shirt", "blouse", []string{"cream"}, "classic"),
		item("x", "pants", "chinos", []string{"beige"}, "smart_casual"),
		item("x", "dress", "evening_dress", []string{"black"}, "formal"),
		item("x", "outerwear", "coat", []string{"camel"}, "classic"), // a colour the catalog does not know
		item("x", "shoes", "loafers", []string{"brown"}, "smart_casual"),
		item("x", "bag", "tote", []string{"black"}, "minimal"),
		item("x", "accessory", "belt", []string{"brown"}, "classic"),
	}
	for _, p := range profiles {
		for _, g := range garments {
			got := Pair(PairInput{Wardrobe: smallWardrobe(), Garment: g, Profile: p.profile, ColorProfile: p.cp})
			want := brute(t, smallWardrobe(), g, p.profile, p.cp)
			if got.Good != want {
				t.Errorf("%s, %s %s: %d good outfits, the rules and Generate give %d", p.name, g.Category, str(g.Subcategory), got.Good, want)
			}
			if want == 0 {
				t.Errorf("%s, %s %s: no good outfit, so the case proves little", p.name, g.Category, str(g.Subcategory))
			}
			if got.Slot != SlotOf(g.Category) || len(got.Missing) != 0 {
				t.Errorf("%s, %s: slot %s, missing %v", p.name, g.Category, got.Slot, got.Missing)
			}
		}
	}
}

// Every outfit holds the garment in its slot, is a valid outfit, is good,
// and comes in the engine's order; no item is in more than two of them
// while others are left; the same input in another order gives the same
// result. Over every golden wardrobe, with a garment of each slot.
func TestEveryPairedOutfitHoldsTheGarmentAndKeepsTheRules(t *testing.T) {
	t.Parallel()
	garments := []Item{
		item("x", "shirt", "tshirt", []string{"white"}, "casual"),
		item("x", "pants", "jeans", []string{"navy"}, "casual"),
		item("x", "dress", "casual_dress", []string{"pink"}, ""),
		item("x", "outerwear", "jacket", []string{"black"}, "streetwear"),
		item("x", "shoes", "sneakers", []string{"white"}, "sporty"),
		item("x", "bag", "crossbody", []string{"tan"}, ""),
		item("x", "accessory", "scarf", []string{"red"}, ""),
	}
	paired := 0
	for _, in := range goldenWardrobes(t) {
		base := in.input()
		for _, g := range garments {
			got := Pair(PairInput{Wardrobe: base.Wardrobe, Garment: g, Profile: base.Profile, ColorProfile: base.ColorProfile})
			slot := SlotOf(g.Category)
			if got.Good < len(got.Outfits) || len(got.Outfits) > 3 || (got.Good > 0) != (len(got.Outfits) > 0) {
				t.Fatalf("%d good, %d shown", got.Good, len(got.Outfits))
			}
			if got.Good > 0 && len(got.Missing) > 0 {
				t.Fatalf("good outfits and missing pieces %v", got.Missing)
			}
			for i, o := range got.Outfits {
				paired++
				holds := false
				var check []CompositionItem
				for _, p := range o.Items {
					check = append(check, CompositionItem{p.Item.ID, p.Item.Category})
					if p.Item.ID == GarmentID {
						holds = p.Slot == slot
					}
				}
				if !holds {
					t.Fatalf("an outfit without the garment in its slot %s: %v", slot, o.Items)
				}
				if e := ValidateComposition(check); e != "" {
					t.Fatalf("an outfit that is no outfit (%s): %v", e, o.Items)
				}
				if o.Score < PairingThreshold() {
					t.Fatalf("an outfit below the threshold: %v", o.Score)
				}
				if i > 0 && o.RawScore > got.Outfits[i-1].RawScore && got.Good <= 3 {
					t.Fatalf("outfits out of order: %v after %v", o.RawScore, got.Outfits[i-1].RawScore)
				}
			}
			ids := map[string]bool{}
			for _, item := range base.Wardrobe {
				ids[item.ID] = true
			}
			if len(ids) < len(base.Wardrobe) {
				continue // an id twice: which one counts depends on the order
			}
			reversed := slices.Clone(base.Wardrobe)
			slices.Reverse(reversed)
			if again := Pair(PairInput{Wardrobe: reversed, Garment: g, Profile: base.Profile, ColorProfile: base.ColorProfile}); !reflect.DeepEqual(again, got) {
				t.Fatalf("another order of the wardrobe gives another result")
			}
		}
	}
	if paired < 500 {
		t.Errorf("only %d outfits paired over the golden wardrobes", paired)
	}
}

// The missing pieces, slot by slot (the rules of BA2.md, worked out by
// hand).
func TestThePiecesAGarmentStillNeeds(t *testing.T) {
	t.Parallel()
	top := item("t", "shirt", "tshirt", []string{"white"}, "")
	bottom := item("b", "pants", "jeans", []string{"blue"}, "")
	dress := item("d", "dress", "midi_dress", []string{"red"}, "")
	shoes := item("s", "shoes", "sneakers", []string{"white"}, "")
	cases := []struct {
		garment  string
		wardrobe []Item
		want     []string
	}{
		{"shirt", nil, []string{"bottom", "shoes"}},
		{"shirt", []Item{bottom}, []string{"shoes"}},
		{"shirt", []Item{shoes, dress}, []string{"bottom"}},
		{"pants", []Item{shoes}, []string{"top"}},
		{"pants", []Item{top}, []string{"shoes"}},
		{"dress", []Item{top, bottom}, []string{"shoes"}},
		{"dress", []Item{shoes}, []string{}},
		{"shoes", nil, []string{"top", "bottom"}},
		{"shoes", []Item{top}, []string{"bottom"}},
		{"shoes", []Item{dress}, []string{}},
		{"outerwear", []Item{top, bottom}, []string{"shoes"}},
		{"outerwear", []Item{shoes, bottom}, []string{"top"}},
		{"outerwear", []Item{shoes, dress}, []string{}},
		{"bag", []Item{shoes}, []string{"top", "bottom"}},
		{"accessory", nil, []string{"top", "bottom", "shoes"}},
	}
	for _, c := range cases {
		got := Pair(PairInput{Wardrobe: c.wardrobe, Garment: Item{Category: c.garment, Colors: []string{"black"}}})
		if !reflect.DeepEqual(got.Missing, c.want) {
			t.Errorf("%s with %d items: missing %v, want %v", c.garment, len(c.wardrobe), got.Missing, c.want)
		}
		if len(c.want) > 0 && (got.Good != 0 || len(got.Outfits) != 0 || got.Evaluated != 0) {
			t.Errorf("%s: outfits with pieces missing: %+v", c.garment, got)
		}
	}
	if got := Pair(PairInput{Garment: Item{Category: "hat"}}); got.Slot != "" || len(got.Missing) != 0 || len(got.Outfits) != 0 {
		t.Errorf("a category without a slot: %+v", got)
	}
}

// An outer layer is never paired over shorts or sandals: a coat with only
// shorts and sandals makes no outfit, and nothing is missing either.
func TestAnOuterLayerIsNeverPairedOverShortsOrSandals(t *testing.T) {
	t.Parallel()
	wardrobe := []Item{
		item("t", "shirt", "tshirt", []string{"white"}, "casual"),
		item("b", "pants", "shorts", []string{"khaki"}, "casual"),
		item("s", "shoes", "sandals", []string{"tan"}, "casual"),
	}
	got := Pair(PairInput{Wardrobe: wardrobe, Garment: item("", "outerwear", "coat", []string{"black"}, "classic")})
	if got.Good != 0 || got.Evaluated != 0 || len(got.Missing) != 0 {
		t.Errorf("a coat over shorts and sandals: %+v", got)
	}
}

// The occasions: only those whose formality and style the garment fits,
// in the engine's order; a garment of unknown formality fits every one.
func TestTheOccasionsAGarmentFits(t *testing.T) {
	t.Parallel()
	names := func(r PairResult) []string {
		var out []string
		for _, o := range r.Occasions {
			out = append(out, o.Occasion)
		}
		return out
	}
	cases := []struct {
		garment Item
		want    []string
	}{
		{item("", "outerwear", "blazer", []string{"navy"}, "formal"), []string{"work", "wedding", "date", "other"}},
		{item("", "shirt", "tshirt", []string{"white"}, "casual"), []string{"date", "travel", "casual", "other"}},
		{item("", "shirt", "polo", []string{"white"}, "sporty"), []string{"date", "travel", "casual", "other"}},
		{Item{Category: "shirt", Colors: []string{"white"}}, []string{"work", "wedding", "date", "travel", "casual", "other"}},
	}
	for _, c := range cases {
		got := Pair(PairInput{Wardrobe: smallWardrobe(), Garment: c.garment})
		if !reflect.DeepEqual(names(got), c.want) {
			t.Errorf("%s %s: occasions %v, want %v", c.garment.Category, str(c.garment.Subcategory), names(got), c.want)
		}
	}
	if !reflect.DeepEqual(Occasions(), catalog.Occasions) || len(tables.OccasionFormality) != len(Occasions()) {
		t.Errorf("the occasions %v, the catalog's %v, the tables' %v", Occasions(), catalog.Occasions, tables.OccasionFormality)
	}
	for _, o := range Occasions() {
		if _, ok := tables.OccasionFormality[o]; !ok {
			t.Errorf("occasion %s has no formalities in the tables", o)
		}
	}
}

// A large wardrobe: the count goes past the cap and three outfits are
// shown, no item in more than two of them.
func TestALargeWardrobeGivesManyOutfitsAndVariedOnes(t *testing.T) {
	t.Parallel()
	var wardrobe []Item
	for i, c := range []string{"white", "black", "gray", "navy", "beige", "cream"} {
		wardrobe = append(wardrobe,
			item("b"+c, "pants", "trousers", []string{c}, "classic"),
			item("s"+c, "shoes", "loafers", []string{c}, "classic"))
		_ = i
	}
	got := Pair(PairInput{Wardrobe: wardrobe, Garment: item("", "shirt", "oxford_shirt", []string{"white"}, "classic")})
	if got.Good <= PairingCountCap() || len(got.Outfits) != 3 {
		t.Fatalf("%d good, %d shown", got.Good, len(got.Outfits))
	}
	uses := map[string]int{}
	for _, o := range got.Outfits {
		for _, p := range o.Items {
			uses[p.Item.ID]++
		}
	}
	for id, n := range uses {
		if id != GarmentID && n > 2 {
			t.Errorf("%s in %d outfits", id, n)
		}
	}
	if uses[GarmentID] != 3 {
		t.Errorf("the garment in %d outfits", uses[GarmentID])
	}
}

// The colour profile's fit of a colour, by the profile's lists and then
// the undertone (worked out by hand from the tables' palettes).
func TestTheColourFitOfAColour(t *testing.T) {
	t.Parallel()
	conf, low := 0.8, 0.1
	autumn := &ColorProfile{Season: sp("autumn"), Undertone: sp("warm"), Confidence: &conf, UndertoneConfidence: &conf, SecondarySeason: sp("spring"), SecondaryConfidence: &conf,
		RecommendedColors: []string{"olive", "rust"}, NeutralColors: []string{"beige"}, CautionColors: []string{"black"}}
	undertoneOnly := &ColorProfile{Undertone: sp("cool"), Confidence: &conf, UndertoneConfidence: &conf}
	cases := []struct {
		color string
		cp    *ColorProfile
		fit   string
		ok    bool
	}{
		{"black", autumn, FitCaution, true},
		{"olive", autumn, FitRecommended, true},
		{"beige", autumn, FitNeutral, true},
		{"light_blue", autumn, FitRecommended, true}, // the secondary season's (spring)
		{"white", autumn, FitNeutral, true},          // on no list, a neutral temperature
		{"blue", undertoneOnly, FitRecommended, true},
		{"orange", undertoneOnly, FitCaution, true},
		{"gray", undertoneOnly, FitNeutral, true},
		{"black", nil, "", false},
		{"", autumn, "", false},
		{"black", &ColorProfile{Season: sp("autumn"), Confidence: &low, CautionColors: []string{"black"}}, "", false},
	}
	for _, c := range cases {
		fit, ok := ProfileColorFit(c.color, c.cp)
		if fit != c.fit || ok != c.ok {
			t.Errorf("%q: %q %v, want %q %v", c.color, fit, ok, c.fit, c.ok)
		}
	}
	for slot, want := range map[Slot]bool{Top: true, Dress: true, Outerwear: true, Bottom: false, Footwear: false, Accessory: false} {
		if FaceSlot(slot) != want {
			t.Errorf("FaceSlot(%s) = %v", slot, !want)
		}
	}
}

// varied prefers variety: a candidate with an item already in two is
// passed over while others are left, and fills the places left at the end;
// the garment is not counted (worked out by hand).
func TestTheShownOutfitsPreferVariety(t *testing.T) {
	t.Parallel()
	c := func(name string, ids ...string) Candidate {
		var pieces []Piece
		for _, id := range append([]string{GarmentID}, ids...) {
			pieces = append(pieces, Piece{Item: Item{ID: id}})
		}
		return Candidate{Key: name, Items: pieces}
	}
	names := func(list []Candidate) []string {
		var out []string
		for _, x := range list {
			out = append(out, x.Key)
		}
		return out
	}
	sorted := []Candidate{c("1", "b1", "s1"), c("2", "b2", "s1"), c("3", "b3", "s1"), c("4", "b1", "s2")}
	if got := names(varied(sorted, 3)); !reflect.DeepEqual(got, []string{"1", "2", "4"}) {
		t.Errorf("varied %v, want 1 2 4", got)
	}
	// Only one pair of shoes: the repeats fill the places.
	only := []Candidate{c("1", "b1", "s1"), c("2", "b2", "s1"), c("3", "b3", "s1")}
	if got := names(varied(only, 3)); !reflect.DeepEqual(got, []string{"1", "2", "3"}) {
		t.Errorf("varied %v, want 1 2 3", got)
	}
	if got := varied(nil, 3); len(got) != 0 {
		t.Errorf("varied of none: %v", got)
	}
}

func TestStylesInOneFamily(t *testing.T) {
	t.Parallel()
	cases := []struct {
		a, b string
		want bool
	}{
		{"casual", "casual", true},
		{"casual", "streetwear", true},
		{"minimal", "formal", true},
		{"formal", "sporty", false},
		{"bohemian", "preppy", false},
		{"", "casual", false},
		{"", "", false},
	}
	for _, c := range cases {
		if got := SameStyleFamily(c.a, c.b); got != c.want {
			t.Errorf("SameStyleFamily(%q, %q) = %v", c.a, c.b, got)
		}
	}
}

var updatePairing = flag.Bool("update-pairing", false, "write testdata/pairing.json from the pairing mode")

// pairingVector is one stored pairing result.
type pairingVector struct {
	Case      string          `json:"case"`
	Garment   string          `json:"garment"`
	Good      int             `json:"good"`
	Evaluated int             `json:"evaluated"`
	Missing   []string        `json:"missing"`
	Occasions []OccasionCount `json:"occasions"`
	Outfits   []struct {
		Key   string  `json:"key"`
		Score float64 `json:"score"`
		Raw   float64 `json:"raw"`
	} `json:"outfits"`
}

// The golden vectors: the pairing mode's results over the first golden
// wardrobes, a garment of each slot, stored in testdata/pairing.json (made
// with -update-pairing; the way it counts is proven against the composition
// rules and Generate by TestPairCountsWhatTheCompositionRulesAndTheEngineCount).
// A change of the engine that moves a count, an outfit or a score shows
// here; write them again only for a change the owner approved.
func TestThePairingModesGoldenVectors(t *testing.T) {
	t.Parallel()
	garments := map[string]Item{
		"shirt":     item("x", "shirt", "oxford_shirt", []string{"light_blue"}, "smart_casual"),
		"pants":     item("x", "pants", "jeans", []string{"blue"}, "casual"),
		"dress":     item("x", "dress", "midi_dress", []string{"olive"}, "classic"),
		"outerwear": item("x", "outerwear", "coat", []string{"beige"}, "classic"),
		"shoes":     item("x", "shoes", "sneakers", []string{"white"}, "casual"),
		"bag":       item("x", "bag", "tote", []string{"brown"}, "minimal"),
	}
	names := []string{"shirt", "pants", "dress", "outerwear", "shoes", "bag"}
	g := loadGolden(t)
	var got []pairingVector
	for _, c := range g.Cases[:24] {
		var in goldenInput
		if err := json.Unmarshal(c.Input, &in); err != nil {
			t.Fatal(err)
		}
		base := in.input()
		for _, name := range names {
			r := Pair(PairInput{Wardrobe: base.Wardrobe, Garment: garments[name], Profile: base.Profile, ColorProfile: base.ColorProfile})
			v := pairingVector{Case: c.Name, Garment: name, Good: r.Good, Evaluated: r.Evaluated, Missing: r.Missing, Occasions: r.Occasions}
			for _, o := range r.Outfits {
				v.Outfits = append(v.Outfits, struct {
					Key   string  `json:"key"`
					Score float64 `json:"score"`
					Raw   float64 `json:"raw"`
				}{o.Key, o.Score, o.RawScore})
			}
			got = append(got, v)
		}
	}
	path := filepath.Join("testdata", "pairing.json")
	if *updatePairing {
		b, err := json.MarshalIndent(got, "", " ")
		if err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(path, append(b, '\n'), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	b, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	var want []pairingVector
	if err := json.Unmarshal(b, &want); err != nil {
		t.Fatal(err)
	}
	if len(want) != len(got) {
		t.Fatalf("%d vectors, %d stored", len(got), len(want))
	}
	withOutfits := 0
	for i := range want {
		// Through JSON on both sides, so that empty and missing lists compare.
		var g pairingVector
		gb, _ := json.Marshal(got[i])
		_ = json.Unmarshal(gb, &g)
		if !reflect.DeepEqual(g, want[i]) {
			t.Errorf("%s, %s: %+v, stored %+v", want[i].Case, want[i].Garment, g, want[i])
		}
		if want[i].Good > 0 {
			withOutfits++
		}
	}
	if withOutfits < len(want)/2 {
		t.Errorf("only %d of %d vectors have outfits", withOutfits, len(want))
	}
}
