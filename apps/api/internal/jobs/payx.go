package jobs

import (
	"context"
	"time"

	"github.com/riverqueue/river"
)

// PayXCheckInterval is how often the worker asks PayX about the invoices
// that are due (docs/plan/PX-payment-keys.md).
const PayXCheckInterval = time.Minute

// PayXQueue is the job's own, with one worker: a slow PayX holds up no mail.
const PayXQueue = "payx"

// PayXChecker asks about them (*payments.Service).
type PayXChecker interface {
	CheckPayX(ctx context.Context) error
}

// PayXCheckArgs is one run: a payment whose webhook never came is found by
// it.
type PayXCheckArgs struct{}

// Kind names the job in River's tables.
func (PayXCheckArgs) Kind() string { return "payx_check" }

type payxCheckWorker struct {
	river.WorkerDefaults[PayXCheckArgs]
	checker PayXChecker
}

// Work is one run. It is not tried again: the next minute's run goes on.
func (w *payxCheckWorker) Work(ctx context.Context, _ *river.Job[PayXCheckArgs]) error {
	return w.checker.CheckPayX(ctx)
}

// Timeout bounds one run (River cancels it after this).
func (w *payxCheckWorker) Timeout(*river.Job[PayXCheckArgs]) time.Duration { return time.Minute }
