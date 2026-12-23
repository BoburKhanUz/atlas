package engine

import (
	"testing"

	"lookly/internal/catalog"
	"lookly/internal/i18n"
)

// TestTheTextsMatchTheTables: every problem and composition error of
// tables.json has a text in the three languages, its Uzbek the table's.
func TestTheTextsMatchTheTables(t *testing.T) {
	if len(problemTexts) != len(tables.ProblemMessages) {
		t.Errorf("%d problem texts for %d problems of tables.json", len(problemTexts), len(tables.ProblemMessages))
	}
	for p, uz := range tables.ProblemMessages {
		if got := p.Message().In(i18n.Uzbek); got != uz {
			t.Errorf("%s: Uzbek %q, tables.json %q", p, got, uz)
		}
	}
	if len(compositionTexts) != len(tables.CompositionMessages) {
		t.Errorf("%d composition texts for %d errors of tables.json", len(compositionTexts), len(tables.CompositionMessages))
	}
	for e, uz := range tables.CompositionMessages {
		if got := e.Message().In(i18n.Uzbek); got != uz {
			t.Errorf("%s: Uzbek %q, tables.json %q", e, got, uz)
		}
	}
}

// TestTheExplanationTextsMatchTheTables: every reason, band and occasion
// phrase of tables.json has its three languages, the Uzbek the table's.
func TestTheExplanationTextsMatchTheTables(t *testing.T) {
	if len(reasonTexts) != len(tables.ReasonLabels) {
		t.Errorf("%d reason texts for %d reasons of tables.json", len(reasonTexts), len(tables.ReasonLabels))
	}
	for _, r := range tables.ReasonLabels {
		if got := reasonTexts[r.Code].In(i18n.Uzbek); got != r.Label {
			t.Errorf("reason %s: Uzbek %q, tables.json %q", r.Code, got, r.Label)
		}
	}
	if len(bandTexts) != len(tables.BandLabel) {
		t.Errorf("%d band texts for %d bands of tables.json", len(bandTexts), len(tables.BandLabel))
	}
	for band, uz := range tables.BandLabel {
		if got := bandTexts[band].In(i18n.Uzbek); got != uz {
			t.Errorf("band %s: Uzbek %q, tables.json %q", band, got, uz)
		}
	}
	phrases := 0
	for occasion, uz := range tables.OccasionPhrase {
		text, ok := occasionTexts[occasion]
		switch {
		case uz == nil || *uz == "":
			if ok {
				t.Errorf("occasion %s has a text and no phrase in tables.json", occasion)
			}
		case !ok || text.In(i18n.Uzbek) != *uz:
			t.Errorf("occasion %s: Uzbek %q, tables.json %q", occasion, text.In(i18n.Uzbek), *uz)
		default:
			phrases++
		}
	}
	if phrases != len(occasionTexts) {
		t.Errorf("%d occasion texts, %d phrases of tables.json", len(occasionTexts), phrases)
	}
}

// TestEveryCatalogEntryHasItsNames: each category, subcategory and colour
// of the catalog has an English and a Russian name (a colour, its four
// Russian forms or one that follows its noun), and nothing else does.
func TestEveryCatalogEntryHasItsNames(t *testing.T) {
	if len(categoryNouns) != len(catalog.CategoryEntries) {
		t.Errorf("%d category nouns for %d categories", len(categoryNouns), len(catalog.CategoryEntries))
	}
	subcategories := 0
	for _, c := range catalog.CategoryEntries {
		if n, ok := categoryNouns[c.ID]; !ok || n.en == "" || n.ru == "" {
			t.Errorf("category %s: %+v", c.ID, n)
		}
		for _, s := range catalog.Subcategories(c.ID) {
			subcategories++
			if n, ok := subcategoryNouns[s.ID]; !ok || n.en == "" || n.ru == "" {
				t.Errorf("subcategory %s: %+v", s.ID, n)
			}
		}
	}
	if len(subcategoryNouns) != subcategories {
		t.Errorf("%d subcategory nouns for %d subcategories", len(subcategoryNouns), subcategories)
	}
	if len(colorNames) != len(catalog.ColorEntries) {
		t.Errorf("%d colour names for %d colours", len(colorNames), len(catalog.ColorEntries))
	}
	for _, c := range catalog.ColorEntries {
		n, ok := colorNames[c.ID]
		forms := 0
		for _, f := range n.ru {
			if f != "" {
				forms++
			}
		}
		if !ok || n.en == "" || (forms != 4 && n.ruAfter == "") || (forms != 0 && n.ruAfter != "") {
			t.Errorf("colour %s: %+v", c.ID, n)
		}
	}
}

func TestTheNamesOfAnItem(t *testing.T) {
	sub := func(s string) *string { return &s }
	cases := []struct {
		item       Item
		uz, en, ru string
	}{
		{Item{Category: "shirt", Subcategory: sub("tshirt"), Colors: []string{"white"}}, "oq futbolka", "white T-shirt", "белая футболка"},
		{Item{Category: "pants", Subcategory: sub("chinos"), Colors: []string{"navy"}}, "to‘q ko‘k chinos", "navy chinos", "тёмно-синие чиносы"},
		{Item{Category: "outerwear", Subcategory: sub("coat"), Colors: []string{"black"}}, "qora palto", "black coat", "чёрное пальто"},
		{Item{Category: "accessory", Subcategory: sub("belt"), Colors: []string{"brown"}}, "jigarrang kamar", "brown belt", "коричневый ремень"},
		{Item{Category: "shirt", Subcategory: sub("tshirt"), Colors: []string{"khaki"}}, "xaki futbolka", "khaki T-shirt", "футболка цвета хаки"},
		{Item{Category: "shoes", Colors: []string{"gray"}}, "kulrang oyoq kiyim", "grey shoes", "серая обувь"},
		{Item{Category: "bag"}, "sumka", "bag", "сумка"},
		{Item{Category: "hat-of-the-future", Colors: []string{"red"}}, "qizil kiyim", "red item", "красная вещь"},
	}
	for _, c := range cases {
		for lang, want := range map[i18n.Lang]string{i18n.Uzbek: c.uz, i18n.English: c.en, i18n.Russian: c.ru} {
			if got := DisplayNameIn(c.item, lang); got != want {
				t.Errorf("%+v in %s: %q, want %q", c.item, lang, got, want)
			}
		}
	}
}

func TestTheExplanationInEachLanguage(t *testing.T) {
	sub := func(s string) *string { return &s }
	items := []Piece{
		{Item: Item{Category: "shirt", Subcategory: sub("tshirt"), Colors: []string{"white"}}},
		{Item: Item{Category: "pants", Subcategory: sub("jeans"), Colors: []string{"blue"}}},
		{Item: Item{Category: "shoes", Subcategory: sub("sneakers"), Colors: []string{"white"}}},
	}
	wx := &WeatherContext{Band: "mild"}
	all := Candidate{Items: items, Reasons: []string{"weather", "rain_ready", "occasion", "color_harmony"}}
	none := Candidate{Items: items[:1]}
	for _, c := range []struct {
		lang      i18n.Lang
		all, none string
	}{
		{i18n.Uzbek,
			"Oq futbolka, ko‘k jins va oq krossovka. Bu obraz bugungi salqin ob-havoga, yomg‘irli kunga va ishga mos keladi. Ranglari bir-biriga uyg‘un.",
			"Oq futbolka. Garderobingizdagi eng mos variantlardan biri."},
		{i18n.English,
			"White T-shirt, blue jeans and white sneakers. This outfit suits today's cool weather, a rainy day and work. Its colours go well together.",
			"White T-shirt. One of the best matches in your wardrobe."},
		{i18n.Russian,
			"Белая футболка, синие джинсы и белые кроссовки. Этот образ подходит для сегодняшней прохладной погоды, дождливого дня и работы. Цвета хорошо сочетаются между собой.",
			"Белая футболка. Один из самых подходящих вариантов в вашем гардеробе."},
	} {
		if got := Explanation(all, "work", wx, c.lang); got != c.all {
			t.Errorf("%s:\n got %q\nwant %q", c.lang, got, c.all)
		}
		if got := Explanation(none, "", nil, c.lang); got != c.none {
			t.Errorf("%s:\n got %q\nwant %q", c.lang, got, c.none)
		}
	}
	if got := ReasonLabels([]string{"weather", "color_profile", "unknown"}, i18n.Russian); len(got) != 2 || got[0] != "По погоде" || got[1] != "Подходит вашему цветовому профилю" {
		t.Errorf("reason labels: %q", got)
	}
}
