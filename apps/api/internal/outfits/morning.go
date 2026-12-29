package outfits

import (
	"context"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/engine"
	"lookly/internal/store"
	"lookly/internal/weather"
)

// Morning is the outfit of a day (midnight UTC, as Today) for the bot's
// morning message (docs/plan/TG-telegram-bot.md, "TG3 design"): the one the
// user planned for it, else the engine's first for the weather w (nil:
// unknown), which goes round the best ones day by day. No garments: none can
// be made. Only read: no AI is asked, no colour profile used, no generation
// counted or recorded, and no limit of the user's taken.
func (s *Service) Morning(ctx context.Context, userID string, day time.Time, w *weather.Current) ([]engine.Item, error) {
	var (
		planned []engine.Item
		data    read
	)
	err := pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.RepeatableRead, AccessMode: pgx.ReadOnly}, func(tx pgx.Tx) error {
		q := store.New(tx)
		rows, err := q.CalendarDaysOfUser(ctx, store.CalendarDaysOfUserParams{UserID: userID, First: day, Last: day})
		if err != nil {
			return fmt.Errorf("calendar: %w", err)
		}
		days, err := daysWithOutfits(ctx, q, userID, rows)
		if err != nil {
			return err
		}
		for _, d := range days {
			for _, g := range d.Outfit.Garments {
				planned = append(planned, engine.Item{ID: g.Link.WardrobeItemID, Category: g.Category, Subcategory: g.Subcategory, Colors: g.Colors})
			}
		}
		if len(planned) > 0 {
			return nil
		}
		data, err = s.load(ctx, q, userID, false)
		return err
	})
	if err != nil {
		return nil, fmt.Errorf("outfits: morning: %w", err)
	}
	if len(planned) > 0 {
		return planned, nil
	}
	one, seed := 1.0, float64(day.Unix()/(24*60*60))
	in := engine.Input{Wardrobe: data.wardrobe, Profile: &data.profile, Feedback: &data.feedback, TopN: &one, Seed: &seed}
	if w != nil {
		in.Weather = conditionsOf(*w)
	}
	result := engine.Generate(in)
	if len(result.Outfits) == 0 {
		return nil, nil
	}
	items := make([]engine.Item, 0, len(result.Outfits[0].Items))
	for _, piece := range result.Outfits[0].Items {
		items = append(items, piece.Item)
	}
	return items, nil
}
