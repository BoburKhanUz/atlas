package jobs

import (
	"context"
	"errors"
	"log/slog"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/riverqueue/river"
)

// The stylist's answer to a stored message (docs/plan/B12-2.md) runs in its
// own queue, so that answers never wait behind uploads' analyses, mail or
// cleanup jobs, nor they behind answers.

// StylistQueue is the queue of the stylist's answers; StylistWorkers is how
// many run at a time in one worker.
const (
	StylistQueue   = "stylist"
	StylistWorkers = 8
)

// StylistMaxAttempts: with River's waits between attempts (the attempt
// number to the fourth power, in seconds: 1, 16), three attempts span about
// a quarter of a minute of waits before a message is left failed.
const StylistMaxAttempts = 3

// StylistAnswerArgs is the answer to one stored message.
type StylistAnswerArgs struct {
	MessageID string `json:"messageId"`
}

// Kind names the job in River's tables (the end of abandoned answers reads
// it: store/queries/stylist_reply.sql).
func (StylistAnswerArgs) Kind() string { return "stylist_answer" }

// InsertOpts puts every answer in its queue, with its attempts.
func (StylistAnswerArgs) InsertOpts() river.InsertOpts {
	return river.InsertOpts{Queue: StylistQueue, MaxAttempts: StylistMaxAttempts}
}

// Answerer prepares the answer to a stored message (*stylist.Service): last
// is the job's last attempt; an error is tried again.
type Answerer interface {
	Answer(ctx context.Context, messageID string, last bool) error
}

type stylistAnswerWorker struct {
	river.WorkerDefaults[StylistAnswerArgs]
	answers Answerer
	timeout time.Duration
}

// Work prepares the answer. Repeating it is harmless: a message answered,
// or removed, is left as it is.
func (w *stylistAnswerWorker) Work(ctx context.Context, job *river.Job[StylistAnswerArgs]) error {
	return w.answers.Answer(ctx, job.Args.MessageID, job.Attempt >= job.MaxAttempts)
}

// Timeout bounds one attempt (River cancels it after this).
func (w *stylistAnswerWorker) Timeout(*river.Job[StylistAnswerArgs]) time.Duration {
	return w.timeout
}

// AnswerTimeout is one attempt's bound for the stylist's deadline (all its
// provider calls together): the deadline, and time to read the context and
// write the outcome.
func AnswerTimeout(deadline time.Duration) time.Duration {
	return deadline + 30*time.Second
}

// AnswerStylistTx queues, inside tx, the answer to a stored message: the job
// exists if and only if tx commits.
func (q *Queue) AnswerStylistTx(ctx context.Context, tx pgx.Tx, messageID string) error {
	_, err := q.client.InsertTx(ctx, tx, StylistAnswerArgs{MessageID: messageID}, nil)
	return explain(err)
}

// AbandonedAnswersInterval is how often the answers whose job is gone are
// ended (and once at every start); abandonedAnswersPerRun bounds one run,
// abandonedAnswersMaxAttempts River's attempts at it. A person waits in the
// chat, so this runs far more often than the uploads' hourly tidying.
const (
	AbandonedAnswersInterval    = 5 * time.Minute
	abandonedAnswersPerRun      = 500
	abandonedAnswersMaxAttempts = 3
)

// AbandonedAnswersArgs ends the answers whose job is gone
// (stylist.AbandonedAfter), and the outfit choices whose job is gone
// (outfits.AbandonedPickAfter): a person waits for both.
type AbandonedAnswersArgs struct{}

// Kind names the job in River's tables.
func (AbandonedAnswersArgs) Kind() string { return "stylist_end_abandoned_answers" }

// AbandonedAnswersEnder ends the answers whose job is gone
// (*stylist.Service).
type AbandonedAnswersEnder interface {
	EndAbandoned(ctx context.Context, limit int) (int, error)
}

// AbandonedPicksEnder ends the outfit choices whose job is gone
// (*outfits.Picker).
type AbandonedPicksEnder interface {
	EndAbandonedPicks(ctx context.Context, limit int) (int, error)
}

type abandonedAnswersWorker struct {
	river.WorkerDefaults[AbandonedAnswersArgs]
	ender AbandonedAnswersEnder
	picks AbandonedPicksEnder
	log   *slog.Logger
}

// Work runs one round of ends of each; more than one run's worth is left to
// the next. A failure of one does not stop the other.
func (w *abandonedAnswersWorker) Work(ctx context.Context, job *river.Job[AbandonedAnswersArgs]) error {
	ended, err := w.ender.EndAbandoned(ctx, abandonedAnswersPerRun)
	if ended > 0 {
		w.log.Warn("abandoned stylist answers ended", "jobId", job.ID, "ended", ended)
	}
	picks, pickErr := w.picks.EndAbandonedPicks(ctx, abandonedAnswersPerRun)
	if picks > 0 {
		w.log.Warn("abandoned outfit choices ended", "jobId", job.ID, "ended", picks)
	}
	return errors.Join(err, pickErr)
}

// Timeout bounds one run (River cancels it after this).
func (w *abandonedAnswersWorker) Timeout(*river.Job[AbandonedAnswersArgs]) time.Duration {
	return 2 * time.Minute
}
