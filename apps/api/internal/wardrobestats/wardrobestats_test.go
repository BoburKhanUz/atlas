package wardrobestats

import (
	"reflect"
	"testing"
	"time"
)

// it builds an item: a category, its colours, its seasons.
func it(category string, colors []string, seasons ...string) Item {
	return Item{Category: category, Colors: colors, Season: seasons}
}

// some returns n copies of an item.
func some(n int, item Item) []Item {
	out := make([]Item, n)
	for i := range out {
		out[i] = item
	}
	return out
}

func join(groups ...[]Item) []Item {
	var out []Item
	for _, g := range groups {
		out = append(out, g...)
	}
	return out
}

var (
	white = []string{"white"}
	red   = []string{"red"}
	// A winter day in Tashkent.
	january = time.Date(2027, 1, 15, 12, 0, 0, 0, time.UTC)
)

func TestSeasonOfUsesTheTashkentDate(t *testing.T) {
	t.Parallel()
	cases := []struct {
		at   time.Time
		want string
	}{
		{time.Date(2027, 1, 1, 0, 0, 0, 0, time.UTC), "winter"},
		{time.Date(2027, 2, 28, 18, 59, 59, 0, time.UTC), "winter"}, // 23:59:59 in Tashkent
		{time.Date(2027, 2, 28, 19, 0, 0, 0, time.UTC), "spring"},   // 1 March, 00:00 in Tashkent
		{time.Date(2027, 4, 15, 12, 0, 0, 0, time.UTC), "spring"},
		{time.Date(2027, 5, 31, 18, 59, 59, 0, time.UTC), "spring"}, // 23:59:59 in Tashkent
		{time.Date(2027, 5, 31, 19, 0, 0, 0, time.UTC), "summer"},   // 1 June, 00:00 in Tashkent
		{time.Date(2027, 7, 15, 12, 0, 0, 0, time.UTC), "summer"},
		{time.Date(2027, 8, 31, 18, 59, 0, 0, time.UTC), "summer"},
		{time.Date(2027, 8, 31, 19, 0, 0, 0, time.UTC), "autumn"},
		{time.Date(2027, 10, 15, 12, 0, 0, 0, time.UTC), "autumn"},
		{time.Date(2027, 11, 30, 12, 0, 0, 0, time.UTC), "autumn"},
		{time.Date(2027, 11, 30, 19, 0, 0, 0, time.UTC), "winter"},
		{time.Date(2027, 12, 31, 12, 0, 0, 0, time.UTC), "winter"},
	}
	for _, c := range cases {
		if got := SeasonOf(c.at); got != c.want {
			t.Errorf("SeasonOf(%s) = %q, want %q", c.at, got, c.want)
		}
	}
}

func TestEmptyWardrobe(t *testing.T) {
	t.Parallel()
	got := Compute(nil, 0, january)
	if got.ItemCount != 0 || got.SavedOutfitCount != 0 || got.Balance != nil || len(got.Colors) != 0 {
		t.Fatalf("empty wardrobe: %+v", got)
	}
	if len(got.Categories) != 7 {
		t.Fatalf("every catalogue category is listed, got %d", len(got.Categories))
	}
	for _, c := range got.Categories {
		if c.Items != 0 {
			t.Errorf("category %s: %d items in an empty wardrobe", c.Category, c.Items)
		}
	}
	want := SeasonStats{Current: "winter", FittingItems: 0, Missing: []string{"top", "bottom", "shoes", "outerwear"}}
	if !reflect.DeepEqual(got.Season, want) {
		t.Errorf("season = %+v, want %+v", got.Season, want)
	}
}

func TestCountsCategoriesAndColours(t *testing.T) {
	t.Parallel()
	items := []Item{
		it("shirt", []string{"red", "white"}),
		it("shirt", []string{"white"}),
		it("pants", []string{"white"}),
		it("shoes", nil),                    // no colour
		it("bag", []string{"not-a-colour"}), // an unknown colour counts as none
		it("unknown", []string{"red"}),      // an unknown category is counted, not listed
	}
	got := Compute(items, 3, january)
	if got.ItemCount != 6 || got.SavedOutfitCount != 3 {
		t.Fatalf("counts = %d items, %d outfits", got.ItemCount, got.SavedOutfitCount)
	}
	wantCategories := []CategoryCount{
		{"outerwear", 0}, {"shirt", 2}, {"pants", 1}, {"dress", 0}, {"shoes", 1}, {"bag", 1}, {"accessory", 0},
	}
	if !reflect.DeepEqual(got.Categories, wantCategories) {
		t.Errorf("categories = %+v", got.Categories)
	}
	// The main colour is the first: white 2, red 2; a tie keeps the catalogue order.
	wantColors := []ColorCount{{"white", 2}, {"red", 2}}
	if !reflect.DeepEqual(got.Colors, wantColors) {
		t.Errorf("colours = %+v, want %+v", got.Colors, wantColors)
	}
}

func TestNoScoreBelowFiveItems(t *testing.T) {
	t.Parallel()
	four := some(4, it("shirt", white))
	if got := Compute(four, 0, january); got.Balance != nil {
		t.Errorf("4 items have a score: %+v", got.Balance)
	}
	if got := Compute(append(four, it("pants", white)), 0, january); got.Balance == nil {
		t.Error("5 items have no score")
	}
	if MinItems != 5 {
		t.Errorf("MinItems = %d, the owner's rule is 5", MinItems)
	}
}

// full is a wardrobe with every key kind for every season, all white,
// two tops for one bottom: 100 points.
func full() []Item {
	return []Item{
		it("shirt", white), it("shirt", white), it("pants", white),
		it("shoes", white), it("outerwear", white),
	}
}

func TestAFullWardrobeScores100(t *testing.T) {
	t.Parallel()
	// Base colours at 100 % are "too many": make 2 of 5 red (60 % base).
	items := full()
	items[0].Colors, items[3].Colors = red, red
	got := Compute(items, 0, january)
	want := &Balance{Score: 100, Level: "excellent", Parts: Parts{KeyKinds: 40, Seasons: 20, BaseColors: 20, TopsAndBottoms: 20}, Tips: []Tip{}}
	if !reflect.DeepEqual(got.Balance, want) {
		t.Fatalf("balance = %+v, want %+v", got.Balance, want)
	}
	if !reflect.DeepEqual(got.Season, SeasonStats{Current: "winter", FittingItems: 5, Missing: []string{}}) {
		t.Errorf("season = %+v", got.Season)
	}
}

func TestKeyKindsAndADressCountsTwice(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name  string
		items []Item
		want  int
		tips  []Tip
	}{
		{"a dress is a top and a bottom", join(some(4, it("dress", white)), []Item{it("shoes", white)}), 30,
			[]Tip{{Code: "add_kind", Kinds: []string{"outerwear"}}}},
		{"only bags", some(5, it("bag", white)), 0,
			[]Tip{{Code: "add_kind", Kinds: []string{"top"}}, {Code: "add_kind", Kinds: []string{"bottom"}}, {Code: "add_kind", Kinds: []string{"shoes"}}}},
	}
	for _, c := range cases {
		got := Compute(c.items, 0, january)
		if got.Balance.Parts.KeyKinds != c.want {
			t.Errorf("%s: key kinds = %d, want %d", c.name, got.Balance.Parts.KeyKinds, c.want)
		}
		if !reflect.DeepEqual(got.Balance.Tips[:len(c.tips)], c.tips) {
			t.Errorf("%s: tips = %+v, want first %+v", c.name, got.Balance.Tips, c.tips)
		}
	}
	// Four dresses and shoes: 4 tops for 4 bottoms is a ratio of 1.
	got := Compute(join(some(4, it("dress", white)), []Item{it("shoes", white)}), 0, january)
	if got.Balance.Parts.TopsAndBottoms != 20 {
		t.Errorf("dresses only: tops and bottoms = %d, want 20", got.Balance.Parts.TopsAndBottoms)
	}
}

func TestSeasons(t *testing.T) {
	t.Parallel()
	// Summer-only clothes and an all-season coat, worked by hand: spring,
	// autumn and winter have no top (the shirts are summer only), so they
	// are not covered; summer has a shirt, trousers and shoes (outerwear is
	// needed in autumn and winter only), so it is.
	items := []Item{
		it("shirt", white, "summer"), it("pants", white, "summer"), it("shoes", white, "summer"),
		it("outerwear", red), it("shirt", red, "summer"),
	}
	got := Compute(items, 0, january)
	if got.Balance.Parts.Seasons != 5 {
		t.Errorf("seasons = %d, want 5 (summer only)", got.Balance.Parts.Seasons)
	}
	// Winter: only the coat fits.
	want := SeasonStats{Current: "winter", FittingItems: 1, Missing: []string{"top", "bottom", "shoes"}}
	if !reflect.DeepEqual(got.Season, want) {
		t.Errorf("season = %+v, want %+v", got.Season, want)
	}
	if !reflect.DeepEqual(got.Balance.Tips[0], Tip{Code: "season_gap", Kinds: []string{"top", "bottom", "shoes"}}) {
		t.Errorf("first tip = %+v, want the winter gap", got.Balance.Tips[0])
	}

	// Every season but no outerwear: spring and summer covered, autumn and winter not.
	noCoat := []Item{it("shirt", white), it("shirt", red), it("pants", white), it("shoes", red), it("bag", red)}
	got = Compute(noCoat, 0, january)
	if got.Balance.Parts.Seasons != 10 {
		t.Errorf("no outerwear: seasons = %d, want 10", got.Balance.Parts.Seasons)
	}
	// The winter gap is only outerwear, already said by its own tip: not repeated.
	for _, tip := range got.Balance.Tips {
		if tip.Code == "season_gap" {
			t.Errorf("a season gap repeats the missing kind: %+v", got.Balance.Tips)
		}
	}
}

func TestTheSeasonGapLeavesOutKindsWithTheirOwnTip(t *testing.T) {
	t.Parallel()
	// Winter, no shoes, the coat summer only, all red: the shoes have their
	// own tip, so the winter gap names only the outerwear.
	items := []Item{it("shirt", red), it("shirt", red), it("pants", red), it("outerwear", red, "summer"), it("bag", red)}
	got := Compute(items, 0, january)
	if want := []string{"shoes", "outerwear"}; !reflect.DeepEqual(got.Season.Missing, want) {
		t.Errorf("season missing = %v, want %v (the season card names every kind)", got.Season.Missing, want)
	}
	want := []Tip{{Code: "add_kind", Kinds: []string{"shoes"}}, {Code: "season_gap", Kinds: []string{"outerwear"}}, {Code: "few_base_colors", Kinds: []string{}}}
	if !reflect.DeepEqual(got.Balance.Tips, want) {
		t.Errorf("tips = %+v, want %+v", got.Balance.Tips, want)
	}
}

func TestBaseColourBands(t *testing.T) {
	t.Parallel()
	// 20 items: n of them white (base), the rest red; a full set of kinds
	// first so only the colour share changes.
	share := func(base int) Parts {
		items := []Item{it("shirt", red), it("pants", red), it("shoes", red), it("outerwear", red)}
		items = append(items, some(16, it("accessory", red))...)
		for i := 0; i < base; i++ {
			items[i].Colors = white
		}
		return Compute(items, 0, january).Balance.Parts
	}
	cases := []struct{ base, want int }{
		{0, 0}, {4, 0}, // 20 %
		{5, 10},          // 25 % — the edge takes the better band
		{7, 10}, {8, 20}, // 40 %
		{16, 20},           // 80 %
		{17, 10}, {18, 10}, // 90 %
		{19, 0}, {20, 0},
	}
	for _, c := range cases {
		if got := share(c.base).BaseColors; got != c.want {
			t.Errorf("%d of 20 base: %d points, want %d", c.base, got, c.want)
		}
	}
	// No colour is not a base colour.
	items := some(5, it("shirt", nil))
	if got := Compute(items, 0, january).Balance.Parts.BaseColors; got != 0 {
		t.Errorf("no colours: %d points", got)
	}
	// Every listed base colour counts.
	for _, c := range []string{"white", "black", "gray", "beige", "navy", "cream", "ivory", "tan", "khaki", "brown"} {
		items := join(some(3, it("shirt", []string{c})), some(2, it("shirt", red)))
		if got := Compute(items, 0, january).Balance.Parts.BaseColors; got != 20 {
			t.Errorf("%s is not a base colour (%d points)", c, got)
		}
	}
	// The tips name the side (every kind present, so the colour tip is first).
	kinds := func(c []string) []Item {
		return []Item{it("shirt", c), it("shirt", c), it("pants", c), it("shoes", c), it("outerwear", c)}
	}
	few := Compute(kinds(red), 0, january).Balance.Tips
	many := Compute(kinds(white), 0, january).Balance.Tips
	if len(few) == 0 || few[0].Code != "few_base_colors" || len(many) == 0 || many[0].Code != "many_base_colors" {
		t.Errorf("colour tips: few %+v, many %+v", few, many)
	}
}

func hasTip(tips []Tip, code string) bool {
	for _, tip := range tips {
		if tip.Code == code {
			return true
		}
	}
	return false
}

func TestTopsAndBottomsBands(t *testing.T) {
	t.Parallel()
	ratio := func(tops, bottoms int) Balance {
		items := join(some(tops, it("shirt", white)), some(bottoms, it("pants", red)),
			[]Item{it("shoes", red), it("outerwear", red)}, some(5, it("accessory", red)))
		return *Compute(items, 0, january).Balance
	}
	cases := []struct{ tops, bottoms, want int }{
		{0, 4, 0}, {4, 0, 0},
		{1, 4, 0},  // 0.25
		{2, 4, 10}, // 0.5 — the edge takes the better band
		{3, 4, 10},
		{4, 4, 20},  // 1
		{12, 4, 20}, // 3
		{13, 4, 10},
		{20, 4, 10}, // 5
		{21, 4, 0},
	}
	for _, c := range cases {
		if got := ratio(c.tops, c.bottoms).Parts.TopsAndBottoms; got != c.want {
			t.Errorf("%d tops, %d bottoms: %d points, want %d", c.tops, c.bottoms, got, c.want)
		}
	}
	if !hasTip(ratio(21, 4).Tips, "many_tops") {
		t.Errorf("21 tops, 4 bottoms: tips %+v", ratio(21, 4).Tips)
	}
	if !hasTip(ratio(1, 4).Tips, "many_bottoms") {
		t.Errorf("1 top, 4 bottoms: tips %+v", ratio(1, 4).Tips)
	}
}

func TestLevelsAndAtMostThreeTips(t *testing.T) {
	t.Parallel()
	cases := map[int]string{100: "excellent", 80: "excellent", 79: "good", 60: "good", 59: "fair", 40: "fair", 39: "low", 0: "low"}
	for score, want := range cases {
		if got := levelOf(score); got != want {
			t.Errorf("levelOf(%d) = %q, want %q", score, got, want)
		}
	}
	// Only bags, all red: four missing kinds, a winter gap, few base colours
	// — three tips, the missing kinds first.
	tips := Compute(some(5, it("bag", red)), 0, january).Balance.Tips
	want := []Tip{{Code: "add_kind", Kinds: []string{"top"}}, {Code: "add_kind", Kinds: []string{"bottom"}}, {Code: "add_kind", Kinds: []string{"shoes"}}}
	if !reflect.DeepEqual(tips, want) {
		t.Errorf("tips = %+v, want %+v", tips, want)
	}
}

func TestTipOrderAfterTheKinds(t *testing.T) {
	t.Parallel()
	// Every kind, winter not covered (the shoes are summer only), all red,
	// 4 tops for 1 bottom: the winter gap, then few base colours, then many tops.
	items := []Item{
		it("shirt", red), it("shirt", red), it("shirt", red), it("shirt", red),
		it("pants", red), it("shoes", red, "summer"), it("outerwear", red),
	}
	got := Compute(items, 0, january).Balance
	want := []Tip{{Code: "season_gap", Kinds: []string{"shoes"}}, {Code: "few_base_colors", Kinds: []string{}}, {Code: "many_tops", Kinds: []string{}}}
	if !reflect.DeepEqual(got.Tips, want) {
		t.Errorf("tips = %+v, want %+v", got.Tips, want)
	}
	// 40 kinds + summer only (5) + 0 colours + 10 (ratio 4) = 55.
	if got.Score != 55 || got.Level != "fair" {
		t.Errorf("score = %d %s, want 55 fair", got.Score, got.Level)
	}
}
