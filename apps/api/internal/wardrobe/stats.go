package wardrobe

import (
	"context"
	"encoding/json"
	"fmt"
	"time"

	"lookly/internal/store"
	"lookly/internal/wardrobestats"
)

// statsRows bounds the items the statistics read, as the stylist and the
// outfit engine bound theirs: twice what a new wardrobe may hold (an
// account from before the limit may hold more; reaching the bound is
// logged).
const statsRows = 2 * MaxItems

// Stats is the user's wardrobe statistics at now (docs/plan/G1.md). A
// stored list that is not a list of texts counts as empty, as the outfit
// engine reads it, so one bad row cannot fail the page.
func (s *Service) Stats(ctx context.Context, userID string, now time.Time) (wardrobestats.Stats, error) {
	q := store.New(s.pool)
	rows, err := q.WardrobeForStats(ctx, store.WardrobeForStatsParams{UserID: userID, RowLimit: statsRows})
	if err != nil {
		return wardrobestats.Stats{}, fmt.Errorf("wardrobe statistics: items: %w", err)
	}
	if len(rows) == statsRows {
		s.log.WarnContext(ctx, "wardrobe statistics: the wardrobe reaches the read bound; items above it are left out", "user", userID, "bound", statsRows)
	}
	saved, err := q.CountSavedOutfitsOfUser(ctx, userID)
	if err != nil {
		return wardrobestats.Stats{}, fmt.Errorf("wardrobe statistics: saved outfits: %w", err)
	}
	items := make([]wardrobestats.Item, 0, len(rows))
	for _, r := range rows {
		items = append(items, wardrobestats.Item{
			Category: r.Category,
			Colors:   s.lenientList(ctx, r.Colors, r.ID, "colors"),
			Season:   s.lenientList(ctx, r.Season, r.ID, "season"),
		})
	}
	return wardrobestats.Compute(items, int(saved), now), nil
}

func (s *Service) lenientList(ctx context.Context, raw, itemID, column string) []string {
	var values []string
	if err := json.Unmarshal([]byte(raw), &values); err != nil || values == nil {
		s.log.WarnContext(ctx, "wardrobe statistics: a stored list is not a list of texts; it counts as empty", "item", itemID, "column", column)
		return []string{}
	}
	return values
}
