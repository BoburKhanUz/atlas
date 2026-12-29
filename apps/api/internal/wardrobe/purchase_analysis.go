package wardrobe

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/ai"
	"lookly/internal/storage"
	"lookly/internal/store"
	"lookly/internal/vision"
)

// The analysis of a purchase check, in the worker: the garment analysis of
// an upload, unchanged, with its outcome written to the check (ready with
// the attributes, rejected, or failed after the job's last attempt). The
// purchase-check unit the check holds is given back in that transaction
// when the analysis did not use it, by the upload's rules.

// ChecksAbandonedAfter is how long after it was sent, or retried, a check
// still analysing is taken for abandoned: longer than its job can last
// (three attempts of at most AnalysisTimeout each and a minute of waits
// between them) plus a wait in a busy queue.
const ChecksAbandonedAfter = 30 * time.Minute

// CheckAnalyses analyse purchase checks. Their Analyzer is the purchase
// check's (strict, charging the purchase_check quota).
type CheckAnalyses struct {
	c AnalysesConfig
}

// NewCheckAnalyses returns the checks' analyses.
func NewCheckAnalyses(c AnalysesConfig) *CheckAnalyses { return &CheckAnalyses{c: c} }

// Analyse analyses the check checkID, if it is still analysing (a check
// removed meanwhile, or its account, is no error: nothing is written).
// last says this is the job's last attempt: a failure worth trying again
// then ends the check as failed instead of being returned. Any error
// returned is worth trying again.
func (a *CheckAnalyses) Analyse(ctx context.Context, checkID string, last bool) error {
	check, err := store.New(a.c.Pool).PurchaseCheckToAnalyse(ctx, checkID)
	if errors.Is(err, pgx.ErrNoRows) {
		a.c.Log.InfoContext(ctx, "wardrobe: a purchase check to analyse is gone or analysed", "checkId", checkID)
		return nil
	}
	if err != nil {
		return fmt.Errorf("wardrobe: read the purchase check: %w", err)
	}
	master, err := a.c.Images.Get(ctx, check.StorageKey)
	if errors.Is(err, storage.ErrNotFound) {
		a.c.Log.ErrorContext(ctx, "wardrobe: a purchase check's stored picture is missing", "checkId", checkID, "userId", check.UserId)
		return a.end(ctx, check, CheckRejected, ReasonImageRejected, false, "check_missing_picture")
	}
	if err != nil {
		return a.retry(ctx, check, last, fmt.Errorf("wardrobe: read the purchase check's picture: %w", err))
	}
	analysis, err := a.c.Analyzer.AnalyzeStored(ctx, vision.Stored{
		UserID: check.UserId, Master: master, Sample: check.Sample, HintName: check.HintName, Mock: !check.ChargedDay.Valid,
	})
	var failure *vision.Failure
	var written error
	switch {
	case err == nil:
		written = a.done(ctx, check, analysis)
	case errors.As(err, &failure) && failure.Kind == vision.NotAGarment:
		written = a.end(ctx, check, CheckRejected, failure.Subject, failure.Billable, "not_a_garment")
	case errors.As(err, &failure) && failure.Kind == vision.ImageRejected:
		written = a.end(ctx, check, CheckRejected, ReasonImageRejected, failure.Billable, refundOf(failure, "image_rejected"))
	case errors.As(err, &failure) && failure.Final:
		// An answer that cannot be used, or the AI refused (the owner's
		// switch, the rollout, the user's consent): asking again would not
		// help.
		written = a.end(ctx, check, CheckFailed, ReasonAIUnavailable, false, failure.Refund)
	default:
		return a.retry(ctx, check, last, err)
	}
	if written != nil {
		return a.retry(ctx, check, last, written)
	}
	return nil
}

// EndAbandoned ends as failed up to limit checks still analysing
// ChecksAbandonedAfter after they were sent or retried, each with its unit
// given back, as the job's last attempt would have. It says how many it
// ended.
func (a *CheckAnalyses) EndAbandoned(ctx context.Context, limit int) (int, error) {
	q := store.New(a.c.Pool)
	now, err := q.WardrobeNow(ctx)
	if err != nil {
		return 0, fmt.Errorf("wardrobe: clock: %w", err)
	}
	before := now.Add(-ChecksAbandonedAfter).UTC()
	rows, err := q.AbandonedPurchaseChecks(ctx, store.AbandonedPurchaseChecksParams{Before: before, RowLimit: int32(limit)})
	if err != nil {
		return 0, fmt.Errorf("wardrobe: find abandoned purchase checks: %w", err)
	}
	ended := 0
	for _, check := range rows {
		if err := ctx.Err(); err != nil {
			return ended, err
		}
		reason := ReasonAIUnavailable
		err := a.inCheck(ctx, check, false, "analysis_abandoned", func(ctx context.Context, q *store.Queries) error {
			still, err := q.PurchaseCheckStillAbandoned(ctx, store.PurchaseCheckStillAbandonedParams{ID: check.ID, Before: before})
			if err != nil {
				return err
			}
			if !still {
				return errNotAbandoned
			}
			return q.EndPurchaseCheck(ctx, store.EndPurchaseCheckParams{ID: check.ID, State: CheckFailed, Reason: &reason})
		})
		if errors.Is(err, errNotAbandoned) {
			continue
		}
		if err != nil {
			return ended, err
		}
		a.c.Log.WarnContext(ctx, "wardrobe: a purchase check's analysis was abandoned; it ended failed", "checkId", check.ID, "userId", check.UserId)
		ended++
	}
	return ended, nil
}

// retry returns a failure worth trying again, or, on the last attempt, ends
// the check as failed and gives its unit back.
func (a *CheckAnalyses) retry(ctx context.Context, check store.PurchaseCheck, last bool, cause error) error {
	if !last {
		return cause
	}
	a.c.Log.WarnContext(ctx, "wardrobe: a purchase check's analysis failed for the last time", "checkId", check.ID, "err", cause.Error())
	var failure *vision.Failure
	errors.As(cause, &failure)
	return a.end(ctx, check, CheckFailed, ReasonAIUnavailable, false, refundOf(failure, "analysis_failed"))
}

// end ends the check without attributes; used says whether the analysis
// used the unit it holds.
func (a *CheckAnalyses) end(ctx context.Context, check store.PurchaseCheck, state, reason string, used bool, refund string) error {
	return a.inCheck(ctx, check, used, refund, func(ctx context.Context, q *store.Queries) error {
		return q.EndPurchaseCheck(ctx, store.EndPurchaseCheckParams{ID: check.ID, State: state, Reason: &reason})
	})
}

// done writes the analysis's attributes to the check, ready.
func (a *CheckAnalyses) done(ctx context.Context, check store.PurchaseCheck, analysis vision.Analysis) error {
	item := analysedItem(check.ID, check.UserId, analysis)
	return a.inCheck(ctx, check, analysis.Used, "mock_analysis", func(ctx context.Context, q *store.Queries) error {
		return q.ReadyPurchaseCheck(ctx, store.ReadyPurchaseCheckParams{
			ID: check.ID, Category: &item.Category, Subcategory: item.Subcategory, Colors: item.Colors, Pattern: item.Pattern,
			Material: item.Material, SleeveLength: item.SleeveLength, Fit: item.Fit, Style: item.Style, Season: item.Season,
			Gender: item.Gender, Formality: item.Formality, Confidences: item.Confidences,
			AnalysisProvider: item.AnalysisProvider, AnalysisModel: item.AnalysisModel, AnalysisVersion: item.AnalysisVersion,
			AnalysisRawConfidences: item.AnalysisRawConfidences,
		})
	})
}

// inCheck runs write in a transaction that holds the user and the check,
// still analysing, in that order (the order of an account's deletion), and
// gives the check's unit back in it when it was not used. An account or a
// check removed meanwhile ends it without writing.
func (a *CheckAnalyses) inCheck(ctx context.Context, check store.PurchaseCheck, used bool, refund string, write func(ctx context.Context, q *store.Queries) error) error {
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), createTimeout)
	defer cancel()
	refunded := false
	err := pgx.BeginTxFunc(ctx, a.c.Pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		if _, err := q.LockUser(ctx, check.UserId); err != nil {
			return err
		}
		locked, err := q.LockPurchaseCheckToAnalyse(ctx, check.ID)
		if err != nil {
			return err
		}
		if err := write(ctx, q); err != nil {
			return err
		}
		if used || !locked.ChargedDay.Valid {
			return nil
		}
		refunded = true
		return q.RefundAIUsage(ctx, store.RefundAIUsageParams{UserId: check.UserId, Feature: string(ai.PurchaseCheck), Day: locked.ChargedDay})
	})
	if errors.Is(err, pgx.ErrNoRows) {
		a.c.Log.InfoContext(ctx, "wardrobe: a purchase check was removed during its analysis", "checkId", check.ID)
		return nil
	}
	if err != nil {
		return fmt.Errorf("wardrobe: end the purchase check's analysis: %w", err)
	}
	if refunded {
		a.c.Events.RecordQuota(ctx, ai.PurchaseCheck, "", "refunded", refund)
	}
	return nil
}
