package jobs

import (
	"context"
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
