package jobs

import (
	"context"
	"errors"
	"log/slog"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/riverqueue/river"

	"lookly/internal/notices"
	"lookly/internal/telegram"
)

// The Telegram bot's jobs (docs/plan/TG-telegram-bot.md, TG2 design) have a
// queue of their own: a person waits for the code, so it does not wait for
// a clean-up, and a worker released before them never takes one.
const (
	TelegramQueue   = "telegram"
	TelegramWorkers = 4

	// TelegramCheckInterval is how often Telegram is asked whether the
	// bot's webhook works (and once at every start).
	TelegramCheckInterval    = 5 * time.Minute
	telegramCheckMaxAttempts = 3

	// TelegramLinkQueue is of the codes that link an account in the profile
	// (TG3). A worker released before them would take such a job from
	// TelegramQueue for a sign-in that is over, and the code would be lost.
	TelegramLinkQueue = "telegram_link"

	// NoticesQueue is the notifications' own: a run may take most of its
	// minute, and holds up no code of a sign-in.
	NoticesQueue = "telegram_notices"
	// TelegramNoticesInterval is how often what is due is found and sent.
	TelegramNoticesInterval = time.Minute

	// telegramSignInMaxAttempts bounds the attempts at one message: River's
	// backoff puts the fourth about two minutes after the first, inside the
	// time a code works (telegram.CodeTTL).
	telegramSignInMaxAttempts = 4
)

// TelegramMessenger is the bot's side of the jobs (*telegram.Messenger).
type TelegramMessenger interface {
	SendSignIn(ctx context.Context, id string, step telegram.Step) error
	CheckWebhook(ctx context.Context) error
}

// TelegramSignInArgs is the job that sends a message of a sign-in attempt.
// It carries the id of the attempt's row, which is in no link: never the
// code, the number or whom it goes to.
type TelegramSignInArgs struct {
	AttemptID string        `json:"attemptId"`
	Step      telegram.Step `json:"step"`
}

// Kind names the job in River's tables.
func (TelegramSignInArgs) Kind() string { return "telegram_sign_in_message" }

// InsertOpts are the job's own defaults.
func (TelegramSignInArgs) InsertOpts() river.InsertOpts {
	return river.InsertOpts{Queue: TelegramQueue, MaxAttempts: telegramSignInMaxAttempts}
}

type telegramSignInWorker struct {
	river.WorkerDefaults[TelegramSignInArgs]
	messenger TelegramMessenger
	log       *slog.Logger
}

// Work sends one message. An error makes River retry it with backoff, the
// same message again, except when trying again cannot help. When Telegram
// asks to wait, the job waits that long, which is no attempt of its four:
// the messenger ends it once the attempt would be over.
func (w *telegramSignInWorker) Work(ctx context.Context, job *river.Job[TelegramSignInArgs]) error {
	err := w.messenger.SendSignIn(ctx, job.Args.AttemptID, job.Args.Step)
	if err != nil && telegram.Final(err) {
		w.log.WarnContext(ctx, "telegram: a sign-in message cannot be sent", "jobId", job.ID, "step", job.Args.Step, "err", err.Error())
		return river.JobCancel(err)
	}
	if later := (*telegram.LaterError)(nil); errors.As(err, &later) {
		w.log.WarnContext(ctx, "telegram: asked to wait before a sign-in message", "jobId", job.ID, "step", job.Args.Step, "for", later.After.String())
		return river.JobSnooze(later.After)
	}
	return err
}

// Timeout bounds one attempt (River cancels it after this).
func (w *telegramSignInWorker) Timeout(*river.Job[TelegramSignInArgs]) time.Duration {
	return 30 * time.Second
}

// TelegramCheckArgs is the question to Telegram whether the bot's webhook
// works.
type TelegramCheckArgs struct{}

// Kind names the job in River's tables.
func (TelegramCheckArgs) Kind() string { return "telegram_webhook_check" }

type telegramCheckWorker struct {
	river.WorkerDefaults[TelegramCheckArgs]
	messenger TelegramMessenger
}

// Work asks once. An error makes River retry it with backoff.
func (w *telegramCheckWorker) Work(ctx context.Context, _ *river.Job[TelegramCheckArgs]) error {
	return w.messenger.CheckWebhook(ctx)
}

// Timeout bounds one run (River cancels it after this).
func (w *telegramCheckWorker) Timeout(*river.Job[TelegramCheckArgs]) time.Duration {
	return 30 * time.Second
}

// TelegramNotifier sends the bot's notifications (*notices.Service).
type TelegramNotifier interface {
	Run(ctx context.Context) error
}

// TelegramNoticesArgs is one run of the bot's notifications (TG3 design).
type TelegramNoticesArgs struct{}

// Kind names the job in River's tables.
func (TelegramNoticesArgs) Kind() string { return "telegram_notices" }

type telegramNoticesWorker struct {
	river.WorkerDefaults[TelegramNoticesArgs]
	notifier TelegramNotifier
}

// Work is one run. It is not tried again: the next minute's run goes on.
func (w *telegramNoticesWorker) Work(ctx context.Context, _ *river.Job[TelegramNoticesArgs]) error {
	return w.notifier.Run(ctx)
}

// Timeout bounds one run (River cancels it after this): it picks messages
// for notices.RunTime, and the last ones end after it.
func (w *telegramNoticesWorker) Timeout(*river.Job[TelegramNoticesArgs]) time.Duration {
	return notices.RunTime + 45*time.Second
}

// TelegramSignInTx queues, inside tx, a message of the sign-in attempt whose
// row is id: the job exists if and only if tx commits.
func (q *Queue) TelegramSignInTx(ctx context.Context, tx pgx.Tx, id string, step telegram.Step) error {
	args := TelegramSignInArgs{AttemptID: id, Step: step}
	opts := args.InsertOpts()
	if step == telegram.StepLink {
		opts.Queue = TelegramLinkQueue
	}
	_, err := q.client.InsertTx(ctx, tx, args, &opts)
	return explain(err)
}
