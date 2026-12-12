package jobs

import (
	"context"
	"errors"
	"log/slog"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/riverqueue/river"
)

// The analysis of an accepted upload (docs/plan/B12.md) runs in its own
// queue, so that analyses never wait behind mail or cleanup jobs, nor they
// behind analyses.

// AnalysisQueue is the queue of the uploads' analyses; AnalysisWorkers is
// how many run at a time in one worker.
const (
	AnalysisQueue   = "analysis"
	AnalysisWorkers = 4
)

// analysisMaxAttempts: with River's waits between attempts (the attempt
// number to the fourth power, in seconds: 1, 16, 81, 256, 625), six
// attempts span about sixteen minutes before an upload is left failed.
const analysisMaxAttempts = 6

// AnalyseUploadArgs is the analysis of one accepted upload.
type AnalyseUploadArgs struct {
	UploadID string `json:"uploadId"`
}

// Kind names the job in River's tables.
func (AnalyseUploadArgs) Kind() string { return "wardrobe_analyse_upload" }

// InsertOpts puts every analysis in its queue, with its attempts.
func (AnalyseUploadArgs) InsertOpts() river.InsertOpts {
	return river.InsertOpts{Queue: AnalysisQueue, MaxAttempts: analysisMaxAttempts}
}

// Analyser analyses an accepted upload (*wardrobe.Analyses): last is the
// job's last attempt; an error is tried again.
type Analyser interface {
	Analyse(ctx context.Context, uploadID string, last bool) error
}

type analyseUploadWorker struct {
	river.WorkerDefaults[AnalyseUploadArgs]
	analyses Analyser
	timeout  time.Duration
}

// Work analyses the upload. Repeating it is harmless: an upload already
// analysed, or removed, is left as it is.
func (w *analyseUploadWorker) Work(ctx context.Context, job *river.Job[AnalyseUploadArgs]) error {
	return w.analyses.Analyse(ctx, job.Args.UploadID, job.Attempt >= job.MaxAttempts)
}

// Timeout bounds one attempt (River cancels it after this).
func (w *analyseUploadWorker) Timeout(*river.Job[AnalyseUploadArgs]) time.Duration {
	return w.timeout
}

// AnalysisTimeout is one attempt's bound for a vision provider's attempt
// limit: two attempts of the provider (the client's one safe retry), the
// wait between them, and time to read the picture and write the outcome.
func AnalysisTimeout(visionTimeout time.Duration) time.Duration {
	return 2*visionTimeout + time.Minute
}

// AnalyseUploadTx queues, inside tx, the analysis of an accepted upload:
// the job exists if and only if tx commits.
func (q *Queue) AnalyseUploadTx(ctx context.Context, tx pgx.Tx, uploadID string) error {
	_, err := q.client.InsertTx(ctx, tx, AnalyseUploadArgs{UploadID: uploadID}, nil)
	return explain(err)
}

// RejectedUploadsInterval is how often the rejected uploads kept longer
// than a week are removed, and the abandoned analyses ended (and once at
// every start); rejectedUploadsPerRun bounds each part of one run,
// rejectedMaxAttempts River's attempts at it.
const (
	RejectedUploadsInterval = time.Hour
	rejectedUploadsPerRun   = 500
	rejectedMaxAttempts     = 3
)

// RejectedUploadsArgs is the uploads' hourly tidying: the removal of the
// rejected uploads their users did not delete (wardrobe.RejectedUploadsKept)
// and the end of the analyses whose job is gone (wardrobe.AbandonedAfter).
// The kind keeps its first name: the system status lists it by that name.
type RejectedUploadsArgs struct{}

// Kind names the job in River's tables.
func (RejectedUploadsArgs) Kind() string { return "wardrobe_remove_rejected_uploads" }

// RejectedRemover removes rejected uploads (*wardrobe.Service).
type RejectedRemover interface {
	RemoveRejected(ctx context.Context, limit int) (int, error)
}

// AbandonedEnder ends the analyses whose job is gone (*wardrobe.Analyses).
type AbandonedEnder interface {
	EndAbandoned(ctx context.Context, limit int) (int, error)
}

type rejectedUploadsWorker struct {
	river.WorkerDefaults[RejectedUploadsArgs]
	remover   RejectedRemover
	abandoned AbandonedEnder
	log       *slog.Logger
}

// Work runs one removal and one round of ends; more than one run's worth
// is left to the next.
func (w *rejectedUploadsWorker) Work(ctx context.Context, job *river.Job[RejectedUploadsArgs]) error {
	// Each part runs even when the other fails; the job retries on either.
	ended, endErr := w.abandoned.EndAbandoned(ctx, rejectedUploadsPerRun)
	if ended > 0 {
		w.log.Warn("abandoned analyses ended", "jobId", job.ID, "ended", ended)
	}
	removed, removeErr := w.remover.RemoveRejected(ctx, rejectedUploadsPerRun)
	if removed > 0 {
		w.log.Info("rejected uploads removed", "jobId", job.ID, "removed", removed)
	}
	return errors.Join(endErr, removeErr)
}

// Timeout bounds one run (River cancels it after this).
func (w *rejectedUploadsWorker) Timeout(*river.Job[RejectedUploadsArgs]) time.Duration {
	return 2 * time.Minute
}
