package wardrobe

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"

	"github.com/jackc/pgx/v5"

	"lookly/internal/advisor"
	"lookly/internal/engine"
	"lookly/internal/store"
)

// AdviceLocks are the Premium-only parts the user is refused (B11): the
// colour profile (no colour fit is judged) and the wardrobe's insights (no
// balance is shown).
type AdviceLocks struct {
	ColorProfile, Balance bool
	// ColorProfileUsed says that a saved colour profile may be read: false,
	// as in the zero value, while the feature is off.
	ColorProfileUsed bool
}

// Advice is a check's result against the wardrobe, with the primary image
// of each item it names (by item id; an item without one is missing).
type Advice struct {
	advisor.Result
	Images map[string]*Image
}

// adviceRows bounds what is read of a wardrobe: above what one may hold.
const adviceRows = 2 * MaxItems

// withAdvice works out the result of each ready check against the user's
// wardrobe as it is now, read once. full: the result with the images of
// the items it names (a check read alone); else only the level (a list).
func withAdvice(ctx context.Context, q *store.Queries, userID string, checks []*Check, locks AdviceLocks, full bool) error {
	var ready []*Check
	for _, c := range checks {
		if c.Garment != nil {
			ready = append(ready, c)
		}
	}
	if len(ready) == 0 {
		return nil
	}
	in, err := adviceInput(ctx, q, userID, locks)
	if err != nil {
		return fmt.Errorf("wardrobe: read what a purchase check is judged against: %w", err)
	}
	for _, c := range ready {
		in.Garment = GarmentItem(*c.Garment)
		result := advisor.Check(in)
		c.Level = result.Level
		if !full {
			continue
		}
		images, err := adviceImages(ctx, q, userID, result)
		if err != nil {
			return err
		}
		c.Advice = &Advice{Result: result, Images: images}
	}
	return nil
}

// adviceInput reads the user's analysed items, preferences, profile and
// colour profile as the outfits read them (uploads not analysed yet are
// not items). The colour profile is not read while it is off or locked.
func adviceInput(ctx context.Context, q *store.Queries, userID string, locks AdviceLocks) (advisor.Input, error) {
	in := advisor.Input{ColorProfileLocked: locks.ColorProfile, BalanceLocked: locks.Balance}
	now, err := q.WardrobeNow(ctx)
	if err != nil {
		return advisor.Input{}, err
	}
	in.Now = now
	rows, err := q.WardrobeForOutfits(ctx, store.WardrobeForOutfitsParams{UserID: userID, RowLimit: adviceRows})
	if err != nil {
		return advisor.Input{}, fmt.Errorf("wardrobe: %w", err)
	}
	in.Wardrobe = make([]engine.Item, 0, len(rows))
	for _, r := range rows {
		colors, err := textList(r.Colors, "colors", r.ID)
		if err != nil {
			return advisor.Input{}, err
		}
		season, err := textList(r.Season, "season", r.ID)
		if err != nil {
			return advisor.Input{}, err
		}
		in.Wardrobe = append(in.Wardrobe, engine.Item{
			ID: r.ID, Category: r.Category, Subcategory: r.Subcategory, Colors: colors, Pattern: r.Pattern,
			Material: r.Material, SleeveLength: r.SleeveLength, Fit: r.Fit, Style: r.Style, Season: season,
			Gender: r.Gender, Formality: r.Formality,
		})
	}
	profile := engine.Profile{PreferredStyles: []string{}, DislikedStyles: []string{}, FavoriteColors: []string{}, DislikedColors: []string{}}
	switch p, err := q.UserProfileByUser(ctx, userID); {
	case err == nil:
		profile.Gender, profile.PreferredFit = p.Gender, p.PreferredFit
	case !errors.Is(err, pgx.ErrNoRows):
		return advisor.Input{}, fmt.Errorf("profile: %w", err)
	}
	switch p, err := q.UserPreferencesByUser(ctx, userID); {
	case err == nil:
		for _, list := range []struct {
			raw, name string
			into      *[]string
		}{
			{p.PreferredStyles, "preferredStyles", &profile.PreferredStyles}, {p.DislikedStyles, "dislikedStyles", &profile.DislikedStyles},
			{p.FavoriteColors, "favoriteColors", &profile.FavoriteColors}, {p.DislikedColors, "dislikedColors", &profile.DislikedColors},
		} {
			if *list.into, err = textList(list.raw, list.name, p.ID); err != nil {
				return advisor.Input{}, err
			}
		}
	case !errors.Is(err, pgx.ErrNoRows):
		return advisor.Input{}, fmt.Errorf("preferences: %w", err)
	}
	in.Profile = &profile
	if !locks.ColorProfileUsed || locks.ColorProfile {
		return in, nil
	}
	switch cp, err := q.ColorProfileOfUser(ctx, userID); {
	case err == nil:
		colors := &engine.ColorProfile{
			Season: cp.Season, SecondarySeason: cp.SecondarySeason, Undertone: cp.Undertone,
			Confidence: cp.Confidence, UndertoneConfidence: cp.UndertoneConfidence, SecondaryConfidence: cp.SecondaryConfidence,
		}
		for _, list := range []struct {
			raw, name string
			into      *[]string
		}{
			{cp.RecommendedColors, "recommendedColors", &colors.RecommendedColors}, {cp.NeutralColors, "neutralColors", &colors.NeutralColors},
			{cp.CautionColors, "cautionColors", &colors.CautionColors},
		} {
			if *list.into, err = textList(list.raw, list.name, cp.ID); err != nil {
				return advisor.Input{}, err
			}
		}
		in.ColorProfile = colors
	case !errors.Is(err, pgx.ErrNoRows):
		return advisor.Input{}, fmt.Errorf("colour profile: %w", err)
	}
	return in, nil
}

// textList reads a stored JSON list of texts; anything else is an error
// (only this server writes them, from validated values).
func textList(raw, column, rowID string) ([]string, error) {
	var values []string
	if err := json.Unmarshal([]byte(raw), &values); err != nil || values == nil {
		return nil, fmt.Errorf("wardrobe: the stored %s of %s is not a list of texts", column, rowID)
	}
	return values, nil
}

// GarmentItem is a check's garment as the engine reads it.
func GarmentItem(g Item) engine.Item {
	return engine.Item{
		ID: g.ID, Category: g.Category, Subcategory: g.Subcategory, Colors: g.Colors, Pattern: g.Pattern,
		Material: g.Material, SleeveLength: g.SleeveLength, Fit: g.Fit, Style: g.Style, Season: g.Season,
		Gender: g.Gender, Formality: g.Formality,
	}
}

// adviceImages are the primary images of the items the result names.
func adviceImages(ctx context.Context, q *store.Queries, userID string, r advisor.Result) (map[string]*Image, error) {
	var ids []string
	seen := map[string]bool{}
	add := func(id string) {
		if id != engine.GarmentID && !seen[id] {
			seen[id] = true
			ids = append(ids, id)
		}
	}
	for _, outfit := range r.Best {
		for _, piece := range outfit.Items {
			add(piece.Item.ID)
		}
	}
	for _, s := range r.Similar {
		add(s.ItemID)
	}
	out := map[string]*Image{}
	if len(ids) == 0 {
		return out, nil
	}
	images, err := ImagesOf(ctx, q, userID, ids)
	if err != nil {
		return nil, err
	}
	for id, found := range images {
		if at := Primary(found); at >= 0 {
			out[id] = &found[at]
		}
	}
	return out, nil
}
