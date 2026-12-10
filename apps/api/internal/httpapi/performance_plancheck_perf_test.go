//go:build integration && perf

package httpapi_test

import (
	"slices"
	"testing"
)

// The plan checker of TestPerformance on plans written by hand: what it
// lets through and what it flags, independently of what the planner
// happens to choose for today's queries.
func TestThePlanCheckerFlagsReadsOfEveryUsersRows(t *testing.T) {
	scan := func(typ, table, cond string) planNode {
		n := planNode{Type: typ, Relation: table}
		if typ == "Bitmap Heap Scan" {
			n.RecheckCond = cond
		} else {
			n.IndexCond = cond
		}
		return n
	}
	under := func(children ...planNode) planNode { return planNode{Type: "Nested Loop", Plans: children} }

	cases := []struct {
		name       string
		plan       planNode
		bad, small []string
	}{
		{name: "an index condition on the owner", plan: scan("Index Scan", "WardrobeItem", `("userId" = $1)`)},
		{name: "a qualified owner key", plan: scan("Index Scan", "Outfit", `(o."userId" = $1)`)},
		{name: "a bitmap read rechecked by owner", plan: scan("Bitmap Heap Scan", "OutfitDay", `(("userId" = $1) AND (date >= $2))`)},
		{name: "a parent's key in a join", plan: under(
			scan("Index Scan", "Outfit", `("userId" = $1)`),
			scan("Index Scan", "OutfitItem", `("outfitId" = o.id)`),
		)},
		{
			name: "a sequential scan of a big table",
			plan: scan("Seq Scan", "WardrobeItem", ""),
			bad:  []string{"WardrobeItem (Seq Scan"},
		},
		{
			name: "an index walked for its order",
			plan: scan("Index Scan", "WardrobeItem", ""),
			bad:  []string{"WardrobeItem (Index Scan"},
		},
		{
			name: "a condition on no key column",
			plan: scan("Index Scan", "WardrobeItem", `("createdAt" < $1)`),
			bad:  []string{"WardrobeItem (Index Scan"},
		},
		{
			name: "a key column only compared as a range",
			plan: scan("Index Scan", "WardrobeItem", `("userId" > $1)`),
			bad:  []string{"WardrobeItem (Index Scan"},
		},
		{
			name: "an OR with a branch that names no key",
			plan: scan("Bitmap Heap Scan", "WardrobeItem", `(("userId" = $1) OR ("createdAt" < $2))`),
			bad:  []string{"WardrobeItem (Bitmap Heap Scan"},
		},
		{
			name: "a key name inside a longer column name",
			plan: scan("Index Scan", "Outfit", `("otherid" = $1)`),
			bad:  []string{"Outfit (Index Scan"},
		},
		{
			name:  "a small table scanned is planned again",
			plan:  scan("Seq Scan", "SessionFamily", ""),
			small: []string{"SessionFamily"},
		},
		{
			name: "a small table's whole index walked",
			plan: scan("Index Only Scan", "SessionFamily", ""),
			bad:  []string{"SessionFamily (Index Only Scan without a condition"},
		},
		{name: "the settings table read whole by design", plan: under(scan("Seq Scan", "AppSetting", ""), scan("Index Scan", "AppSetting", ""))},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			bad, small := unbounded(c.plan)
			if !slices.Equal(bad, c.bad) || !slices.Equal(small, c.small) {
				t.Errorf("flagged %q and small %q, want %q and %q", bad, small, c.bad, c.small)
			}
		})
	}

	small := []string{"SessionFamily"}
	if got := unindexed(scan("Index Scan", "SessionFamily", `("userId" = $1)`), small); got != nil {
		t.Errorf("an index condition after scans were discouraged was flagged: %q", got)
	}
	for _, still := range []planNode{scan("Seq Scan", "SessionFamily", ""), scan("Index Only Scan", "SessionFamily", "")} {
		if got := unindexed(still, small); !slices.Equal(got, []string{"SessionFamily (no index serves it"}) {
			t.Errorf("%s with scans discouraged: flagged %q", still.Type, got)
		}
	}
}
