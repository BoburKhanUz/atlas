package wardrobe

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"

	"lookly/internal/store"
)

// The uploads a user sees until they are items (docs/plan/B12.md): the
// list the app polls, the retry of a failed analysis, and the removal of
// rejected uploads nobody deleted.

// MaxUploadsListed is how many uploads, newest first, one list holds.
const MaxUploadsListed = 100

// RejectedUploadsKept is how long a rejected upload is kept for its user
// to see the notice; then the cleanup removes it.
const RejectedUploadsKept = 7 * 24 * time.Hour

// ErrNotFailed: the upload to analyse again is not failed (it is analysing
// or rejected).
var ErrNotFailed = errors.New("wardrobe: the upload is not failed")

// List returns the user's uploads that are not items yet, newest first, at
// most MaxUploadsListed; more says there are more.
func (u *Uploads) List(ctx context.Context, userID string) (uploads []Accepted, more bool, err error) {
	rows, err := store.New(u.pool).ListWardrobeUploadsOfUser(ctx, store.ListWardrobeUploadsOfUserParams{UserID: userID, RowLimit: MaxUploadsListed + 1})
	if err != nil {
		return nil, false, fmt.Errorf("wardrobe: list uploads: %w", err)
	}
	if len(rows) > MaxUploadsListed {
		rows, more = rows[:MaxUploadsListed], true
	}
	uploads = make([]Accepted, len(rows))
	for i, row := range rows {
		uploads[i] = acceptedOf(row)
	}
	return uploads, more, nil
}

// Retry analyses a failed upload of the user's again: it takes a new unit
// of the day's analyses (none for the mock) and queues the analysis, with
// the upload analysing, in one transaction. The refusals: ErrNotFound (no
// such upload, or the account is gone), ErrNotFailed, and *vision.Failure
// for the day's analyses used up, ErrTooManyAnalysing.
func (u *Uploads) Retry(ctx context.Context, userID, id string) (Accepted, error) {
	q := store.New(u.pool)
	row, err := q.WardrobeUploadOfUser(ctx, store.WardrobeUploadOfUserParams{ID: id, UserID: userID})
	if errors.Is(err, pgx.ErrNoRows) {
		return Accepted{}, ErrNotFound
	}
	if err != nil {
		return Accepted{}, fmt.Errorf("wardrobe: read the upload: %w", err)
	}
	if row.State != UploadFailed {
		return Accepted{}, ErrNotFailed
	}
	// Refused before a unit is taken; taken again under the lock.
	if err := tooManyAnalysing(ctx, q, userID); err != nil {
		return Accepted{}, err
	}
	admission, err := u.analyzer.AdmitAgain(ctx, userID)
	if err != nil {
		return Accepted{}, err
	}
	var chargedDay pgtype.Date
	if !admission.Mock {
		chargedDay = admission.Charge.Day()
	}
	var accepted Accepted
	written := false
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), createTimeout)
	defer cancel()
	err = u.inTx(ctx, u.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) (err error) {
		defer func() { written = err == nil }()
		q := store.New(tx)
		// The user, then the upload: the order of the analysis's end and
		// of an account's deletion.
		if _, err := q.LockUser(ctx, userID); err != nil {
			return err
		}
		locked, err := q.LockWardrobeUploadOfUser(ctx, store.LockWardrobeUploadOfUserParams{ID: id, UserID: userID})
		if err != nil {
			return err
		}
		if locked.State != UploadFailed {
			return ErrNotFailed // another retry came first
		}
		if err := tooManyAnalysing(ctx, q, userID); err != nil {
			return err
		}
		if err := q.RestartWardrobeUpload(ctx, store.RestartWardrobeUploadParams{ID: id, ChargedDay: chargedDay}); err != nil {
			return err
		}
		if err := u.queue.AnalyseUploadTx(ctx, tx, id); err != nil {
			return err
		}
		restarted, err := q.WardrobeUploadOfUser(ctx, store.WardrobeUploadOfUserParams{ID: id, UserID: userID})
		accepted = acceptedOf(restarted)
		return err
	})
	switch {
	case err == nil:
		return accepted, nil
	case written:
		// The commit did not report success: if it landed, the upload holds
		// the unit and its job gives it back if unused; if not, the unit is
		// lost to the user's day. Neither can be told here.
		u.log.Error("wardrobe: whether a retried upload holds its unit is not known", "userId", userID, "uploadId", id, "err", err.Error())
		return Accepted{}, fmt.Errorf("wardrobe: retry the upload: %w", err)
	}
	u.analyzer.Release(ctx, admission, "retry_failed")
	switch {
	case errors.Is(err, pgx.ErrNoRows):
		return Accepted{}, ErrNotFound
	case errors.Is(err, ErrNotFailed), errors.Is(err, ErrTooManyAnalysing):
		return Accepted{}, err
	}
	return Accepted{}, fmt.Errorf("wardrobe: retry the upload: %w", err)
}

// RemoveRejected removes up to limit rejected uploads kept longer than
// RejectedUploadsKept, with their files, and says how many it removed. A
// file that cannot be removed is logged and left to the sweep.
func (s *Service) RemoveRejected(ctx context.Context, limit int) (int, error) {
	q := store.New(s.pool)
	now, err := q.WardrobeNow(ctx)
	if err != nil {
		return 0, fmt.Errorf("wardrobe: clock: %w", err)
	}
	rows, err := q.DeleteRejectedWardrobeUploads(ctx, store.DeleteRejectedWardrobeUploadsParams{
		Before: now.Add(-RejectedUploadsKept).UTC(), RowLimit: int32(limit),
	})
	if err != nil {
		return 0, fmt.Errorf("wardrobe: remove rejected uploads: %w", err)
	}
	var keys []string
	for _, row := range rows {
		keys = append(keys, row.StorageKey, row.DisplayKey, row.ThumbnailKey)
	}
	if len(keys) > 0 {
		removeCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), removeTimeout)
		defer cancel()
		if err := s.images.Delete(removeCtx, keys...); err != nil {
			s.log.Warn("wardrobe: files of removed rejected uploads not removed; the sweep removes them", "uploads", len(rows), "err", err.Error())
		}
	}
	return len(rows), nil
}
