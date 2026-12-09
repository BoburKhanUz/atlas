package stylist

import (
	"encoding/json"
	"reflect"
	"strings"
	"testing"
)

func TestAnAnswersMetadataNamesItsItemsOnceInOrder(t *testing.T) {
	t.Parallel()
	cases := []struct {
		name, raw string
		want      answerRefs
	}{
		{"items and an outfit", `{"provider":"openai","referencedItemIds":["b","a","b","","c"],"savedOutfitId":"o-1"}`,
			answerRefs{items: []string{"b", "a", "c"}, saved: "o-1"}},
		{"no outfit yet", `{"referencedItemIds":["a"]}`, answerRefs{items: []string{"a"}}},
		{"a null outfit", `{"referencedItemIds":["a"],"savedOutfitId":null}`, answerRefs{items: []string{"a"}}},
		{"an answer from before the lists", `{"provider":"openai","model":"m"}`, answerRefs{}},
		{"an empty object", `{}`, answerRefs{}},
		{"not JSON", `{"referencedItemIds":`, answerRefs{}},
		{"the ids are no list", `{"referencedItemIds":"a"}`, answerRefs{}},
		{"null", `null`, answerRefs{}},
	}
	for _, c := range cases {
		if got := refsOf(c.raw); !reflect.DeepEqual(got, c.want) {
			t.Errorf("%s: %+v, want %+v", c.name, got, c.want)
		}
	}
}

func TestAnExplanationIsCutAtWholeCharacters(t *testing.T) {
	t.Parallel()
	cases := []struct {
		text string
		max  int
		want string
	}{
		{"", 3, ""},
		{"abc", 3, "abc"},
		{"abcd", 3, "abc"},
		{"o‘zbek", 2, "o‘"}, // ‘ is one UTF-16 unit, three bytes
		{"a😀b", 2, "a"},     // the emoji takes two units: it does not fit in one
		{"a😀b", 3, "a😀"},
		{"😀😀", 3, "😀"},
	}
	for _, c := range cases {
		if got := cut(c.text, c.max); got != c.want {
			t.Errorf("cut(%q, %d) = %q, want %q", c.text, c.max, got, c.want)
		}
	}
	long := strings.Repeat("ab", explanationMax) // twice the limit
	if got := cut(long, explanationMax); len(got) != explanationMax {
		t.Errorf("a long answer is cut to %d units, want %d", len(got), explanationMax)
	}
}

func TestAnItemTakesItsKindsOlderRole(t *testing.T) {
	t.Parallel()
	for category, want := range map[string]string{
		"shirt": "top", "dress": "top", "outerwear": "top", "pants": "bottom", "shoes": "shoes",
		"bag": "accessory", "accessory": "accessory",
		"no-such-kind": "",
	} {
		if got := roleOf(category); got != want {
			t.Errorf("roleOf(%q) = %q, want %q", category, got, want)
		}
	}
}

func TestASavedOutfitIsAddedToTheMetadataKeepingTheRest(t *testing.T) {
	t.Parallel()
	cases := []struct{ name, raw, want string }{
		{"the rest is kept", `{"provider":"openai","referencedItemIds":["a","b"],"needsMoreInfo":false}`,
			`{"needsMoreInfo":false,"provider":"openai","referencedItemIds":["a","b"],"savedOutfitId":"o-2"}`},
		{"an older outfit is replaced", `{"savedOutfitId":"o-1"}`, `{"savedOutfitId":"o-2"}`},
		{"unreadable metadata", `not json`, `{"savedOutfitId":"o-2"}`},
		{"null", `null`, `{"savedOutfitId":"o-2"}`},
		{"text is not escaped", `{"note":"<a> & ‘b’"}`, `{"note":"<a> & ‘b’","savedOutfitId":"o-2"}`},
	}
	for _, c := range cases {
		got, err := withSavedOutfit(c.raw, "o-2")
		if err != nil {
			t.Fatalf("%s: %v", c.name, err)
		}
		if got != c.want {
			t.Errorf("%s:\n got %s\nwant %s", c.name, got, c.want)
		}
		if !json.Valid([]byte(got)) {
			t.Errorf("%s: not JSON: %s", c.name, got)
		}
	}
}
