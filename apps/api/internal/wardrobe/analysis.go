package wardrobe

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/ai"
	"lookly/internal/platform"
	"lookly/internal/quota"
	"lookly/internal/storage"
	"lookly/internal/store"
	"lookly/internal/vision"
)

// The analysis of an accepted upload, in the worker (docs/plan/B12.md). An
// upload is analysed from its stored master; then, in one transaction, it
// becomes the item with the same id, or is rejected (no single garment), or,
// once the job's last attempt has failed, is left failed for the user to try
// again. The unit of the day's quota the upload holds is given back in that
// transaction when the analysis did not use it (quota.GiveBack: within a
// daily bound when the provider answered, but its answer cannot be used).

// The reasons an upload ends without an item ("WardrobeUpload".reason).
const (
	// ReasonAIUnavailable: the AI failed after the job's retries (state
	// failed: the user may try again).
	ReasonAIUnavailable = vision.AIUnavailable
	// ReasonImageRejected: the provider refused the photo, or its stored
	// picture could not be read (state rejected).
	ReasonImageRejected = vision.ImageRejected
)

// AbandonedAfter is how long after it was sent, or retried, an upload still
// analysing is taken for abandoned: longer than its job can last (six
// attempts of at most AnalysisTimeout each, a few minutes with the vision
// timeout's bounds, and about sixteen minutes of waits between them) plus
// a wait in a busy queue. Its job is gone: the worker stopped during the
// last attempt, or that attempt could not write the end.
const AbandonedAfter = 2 * time.Hour

// The states of an upload.
const (
	UploadAnalysing = "analysing"
	UploadFailed    = "failed"
	UploadRejected  = "rejected"
)

// StoredAnalyzer analyses an accepted upload's stored picture
// (*vision.Analyzer).
type StoredAnalyzer interface {
	AnalyzeStored(ctx context.Context, s vision.Stored) (vision.Analysis, error)
}

// AnalysesConfig is what the analyses work with.
type AnalysesConfig struct {
	Pool     *pgxpool.Pool
	Images   storage.Store
	Analyzer StoredAnalyzer
	// Events are told every unit given back (the monitoring's "ai.quota").
	Events quota.Recorder
	Log    *slog.Logger
}

// Analyses analyse accepted uploads.
type Analyses struct {
	c AnalysesConfig
}

// NewAnalyses returns the analyses.
func NewAnalyses(c AnalysesConfig) *Analyses { return &Analyses{c: c} }

// Analyse analyses the upload uploadID, if it is still analysing (an upload
// removed meanwhile, or its account, is no error: nothing is written).
// last says this is the job's last attempt: a failure worth trying again
// then ends the upload as failed instead of being returned. Any error
// returned is worth trying again.
func (a *Analyses) Analyse(ctx context.Context, uploadID string, last bool) error {
	up, err := store.New(a.c.Pool).WardrobeUploadToAnalyse(ctx, uploadID)
	if errors.Is(err, pgx.ErrNoRows) {
		a.c.Log.InfoContext(ctx, "wardrobe: an upload to analyse is gone or analysed", "uploadId", uploadID)
		return nil
	}
	if err != nil {
		return fmt.Errorf("wardrobe: read the upload: %w", err)
	}
	master, err := a.c.Images.Get(ctx, up.StorageKey)
	if errors.Is(err, storage.ErrNotFound) {
		// Nothing to analyse, now or later: the sweep never removes an
		// upload's files, so this is a fault to see in the log.
		a.c.Log.ErrorContext(ctx, "wardrobe: an upload's stored picture is missing", "uploadId", uploadID, "userId", up.UserId)
		return a.end(ctx, up, UploadRejected, ReasonImageRejected, unused("upload_missing_picture"))
	}
	if err != nil {
		return a.retry(ctx, up, last, fmt.Errorf("wardrobe: read the upload's picture: %w", err))
	}
	// An upload analysing holds a unit exactly when it was admitted for the
	// provider; one admitted for the mock stays with the mock.
	analysis, err := a.c.Analyzer.AnalyzeStored(ctx, vision.Stored{
		UserID: up.UserId, Master: master, Sample: up.Sample, HintName: up.HintName, Mock: !up.ChargedDay.Valid,
	})
	var failure *vision.Failure
	var written error
	switch {
	case err == nil:
		written = a.done(ctx, up, analysis)
	case errors.As(err, &failure) && failure.Kind == vision.NotAGarment:
		written = a.end(ctx, up, UploadRejected, failure.Subject, unitOf(failure, "not_a_garment"))
	case errors.As(err, &failure) && failure.Kind == vision.ImageRejected:
		written = a.end(ctx, up, UploadRejected, ReasonImageRejected, unitOf(failure, "image_rejected"))
	case errors.As(err, &failure) && failure.Final:
		// Nothing may be sent for the user (a consent withdrawn since), or
		// the provider answered, but the answer cannot be used (not the
		// expected JSON, or a broken contract): asked again on every
		// attempt, it would bill each answer (a photo made to derail the
		// model costs one analysis, not six). The upload ends failed now;
		// the user may try again.
		written = a.end(ctx, up, UploadFailed, ReasonAIUnavailable, unitOf(failure, "analysis_failed"))
	default:
		// The AI failed, a processing slot did not come free, or the server
		// failed: worth trying again.
		return a.retry(ctx, up, last, err)
	}
	if written != nil {
		// The outcome could not be stored: worth trying again, and on the
		// last attempt the upload ends failed rather than analysing for
		// ever.
		return a.retry(ctx, up, last, written)
	}
	return nil
}

// EndAbandoned ends as failed up to limit uploads still analysing
// AbandonedAfter after they were sent or retried, each with its unit given
// back, as the job's last attempt would have; the user may try again. An
// upload with an analysis job that can still run is not abandoned: River
// gives a stuck job back on its own. One retried or given a job between the
// read and the lock is left as it is. It says how many it ended (one removed
// meanwhile counts as ended).
func (a *Analyses) EndAbandoned(ctx context.Context, limit int) (int, error) {
	q := store.New(a.c.Pool)
	now, err := q.WardrobeNow(ctx)
	if err != nil {
		return 0, fmt.Errorf("wardrobe: clock: %w", err)
	}
	before := now.Add(-AbandonedAfter).UTC()
	rows, err := q.AbandonedWardrobeUploads(ctx, store.AbandonedWardrobeUploadsParams{Before: before, RowLimit: int32(limit)})
	if err != nil {
		return 0, fmt.Errorf("wardrobe: find abandoned uploads: %w", err)
	}
	ended := 0
	for _, up := range rows {
		// Each end runs on its own context (a unit is held); a stopped run
		// leaves the rest to the next.
		if err := ctx.Err(); err != nil {
			return ended, err
		}
		reason := ReasonAIUnavailable
		err := a.inUpload(ctx, up, unused("analysis_abandoned"), func(ctx context.Context, q *store.Queries) error {
			// A retry or a new job may have come between the read and the lock.
			still, err := q.WardrobeUploadStillAbandoned(ctx, store.WardrobeUploadStillAbandonedParams{ID: up.ID, Before: before})
			if err != nil {
				return err
			}
			if !still {
				return errNotAbandoned
			}
			return q.EndWardrobeUpload(ctx, store.EndWardrobeUploadParams{ID: up.ID, State: UploadFailed, Reason: &reason})
		})
		if errors.Is(err, errNotAbandoned) {
			continue
		}
		if err != nil {
			return ended, err
		}
		a.c.Log.WarnContext(ctx, "wardrobe: an upload's analysis was abandoned; it ended failed", "uploadId", up.ID, "userId", up.UserId)
		ended++
	}
	return ended, nil
}

// errNotAbandoned leaves an upload that is analysing again, or has a job
// again, by the time it is locked.
var errNotAbandoned = errors.New("wardrobe: the upload is not abandoned")

// retry returns a failure worth trying again, or, on the last attempt, ends
// the upload as failed and gives its unit back.
func (a *Analyses) retry(ctx context.Context, up store.WardrobeUpload, last bool, cause error) error {
	if !last {
		return cause
	}
	a.c.Log.WarnContext(ctx, "wardrobe: an upload's analysis failed for the last time", "uploadId", up.ID, "err", cause.Error())
	var failure *vision.Failure
	errors.As(cause, &failure)
	return a.end(ctx, up, UploadFailed, ReasonAIUnavailable, unitOf(failure, "analysis_failed"))
}

// unit is what becomes of the unit an upload or a check holds when it ends:
// used, it stays; otherwise it goes back (quota.GiveBack), refund being the
// monitoring's reason. refused: the provider gave an answer that cannot be
// used, so it goes back within the day's bound only.
type unit struct {
	used, refused bool
	refund        string
}

// unused is a unit that goes back for reason.
func unused(reason string) unit { return unit{refund: reason} }

// unitOf is what becomes of the unit after the failure (nil: none of the
// analyzer's); its reason is the failure's own, else otherwise.
func unitOf(failure *vision.Failure, otherwise string) unit {
	if failure == nil {
		return unused(otherwise)
	}
	u := unit{used: failure.Billable, refused: failure.Answered, refund: failure.Refund}
	if u.refund == "" {
		u.refund = otherwise
	}
	return u
}

// end ends the upload without an item.
func (a *Analyses) end(ctx context.Context, up store.WardrobeUpload, state, reason string, u unit) error {
	return a.inUpload(ctx, up, u, func(ctx context.Context, q *store.Queries) error {
		return q.EndWardrobeUpload(ctx, store.EndWardrobeUploadParams{ID: up.ID, State: state, Reason: &reason})
	})
}

// done makes the upload the item the analysis describes, under the same id,
// and removes the upload.
func (a *Analyses) done(ctx context.Context, up store.WardrobeUpload, analysis vision.Analysis) error {
	return a.inUpload(ctx, up, unit{used: analysis.Used, refund: "mock_analysis"}, func(ctx context.Context, q *store.Queries) error {
		if _, err := q.InsertWardrobeItem(ctx, analysedItem(up.ID, up.UserId, analysis)); err != nil {
			return err
		}
		if err := q.InsertWardrobeImage(ctx, uploadImage(up)); err != nil {
			return err
		}
		return q.DeleteWardrobeUpload(ctx, up.ID)
	})
}

// inUpload runs write in a transaction that holds the user and the upload,
// still analysing, in that order (the order of an account's deletion), and
// in it gives the upload's unit back, as u says. An account or an
// upload removed meanwhile ends it without writing.
func (a *Analyses) inUpload(ctx context.Context, up store.WardrobeUpload, u unit, write func(ctx context.Context, q *store.Queries) error) error {
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), createTimeout)
	defer cancel()
	refunded := false
	err := pgx.BeginTxFunc(ctx, a.c.Pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		if _, err := q.LockUser(ctx, up.UserId); err != nil {
			return err
		}
		locked, err := q.LockWardrobeUploadToAnalyse(ctx, up.ID)
		if err != nil {
			return err
		}
		if err := write(ctx, q); err != nil {
			return err
		}
		if u.used || !locked.ChargedDay.Valid {
			return nil
		}
		refunded, err = quota.GiveBack(ctx, q, up.UserId, ai.ClothingAnalysis, locked.ChargedDay, u.refused)
		return err
	})
	if errors.Is(err, pgx.ErrNoRows) {
		a.c.Log.InfoContext(ctx, "wardrobe: an upload was removed during its analysis", "uploadId", up.ID)
		return nil
	}
	if err != nil {
		return fmt.Errorf("wardrobe: end the upload's analysis: %w", err)
	}
	if refunded {
		a.c.Events.RecordQuota(ctx, ai.ClothingAnalysis, "", "refunded", u.refund)
	}
	return nil
}

// uploadImage is the image row of the item an upload becomes.
func uploadImage(up store.WardrobeUpload) store.InsertWardrobeImageParams {
	return store.InsertWardrobeImageParams{
		ID: platform.NewID(), ItemID: up.ID, StorageKey: up.StorageKey, DisplayKey: ptr(up.DisplayKey), ThumbnailKey: ptr(up.ThumbnailKey),
		Width: ptr(up.Width), Height: ptr(up.Height), MimeType: ptr(up.MimeType), Bytes: ptr(up.Bytes), Sha256: ptr(up.Sha256),
	}
}
