package wardrobe

import (
	"encoding/json"
	"fmt"
	"strings"
	"testing"

	"lookly/internal/store"
)

// An item's correction log keeps its latest hundred entries, as they are
// stored, however often the item is changed.
func TestTheCorrectionLogKeepsTheLatestEntries(t *testing.T) {
	t.Parallel()
	entry := func(i int) string { return fmt.Sprintf(`{"field":"fit","from":null,"to":"n%d","at":"x"}`, i) }
	stored := func(n int) store.WardrobeItem {
		entries := make([]string, n)
		for i := range entries {
			entries[i] = entry(i)
		}
		return store.WardrobeItem{ID: "item-1", CorrectionLog: "[" + strings.Join(entries, ",") + "]"}
	}
	for _, c := range []struct{ had, first, want int }{{0, -1, 2}, {98, 0, 100}, {99, 1, 100}, {100, 2, 100}, {5000, 4902, 100}} {
		text, err := appendLog(stored(c.had), []Correction{{Field: "colors"}, {Field: "season"}})
		if err != nil {
			t.Fatal(err)
		}
		var log []json.RawMessage
		if err := json.Unmarshal([]byte(text), &log); err != nil {
			t.Fatal(err)
		}
		if len(log) != c.want {
			t.Errorf("%d entries and two more: %d kept, want %d", c.had, len(log), c.want)
			continue
		}
		if c.first >= 0 && string(log[0]) != entry(c.first) {
			t.Errorf("%d entries: the oldest kept is %s, want %s", c.had, log[0], entry(c.first))
		}
		if last := string(log[len(log)-2]) + string(log[len(log)-1]); !strings.Contains(last, `"colors"`) || !strings.Contains(last, `"season"`) {
			t.Errorf("%d entries: the newest are %s", c.had, last)
		}
	}
}
