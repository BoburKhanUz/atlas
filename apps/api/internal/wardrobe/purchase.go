package wardrobe

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/advisor"
	"lookly/internal/idempotency"
	"lookly/internal/imaging"
	"lookly/internal/platform"
	"lookly/internal/ratelimit"
	"lookly/internal/storage"
	"lookly/internal/store"
)

// Purchase checks (the buying advisor, docs/plan/BA2.md): one photo of a
// garment the user thinks of buying, analysed by the garment analysis as an
// upload is, then judged against the wardrobe (package advisor). A check is
// never a wardrobe item: it is not counted, listed or used anywhere an item
// is until "Sotib oldim" makes one of it. It lives in this package because
// it is an upload's picture, analysis and correction under another table.

// PurchaseRoute names the check in the idempotency keys.
const PurchaseRoute = "POST /api/v1/purchase-checks"

// The checks' limits (docs/plan/BA2.md, owner decisions of 2026-12-24).
const (
	// MaxChecksAnalysing is how many of one user's checks may analyse at
	// once.
	MaxChecksAnalysing = 3
	// ChecksKept is how long a check that was not added is kept.
	ChecksKept = 7 * 24 * time.Hour
	// MaxChecksListed is how many checks, newest first, "Oxirgi
	// tekshiruvlar" holds.
	MaxChecksListed = 20
	// DailyCheckAttempts is how many photos a user may send for a check in
	// a day without a check coming of them: each such attempt was
	// processed (the quota's unit is taken after the processing), so they
	// are bounded as the uploads are. A check that is accepted gives its
	// attempt back: the day's checks are bounded by the quota.
	DailyCheckAttempts = 100
)

// The states of a check.
const (
	CheckAnalysing = "analysing"
	CheckReady     = "ready"
	CheckFailed    = "failed"
	CheckRejected  = "rejected"
)

var (
	// ErrTooManyChecks: MaxChecksAnalysing of the user's checks are
	// analysing.
	ErrTooManyChecks = errors.New("wardrobe: too many of the user's purchase checks are analysing")
	// ErrNotReady: the check is not ready (analysing, failed or rejected).
	ErrNotReady = errors.New("wardrobe: the purchase check is not ready")
)

// WardrobeTooSmallError: the wardrobe has fewer than Min analysed items, so
// a check would have nothing to be judged against.
type WardrobeTooSmallError struct{ Min int }

func (e *WardrobeTooSmallError) Error() string {
	return fmt.Sprintf("wardrobe: a purchase check needs at least %d items", e.Min)
}

// CheckUpload is one photo sent for a check.
type CheckUpload struct {
	UserID string
	// File, FileName, HintName, Fields and IdempotencyKey are an upload's.
	File               []byte
	FileName, HintName string
	Fields             map[string]string
	IdempotencyKey     string
}

// Check is a purchase check as its user sees it.
type Check struct {
	ID, State string
	// Reason says why a failed or rejected check ended.
	Reason *string
	// Image is its picture, under the check's id.
	Image Image
	// Garment is the analysed (and corrected) garment: nil until ready.
	// Its ID is the check's and it has no images.
	Garment *Item
	// AddedItemID is the item "Sotib oldim" made, while it exists.
	AddedItemID          *string
	CreatedAt, UpdatedAt time.Time
	// Advice is the result against the wardrobe as it is now, with the
	// primary images of the items it names (by item id); nil until ready,
	// and in a list.
	Advice *Advice
	// Level is the verdict's level in a list ("" until ready).
	Level string
}

// ExpiresAt is when the cleanup removes the check, added or not (an added
// check's files are the item's and stay).
func (c Check) ExpiresAt() time.Time { return c.CreatedAt.Add(ChecksKept) }

// CreatedCheck is the outcome of a check's photo.
type CreatedCheck struct {
	Check Check
	// Replayed: the request had been completed before; this is its check
	// as it is now, and nothing was created.
	Replayed bool
}

// CheckQueue queues a check's analysis inside a transaction (*jobs.Queue).
type CheckQueue interface {
	AnalysePurchaseCheckTx(ctx context.Context, tx pgx.Tx, checkID string) error
}

// Checks are the purchase checks.
type Checks struct {
	pool      *pgxpool.Pool
	images    storage.Store
	processor Processor
	analyzer  Analyzer
	queue     CheckQueue
	limiter   *ratelimit.Limiter
	keys      *idempotency.Service
	log       *slog.Logger
	tiers     TierLimits
	inTx      func(ctx context.Context, pool *pgxpool.Pool, options pgx.TxOptions, fn func(pgx.Tx) error) error
}

// ChecksConfig is what Checks work with. Analyzer must be the purchase
// check's: strict (never the mock in production) and charging the
// purchase_check quota (vision.AnalyzerConfig).
type ChecksConfig struct {
	Pool      *pgxpool.Pool
	Images    storage.Store
	Processor Processor
	Analyzer  Analyzer
	Queue     CheckQueue
	Limiter   *ratelimit.Limiter
	Keys      *idempotency.Service
	Log       *slog.Logger
	// Tiers is the wardrobe limit of each user's tier ("Sotib oldim"); nil:
	// none.
	Tiers TierLimits
}

// NewChecks returns the purchase checks.
func NewChecks(c ChecksConfig) *Checks {
	return &Checks{
		pool: c.Pool, images: c.Images, processor: c.Processor, analyzer: c.Analyzer, queue: c.Queue, limiter: c.Limiter, keys: c.Keys,
		log: c.Log, tiers: c.Tiers,
		inTx: func(ctx context.Context, pool *pgxpool.Pool, options pgx.TxOptions, fn func(pgx.Tx) error) error {
			return pgx.BeginTxFunc(ctx, pool, options, fn)
		},
	}
}

// checkAttemptDay is the daily rule of the photos processed without a check
// coming of them.
var checkAttemptDay = ratelimit.Rule{Name: "purchase:check:attempt:day", Limit: DailyCheckAttempts, Window: 24 * time.Hour}

// DailyCheckAttemptHit is one attempt of the user's on the day (of
// Uzbekistan time) that now falls on.
func DailyCheckAttemptHit(userID string, now time.Time) ratelimit.Hit {
	return checkAttemptDay.For(userID + " " + platform.TashkentWall(now).Format(time.DateOnly))
}

// Create checks and stores a check's photo and accepts it for its analysis
// in the worker, in this order: the claim on the idempotency key; the
// picture's header; the wardrobe's size (at least advisor.MinWardrobe
// analysed items) and the checks analysing (before anything is spent); the
// day's attempts; the processing; the admission (the route, which refuses
// the mock in production, the blur check and the day's purchase-check
// unit); the files; the check's row and its job, in one transaction.
// Nothing is left behind by a failure, as for an upload (Uploads.Create,
// whose rules for a commit that did not report success it follows).
//
// The refusals: imaging's for the picture; *vision.Failure for the
// admission (the AI not available, an unprocessable or blurred photo, the
// day's checks used up); *WardrobeTooSmallError; ErrTooManyChecks;
// *DailyLimitError; idempotency.ErrMismatch and
// *idempotency.InProgressError; ErrReplayGone; ErrNoUser.
func (c *Checks) Create(ctx context.Context, up CheckUpload) (CreatedCheck, error) {
	var claim *idempotency.Claim
	if up.IdempotencyKey != "" {
		cl, replay, err := c.keys.Begin(ctx, idempotency.Request{
			UserID: up.UserID, Route: PurchaseRoute, Key: up.IdempotencyKey,
			Hash: idempotency.MultipartHash(up.File, up.FileName, up.Fields),
		})
		if err != nil {
			var pg *pgconn.PgError
			if errors.As(err, &pg) && pg.Code == foreignKeyViolation {
				return CreatedCheck{}, ErrNoUser
			}
			return CreatedCheck{}, err
		}
		if replay != nil {
			return c.replay(ctx, up.UserID, replay)
		}
		claim = cl
	}
	created, undo, err := c.create(ctx, up, claim)
	if err != nil {
		if panicked := (*imaging.DecoderPanic)(nil); errors.As(err, &panicked) {
			c.log.Error("wardrobe: a decoder panicked on a purchase check's picture", "userId", up.UserID, "panic", panicked.Value, "stack", string(panicked.Stack))
		}
		cleanup, cancel := context.WithTimeout(context.WithoutCancel(ctx), removeTimeout)
		defer cancel()
		undo(cleanup, err)
		if claim != nil {
			if releaseErr := c.keys.Release(cleanup, *claim); releaseErr != nil {
				c.log.Warn("wardrobe: an idempotency key of a failed purchase check not released; a commit still on its way completes it, else it is taken for crashed five minutes after its claim",
					"userId", up.UserID, "err", releaseErr.Error())
			}
		}
		return CreatedCheck{}, err
	}
	return created, nil
}

// replay answers a request completed earlier with its check as it is now.
func (c *Checks) replay(ctx context.Context, userID string, r *idempotency.Replay) (CreatedCheck, error) {
	if r.ResourceID == nil {
		return CreatedCheck{}, ErrReplayGone
	}
	row, err := store.New(c.pool).PurchaseCheckOfUser(ctx, store.PurchaseCheckOfUserParams{ID: *r.ResourceID, UserID: userID})
	if errors.Is(err, pgx.ErrNoRows) {
		return CreatedCheck{}, ErrReplayGone
	}
	if err != nil {
		return CreatedCheck{}, fmt.Errorf("wardrobe: read the replayed purchase check: %w", err)
	}
	check, err := checkOf(row)
	if err != nil {
		return CreatedCheck{}, err
	}
	c.analyzer.Replayed(ctx)
	return CreatedCheck{Check: check, Replayed: true}, nil
}

// create does the work of a check that holds its claim; undo gives back
// what was taken so far.
func (c *Checks) create(ctx context.Context, up CheckUpload, claim *idempotency.Claim) (created CreatedCheck, undo func(ctx context.Context, cause error), err error) {
	var undos []func(context.Context, error)
	undo = func(ctx context.Context, cause error) {
		if errors.Is(cause, ErrOutcomeUnknown) {
			return // the check may exist: its files and its unit stay
		}
		for i := len(undos) - 1; i >= 0; i-- {
			undos[i](ctx, cause)
		}
	}
	q := store.New(c.pool)
	if err := imaging.Inspect(up.File); err != nil {
		return CreatedCheck{}, undo, err
	}
	// Before anything is spent: a wardrobe too small to judge against,
	// and too many checks at once. Both are taken again under the lock.
	if err := checkAdmissible(ctx, q, up.UserID); err != nil {
		return CreatedCheck{}, undo, err
	}

	now, err := q.WardrobeNow(ctx)
	if err != nil {
		return CreatedCheck{}, undo, fmt.Errorf("wardrobe: clock: %w", err)
	}
	today := DailyCheckAttemptHit(up.UserID, now)
	decision, err := c.limiter.Take(ctx, today)
	if err != nil {
		return CreatedCheck{}, undo, fmt.Errorf("wardrobe: count the attempt: %w", err)
	}
	if !decision.Allowed {
		local := platform.TashkentWall(now)
		midnight := local.Truncate(24 * time.Hour).Add(24 * time.Hour)
		return CreatedCheck{}, undo, &DailyLimitError{RetryAfter: max(midnight.Sub(local), time.Second)}
	}
	// What did not process the picture gives its attempt back.
	undos = append(undos, func(ctx context.Context, cause error) {
		if errors.Is(cause, imaging.ErrInvalid) || errors.Is(cause, imaging.ErrMasterTooLarge) {
			return // it took a processing slot: counted
		}
		c.refundAttempt(ctx, up.UserID, today)
	})

	// Held from here to the end: the picture's variants.
	leave, err := c.processor.Keep(ctx)
	if err != nil {
		return CreatedCheck{}, undo, err
	}
	defer leave()
	variants, err := c.processor.Process(ctx, up.File)
	if err != nil {
		return CreatedCheck{}, undo, err
	}
	picture, err := NewPicture(up.UserID, up.File, variants)
	if err != nil {
		return CreatedCheck{}, undo, err
	}
	admission, err := c.analyzer.Admit(ctx, up.UserID, up.File)
	if err != nil {
		return CreatedCheck{}, undo, err
	}
	undos = append(undos, func(ctx context.Context, _ error) { c.analyzer.Release(ctx, admission, "purchase_check_failed") })
	undos = append(undos, func(ctx context.Context, _ error) {
		if err := picture.Remove(ctx, c.images); err != nil {
			c.log.Warn("wardrobe: files of a failed purchase check not removed; the sweep removes them", "userId", up.UserID, "err", err.Error())
		}
	})
	if err := picture.Put(ctx, c.images); err != nil {
		return CreatedCheck{}, undo, err
	}

	var chargedDay pgtype.Date
	if !admission.Mock {
		chargedDay = admission.Charge.Day()
	}
	checkID := platform.NewID()
	uploadRow := picture.UploadRow(checkID, up.UserID, truncatedName(up.HintName, maxHintName), chargedDay)
	row := store.InsertPurchaseCheckParams(uploadRow)
	var check Check
	written := false
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), createTimeout)
	defer cancel()
	err = c.inTx(ctx, c.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) (err error) {
		defer func() { written = err == nil }()
		q := store.New(tx)
		if _, err := q.LockUser(ctx, up.UserID); err != nil {
			if errors.Is(err, pgx.ErrNoRows) {
				return ErrNoUser
			}
			return err
		}
		if err := checkAdmissible(ctx, q, up.UserID); err != nil {
			return err
		}
		if err := q.InsertPurchaseCheck(ctx, row); err != nil {
			return err
		}
		if err := c.queue.AnalysePurchaseCheckTx(ctx, tx, checkID); err != nil {
			return err
		}
		if claim != nil {
			if err := idempotency.Complete(ctx, q, *claim, checkID, http.StatusAccepted); err != nil {
				return err
			}
		}
		stored, err := q.PurchaseCheckOfUser(ctx, store.PurchaseCheckOfUserParams{ID: checkID, UserID: up.UserID})
		if err != nil {
			return err
		}
		check, err = checkOf(stored)
		return err
	})
	if err != nil {
		for _, refusal := range []error{ErrNoUser, ErrTooManyChecks, idempotency.ErrClaimLost} {
			if errors.Is(err, refusal) {
				return CreatedCheck{}, undo, err
			}
		}
		if small := (*WardrobeTooSmallError)(nil); errors.As(err, &small) {
			return CreatedCheck{}, undo, err
		}
		if !written {
			return CreatedCheck{}, undo, fmt.Errorf("wardrobe: create the purchase check: %w", err)
		}
		found, lookErr := c.lookUp(ctx, up.UserID, checkID)
		if found == nil {
			lookup := "not found"
			if lookErr != nil {
				lookup = lookErr.Error()
			}
			c.log.Error("wardrobe: a purchase check may or may not exist; its files are left to the sweep",
				"userId", up.UserID, "checkId", checkID, "err", err.Error(), "lookup", lookup)
			return CreatedCheck{}, undo, fmt.Errorf("%w: %w", ErrOutcomeUnknown, err)
		}
		c.log.Warn("wardrobe: a purchase check's transaction reported a failure after its commit", "userId", up.UserID, "checkId", checkID, "err", err.Error())
		check = *found
	}
	// Accepted: the day's checks are the quota's to bound.
	c.refundAttempt(context.WithoutCancel(ctx), up.UserID, today)
	return CreatedCheck{Check: check}, undo, nil
}

func (c *Checks) refundAttempt(ctx context.Context, userID string, hit ratelimit.Hit) {
	if err := c.limiter.Refund(ctx, hit); err != nil {
		c.log.Warn("wardrobe: a purchase check's attempt stays counted against the day", "userId", userID, "err", err.Error())
	}
}

// lookUp looks a check up after its commit failed: nil when it is not
// there (yet).
func (c *Checks) lookUp(ctx context.Context, userID, id string) (*Check, error) {
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), removeTimeout)
	defer cancel()
	row, err := store.New(c.pool).PurchaseCheckOfUser(ctx, store.PurchaseCheckOfUserParams{ID: id, UserID: userID})
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	check, err := checkOf(row)
	if err != nil {
		return nil, err
	}
	return &check, nil
}

// checkAdmissible refuses a check to a wardrobe of fewer than
// advisor.MinWardrobe items (uploads not analysed yet do not count) and
// while MaxChecksAnalysing of the user's checks are analysing.
func checkAdmissible(ctx context.Context, q *store.Queries, userID string) error {
	items, err := q.CountWardrobeItemsOfUser(ctx, userID)
	if err != nil {
		return fmt.Errorf("wardrobe: count items: %w", err)
	}
	if items < advisor.MinWardrobe {
		return &WardrobeTooSmallError{Min: advisor.MinWardrobe}
	}
	analysing, err := q.CountAnalysingPurchaseChecksOfUser(ctx, userID)
	if err != nil {
		return fmt.Errorf("wardrobe: count the analysing purchase checks: %w", err)
	}
	if analysing >= MaxChecksAnalysing {
		return ErrTooManyChecks
	}
	return nil
}

// Get is a check of the user's with its result against the wardrobe as it
// is now (when ready). ErrNotFound.
func (c *Checks) Get(ctx context.Context, userID, id string, locks AdviceLocks) (Check, error) {
	q := store.New(c.pool)
	row, err := q.PurchaseCheckOfUser(ctx, store.PurchaseCheckOfUserParams{ID: id, UserID: userID})
	if errors.Is(err, pgx.ErrNoRows) {
		return Check{}, ErrNotFound
	}
	if err != nil {
		return Check{}, fmt.Errorf("wardrobe: read the purchase check: %w", err)
	}
	check, err := checkOf(row)
	if err != nil {
		return Check{}, err
	}
	if err := withAdvice(ctx, q, userID, []*Check{&check}, locks, true); err != nil {
		return Check{}, err
	}
	return check, nil
}

// List is the user's checks of the last ChecksKept, newest first, at most
// MaxChecksListed, each ready one with its level now.
func (c *Checks) List(ctx context.Context, userID string, locks AdviceLocks) ([]Check, error) {
	q := store.New(c.pool)
	now, err := q.WardrobeNow(ctx)
	if err != nil {
		return nil, fmt.Errorf("wardrobe: clock: %w", err)
	}
	rows, err := q.ListPurchaseChecksOfUser(ctx, store.ListPurchaseChecksOfUserParams{
		UserID: userID, Since: now.Add(-ChecksKept).UTC(), RowLimit: MaxChecksListed,
	})
	if err != nil {
		return nil, fmt.Errorf("wardrobe: list purchase checks: %w", err)
	}
	checks := make([]Check, len(rows))
	refs := make([]*Check, len(rows))
	for i, row := range rows {
		if checks[i], err = checkOf(row); err != nil {
			return nil, err
		}
		refs[i] = &checks[i]
	}
	if err := withAdvice(ctx, q, userID, refs, locks, false); err != nil {
		return nil, err
	}
	return checks, nil
}

// DeleteCheck removes a check of the user's, then its files unless it was
// added (they are the item's). A check still analysing keeps its unit used
// (the AI may be looking at it); its job finds it gone and writes nothing.
// ErrNotFound.
func (c *Checks) Delete(ctx context.Context, userID, id string) error {
	var keys []string
	err := pgx.BeginTxFunc(ctx, c.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		// The user first, as the analysis's end and "Sotib oldim" take it.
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
		if row.BoughtAt == nil {
			keys = []string{row.StorageKey, row.DisplayKey, row.ThumbnailKey}
		}
		return q.DeletePurchaseCheck(ctx, id)
	})
	if errors.Is(err, ErrNotFound) {
		return err
	}
	if err != nil {
		return fmt.Errorf("wardrobe: delete the purchase check: %w", err)
	}
	if len(keys) > 0 {
		removeCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), removeTimeout)
		defer cancel()
		if err := c.images.Delete(removeCtx, keys...); err != nil {
			c.log.Warn("wardrobe: files of a deleted purchase check not removed; the sweep removes them", "checkId", id, "userId", userID, "err", err.Error())
		}
	}
	return nil
}

// CheckRemovalChunk is how many expired checks are removed together: their
// rows, then their files under a time limit of their own.
const CheckRemovalChunk = 50

// RemoveExpiredChecks removes up to limit checks older than ChecksKept that
// are not analysing, with the files of those that were not added, and says
// how many it removed. It works in chunks of CheckRemovalChunk, each
// chunk's files removed under their own time limit, so a backlog's files
// are not cut short by one limit for all; it stops early when ctx ends,
// leaving the rest (rows and files together) to the next run. A file that
// cannot be removed is logged and left to the sweep.
func (s *Service) RemoveExpiredChecks(ctx context.Context, limit int) (int, error) {
	q := store.New(s.pool)
	now, err := q.WardrobeNow(ctx)
	if err != nil {
		return 0, fmt.Errorf("wardrobe: clock: %w", err)
	}
	removed := 0
	for removed < limit && ctx.Err() == nil {
		chunk := min(CheckRemovalChunk, limit-removed)
		rows, err := q.DeleteExpiredPurchaseChecks(ctx, store.DeleteExpiredPurchaseChecksParams{
			Before: now.Add(-ChecksKept).UTC(), RowLimit: int32(chunk),
		})
		if err != nil {
			return removed, fmt.Errorf("wardrobe: remove expired purchase checks: %w", err)
		}
		s.removeCheckFiles(ctx, rows)
		removed += len(rows)
		if len(rows) < chunk {
			break
		}
	}
	return removed, nil
}

// removeCheckFiles removes the files of removed checks that were not added
// (an added check's files are the item's), under a time limit of its own.
func (s *Service) removeCheckFiles(ctx context.Context, rows []store.DeleteExpiredPurchaseChecksRow) {
	var keys []string
	for _, row := range rows {
		if row.BoughtAt == nil {
			keys = append(keys, row.StorageKey, row.DisplayKey, row.ThumbnailKey)
		}
	}
	if len(keys) == 0 {
		return
	}
	removeCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), removeTimeout)
	defer cancel()
	if err := s.images.Delete(removeCtx, keys...); err != nil {
		s.log.Warn("wardrobe: files of expired purchase checks not removed; the sweep removes them", "checks", len(rows), "err", err.Error())
	}
}

// checkOf reads a stored check: the garment only once it is ready, its
// lists, confidences and log being JSON text written by this server.
func checkOf(row store.PurchaseCheck) (Check, error) {
	check := Check{
		ID: row.ID, State: row.State, Reason: row.Reason, AddedItemID: row.AddedItemId,
		CreatedAt: row.CreatedAt, UpdatedAt: row.UpdatedAt,
		Image: Image{
			ID: row.ID, StorageKey: row.StorageKey, DisplayKey: &row.DisplayKey, ThumbnailKey: &row.ThumbnailKey,
			IsPrimary: true, Width: &row.Width, Height: &row.Height,
		},
	}
	if row.State != CheckReady {
		return check, nil
	}
	if row.Category == nil {
		return Check{}, fmt.Errorf("wardrobe: the ready purchase check %s has no category", row.ID)
	}
	garment := Item{
		ID: row.ID, UserID: row.UserId, Category: *row.Category,
		Subcategory: row.Subcategory, Pattern: row.Pattern, Material: row.Material, SleeveLength: row.SleeveLength,
		Fit: row.Fit, Style: row.Style, Gender: row.Gender, Formality: row.Formality,
		WasCorrected: row.WasCorrected, CreatedAt: row.CreatedAt, UpdatedAt: row.UpdatedAt, Images: []Image{},
	}
	for _, column := range []struct {
		name, text string
		into       any
		missing    func() bool
	}{
		{"colors", row.Colors, &garment.Colors, func() bool { return garment.Colors == nil }},
		{"season", row.Season, &garment.Season, func() bool { return garment.Season == nil }},
		{"confidences", row.Confidences, &garment.Confidences, func() bool { return garment.Confidences == nil }},
		{"correctionLog", row.CorrectionLog, &garment.CorrectionLog, func() bool { return garment.CorrectionLog == nil }},
	} {
		if err := json.Unmarshal([]byte(column.text), column.into); err != nil || column.missing() {
			return Check{}, fmt.Errorf("wardrobe: the stored %s of purchase check %s is not the JSON it should be", column.name, row.ID)
		}
	}
	check.Garment = &garment
	return check, nil
}
