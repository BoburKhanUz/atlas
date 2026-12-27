package wardrobe

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/idempotency"
	"lookly/internal/imaging"
	"lookly/internal/platform"
	"lookly/internal/ratelimit"
	"lookly/internal/storage"
	"lookly/internal/store"
	"lookly/internal/vision"
)

// The limits of one user (owner decision, 2026-11-26).
const (
	// MaxItems is how many items a wardrobe holds.
	MaxItems = 1000
	// DailyUploads is how many pictures a user uploads in a day of
	// Uzbekistan time.
	DailyUploads = 100
)

// UploadRoute names the upload in the idempotency keys, as the Next.js API
// names it.
const UploadRoute = "POST /api/v1/wardrobe/items"

// MaxAnalysingPerUser is how many of one user's uploads may be analysing
// at once: the analyses of every user share one queue, and one account
// must not keep the others' photos waiting behind its own.
const MaxAnalysingPerUser = 10

var (
	// ErrWardrobeFull: the user has MaxItems items.
	ErrWardrobeFull = errors.New("wardrobe: the wardrobe is full")
	// ErrTooManyAnalysing: MaxAnalysingPerUser of the user's uploads are
	// analysing; another waits until one of them ends.
	ErrTooManyAnalysing = errors.New("wardrobe: too many of the user's uploads are analysing")
	// ErrReplayGone: the request was completed earlier, and the upload it
	// created (or the item it became) has been deleted since.
	ErrReplayGone = errors.New("wardrobe: the upload this request created was deleted")
	// ErrNoUser: the account does not exist (any more).
	ErrNoUser = errors.New("wardrobe: no such user")
	// ErrOutcomeUnknown: the upload's row was written and its commit did
	// not report success; the upload was not found afterwards, or could not
	// be looked up. The stored files, the unit and the day's count were left.
	ErrOutcomeUnknown = errors.New("wardrobe: whether the upload was accepted is not known")
)

// DailyLimitError: the user has uploaded DailyUploads pictures today.
type DailyLimitError struct {
	// RetryAfter is the time to the next day in Uzbekistan.
	RetryAfter time.Duration
}

func (e *DailyLimitError) Error() string { return "wardrobe: today's uploads are used up" }

// Upload is one uploaded picture.
type Upload struct {
	UserID string
	// File is the picture as it was sent; FileName the name it was sent
	// under (part of the request's identity).
	File     []byte
	FileName string
	// HintName is the name the development mock reads a category from.
	HintName string
	// Fields are the other text fields of the form (part of the request's
	// identity).
	Fields map[string]string
	// IdempotencyKey is the request's key, or "" when it carries none.
	IdempotencyKey string
}

// Accepted is an accepted upload as its user sees it: a photo stored for
// the wardrobe whose analysis runs in the worker, or (State UploadDone,
// only in a replay) the item it became.
type Accepted struct {
	ID, State string
	// Reason says why a failed or rejected upload ended without an item.
	Reason *string
	// Image is its picture (for an upload, an image under the upload's id).
	Image                Image
	CreatedAt, UpdatedAt time.Time
}

// UploadDone is the state of a replayed upload whose analysis is done: it
// is the item with its id now.
const UploadDone = "done"

// Created is the outcome of an upload.
type Created struct {
	Upload Accepted
	// Replayed: the request had been completed before; this is its upload
	// as it is now, and nothing was created.
	Replayed bool
}

// Processor checks and converts a picture (*imaging.Processor).
type Processor interface {
	Process(ctx context.Context, data []byte) (imaging.Variants, error)
	// Keep waits for a place to hold Process's result in, until leave.
	Keep(ctx context.Context) (leave func(), err error)
}

// Analyzer admits an uploaded garment for its analysis in the worker
// (*vision.Analyzer).
type Analyzer interface {
	Admit(ctx context.Context, userID string, file []byte) (vision.Admission, error)
	AdmitAgain(ctx context.Context, userID string) (vision.Admission, error)
	Release(ctx context.Context, admission vision.Admission, reason string)
	// Replayed tells the monitoring a request was answered from an earlier one.
	Replayed(ctx context.Context)
}

// AnalysisQueue queues an accepted upload's analysis inside a transaction
// (*jobs.Queue): the job exists if and only if the transaction commits.
type AnalysisQueue interface {
	AnalyseUploadTx(ctx context.Context, tx pgx.Tx, uploadID string) error
}

// Uploads accepts uploaded pictures for the wardrobe.
type Uploads struct {
	pool      *pgxpool.Pool
	images    storage.Store
	processor Processor
	analyzer  Analyzer
	queue     AnalysisQueue
	limiter   *ratelimit.Limiter
	keys      *idempotency.Service
	log       *slog.Logger
	tiers     TierLimits
	// inTx runs the transaction that creates an upload's row.
	inTx func(ctx context.Context, pool *pgxpool.Pool, options pgx.TxOptions, fn func(pgx.Tx) error) error
}

// TierLimits is the wardrobe limit of a user's tier (B11,
// subscriptions.Service): ok is false when the user's tier has none (the
// wardrobe's own MaxItems still holds).
type TierLimits interface {
	WardrobeLimit(ctx context.Context, userID string) (limit int, ok bool, err error)
}

// TierLimitError: the wardrobe holds the free tier's Limit items (B11);
// what it holds stays, only adding is refused.
type TierLimitError struct{ Limit int }

func (e *TierLimitError) Error() string {
	return fmt.Sprintf("wardrobe: the free wardrobe holds %d items", e.Limit)
}

// tierLimit is the wardrobe limit of the user's tier, read before the
// upload's transaction (the tiers read on the pool: inside the transaction
// that would take a second connection while holding the first); ok is
// false when the tier has none.
type tierLimit struct {
	limit int
	ok    bool
}

func (u *Uploads) tierLimitOf(ctx context.Context, userID string) (tierLimit, error) {
	if u.tiers == nil {
		return tierLimit{}, nil
	}
	limit, ok, err := u.tiers.WardrobeLimit(ctx, userID)
	if err != nil {
		return tierLimit{}, fmt.Errorf("wardrobe: the tier's limit: %w", err)
	}
	return tierLimit{limit: limit, ok: ok}, nil
}

// refuse refuses an upload to a wardrobe of count items at the limit.
func (l tierLimit) refuse(count int64) error {
	if l.ok && count >= int64(l.limit) {
		return &TierLimitError{Limit: l.limit}
	}
	return nil
}

// UploadsConfig is what Uploads works with.
type UploadsConfig struct {
	Pool      *pgxpool.Pool
	Images    storage.Store
	Processor Processor
	Analyzer  Analyzer
	Queue     AnalysisQueue
	Limiter   *ratelimit.Limiter
	Keys      *idempotency.Service
	Log       *slog.Logger
	// Tiers is the wardrobe limit of each user's tier; nil: none.
	Tiers TierLimits
}

// NewUploads returns the upload use case.
func NewUploads(c UploadsConfig) *Uploads {
	return &Uploads{
		pool: c.Pool, images: c.Images, processor: c.Processor, analyzer: c.Analyzer, queue: c.Queue, limiter: c.Limiter, keys: c.Keys, log: c.Log,
		tiers: c.Tiers,
		inTx: func(ctx context.Context, pool *pgxpool.Pool, options pgx.TxOptions, fn func(pgx.Tx) error) error {
			return pgx.BeginTxFunc(ctx, pool, options, fn)
		},
	}
}

// uploadDay is the daily rule: the day is part of the subject, so each day
// has its own count, and a count is forgotten a day after its first upload.
var uploadDay = ratelimit.Rule{Name: "wardrobe:upload:day", Limit: DailyUploads, Window: 24 * time.Hour}

// DailyUploadHit is one upload of the user's on the day (of Uzbekistan
// time) that now falls on, as the rate limiter counts it.
func DailyUploadHit(userID string, now time.Time) ratelimit.Hit {
	return uploadDay.For(userID + " " + platform.TashkentWall(now).Format(time.DateOnly))
}

// Create checks and stores an uploaded picture and accepts it for its
// analysis in the worker, in this order: the claim on the idempotency key;
// the picture's header (format, dimensions); the wardrobe's size (items and
// uploads); the day's count; the processing; the admission (the blur check
// and the day's analysis unit, docs/plan/B12.md); the files; the upload's
// row and its analysis job, in one transaction. Nothing is left behind by a
// failure: no row, no job, no file, no unit, no claim on the key. The
// attempt is given back to the day too, with one exception: a picture whose
// header passed and whose pixels did not decode, or whose master came out
// too large, stays counted, because it took a processing slot (else a stream of such files would keep the slots
// busy at no cost).
//
// One failure is of another kind: the row was written and the commit did
// not report success (a timeout during the commit, a lost connection). The
// commit may have been done, or may still be done. The upload is looked up:
// if it is there (or is an item already), the upload succeeded; if not,
// nothing is taken back, the files, the unit and the count are kept for the
// sweep to judge (it asks the database before it removes a file), and the
// error says so (ErrOutcomeUnknown). The claim on the key is released if the
// database lets its row go within the cleanup's time (the commit was lost: a
// retry runs at once); a commit still on its way then keeps it, and
// completes it when it lands (if that commit is lost after all, the key
// stays "in progress" until it is taken for crashed, five minutes after it
// was claimed).
//
// The refusals: imaging.ErrUnsupported, imaging.ErrInvalid and
// imaging.ErrDimensions for the picture; *vision.Failure for the admission
// (an unprocessable picture, a blurred photo, the day's analyses used up);
// ErrWardrobeFull and *DailyLimitError for the limits;
// idempotency.ErrMismatch and *idempotency.InProgressError for the key;
// ErrReplayGone; ErrNoUser.
func (u *Uploads) Create(ctx context.Context, up Upload) (Created, error) {
	var claim *idempotency.Claim
	if up.IdempotencyKey != "" {
		c, replay, err := u.keys.Begin(ctx, idempotency.Request{
			UserID: up.UserID, Route: UploadRoute, Key: up.IdempotencyKey,
			Hash: idempotency.MultipartHash(up.File, up.FileName, up.Fields),
		})
		if err != nil {
			// The key's row names its user: an account deleted since the
			// gate let the request in cannot hold one.
			var pg *pgconn.PgError
			if errors.As(err, &pg) && pg.Code == foreignKeyViolation {
				return Created{}, ErrNoUser
			}
			return Created{}, err
		}
		if replay != nil {
			return u.replay(ctx, up.UserID, replay)
		}
		claim = c
	}

	created, undo, err := u.create(ctx, up, claim)
	if err != nil {
		if panicked := (*imaging.DecoderPanic)(nil); errors.As(err, &panicked) {
			// The picture is refused as unreadable; that a decoder fell
			// over it is ours to know.
			u.log.Error("wardrobe: a decoder panicked on an uploaded picture", "userId", up.UserID, "panic", panicked.Value, "stack", string(panicked.Stack))
		}
		// What the attempt took is given back whatever became of the
		// request (the client may have left).
		cleanup, cancel := context.WithTimeout(context.WithoutCancel(ctx), removeTimeout)
		defer cancel()
		undo(cleanup, err)
		// The claim is released whatever the failure. After an unknown
		// outcome: a lost commit has let the key's row go, and the key is
		// freed for the retry; a commit that landed has completed the key,
		// which the release leaves alone; a commit still on its way holds
		// the row, and the release gives up when the cleanup's time is up.
		if claim != nil {
			if releaseErr := u.keys.Release(cleanup, *claim); releaseErr != nil {
				u.log.Warn("wardrobe: an idempotency key of a failed upload not released; a commit still on its way completes it, else it is taken for crashed five minutes after its claim",
					"userId", up.UserID, "err", releaseErr.Error())
			}
		}
		return Created{}, err
	}
	return created, nil
}

// replay answers a request completed earlier with its upload as it is now:
// the upload, or the item it became.
func (u *Uploads) replay(ctx context.Context, userID string, r *idempotency.Replay) (Created, error) {
	if r.ResourceID == nil {
		return Created{}, ErrReplayGone
	}
	found, err := u.accepted(ctx, userID, *r.ResourceID)
	if err != nil {
		return Created{}, fmt.Errorf("wardrobe: read the replayed upload: %w", err)
	}
	if found == nil {
		return Created{}, ErrReplayGone
	}
	u.analyzer.Replayed(ctx)
	return Created{Upload: *found, Replayed: true}, nil
}

// foreignKeyViolation is PostgreSQL's error code for a row that names a row
// which is not there.
const foreignKeyViolation = "23503"

// createTimeout bounds the transaction that creates an upload's row. It
// runs to its end whatever becomes of the request: once the files are
// stored, a request that ends while the commit is on its way must not leave
// the caller guessing whether the upload exists.
const createTimeout = 10 * time.Second

// maxHintName is how many characters of the file's name the upload keeps
// for the development mock (the column's limit).
const maxHintName = 255

// create does the work of an upload that holds its claim. On failure, undo
// gives back what was taken so far (the day's count, the analysis unit, the
// stored files), given the failure.
func (u *Uploads) create(ctx context.Context, up Upload, claim *idempotency.Claim) (created Created, undo func(ctx context.Context, cause error), err error) {
	var undos []func(context.Context, error)
	undo = func(ctx context.Context, cause error) {
		if errors.Is(cause, ErrOutcomeUnknown) {
			return // the upload may exist: its files, its unit and its count stay
		}
		for i := len(undos) - 1; i >= 0; i-- {
			undos[i](ctx, cause)
		}
	}
	q := store.New(u.pool)

	// What the picture's header says is judged first: a file that is no
	// picture we take is refused whatever the limits say, without being
	// counted and without waiting for a processing slot.
	if err := imaging.Inspect(up.File); err != nil {
		return Created{}, undo, err
	}

	// A full wardrobe is refused before any work; the count that decides
	// is taken again under the user's lock, with the upload's creation.
	count, err := q.CountWardrobeOfUser(ctx, up.UserID)
	if err != nil {
		return Created{}, undo, fmt.Errorf("wardrobe: count items: %w", err)
	}
	if count >= MaxItems {
		return Created{}, undo, ErrWardrobeFull
	}
	tier, err := u.tierLimitOf(ctx, up.UserID)
	if err != nil {
		return Created{}, undo, err
	}
	if err := tier.refuse(count); err != nil {
		return Created{}, undo, err
	}
	// So are too many analyses at once; taken again under the lock too.
	if err := tooManyAnalysing(ctx, q, up.UserID); err != nil {
		return Created{}, undo, err
	}

	now, err := q.WardrobeNow(ctx)
	if err != nil {
		return Created{}, undo, fmt.Errorf("wardrobe: clock: %w", err)
	}
	today := DailyUploadHit(up.UserID, now)
	decision, err := u.limiter.Take(ctx, today)
	if err != nil {
		return Created{}, undo, fmt.Errorf("wardrobe: count the upload: %w", err)
	}
	if !decision.Allowed {
		local := platform.TashkentWall(now)
		midnight := local.Truncate(24 * time.Hour).Add(24 * time.Hour)
		return Created{}, undo, &DailyLimitError{RetryAfter: max(midnight.Sub(local), time.Second)}
	}
	undos = append(undos, func(ctx context.Context, cause error) {
		if errors.Is(cause, imaging.ErrInvalid) || errors.Is(cause, imaging.ErrMasterTooLarge) {
			return // it took a processing slot: counted
		}
		if err := u.limiter.Refund(ctx, today); err != nil {
			u.log.Warn("wardrobe: a failed upload stays counted against the day", "userId", up.UserID, "err", err.Error())
		}
	})

	// Held from here to the end: the picture's variants.
	leave, err := u.processor.Keep(ctx)
	if err != nil {
		return Created{}, undo, err
	}
	defer leave()
	variants, err := u.processor.Process(ctx, up.File)
	if err != nil {
		return Created{}, undo, err
	}
	picture, err := NewPicture(up.UserID, up.File, variants)
	if err != nil {
		return Created{}, undo, err
	}

	// What needs only the photo is judged in the request, so that its
	// refusals stay immediate; the AI's part runs in the worker.
	admission, err := u.analyzer.Admit(ctx, up.UserID, up.File)
	if err != nil {
		return Created{}, undo, err
	}
	undos = append(undos, func(ctx context.Context, _ error) { u.analyzer.Release(ctx, admission, "upload_failed") })

	undos = append(undos, func(ctx context.Context, _ error) {
		if err := picture.Remove(ctx, u.images); err != nil {
			u.log.Warn("wardrobe: files of a failed upload not removed; the sweep removes them", "userId", up.UserID, "err", err.Error())
		}
	})
	if err := picture.Put(ctx, u.images); err != nil {
		return Created{}, undo, err
	}

	var chargedDay pgtype.Date
	if !admission.Mock {
		chargedDay = admission.Charge.Day()
	}
	uploadID := platform.NewID()
	row := picture.UploadRow(uploadID, up.UserID, truncatedName(up.HintName, maxHintName), chargedDay)
	var accepted Accepted
	// written: every row was written; only the commit was left to do.
	written := false
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), createTimeout)
	defer cancel()
	err = u.inTx(ctx, u.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) (err error) {
		defer func() { written = err == nil }()
		q := store.New(tx)
		// The user's uploads go one at a time from here on, so the count
		// below is the wardrobe's, and not while the account is deleted.
		if _, err := q.LockUser(ctx, up.UserID); err != nil {
			if errors.Is(err, pgx.ErrNoRows) {
				return ErrNoUser
			}
			return err
		}
		count, err := q.CountWardrobeOfUser(ctx, up.UserID)
		if err != nil {
			return err
		}
		if count >= MaxItems {
			return ErrWardrobeFull
		}
		if err := tier.refuse(count); err != nil {
			return err
		}
		if err := tooManyAnalysing(ctx, q, up.UserID); err != nil {
			return err
		}
		if err := q.InsertWardrobeUpload(ctx, row); err != nil {
			return err
		}
		if err := u.queue.AnalyseUploadTx(ctx, tx, uploadID); err != nil {
			return err
		}
		if claim != nil {
			if err := idempotency.Complete(ctx, q, *claim, uploadID, http.StatusAccepted); err != nil {
				return err
			}
		}
		stored, err := q.WardrobeUploadOfUser(ctx, store.WardrobeUploadOfUserParams{ID: uploadID, UserID: up.UserID})
		if err != nil {
			return err
		}
		accepted = acceptedOf(stored)
		return nil
	})
	if err != nil {
		for _, refusal := range []error{ErrNoUser, ErrWardrobeFull, ErrTooManyAnalysing, idempotency.ErrClaimLost} {
			if errors.Is(err, refusal) {
				return Created{}, undo, err
			}
		}
		if tier := (*TierLimitError)(nil); errors.As(err, &tier) {
			return Created{}, undo, err
		}
		if !written {
			// A failure before the commit: rolled back for certain.
			return Created{}, undo, fmt.Errorf("wardrobe: create the upload: %w", err)
		}
		// The commit did not report success: it may have been done, or may
		// still be done (a database finishes a commit it has begun).
		found, lookErr := u.lookUp(ctx, up.UserID, uploadID)
		if found == nil { // not there (yet), or the look-up failed too
			lookup := "not found"
			if lookErr != nil {
				lookup = lookErr.Error()
			}
			u.log.Error("wardrobe: an upload may or may not exist; its files are left to the sweep",
				"userId", up.UserID, "uploadId", uploadID, "err", err.Error(), "lookup", lookup)
			return Created{}, undo, fmt.Errorf("%w: %w", ErrOutcomeUnknown, err)
		}
		u.log.Warn("wardrobe: an upload's transaction reported a failure after its commit", "userId", up.UserID, "uploadId", uploadID, "err", err.Error())
		accepted = *found
	}
	return Created{Upload: accepted}, undo, nil
}

// truncatedName is name cut to at most limit characters, as PostgreSQL
// text can hold it: valid UTF-8 (a stray byte becomes U+FFFD, as the form's
// text fields do) without U+0000. A file's own name (filename*) can carry
// either.
func truncatedName(name string, limit int) string {
	name = platform.StripNUL(strings.ToValidUTF8(name, "\uFFFD"))
	if utf8.RuneCountInString(name) <= limit {
		return name
	}
	return string([]rune(name)[:limit])
}

// acceptedOf is an upload's row as its user sees it.
func acceptedOf(row store.WardrobeUpload) Accepted {
	return Accepted{
		ID: row.ID, State: row.State, Reason: row.Reason, CreatedAt: row.CreatedAt, UpdatedAt: row.UpdatedAt,
		Image: Image{
			ID: row.ID, StorageKey: row.StorageKey, DisplayKey: &row.DisplayKey, ThumbnailKey: &row.ThumbnailKey,
			IsPrimary: true, Width: &row.Width, Height: &row.Height,
		},
	}
}

// accepted is the user's upload id as it is now: the upload, or the item it
// became (UploadDone); nil when neither is there.
func (u *Uploads) accepted(ctx context.Context, userID, id string) (*Accepted, error) {
	q := store.New(u.pool)
	row, err := q.WardrobeUploadOfUser(ctx, store.WardrobeUploadOfUserParams{ID: id, UserID: userID})
	if err == nil {
		found := acceptedOf(row)
		return &found, nil
	}
	if !errors.Is(err, pgx.ErrNoRows) {
		return nil, err
	}
	itemRow, err := q.WardrobeItemOfUser(ctx, store.WardrobeItemOfUserParams{ID: id, UserId: userID})
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	item, err := one(ctx, q, userID, itemRow)
	if err != nil {
		return nil, err
	}
	done := Accepted{ID: item.ID, State: UploadDone, CreatedAt: item.CreatedAt, UpdatedAt: item.UpdatedAt}
	for _, img := range item.Images {
		if img.IsPrimary || done.Image.ID == "" {
			done.Image = img
		}
	}
	return &done, nil
}

// lookUp looks an upload up after its commit failed: nil when it is not
// there (yet). It asks with time of its own; the transaction's may be used
// up.
func (u *Uploads) lookUp(ctx context.Context, userID, id string) (*Accepted, error) {
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), removeTimeout)
	defer cancel()
	return u.accepted(ctx, userID, id)
}

// analysedItem is the row of the item an analysis describes.
func analysedItem(itemID, userID string, analysis vision.Analysis) store.InsertWardrobeItemParams {
	detection := analysis.Detection
	order := vision.ConfidenceKeys
	if analysis.Provider == vision.MockProvider {
		order = vision.ConfidenceOrder
	}
	var raw *string
	if analysis.RawConfidences != nil {
		raw = ptr(confidencesText(analysis.RawConfidences, vision.ConfidenceKeys))
	}
	return store.InsertWardrobeItemParams{
		ID: itemID, UserID: userID,
		Category: detection.Category, Subcategory: detection.Subcategory, Colors: jsonText(detection.Colors),
		Pattern: detection.Pattern, Material: detection.Material, SleeveLength: detection.SleeveLength, Fit: detection.Fit,
		Style: detection.Style, Season: jsonText(detection.Season), Gender: detection.Gender, Formality: detection.Formality,
		Confidences:      confidencesText(detection.Confidence, order),
		AnalysisProvider: &analysis.Provider, AnalysisModel: &analysis.Model, AnalysisVersion: &analysis.Version,
		AnalysisRawConfidences: raw,
	}
}

// confidencesText is the confidences as the Next.js API stores them: a JSON
// object with the attributes in the given order (the mock's or the
// model's), each number as JavaScript writes it.
func confidencesText(confidence map[string]float64, order []string) string {
	var b strings.Builder
	b.WriteByte('{')
	written := 0
	for _, name := range order {
		value, ok := confidence[name]
		if !ok {
			continue
		}
		if written > 0 {
			b.WriteByte(',')
		}
		b.WriteString(jsonText(name) + ":" + platform.JSNumberText(value))
		written++
	}
	if written != len(confidence) {
		return jsonText(confidence) // attributes the order does not know: by name
	}
	b.WriteByte('}')
	return b.String()
}

func ptr[T any](v T) *T { return &v }

// tooManyAnalysing is ErrTooManyAnalysing when MaxAnalysingPerUser of the
// user's uploads are analysing.
func tooManyAnalysing(ctx context.Context, q *store.Queries, userID string) error {
	analysing, err := q.CountAnalysingWardrobeUploadsOfUser(ctx, userID)
	if err != nil {
		return fmt.Errorf("wardrobe: count the analysing uploads: %w", err)
	}
	if analysing >= MaxAnalysingPerUser {
		return ErrTooManyAnalysing
	}
	return nil
}
