package jobs

import (
	"context"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/riverqueue/river"
)

// The stylist's choice among a generation's outfits (docs/plan/B12-2.md) runs
// in its own queue, so that choices never wait behind uploads' analyses,
// stylist answers, mail or cleanup jobs, nor they behind choices.

// PickQueue is the queue of the outfit choices; PickWorkers is how many run
// at a time in one worker.
const (
	PickQueue   = "outfit_pick"
	PickWorkers = 4
)

// PickMaxAttempts: with River's wait of a second between them, two attempts
// of at most PickTimeout each (35 s with the default 25 s budget) end within
// about 71 s of the job starting; after that the user has moved on (the app
// reads the choice for a minute).
const PickMaxAttempts = 2

// OutfitPickArgs is the choice of one generation.
type OutfitPickArgs struct {
	PickID string `json:"pickId"`
}

// Kind names the job in River's tables (the end of abandoned choices reads
// it: store/queries/outfit_pick.sql).
func (OutfitPickArgs) Kind() string { return "outfit_pick" }

// InsertOpts puts every choice in its queue, with its attempts.
func (OutfitPickArgs) InsertOpts() river.InsertOpts {
	return river.InsertOpts{Queue: PickQueue, MaxAttempts: PickMaxAttempts}
}

// Picker makes the stylist's choice among a generation's outfits
// (*outfits.Picker): last is the job's last attempt; an error is tried again.
type Picker interface {
	Pick(ctx context.Context, pickID string, last bool) error
}

type outfitPickWorker struct {
	river.WorkerDefaults[OutfitPickArgs]
	picks   Picker
	timeout time.Duration
}

// Work makes the choice. Repeating it is harmless: a choice ended, or
// removed, is left as it is.
func (w *outfitPickWorker) Work(ctx context.Context, job *river.Job[OutfitPickArgs]) error {
	return w.picks.Pick(ctx, job.Args.PickID, job.Attempt >= job.MaxAttempts)
}

// Timeout bounds one attempt (River cancels it after this).
func (w *outfitPickWorker) Timeout(*river.Job[OutfitPickArgs]) time.Duration {
	return w.timeout
}

// PickTimeout is one attempt's bound for the choice's budget (both its
// provider calls together): the budget, and time to read the choice and
// write its end.
func PickTimeout(budget time.Duration) time.Duration {
	return budget + 10*time.Second
}

// PickOutfitTx queues, inside tx, the choice of a generation: the job exists
// if and only if tx commits.
func (q *Queue) PickOutfitTx(ctx context.Context, tx pgx.Tx, pickID string) error {
	_, err := q.client.InsertTx(ctx, tx, OutfitPickArgs{PickID: pickID}, nil)
	return explain(err)
}
