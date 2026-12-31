package advisor

import (
	"reflect"
	"testing"
	"time"

	"lookly/internal/catalog"
	"lookly/internal/engine"
	"lookly/internal/i18n"
)

func sp(s string) *string { return &s }

// item is a wardrobe item; sub, pattern and style may be "".
func item(id, category, sub string, colors []string, pattern, style string, seasons ...string) engine.Item {
	i := engine.Item{ID: id, Category: category, Colors: colors, Season: seasons}
	if sub != "" {
		i.Subcategory = sp(sub)
	}
	if pattern != "" {
		i.Pattern = sp(pattern)
	}
	if style != "" {
		i.Style = sp(style)
	}
	return i
}

// summer and winter are Tashkent dates (the season is read in Tashkent).
var (
	summer = time.Date(2026, time.July, 10, 12, 0, 0, 0, time.UTC)
	winter = time.Date(2026, time.December, 24, 12, 0, 0, 0, time.UTC)
)

// The verdict table, row by row and in its order (BA2.md, "The verdict
// level"): the first row that holds decides.
func TestTheVerdictTable(t *testing.T) {
	t.Parallel()
	near := []SimilarItem{{ItemID: "a", Level: NearDuplicate}}
	onlySimilar := []SimilarItem{{ItemID: "a", Level: Similar}}
	gap := []Gap{{Kind: GapKind, Kinds: []string{"shoes"}}}
	cases := []struct {
		name    string
		r       Result
		level   string
		reasons []string
	}{
		{"1: a near-duplicate", Result{Similar: near, Outfits: 12}, Skip, []string{ReasonNearDuplicate}},
		{"1 before 2 and 3: a near-duplicate that fills a gap with many outfits", Result{Similar: near, Outfits: 12, Gaps: gap}, Skip, []string{ReasonNearDuplicate}},
		{"1 before 4: a near-duplicate with pieces missing", Result{Similar: near, Missing: []string{"shoes"}}, Skip, []string{ReasonNearDuplicate}},
		{"2: three outfits", Result{Outfits: 3}, WorthIt, []string{ReasonManyOutfits}},
		{"2: a similar item is no near-duplicate", Result{Similar: onlySimilar, Outfits: 5}, WorthIt, []string{ReasonManyOutfits}},
		{"2 with a gap", Result{Outfits: 25, Capped: true, Gaps: gap}, WorthIt, []string{ReasonManyOutfits, ReasonFillsGap}},
		{"2 not with a colour caution", Result{Outfits: 9, Color: ColorFit{Fit: engine.FitCaution}}, Think, []string{ReasonColorCaution}},
		{"2 not with a disliked colour", Result{Outfits: 9, Style: Style{DislikedColor: true}}, Think, []string{ReasonDislikedColor}},
		{"2 not with a disliked style", Result{Outfits: 9, Style: Style{DislikedStyle: true}}, Think, []string{ReasonDislikedStyle}},
		{"3: a gap and one outfit", Result{Outfits: 1, Gaps: gap}, WorthIt, []string{ReasonFillsGap}},
		{"3: a season's gap and two outfits", Result{Outfits: 2, Gaps: []Gap{{Kind: GapSeason, Kinds: []string{"outerwear"}}}}, WorthIt, []string{ReasonFillsGap}},
		{"3 not with a warning", Result{Outfits: 2, Gaps: gap, Style: Style{DislikedStyle: true}}, Think, []string{ReasonDislikedStyle, ReasonFewOutfits}},
		{"3 not without an outfit", Result{Outfits: 0, Gaps: gap, Missing: []string{"top"}}, Think, []string{ReasonMissingPieces}},
		{"4: no outfit, pieces missing", Result{Missing: []string{"bottom", "shoes"}}, Think, []string{ReasonMissingPieces}},
		{"4 before 5, whatever the warnings", Result{Missing: []string{"shoes"}, Color: ColorFit{Fit: engine.FitCaution}}, Think, []string{ReasonMissingPieces}},
		{"5: no outfit", Result{}, Skip, []string{ReasonNoOutfits}},
		{"5 whatever the gap", Result{Gaps: gap}, Skip, []string{ReasonNoOutfits}},
		{"6: one outfit", Result{Outfits: 1}, Think, []string{ReasonFewOutfits}},
		{"6: two outfits", Result{Outfits: 2}, Think, []string{ReasonFewOutfits}},
		{"6: every warning, in order", Result{Outfits: 2, Color: ColorFit{Fit: engine.FitCaution}, Style: Style{DislikedColor: true, DislikedStyle: true}}, Think,
			[]string{ReasonColorCaution, ReasonDislikedColor, ReasonDislikedStyle, ReasonFewOutfits}},
		{"a neutral or recommended colour is no warning", Result{Outfits: 3, Color: ColorFit{Fit: engine.FitNeutral}}, WorthIt, []string{ReasonManyOutfits}},
	}
	for _, c := range cases {
		level, reasons := verdict(c.r)
		if level != c.level || !reflect.DeepEqual(reasons, c.reasons) {
			t.Errorf("%s: %s %v, want %s %v", c.name, level, reasons, c.level, c.reasons)
		}
	}
	if engine.PairingWorthOutfits() != 3 {
		t.Errorf("the table's outfit count is %d; BA2.md says 3", engine.PairingWorthOutfits())
	}
}

// The close colours, BA2.md's list exactly: every pair of catalog colours.
func TestCloseColours(t *testing.T) {
	t.Parallel()
	close := map[[2]string]bool{}
	for _, group := range [][]string{
		{"white", "ivory"}, {"white", "cream"}, {"ivory", "cream"}, {"beige", "tan"}, {"beige", "khaki"}, {"tan", "khaki"},
		{"tan", "brown"}, {"olive", "khaki"}, {"blue", "light_blue"}, {"red", "burgundy"}, {"orange", "rust"},
		{"yellow", "mustard"}, {"green", "teal"},
	} {
		close[[2]string{group[0], group[1]}] = true
		close[[2]string{group[1], group[0]}] = true
	}
	for _, a := range catalog.Colors {
		for _, b := range catalog.Colors {
			want := a == b || close[[2]string{a, b}]
			if got := CloseColors(a, b); got != want {
				t.Errorf("CloseColors(%s, %s) = %v", a, b, got)
			}
		}
	}
	for _, alone := range []string{"black", "gray", "navy", "pink", "purple"} {
		for _, other := range catalog.Colors {
			if other != alone && CloseColors(alone, other) {
				t.Errorf("%s is close to %s", alone, other)
			}
		}
	}
	if CloseColors("", "") || CloseColors("", "white") {
		t.Error("an unknown colour is close to something")
	}
}

func TestHowAlikeAnItemIsToTheGarment(t *testing.T) {
	t.Parallel()
	garment := item("", "shirt", "tshirt", []string{"black"}, "", "casual")
	cases := []struct {
		name string
		item engine.Item
		want string
	}{
		{"the same kind, colour and pattern (unknown is solid)", item("a", "shirt", "tshirt", []string{"black"}, "solid", "sporty"), NearDuplicate},
		{"the main colour decides, not the others", item("a", "shirt", "tshirt", []string{"black", "white"}, "", ""), NearDuplicate},
		{"another pattern", item("a", "shirt", "tshirt", []string{"black"}, "striped", "casual"), Similar},
		{"a close colour is not one for black", item("a", "shirt", "tshirt", []string{"gray"}, "", "casual"), ""},
		{"another subcategory", item("a", "shirt", "polo", []string{"black"}, "", "casual"), ""},
		{"another category", item("a", "dress", "tshirt", []string{"black"}, "", "casual"), ""},
		{"no colour", item("a", "shirt", "tshirt", nil, "", "casual"), ""},
		{"no subcategory on one side", item("a", "shirt", "", []string{"black"}, "", "casual"), ""},
	}
	for _, c := range cases {
		if got := SimilarityOf(garment, c.item); got != c.want {
			t.Errorf("%s: %q, want %q", c.name, got, c.want)
		}
	}
	// Both without a subcategory: the same style makes a near-duplicate;
	// another style or none, nothing.
	unknown := item("", "pants", "", []string{"beige"}, "", "classic")
	for _, c := range []struct {
		item engine.Item
		want string
	}{
		{item("a", "pants", "", []string{"tan"}, "", "classic"), NearDuplicate},
		{item("a", "pants", "", []string{"tan"}, "checked", "classic"), ""},
		{item("a", "pants", "", []string{"tan"}, "", "casual"), ""},
		{item("a", "pants", "", []string{"tan"}, "", ""), ""},
	} {
		if got := SimilarityOf(unknown, c.item); got != c.want {
			t.Errorf("no subcategory, %v: %q, want %q", c.item, got, c.want)
		}
	}
	if got := SimilarityOf(item("", "pants", "", []string{"tan"}, "", ""), item("a", "pants", "", []string{"tan"}, "", "")); got != "" {
		t.Errorf("no subcategory and no style: %q", got)
	}
}

// Up to three similar items, near-duplicates first, each group by id; the
// same-kind count is of the subcategory, or the category when the
// garment's is not known.
func TestTheSimilarItemsAndTheSameKindCount(t *testing.T) {
	t.Parallel()
	wardrobe := []engine.Item{
		item("e", "pants", "jeans", []string{"blue"}, "denim", ""),
		item("d", "pants", "jeans", []string{"light_blue"}, "", ""),
		item("c", "pants", "jeans", []string{"black"}, "", ""),
		item("b", "pants", "jeans", []string{"blue"}, "", ""),
		item("a", "pants", "jeans", []string{"blue"}, "striped", ""),
		item("f", "pants", "trousers", []string{"blue"}, "", ""),
		item("g", "shirt", "tshirt", []string{"blue"}, "", ""),
	}
	list, sameKind := similar(item("", "pants", "jeans", []string{"blue"}, "", ""), wardrobe)
	want := []SimilarItem{{"b", NearDuplicate}, {"d", NearDuplicate}, {"a", Similar}}
	if !reflect.DeepEqual(list, want) || sameKind != 5 {
		t.Errorf("similar %v and %d of a kind, want %v and 5", list, sameKind, want)
	}
	if _, n := similar(item("", "pants", "", []string{"blue"}, "", ""), wardrobe); n != 6 {
		t.Errorf("a garment without a subcategory: %d of its category, want 6", n)
	}
	if list, n := similar(item("", "bag", "tote", []string{"red"}, "", ""), wardrobe); len(list) != 0 || list == nil || n != 0 {
		t.Errorf("a bag: %v, %d", list, n)
	}
}

func TestTheColourFit(t *testing.T) {
	t.Parallel()
	conf := 0.9
	profile := &engine.ColorProfile{Season: sp("winter"), Undertone: sp("cool"), Confidence: &conf, UndertoneConfidence: &conf,
		RecommendedColors: []string{"navy"}, NeutralColors: []string{"gray"}, CautionColors: []string{"orange"}}
	weak := &engine.ColorProfile{Season: sp("winter"), Confidence: sp2(0.1), CautionColors: []string{"orange"}}
	cases := []struct {
		name    string
		garment engine.Item
		in      Input
		want    ColorFit
	}{
		{"a caution colour near the face", item("", "shirt", "", []string{"orange"}, "", ""), Input{ColorProfile: profile}, ColorFit{Fit: engine.FitCaution, HasProfile: true}},
		{"a recommended colour", item("", "outerwear", "", []string{"navy"}, "", ""), Input{ColorProfile: profile}, ColorFit{Fit: engine.FitRecommended, HasProfile: true}},
		{"a neutral colour", item("", "dress", "", []string{"gray"}, "", ""), Input{ColorProfile: profile}, ColorFit{Fit: engine.FitNeutral, HasProfile: true}},
		{"away from the face", item("", "pants", "", []string{"orange"}, "", ""), Input{ColorProfile: profile}, ColorFit{HasProfile: true}},
		{"shoes", item("", "shoes", "", []string{"orange"}, "", ""), Input{ColorProfile: profile}, ColorFit{HasProfile: true}},
		{"locked", item("", "shirt", "", []string{"orange"}, "", ""), Input{ColorProfile: profile, ColorProfileLocked: true}, ColorFit{Locked: true, HasProfile: true}},
		{"no profile", item("", "shirt", "", []string{"orange"}, "", ""), Input{}, ColorFit{}},
		{"a weak profile", item("", "shirt", "", []string{"orange"}, "", ""), Input{ColorProfile: weak}, ColorFit{HasProfile: true}},
		{"no colour", item("", "shirt", "", nil, "", ""), Input{ColorProfile: profile}, ColorFit{HasProfile: true}},
	}
	for _, c := range cases {
		if got := colorFit(c.garment, engine.SlotOf(c.garment.Category), c.in); got != c.want {
			t.Errorf("%s: %+v, want %+v", c.name, got, c.want)
		}
	}
}

func sp2(f float64) *float64 { return &f }

func TestTheStyleNotes(t *testing.T) {
	t.Parallel()
	wardrobe := []engine.Item{
		item("a", "shirt", "", []string{"white"}, "", "streetwear"),
		item("b", "pants", "", []string{"blue"}, "", "streetwear"),
		item("c", "shoes", "", []string{"white"}, "", "formal"),
	}
	profile := &engine.Profile{PreferredStyles: []string{"classic"}, DislikedStyles: []string{"bohemian"}, DislikedColors: []string{"pink"}}
	cases := []struct {
		name    string
		garment engine.Item
		profile *engine.Profile
		want    Style
	}{
		{"a preferred style", item("", "shirt", "", []string{"white"}, "", "classic"), profile, Style{Matches: true}},
		{"in one family with a preferred style", item("", "shirt", "", []string{"white"}, "", "preppy"), profile, Style{Matches: true}},
		{"the wardrobe's most common style's family", item("", "shirt", "", []string{"white"}, "", "sporty"), profile, Style{Matches: true, MatchedStyle: "streetwear"}},
		{"neither", item("", "shirt", "", []string{"white"}, "", "formal"), &engine.Profile{PreferredStyles: []string{"bohemian"}}, Style{}},
		{"a disliked style never matches", item("", "shirt", "", []string{"white"}, "", "bohemian"), profile, Style{DislikedStyle: true}},
		{"a disliked colour, a matching style", item("", "shirt", "", []string{"pink", "white"}, "", "classic"), profile, Style{DislikedColor: true, Matches: true}},
		{"only the main colour counts", item("", "shirt", "", []string{"white", "pink"}, "", ""), profile, Style{}},
		{"no profile: the wardrobe's style", item("", "shirt", "", []string{"white"}, "", "casual"), nil, Style{Matches: true, MatchedStyle: "streetwear"}},
		{"the wardrobe's most common style", item("", "shirt", "", []string{"white"}, "", "streetwear"), profile, Style{Matches: true, MatchedStyle: "streetwear"}},
		{"preferred, and the wardrobe's most common one too", item("", "shirt", "", []string{"white"}, "", "streetwear"), &engine.Profile{PreferredStyles: []string{"streetwear"}}, Style{Matches: true, MatchedStyle: "streetwear"}},
		{"preferred, worn in a family with the most common one", item("", "shirt", "", []string{"white"}, "", "casual"), &engine.Profile{PreferredStyles: []string{"casual"}}, Style{Matches: true, MatchedStyle: "streetwear"}},
		{"no style", item("", "shirt", "", []string{"white"}, "", ""), profile, Style{}},
	}
	for _, c := range cases {
		if got := styleOf(c.garment, wardrobe, c.profile); got != c.want {
			t.Errorf("%s: %+v, want %+v", c.name, got, c.want)
		}
	}
	// A tie: the catalog's first style is the most common, but the user does
	// not wear it more than the other: a match does not name it.
	tie := []engine.Item{item("a", "shirt", "", nil, "", "classic"), item("b", "shirt", "", nil, "", "casual")}
	if got, alone := mostCommonStyle(tie); got != "casual" || alone {
		t.Errorf("most common of a tie: %q, alone %v", got, alone)
	}
	if got := styleOf(item("", "shirt", "", nil, "", "casual"), tie, nil); got != (Style{Matches: true}) {
		t.Errorf("a match with a tie: %+v", got)
	}
	if got, alone := mostCommonStyle(nil); got != "" || alone {
		t.Errorf("most common of none: %q, alone %v", got, alone)
	}
}

func TestTheGapsAndTheBalance(t *testing.T) {
	t.Parallel()
	five := []engine.Item{
		item("a", "shirt", "", []string{"white"}, "", ""),
		item("b", "shirt", "", []string{"red"}, "", ""),
		item("c", "pants", "", []string{"black"}, "", ""),
		item("d", "pants", "", []string{"blue"}, "", ""),
		item("e", "bag", "", []string{"tan"}, "", ""),
	}
	shoes := item("", "shoes", "", []string{"black"}, "", "")
	coat := item("", "outerwear", "", []string{"navy"}, "", "", "autumn", "winter")
	summerCoat := item("", "outerwear", "", []string{"navy"}, "", "", "summer")
	cases := []struct {
		name     string
		garment  engine.Item
		wardrobe []engine.Item
		now      time.Time
		locked   bool
		gaps     []Gap
		balance  *BalanceChange
	}{
		// Before: kinds 20 (no shoes, no outerwear), seasons 0, base colours
		// 3 of 5 → 20, tops per bottom 1 → 20: 60. After shoes: kinds 30,
		// spring and summer complete → 10, base 4 of 6 → 20, 20: 80.
		{"a missing kind", shoes, five, summer, false, []Gap{{GapKind, []string{"shoes"}}}, &BalanceChange{60, 80}},
		{"locked", shoes, five, summer, true, []Gap{{GapKind, []string{"shoes"}}}, nil},
		{"under five items: no balance", shoes, five[:4], summer, false, []Gap{{GapKind, []string{"shoes"}}}, nil},
		// A coat for autumn and winter in winter: a kind the wardrobe lacks,
		// not named again for the season.
		{"a missing kind is not the season's again", coat, five, winter, false, []Gap{{GapKind, []string{"outerwear"}}}, &BalanceChange{60, 70}},
		// With a summer coat already: in winter outerwear is the season's
		// gap, not a missing kind.
		{"the season's gap", coat, append(five[:4:4], summerCoat), winter, false, []Gap{{GapSeason, []string{"outerwear"}}}, &BalanceChange{70, 70}},
		{"no gap", item("", "shirt", "", []string{"gray"}, "", ""), five, summer, false, []Gap{}, &BalanceChange{60, 60}},
		{"a coat that does not fit the season fills no season gap", summerCoat, append(five[:4:4], item("z", "shoes", "", []string{"black"}, "", "", "summer")), winter, false,
			// Before: kinds 30, summer complete 5, base 3 of 5 → 20, 20: 75;
			// after: kinds 40, 5, base 4 of 6 → 20, 20: 85.
			[]Gap{{GapKind, []string{"outerwear"}}}, &BalanceChange{75, 85}},
	}
	for _, c := range cases {
		gaps, balance := gaps(c.garment, Input{Wardrobe: c.wardrobe, Now: c.now, BalanceLocked: c.locked})
		if !reflect.DeepEqual(gaps, c.gaps) {
			t.Errorf("%s: gaps %v, want %v", c.name, gaps, c.gaps)
		}
		if !reflect.DeepEqual(balance, c.balance) {
			t.Errorf("%s: balance %v, want %v", c.name, balance, c.balance)
		}
	}
}

// Every level, reason, colour fit and similarity has its label, and every
// missing piece its name, in the three languages.
func TestEveryCodeHasItsWords(t *testing.T) {
	t.Parallel()
	for _, l := range Levels {
		if LevelLabel(l) == (i18n.Text{}) {
			t.Errorf("level %s has no label", l)
		}
	}
	for _, r := range Reasons {
		if ReasonLabel(r) == (i18n.Text{}) {
			t.Errorf("reason %s has no label", r)
		}
	}
	for _, f := range []string{engine.FitRecommended, engine.FitNeutral, engine.FitCaution} {
		if ColorFitLabel(f) == (i18n.Text{}) {
			t.Errorf("colour fit %s has no label", f)
		}
	}
	for _, s := range []string{NearDuplicate, Similar} {
		if SimilarityLabel(s) == (i18n.Text{}) {
			t.Errorf("similarity %s has no label", s)
		}
	}
	for _, p := range []string{engine.MissingTop, engine.MissingBottom, engine.MissingShoes} {
		if pieceNames[p] == (i18n.Text{}) {
			t.Errorf("piece %s has no name", p)
		}
	}
	if len(levelLabels) != len(Levels) || len(reasonLabels) != len(Reasons) {
		t.Errorf("labels for codes that are not listed")
	}
	if StyleMatchesLabel().In(i18n.Uzbek) != "Uslubingizga mos" {
		t.Errorf("the style note: %q", StyleMatchesLabel())
	}
}

// The fixed text of each row of the table, in each language (worked out by
// hand).
func TestTheFixedTexts(t *testing.T) {
	t.Parallel()
	gap := []Gap{{Kind: GapKind, Kinds: []string{"shoes"}}}
	cases := []struct {
		name       string
		r          Result
		uz, en, ru string
	}{
		{"near-duplicate", Result{Similar: []SimilarItem{{"a", NearDuplicate}}, Outfits: 4},
			"Sizda deyarli bir xil kiyim bor, yana bittasi shart emas.",
			"You already own an almost identical garment, so another one is not needed.",
			"У вас уже есть почти такая же вещь, вторая не нужна."},
		{"many outfits, the colour suits", Result{Outfits: 7, Color: ColorFit{Fit: engine.FitRecommended}},
			"Bu kiyim garderobingiz bilan 7 ta obraz beradi. Rangi rang profilingizga mos.",
			"This garment makes 7 outfits with your wardrobe. Its colour suits your colour profile.",
			"Эта вещь даёт 7 образов с вашим гардеробом. Её цвет подходит вашему цветотипу."},
		{"many outfits, capped", Result{Outfits: 31, Capped: true, OutfitCap: 20},
			"Bu kiyim garderobingiz bilan 20 tadan ortiq obraz beradi.",
			"This garment makes more than 20 outfits with your wardrobe.",
			"Эта вещь даёт больше 20 образов с вашим гардеробом."},
		{"many outfits, a neutral colour says nothing of it", Result{Outfits: 3, Color: ColorFit{Fit: engine.FitNeutral}},
			"Bu kiyim garderobingiz bilan 3 ta obraz beradi.",
			"This garment makes 3 outfits with your wardrobe.",
			"Эта вещь даёт 3 образа с вашим гардеробом."},
		{"fills a gap", Result{Outfits: 1, Gaps: gap},
			"Garderobingizda bunday kiyim yetishmayapti. Bu kiyim garderobingiz bilan 1 ta obraz beradi.",
			"Your wardrobe is missing a garment like this. This garment makes 1 outfit with your wardrobe.",
			"В вашем гардеробе не хватает такой вещи. Эта вещь даёт 1 образ с вашим гардеробом."},
		{"fills the season's gap", Result{Outfits: 2, Gaps: []Gap{{GapSeason, []string{"outerwear"}}}},
			"Bu mavsum uchun garderobingizda bunday kiyim yetishmayapti. Bu kiyim garderobingiz bilan 2 ta obraz beradi.",
			"Your wardrobe is missing a garment like this for this season. This garment makes 2 outfits with your wardrobe.",
			"Для этого сезона в вашем гардеробе не хватает такой вещи. Эта вещь даёт 2 образа с вашим гардеробом."},
		{"pieces missing", Result{Missing: []string{"top", "shoes"}},
			"Bu kiyim bilan obraz tuzish uchun sizga ko‘ylak yoki futbolka va poyabzal ham kerak bo‘ladi.",
			"To make an outfit with this garment you would also need a top and shoes.",
			"Чтобы составить образ с этой вещью, вам ещё нужно: верх и обувь."},
		{"shoes missing", Result{Missing: []string{"shoes"}},
			"Bu kiyim bilan obraz tuzish uchun sizga poyabzal ham kerak bo‘ladi.",
			"To make an outfit with this garment you would also need shoes.",
			"Чтобы составить образ с этой вещью, вам ещё нужно: обувь."},
		{"no outfit", Result{},
			"Garderobingizdagi kiyimlar bilan mos tushmaydi.",
			"It does not go with the clothes in your wardrobe.",
			"Она не сочетается с вещами из вашего гардероба."},
		{"few outfits", Result{Outfits: 2},
			"Bu kiyim garderobingiz bilan atigi 2 ta obraz beradi.",
			"This garment makes only 2 outfits with your wardrobe.",
			"Эта вещь даёт всего 2 образа с вашим гардеробом."},
		{"warnings and many outfits", Result{Outfits: 5, Color: ColorFit{Fit: engine.FitCaution}, Style: Style{DislikedStyle: true}},
			"Bu rangni yuzga yaqin kiymagan ma’qul. Bu uslub siz yoqtirmaydigan uslublar qatorida. Bu kiyim garderobingiz bilan 5 ta obraz beradi.",
			"This colour is better not worn near the face. This is a style you said you dislike. This garment makes 5 outfits with your wardrobe.",
			"Этот цвет лучше не носить у лица. Этот стиль вы отметили как нелюбимый. Эта вещь даёт 5 образов с вашим гардеробом."},
		{"a disliked colour and one outfit", Result{Outfits: 1, Style: Style{DislikedColor: true}},
			"Bu rang siz yoqtirmaydigan ranglar qatorida. Bu kiyim garderobingiz bilan atigi 1 ta obraz beradi.",
			"This is a colour you said you dislike. This garment makes only 1 outfit with your wardrobe.",
			"Этот цвет вы отметили как нелюбимый. Эта вещь даёт всего 1 образ с вашим гардеробом."},
	}
	for _, c := range cases {
		c.r.Level, c.r.Reasons = verdict(c.r)
		text := Text(c.r)
		for _, w := range []struct {
			lang i18n.Lang
			want string
		}{{i18n.Uzbek, c.uz}, {i18n.English, c.en}, {i18n.Russian, c.ru}} {
			if got := text.In(w.lang); got != w.want {
				t.Errorf("%s (%s): %q, want %q", c.name, w.lang, got, w.want)
			}
		}
	}
}

// Check from end to end, on small wardrobes worked out by hand: the level,
// the reasons, the count and the pieces.
func TestACheckFromEndToEnd(t *testing.T) {
	t.Parallel()
	base := []engine.Item{
		item("t1", "shirt", "oxford_shirt", []string{"white"}, "", "classic"),
		item("t2", "shirt", "tshirt", []string{"black"}, "", "casual"),
		item("b1", "pants", "trousers", []string{"gray"}, "", "classic"),
		item("b2", "pants", "chinos", []string{"beige"}, "", "smart_casual"),
		item("s1", "shoes", "loafers", []string{"brown"}, "", "classic"),
		item("s2", "shoes", "sneakers", []string{"white"}, "", "casual"),
	}
	// A black T-shirt with a black T-shirt in the wardrobe.
	r := Check(Input{Garment: item("x", "shirt", "tshirt", []string{"black"}, "", "casual"), Wardrobe: base, Now: summer})
	if r.Level != Skip || !reflect.DeepEqual(r.Reasons, []string{ReasonNearDuplicate}) || r.Similar[0].ItemID != "t2" || r.SameKind != 1 {
		t.Errorf("a duplicate T-shirt: %s %v %v %d", r.Level, r.Reasons, r.Similar, r.SameKind)
	}
	// Navy trousers: good outfits with the tops and shoes; the best three
	// hold the garment.
	r = Check(Input{Garment: item("x", "pants", "trousers", []string{"navy"}, "", "classic"), Wardrobe: base, Now: summer})
	if r.Level != WorthIt || r.Outfits < 3 || r.Capped || len(r.Best) != 3 || r.Slot != engine.Bottom || len(r.Occasions) == 0 {
		t.Errorf("navy trousers: %s %v, %d outfits, %d shown, slot %s", r.Level, r.Reasons, r.Outfits, len(r.Best), r.Slot)
	}
	// A top with no shoes in the wardrobe.
	r = Check(Input{Garment: item("x", "shirt", "blouse", []string{"cream"}, "", ""), Wardrobe: base[:4], Now: summer})
	if r.Level != Think || !reflect.DeepEqual(r.Reasons, []string{ReasonMissingPieces}) || !reflect.DeepEqual(r.Missing, []string{"shoes"}) || r.Outfits != 0 {
		t.Errorf("a top without shoes: %s %v %v", r.Level, r.Reasons, r.Missing)
	}
	if got := Text(r).In(i18n.Uzbek); got != "Bu kiyim bilan obraz tuzish uchun sizga poyabzal ham kerak bo‘ladi." {
		t.Errorf("a top without shoes: %q", got)
	}
	// The colour profile is not used while it is locked: the engine pairs
	// without it and the fit is not judged.
	conf := 0.9
	cp := &engine.ColorProfile{Season: sp("autumn"), Undertone: sp("warm"), Confidence: &conf, UndertoneConfidence: &conf, CautionColors: []string{"black"}}
	garment := item("x", "shirt", "polo", []string{"black"}, "", "casual")
	open := Check(Input{Garment: garment, Wardrobe: base, ColorProfile: cp, Now: summer})
	locked := Check(Input{Garment: garment, Wardrobe: base, ColorProfile: cp, ColorProfileLocked: true, Now: summer})
	none := Check(Input{Garment: garment, Wardrobe: base, Now: summer})
	if open.Color.Fit != engine.FitCaution || open.Level != Think || locked.Color != (ColorFit{Locked: true, HasProfile: true}) {
		t.Errorf("a caution colour: %+v %s; locked %+v", open.Color, open.Level, locked.Color)
	}
	if locked.Outfits != none.Outfits || locked.Level != none.Level {
		t.Errorf("a locked profile is used: %d/%s, without one %d/%s", locked.Outfits, locked.Level, none.Outfits, none.Level)
	}
	// A large wardrobe: the count is capped.
	var large []engine.Item
	for _, c := range []string{"white", "black", "gray", "navy", "beige", "cream"} {
		large = append(large, item("b"+c, "pants", "trousers", []string{c}, "", "classic"), item("s"+c, "shoes", "loafers", []string{c}, "", "classic"))
	}
	r = Check(Input{Garment: item("x", "shirt", "oxford_shirt", []string{"light_blue"}, "", "classic"), Wardrobe: large, Now: summer})
	if !r.Capped || r.OutfitCap != 20 || r.Outfits <= 20 {
		t.Errorf("a large wardrobe: %d outfits, capped %v at %d", r.Outfits, r.Capped, r.OutfitCap)
	}
	// The same input gives the same result.
	again := Check(Input{Garment: item("x", "shirt", "oxford_shirt", []string{"light_blue"}, "", "classic"), Wardrobe: large, Now: summer})
	if !reflect.DeepEqual(again, r) {
		t.Error("the same check gives another result")
	}
	if MinWardrobe != 3 {
		t.Errorf("MinWardrobe %d; the owner decided 3", MinWardrobe)
	}
}
