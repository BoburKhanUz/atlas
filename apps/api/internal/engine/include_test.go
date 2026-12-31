package engine

import (
	"slices"
	"testing"
)

// closet is a wardrobe with a choice in every slot.
func closet() []Item {
	piece := func(id, category, sub, color string) Item {
		return Item{ID: id, Category: category, Subcategory: &sub, Colors: []string{color}}
	}
	return []Item{
		piece("t1", "shirt", "t-shirt", "white"), piece("t2", "shirt", "shirt", "blue"), piece("t3", "shirt", "sweater", "black"),
		piece("b1", "pants", "jeans", "blue"), piece("b2", "pants", "trousers", "black"),
		piece("d1", "dress", "midi-dress", "red"),
		piece("o1", "outerwear", "jacket", "black"), piece("o2", "outerwear", "coat", "gray"),
		piece("s1", "shoes", "sneakers", "white"), piece("s2", "shoes", "boots", "black"),
		piece("b3", "pants", "shorts", "beige"), piece("s3", "shoes", "sandals", "brown"),
		piece("a1", "accessory", "belt", "black"), piece("g1", "bag", "tote", "brown"),
	}
}

func hasItem(c Candidate, id string) bool {
	return slices.ContainsFunc(c.Items, func(p Piece) bool { return p.Item.ID == id })
}

// "Shu kiyim bilan obraz tuzish": every outfit has the garment asked for,
// whatever its slot, also when the weather would have left it out.
func TestEveryOutfitHasTheIncludedItem(t *testing.T) {
	at := func(temperature float64) *Weather {
		wet := 0.0
		return &Weather{Temperature: &temperature, FeelsLike: &temperature, PrecipitationProbability: &wet}
	}
	for _, item := range closet() {
		for name, weather := range map[string]*Weather{"no weather": nil, "hot": at(34), "cold": at(7), "very cold": at(-12)} {
			for seed := range 5 {
				s, n := float64(seed), 3.0
				got := Generate(Input{Wardrobe: closet(), Include: item.ID, Weather: weather, Seed: &s, TopN: &n})
				if len(got.Outfits) == 0 {
					t.Fatalf("%s, %s, seed %d: no outfits (%s)", item.ID, name, seed, got.Problem)
				}
				for _, c := range got.Outfits {
					if !hasItem(c, item.ID) {
						t.Errorf("%s, %s, seed %d: an outfit without it: %s", item.ID, name, seed, c.Key)
					}
				}
			}
		}
	}
}

func TestAnIncludedItemThatCannotBeCompletedSaysWhatIsMissing(t *testing.T) {
	without := func(categories ...string) []Item {
		return slices.DeleteFunc(closet(), func(i Item) bool { return slices.Contains(categories, i.Category) })
	}
	for _, c := range []struct {
		name     string
		wardrobe []Item
		include  string
		want     Problem
	}{
		{"no shoes", without("shoes"), "t1", NoFootwear},
		{"a top with no bottom, though there is a dress", without("pants"), "t1", NoMainPieces},
		{"a coat with only sandals", slices.DeleteFunc(closet(), func(i Item) bool { return i.ID == "s1" || i.ID == "s2" }), "o2", NothingSuitable},
		{"not in the wardrobe", closet(), "other", NothingSuitable},
	} {
		if got := Generate(Input{Wardrobe: c.wardrobe, Include: c.include}); len(got.Outfits) != 0 || got.Problem != c.want {
			t.Errorf("%s: %d outfits, %q; want none and %q", c.name, len(got.Outfits), got.Problem, c.want)
		}
	}
}
