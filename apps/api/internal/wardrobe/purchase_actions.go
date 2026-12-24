package wardrobe

import (
	"context"
	"errors"
	"fmt"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"

	"lookly/internal/platform"
	"lookly/internal/store"
)

// What the user does with a check after its analysis (BA2.3,
// docs/plan/BA2.md): correct the garment, analyse a failed check again, and
// "Sotib oldim", which makes a wardrobe item of it.

var (
	// ErrCheckAdded: the check was added to the wardrobe; it is not
	// corrected any more (the item is).
	ErrCheckAdded = errors.New("wardrobe: the purchase check was added to the wardrobe")
	// ErrCheckNotFailed: the check to analyse again is not failed.
	ErrCheckNotFailed = errors.New("wardrobe: the purchase check is not failed")
	// ErrAddedItemGone: the check was added, and the item it became was
	// deleted since; it is not added a second time.
	ErrAddedItemGone = errors.New("wardrobe: the item the purchase check became was deleted")
)

// CheckPatch is a correction of a check's garment: the item correction's
// rules for its category, subcategory, colours and pattern. The values are
// valid already (the HTTP edge's body rule).
type CheckPatch struct {
	Category             *string
	Subcategory, Pattern Field
	Colors               *[]string
}

// Correct applies a correction to a ready check of the user's that was not
// added: each attribute that differs is written and logged (the log becomes
// the item's on "Sotib oldim"), and the garment is marked corrected; a
// patch that changes nothing writes nothing. The result is worked out again
// on the read that follows; no AI is called. ErrNotFound, ErrNotReady,
// ErrCheckAdded, ErrSubcategoryMismatch.
func (c *Checks) Correct(ctx context.Context, userID, id string, p CheckPatch, locks AdviceLocks) (Check, error) {
	err := pgx.BeginTxFunc(ctx, c.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		row, err := q.LockPurchaseCheckOfUser(ctx, store.LockPurchaseCheckOfUserParams{ID: id, UserID: userID})
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		if err != nil {
			return err
		}
		switch {
		case row.State != CheckReady || row.Category == nil:
			return ErrNotReady
		case row.BoughtAt != nil:
			return ErrCheckAdded
		}
		// The item correction's rules, on the check seen as an item.
		current := store.WardrobeItem{
			ID: row.ID, Category: *row.Category, Subcategory: row.Subcategory, Colors: row.Colors, Pattern: row.Pattern,
			CorrectionLog: row.CorrectionLog,
		}
		patch := Patch{Category: p.Category, Subcategory: p.Subcategory, Pattern: p.Pattern, Colors: p.Colors}
		if subcategoryMismatch(current, patch) {
			return ErrSubcategoryMismatch
		}
		now, err := q.WardrobeNow(ctx)
		if err != nil {
			return err
		}
		made, change := corrections(current, patch, now.UTC().Format("2006-01-02T15:04:05.000Z"))
		if change.empty() {
			return nil
		}
		log, err := appendLog(current, made)
		if err != nil {
			return err
		}
		params := store.CorrectPurchaseCheckParams{
			ID: id, Category: &current.Category, Subcategory: current.Subcategory, Colors: current.Colors, Pattern: current.Pattern,
			CorrectionLog: log,
		}
		if change.category != nil {
			params.Category = change.category
		}
		if change.subcategory.Set {
			params.Subcategory = change.subcategory.Value
		}
		if change.colors != nil {
			params.Colors = *change.colors
		}
		if change.pattern.Set {
			params.Pattern = change.pattern.Value
		}
		_, err = q.CorrectPurchaseCheck(ctx, params)
		return err
	})
	switch {
	case errors.Is(err, ErrNotFound), errors.Is(err, ErrNotReady), errors.Is(err, ErrCheckAdded), errors.Is(err, ErrSubcategoryMismatch):
		return Check{}, err
	case err != nil:
		return Check{}, fmt.Errorf("wardrobe: correct the purchase check: %w", err)
	}
	return c.Get(ctx, userID, id, locks)
}

// Retry analyses a failed check of the user's again: as for a new check,
// the wardrobe must hold advisor.MinWardrobe analysed items and fewer than
// MaxChecksAnalysing checks may be analysing; then a new unit of the day's
// purchase checks is taken (none for the mock, which the analyzer refuses
// in production) and the analysis is queued, with the check analysing, in
// one transaction. The refusals: ErrNotFound, ErrCheckNotFailed,
// *WardrobeTooSmallError, ErrTooManyChecks, and *vision.Failure (the AI not
// available, the day's checks used up).
func (c *Checks) Retry(ctx context.Context, userID, id string) (Check, error) {
	q := store.New(c.pool)
	row, err := q.PurchaseCheckOfUser(ctx, store.PurchaseCheckOfUserParams{ID: id, UserID: userID})
	if errors.Is(err, pgx.ErrNoRows) {
		return Check{}, ErrNotFound
	}
	if err != nil {
		return Check{}, fmt.Errorf("wardrobe: read the purchase check: %w", err)
	}
	if row.State != CheckFailed {
		return Check{}, ErrCheckNotFailed
	}
	// Refused before a unit is taken; taken again under the lock.
	if err := checkAdmissible(ctx, q, userID); err != nil {
		return Check{}, err
	}
	admission, err := c.analyzer.AdmitAgain(ctx, userID)
	if err != nil {
		return Check{}, err
	}
	var chargedDay pgtype.Date
	if !admission.Mock {
		chargedDay = admission.Charge.Day()
	}
	var check Check
	written := false
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), createTimeout)
	defer cancel()
	err = c.inTx(ctx, c.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) (err error) {
		defer func() { written = err == nil }()
		q := store.New(tx)
		// The user, then the check: the order of the analysis's end, of a
		// deletion and of an account's deletion.
		if _, err := q.LockUser(ctx, userID); err != nil {
			return err
		}
		locked, err := q.LockPurchaseCheckOfUser(ctx, store.LockPurchaseCheckOfUserParams{ID: id, UserID: userID})
		if err != nil {
			return err
		}
		if locked.State != CheckFailed {
			return ErrCheckNotFailed // another retry came first
		}
		if err := checkAdmissible(ctx, q, userID); err != nil {
			return err
		}
		if err := q.RestartPurchaseCheck(ctx, store.RestartPurchaseCheckParams{ID: id, ChargedDay: chargedDay}); err != nil {
			return err
		}
		if err := c.queue.AnalysePurchaseCheckTx(ctx, tx, id); err != nil {
			return err
		}
		restarted, err := q.PurchaseCheckOfUser(ctx, store.PurchaseCheckOfUserParams{ID: id, UserID: userID})
		if err != nil {
			return err
		}
		check, err = checkOf(restarted)
		return err
	})
	switch {
	case err == nil:
		return check, nil
	case written:
		// The commit did not report success: if it landed, the check holds
		// the unit and its job gives it back if unused; if not, the unit is
		// lost to the user's day. Neither can be told here.
		c.log.Error("wardrobe: whether a retried purchase check holds its unit is not known", "userId", userID, "checkId", id, "err", err.Error())
		return Check{}, fmt.Errorf("wardrobe: retry the purchase check: %w", err)
	}
	c.analyzer.Release(ctx, admission, "purchase_check_retry_failed")
	var small *WardrobeTooSmallError
	switch {
	case errors.Is(err, pgx.ErrNoRows):
		return Check{}, ErrNotFound
	case errors.Is(err, ErrCheckNotFailed), errors.Is(err, ErrTooManyChecks), errors.As(err, &small):
		return Check{}, err
	}
	return Check{}, fmt.Errorf("wardrobe: retry the purchase check: %w", err)
}

// AddedItem is the outcome of "Sotib oldim".
type AddedItem struct {
	ItemID string
	// Again: the check had been added before; ItemID is the item it became
	// and nothing was written.
	Again bool
}

// AddToWardrobe ("Sotib oldim") makes a wardrobe item of a ready check of
// the user's: its pictures (the same files, which are the item's from then
// on), its attributes as analysed and corrected, its corrections as the
// item's log, and who analysed it and when. No analysis is made and no unit
// of any limit is taken. The wardrobe's limits hold as for an upload: the
// user is locked, so concurrent additions are counted one after the other.
// A check added before answers the item it became. The refusals:
// ErrNotFound, ErrNotReady, ErrAddedItemGone, ErrWardrobeFull,
// *TierLimitError.
func (c *Checks) AddToWardrobe(ctx context.Context, userID, id string) (AddedItem, error) {
	// The tier's limit is read before the transaction, as an upload reads
	// it (on the pool: inside, it would take a second connection while
	// holding the first).
	tier := tierLimit{}
	if c.tiers != nil {
		limit, ok, err := c.tiers.WardrobeLimit(ctx, userID)
		if err != nil {
			return AddedItem{}, fmt.Errorf("wardrobe: the tier's limit: %w", err)
		}
		tier = tierLimit{limit: limit, ok: ok}
	}
	var added AddedItem
	err := pgx.BeginTxFunc(ctx, c.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		if _, err := q.LockUser(ctx, userID); err != nil {
			if errors.Is(err, pgx.ErrNoRows) {
				return ErrNotFound
			}
			return err
		}
		row, err := q.LockPurchaseCheckOfUser(ctx, store.LockPurchaseCheckOfUserParams{ID: id, UserID: userID})
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrNotFound
		}
		if err != nil {
			return err
		}
		if row.BoughtAt != nil {
			if row.AddedItemId == nil {
				return ErrAddedItemGone
			}
			added = AddedItem{ItemID: *row.AddedItemId, Again: true}
			return nil
		}
		if row.State != CheckReady {
			return ErrNotReady
		}
		count, err := q.CountWardrobeOfUser(ctx, userID)
		if err != nil {
			return err
		}
		if count >= MaxItems {
			return ErrWardrobeFull
		}
		if err := tier.refuse(count); err != nil {
			return err
		}
		itemID := platform.NewID()
		if _, err := q.InsertBoughtWardrobeItem(ctx, store.InsertBoughtWardrobeItemParams{ItemID: itemID, CheckID: id}); err != nil {
			return err
		}
		if err := q.InsertWardrobeImage(ctx, store.InsertWardrobeImageParams{
			ID: platform.NewID(), ItemID: itemID, StorageKey: row.StorageKey, DisplayKey: &row.DisplayKey, ThumbnailKey: &row.ThumbnailKey,
			Width: &row.Width, Height: &row.Height, MimeType: &row.MimeType, Bytes: &row.Bytes, Sha256: &row.Sha256,
		}); err != nil {
			return err
		}
		if err := q.MarkPurchaseCheckBought(ctx, store.MarkPurchaseCheckBoughtParams{ID: id, ItemID: &itemID}); err != nil {
			return err
		}
		added = AddedItem{ItemID: itemID}
		return nil
	})
	var tierErr *TierLimitError
	switch {
	case err == nil:
		return added, nil
	case errors.Is(err, ErrNotFound), errors.Is(err, ErrNotReady), errors.Is(err, ErrAddedItemGone), errors.Is(err, ErrWardrobeFull),
		errors.As(err, &tierErr):
		return AddedItem{}, err
	}
	return AddedItem{}, fmt.Errorf("wardrobe: add the purchase check to the wardrobe: %w", err)
}
