package stylist

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"slices"

	"github.com/jackc/pgx/v5"

	"lookly/internal/engine"
	"lookly/internal/outfits"
	"lookly/internal/platform"
	"lookly/internal/store"
	"lookly/internal/wardrobe"
)

// The wardrobe items a stylist answer names, shown under it and saved as an
// outfit (docs/plan/G2.md). The answer's stored metadata holds the ids of
// the items it used (referencedItemIds, in first-use order) and, once it is
// saved, the outfit made of them (savedOutfitId).

// ErrAnswerNotFound: the message is not one of the user's stylist answers.
var ErrAnswerNotFound = errors.New("stylist: no such answer")

// NotAnOutfitError: an answer's items (those still in the wardrobe) are not
// one outfit, for the reason Problem.
type NotAnOutfitError struct{ Problem engine.CompositionError }

func (e *NotAnOutfitError) Error() string {
	return "stylist: the answer's items are no outfit: " + string(e.Problem)
}

// ShownItem is a wardrobe item an answer names, as it is shown.
type ShownItem struct {
	ID, Category string
	Subcategory  *string
	Colors       []string
	// Images are the item's images in the order they were added.
	Images []wardrobe.Image
}

// Shown is what an answer shows of the wardrobe: its items and whether
// they can be saved as an outfit. The zero value shows nothing.
type Shown struct {
	Items []ShownItem
	// CanSave: the items make one outfit and no saved outfit was made of
	// this answer.
	CanSave bool
	// SavedOutfitID is the outfit saved from this answer while it exists
	// and is saved.
	SavedOutfitID *string
}

// answerRefs is what an answer's metadata says of its items.
type answerRefs struct {
	items []string
	saved string
}

// refsOf reads an answer's metadata; what it does not say (an old answer, an
// unreadable row) names nothing.
func refsOf(raw string) answerRefs {
	var meta struct {
		ReferencedItemIDs []string `json:"referencedItemIds"`
		SavedOutfitID     *string  `json:"savedOutfitId"`
	}
	if json.Unmarshal([]byte(raw), &meta) != nil {
		return answerRefs{}
	}
	refs := answerRefs{}
	for _, id := range meta.ReferencedItemIDs {
		if id != "" && !slices.Contains(refs.items, id) {
			refs.items = append(refs.items, id)
		}
	}
	if meta.SavedOutfitID != nil {
		refs.saved = *meta.SavedOutfitID
	}
	return refs
}

// shownFor is the answers' items still in the user's wardrobe, in each
// answer's order, with their images, and whether each answer can be saved.
func (s *Service) shownFor(ctx context.Context, q *store.Queries, userID string, answers []answerRefs) ([]Shown, error) {
	out := make([]Shown, len(answers))
	var ids, saved []string
	for _, a := range answers {
		for _, id := range a.items {
			if !slices.Contains(ids, id) {
				ids = append(ids, id)
			}
		}
		if a.saved != "" && !slices.Contains(saved, a.saved) {
			saved = append(saved, a.saved)
		}
	}
	if len(ids) == 0 {
		for i := range out {
			out[i].Items = []ShownItem{}
		}
		return out, nil
	}
	rows, err := q.AnswerItems(ctx, store.AnswerItemsParams{UserID: userID, Ids: ids})
	if err != nil {
		return nil, fmt.Errorf("the answers' items: %w", err)
	}
	found := make(map[string]ShownItem, len(rows))
	var foundIDs []string
	for _, r := range rows {
		found[r.ID] = ShownItem{ID: r.ID, Category: r.Category, Subcategory: r.Subcategory, Colors: s.list(ctx, r.Colors, "item", r.ID, "column", "colors"), Images: []wardrobe.Image{}}
		foundIDs = append(foundIDs, r.ID)
	}
	if len(foundIDs) > 0 {
		images, err := wardrobe.ImagesOf(ctx, q, userID, foundIDs)
		if err != nil {
			return nil, err
		}
		for id, imgs := range images {
			item := found[id]
			item.Images = imgs
			found[id] = item
		}
	}
	stillSaved := map[string]bool{}
	if len(saved) > 0 {
		kept, err := q.SavedOutfitsAmong(ctx, store.SavedOutfitsAmongParams{UserID: userID, Ids: saved})
		if err != nil {
			return nil, fmt.Errorf("the answers' outfits: %w", err)
		}
		for _, id := range kept {
			stillSaved[id] = true
		}
	}
	for i, a := range answers {
		out[i].Items = []ShownItem{}
		for _, id := range a.items {
			if item, ok := found[id]; ok {
				out[i].Items = append(out[i].Items, item)
			}
		}
		if a.saved != "" && stillSaved[a.saved] {
			id := a.saved
			out[i].SavedOutfitID = &id
			continue
		}
		shown := make([]engine.CompositionItem, len(out[i].Items))
		for j, item := range out[i].Items {
			shown[j] = engine.CompositionItem{ID: item.ID, Category: item.Category}
		}
		out[i].CanSave = len(shown) > 0 && engine.ValidateComposition(shown) == ""
	}
	return out, nil
}

// explanationMax is a saved outfit's longest explanation (UTF-16 units, as
// the outfit request's rule counts them).
const explanationMax = 2000

// cut is text at most max UTF-16 units long, whole characters only.
func cut(text string, max int) string {
	if platform.UTF16Length(text) <= max {
		return text
	}
	n := 0
	for i, r := range text {
		w := 1
		if r > 0xFFFF {
			w = 2
		}
		if n+w > max {
			return text[:i]
		}
		n += w
	}
	return text
}

// SaveOutfit saves the items of one of the user's answers as an outfit:
// each with the role of its kind, the answer's text as the explanation.
// created is false when the answer was saved before and that outfit still
// exists (an outfit no longer saved is saved again, while its items are
// still one outfit). The refusals: ErrAnswerNotFound and *NotAnOutfitError.
func (s *Service) SaveOutfit(ctx context.Context, userID, messageID string) (saved outfits.Saved, created bool, err error) {
	err = pgx.BeginTxFunc(ctx, s.c.Pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		// The answer stays locked until the outfit is stored and named in it:
		// a second save waits and then finds it.
		answer, err := q.LockAnswerOfUser(ctx, store.LockAnswerOfUserParams{UserID: userID, ID: messageID})
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrAnswerNotFound
		}
		if err != nil {
			return fmt.Errorf("the answer: %w", err)
		}
		refs := refsOf(answer.MetadataJson)
		if refs.saved != "" {
			saved, err = outfits.Resave(ctx, q, userID, refs.saved)
			if err == nil {
				return nil
			}
			if !errors.Is(err, outfits.ErrNotFound) {
				return err
			}
		}
		owned, err := q.LockItemsForOutfit(ctx, store.LockItemsForOutfitParams{Ids: refs.items, UserID: userID})
		if err != nil {
			return fmt.Errorf("the items: %w", err)
		}
		categories := make(map[string]string, len(owned))
		for _, item := range owned {
			categories[item.ID] = item.Category
		}
		// Deleted items are left out; SaveIn refuses what is left when it is
		// no outfit.
		var items []outfits.SaveItem
		for _, id := range refs.items {
			if category, ok := categories[id]; ok {
				role := roleOf(category)
				if role == "" {
					return &NotAnOutfitError{Problem: engine.UnknownCategory}
				}
				items = append(items, outfits.SaveItem{ItemID: id, Role: role})
			}
		}
		explanation := cut(answer.Content, explanationMax)
		saved, err = outfits.SaveIn(ctx, q, userID, outfits.SaveRequest{Items: items, Explanation: &explanation, IsSaved: true})
		if err != nil {
			return err
		}
		meta, err := withSavedOutfit(answer.MetadataJson, saved.ID)
		if err != nil {
			return err
		}
		created = true
		changed, err := q.SetMessageMetadata(ctx, store.SetMessageMetadataParams{ID: answer.ID, UserID: userID, MetadataJson: meta})
		if err == nil && changed != 1 {
			return fmt.Errorf("changed %d rows of the locked answer", changed)
		}
		return err
	})
	var notAnOutfit *outfits.CompositionError
	switch {
	case errors.Is(err, ErrAnswerNotFound):
		return outfits.Saved{}, false, err
	case errors.As(err, &notAnOutfit):
		return outfits.Saved{}, false, &NotAnOutfitError{Problem: notAnOutfit.Problem}
	case err != nil:
		return outfits.Saved{}, false, fmt.Errorf("stylist: save the answer %s as an outfit: %w", messageID, err)
	}
	return saved, created, nil
}

// roleOf is the role an item of the category takes in a saved outfit: its
// slot's first (older) name, as a generated outfit names it. An unknown
// category has none, and SaveOutfit refuses it.
func roleOf(category string) string {
	if roles := engine.RolesFor(engine.SlotOf(category)); len(roles) > 0 {
		return roles[0]
	}
	return ""
}

// withSavedOutfit is the answer's metadata naming the outfit saved from it,
// every other member kept as it was.
func withSavedOutfit(raw, outfitID string) (string, error) {
	members := map[string]json.RawMessage{}
	if err := json.Unmarshal([]byte(raw), &members); err != nil || members == nil {
		members = map[string]json.RawMessage{}
	}
	id, err := json.Marshal(outfitID)
	if err != nil {
		return "", err
	}
	members["savedOutfitId"] = id
	var b bytes.Buffer
	e := json.NewEncoder(&b)
	e.SetEscapeHTML(false)
	if err := e.Encode(members); err != nil {
		return "", fmt.Errorf("the answer's metadata: %w", err)
	}
	return string(bytes.TrimSuffix(b.Bytes(), []byte("\n"))), nil
}

// shownOf is what a stored answer shows, read on its own. The answer
// is stored and answered either way: a failure to read its items is logged
// and shows none.
func (s *Service) shownOf(ctx context.Context, userID, messageID, meta string) Shown {
	var shown []Shown
	err := pgx.BeginTxFunc(ctx, s.c.Pool, pgx.TxOptions{IsoLevel: pgx.RepeatableRead, AccessMode: pgx.ReadOnly}, func(tx pgx.Tx) (err error) {
		shown, err = s.shownFor(ctx, store.New(tx), userID, []answerRefs{refsOf(meta)})
		return err
	})
	if err != nil {
		s.c.Log.ErrorContext(ctx, "stylist: the items of a stored answer could not be read; it shows none", "message", messageID, "err", err.Error())
		return Shown{Items: []ShownItem{}}
	}
	return shown[0]
}
