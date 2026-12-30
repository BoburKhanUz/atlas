// Package jobs runs background work on River. River's tables live in their
// own schema (Schema), apart from the application's tables in "public"
// (ADR 0007). `lookly migrate river` creates them;
// `lookly worker` runs the queue.
package jobs

import (
	"context"
	"fmt"
	"log/slog"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/riverqueue/river"
	"github.com/riverqueue/river/riverdriver/riverpgxv5"
	"github.com/riverqueue/river/rivermigrate"

	"lookly/internal/accounts"
	"lookly/internal/admin"
	"lookly/internal/database"
	"lookly/internal/maintenance"
	"lookly/internal/wardrobe"
)

// Schema holds River's tables.
const Schema = "river"

// CleanupInterval is how often the cleanup runs (and once at every start).
const CleanupInterval = time.Hour

// SweepInterval is how often the storage sweep runs (and once at every
// start); sweepMaxAttempts bounds River's attempts at one run.
const (
	SweepInterval    = time.Hour
	sweepMaxAttempts = 3
)

// BudgetCheckInterval is how often the month's AI cost is checked against
// the budget (and once at every start); budgetCheckMaxAttempts bounds
// River's attempts at one check: a warning not sent is tried at the next.
const (
	BudgetCheckInterval    = 15 * time.Minute
	budgetCheckMaxAttempts = 3
)

// cleanupMaxAttempts bounds River's attempts at one cleanup (its default is
// 25, spread over weeks): a run that keeps failing is left to the next hour.
const cleanupMaxAttempts = 3

// Migrate creates the schema and applies River's own migrations. It returns
// the names of the migrations applied (none when already current).
func Migrate(ctx context.Context, pool *pgxpool.Pool) ([]string, error) {
	if _, err := pool.Exec(ctx, "CREATE SCHEMA IF NOT EXISTS "+Schema); err != nil {
		return nil, fmt.Errorf("create schema %s: %w", Schema, err)
	}
	migrator, err := rivermigrate.New(riverpgxv5.New(pool), &rivermigrate.Config{Schema: Schema})
	if err != nil {
		return nil, fmt.Errorf("river migrator: %w", err)
	}
	res, err := migrator.Migrate(ctx, rivermigrate.DirectionUp, nil)
	if err != nil {
		return nil, fmt.Errorf("river migrations: %w", err)
	}
	var applied []string
	for _, v := range res.Versions {
		applied = append(applied, fmt.Sprintf("%03d_%s", v.Version, v.Name))
	}
	return applied, nil
}

// CheckMigrated fails, saying what to run, when River's tables are missing
// or behind this build.
func CheckMigrated(ctx context.Context, pool *pgxpool.Pool) error {
	const fix = "run `lookly migrate river` first"
	migrator, err := rivermigrate.New(riverpgxv5.New(pool), &rivermigrate.Config{Schema: Schema})
	if err != nil {
		return fmt.Errorf("river migrator: %w", err)
	}
	res, err := migrator.Validate(ctx, nil)
	if err != nil {
		return fmt.Errorf("river's tables are missing (%s): %s", database.Describe(err), fix)
	}
	if !res.OK {
		return fmt.Errorf("river's tables are behind this build (%s): %s", strings.Join(res.Messages, "; "), fix)
	}
	return nil
}

// CleanupArgs is the hourly cleanup job.
type CleanupArgs struct{}

// Kind names the job in River's tables.
func (CleanupArgs) Kind() string { return "maintenance_cleanup" }

type cleanupWorker struct {
	river.WorkerDefaults[CleanupArgs]
	svc *maintenance.Service
	log *slog.Logger
}

// Work runs one cleanup. An error makes River retry it with backoff.
func (w *cleanupWorker) Work(ctx context.Context, job *river.Job[CleanupArgs]) error {
	report, err := w.svc.Cleanup(ctx)
	if err != nil {
		return err
	}
	w.log.Info("cleanup done", "jobId", job.ID, "removed", report)
	return nil
}

// Timeout bounds one run (River cancels it after this).
func (w *cleanupWorker) Timeout(*river.Job[CleanupArgs]) time.Duration { return 2 * time.Minute }

// SweepArgs is the hourly sweep of stored image files nothing references.
type SweepArgs struct{}

// Kind names the job in River's tables.
func (SweepArgs) Kind() string { return "storage_sweep" }

type sweepWorker struct {
	river.WorkerDefaults[SweepArgs]
	sweeper *wardrobe.Sweeper
	log     *slog.Logger
}

// Work runs one sweep. A sweep that refuses to remove anything (an empty
// database before a full storage, or more orphans than a run may remove) is
// an error on every attempt: someone must look.
func (w *sweepWorker) Work(ctx context.Context, job *river.Job[SweepArgs]) error {
	report, err := w.sweeper.Sweep(ctx)
	if err != nil {
		w.log.Error("storage sweep failed", "jobId", job.ID, "found", report, "err", err.Error())
		return err
	}
	w.log.Info("storage sweep done", "jobId", job.ID, "found", report)
	return nil
}

// Timeout bounds one run (River cancels it after this).
func (w *sweepWorker) Timeout(*river.Job[SweepArgs]) time.Duration { return 10 * time.Minute }

// BudgetCheckArgs is the check of the month's AI cost against the budget,
// which sends the warnings due (docs/plan/B8.md story 20).
type BudgetCheckArgs struct{}

// Kind names the job in River's tables.
func (BudgetCheckArgs) Kind() string { return "ai_budget_check" }

type budgetCheckWorker struct {
	river.WorkerDefaults[BudgetCheckArgs]
	warner *admin.BudgetWarner
	log    *slog.Logger
}

// Work runs one check. An error (a warning not sent) makes River retry it.
func (w *budgetCheckWorker) Work(ctx context.Context, job *river.Job[BudgetCheckArgs]) error {
	sent, err := w.warner.Check(ctx)
	if err != nil {
		return err
	}
	if sent > 0 {
		w.log.Info("budget check done", "jobId", job.ID, "warningsSent", sent)
	}
	return nil
}

// Timeout bounds one run (River cancels it after this).
func (w *budgetCheckWorker) Timeout(*river.Job[BudgetCheckArgs]) time.Duration {
	return 2 * time.Minute
}

// periodicJob is a job the worker runs on a schedule, from its start.
type periodicJob struct {
	interval time.Duration
	args     func() (river.JobArgs, *river.InsertOpts)
}

// periodic are the scheduled jobs: NewClient runs them and Scheduled lists
// them for the system status, from this one list.
var periodic = []periodicJob{
	{CleanupInterval, func() (river.JobArgs, *river.InsertOpts) {
		// Not unique on purpose: a job left "running" by a killed worker
		// must not block the next one. Two cleanups at once are safe: they
		// lock the dead families in the same order and skip each other's
		// session rows; the second finds nothing to do.
		return CleanupArgs{}, &river.InsertOpts{MaxAttempts: cleanupMaxAttempts}
	}},
	{SweepInterval, func() (river.JobArgs, *river.InsertOpts) {
		// Not unique, as the cleanup: two sweeps at once find the same
		// orphans, and removing a file twice is no error.
		return SweepArgs{}, &river.InsertOpts{MaxAttempts: sweepMaxAttempts}
	}},
	{BudgetCheckInterval, func() (river.JobArgs, *river.InsertOpts) {
		// Not unique, as the cleanup: a check that finds another running
		// leaves it to that one.
		return BudgetCheckArgs{}, &river.InsertOpts{MaxAttempts: budgetCheckMaxAttempts}
	}},
	{RejectedUploadsInterval, func() (river.JobArgs, *river.InsertOpts) {
		// Not unique, as the cleanup: two runs at once skip each other's
		// rows.
		return RejectedUploadsArgs{}, &river.InsertOpts{MaxAttempts: rejectedMaxAttempts}
	}},
	{AbandonedAnswersInterval, func() (river.JobArgs, *river.InsertOpts) {
		// Not unique, as the cleanup: of two runs at once, the second waits
		// for the first's lock on a message and then leaves it, ended.
		return AbandonedAnswersArgs{}, &river.InsertOpts{MaxAttempts: abandonedAnswersMaxAttempts}
	}},
	{TelegramCheckInterval, func() (river.JobArgs, *river.InsertOpts) {
		// Not unique, as the cleanup: two checks at once ask twice and keep
		// the same answer.
		return TelegramCheckArgs{}, &river.InsertOpts{Queue: TelegramQueue, MaxAttempts: telegramCheckMaxAttempts}
	}},
	{TelegramNoticesInterval, func() (river.JobArgs, *river.InsertOpts) {
		// Not unique, as the cleanup: a run that finds another at it ends.
		return TelegramNoticesArgs{}, &river.InsertOpts{Queue: NoticesQueue, MaxAttempts: 1}
	}},
	{PayXCheckInterval, func() (river.JobArgs, *river.InsertOpts) {
		// Not unique, as the cleanup: two runs at once never ask about the
		// same invoice.
		return PayXCheckArgs{}, &river.InsertOpts{Queue: PayXQueue, MaxAttempts: 1}
	}},
}

// Scheduled are the jobs NewClient runs on a schedule, with their
// intervals, for the system status.
func Scheduled() []admin.ScheduledJob {
	out := make([]admin.ScheduledJob, len(periodic))
	for i, p := range periodic {
		args, _ := p.args()
		out[i] = admin.ScheduledJob{Kind: args.Kind(), Interval: p.interval}
	}
	return out
}

// Workers are the services the jobs call.
type Workers struct {
	Cleanup     *maintenance.Service
	ResetMailer *accounts.ResetMailer
	// CodeMailer makes and mails the e-mail codes (B9, AU, AP), and tells
	// owners of a changed way to sign in (AP).
	CodeMailer *accounts.CodeMailer
	Invites    *admin.InviteMailer
	// PayX asks PayX about the invoices not known to be paid.
	PayX    PayXChecker
	Storage OwnerPurger
	Sweeper *wardrobe.Sweeper
	Budget  *admin.BudgetWarner
	// Analyses analyse accepted uploads; AnalysisTimeout bounds one
	// attempt (AnalysisTimeout of the vision provider's limit).
	Analyses        Analyser
	AnalysisTimeout time.Duration
	// Rejected removes the rejected uploads kept longer than a week;
	// Abandoned ends the analyses whose job is gone.
	Rejected  RejectedRemover
	Abandoned AbandonedEnder
	// CheckAnalyses analyse purchase checks (BA2; one attempt is bounded
	// by AnalysisTimeout too); Checks removes those kept a week;
	// AbandonedChecks ends the analyses whose job is gone.
	CheckAnalyses   Analyser
	Checks          CheckRemover
	AbandonedChecks AbandonedEnder
	// Answers prepare the stylist's answers and end those whose job is
	// gone; AnswerTimeout bounds one attempt (AnswerTimeout of the
	// stylist's deadline).
	Answers       StylistAnswers
	AnswerTimeout time.Duration
	// Picks make the stylist's choices among generated outfits and end
	// those whose job is gone; PickTimeout bounds one attempt (PickTimeout
	// of the choice's budget).
	Picks       OutfitPicks
	PickTimeout time.Duration
	// Telegram sends the bot's messages of the sign-ins and checks its
	// webhook (TG2).
	Telegram TelegramMessenger
	// Notices sends the bot's notifications (TG3).
	Notices TelegramNotifier
}

// OutfitPicks make the stylist's choices among generated outfits
// (*outfits.Picker).
type OutfitPicks interface {
	Picker
	AbandonedPicksEnder
}

// StylistAnswers prepare the stylist's answers (*stylist.Service).
type StylistAnswers interface {
	Answerer
	AbandonedAnswersEnder
}

// NewClient returns the River client with every worker and periodic job.
func NewClient(pool *pgxpool.Pool, log *slog.Logger, w Workers) (*river.Client[pgx.Tx], error) {
	workers := river.NewWorkers()
	if err := river.AddWorkerSafely(workers, &cleanupWorker{svc: w.Cleanup, log: log}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &resetMailWorker{mailer: w.ResetMailer}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &registerCodeMailWorker{mailer: w.CodeMailer}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &resetCodeMailWorker{mailer: w.CodeMailer}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &signInCodeMailWorker{mailer: w.CodeMailer}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &proofCodeMailWorker{mailer: w.CodeMailer}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &accountMailWorker{mailer: w.CodeMailer}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &inviteMailWorker{mailer: w.Invites}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &purgeImagesWorker{storage: w.Storage, log: log}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &sweepWorker{sweeper: w.Sweeper, log: log}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &budgetCheckWorker{warner: w.Budget, log: log}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &analyseUploadWorker{analyses: w.Analyses, timeout: w.AnalysisTimeout}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &analysePurchaseCheckWorker{analyses: w.CheckAnalyses, timeout: w.AnalysisTimeout}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &rejectedUploadsWorker{
		remover: w.Rejected, abandoned: w.Abandoned, checks: w.Checks, abandonedChecks: w.AbandonedChecks, log: log,
	}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &stylistAnswerWorker{answers: w.Answers, timeout: w.AnswerTimeout}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &abandonedAnswersWorker{ender: w.Answers, picks: w.Picks, log: log}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &outfitPickWorker{picks: w.Picks, timeout: w.PickTimeout}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &telegramSignInWorker{messenger: w.Telegram, log: log}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &telegramCheckWorker{messenger: w.Telegram}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &telegramNoticesWorker{notifier: w.Notices}); err != nil {
		return nil, err
	}
	if err := river.AddWorkerSafely(workers, &payxCheckWorker{checker: w.PayX}); err != nil {
		return nil, err
	}
	return river.NewClient(riverpgxv5.New(pool), &river.Config{
		Schema:       Schema,
		Logger:       log,
		Queues:       map[string]river.QueueConfig{river.QueueDefault: {MaxWorkers: 2}, AnalysisQueue: {MaxWorkers: AnalysisWorkers}, StylistQueue: {MaxWorkers: StylistWorkers}, PickQueue: {MaxWorkers: PickWorkers}, TelegramQueue: {MaxWorkers: TelegramWorkers}, TelegramLinkQueue: {MaxWorkers: TelegramWorkers}, NoticesQueue: {MaxWorkers: 1}, PayXQueue: {MaxWorkers: 1}},
		Workers:      workers,
		PeriodicJobs: periodicJobs(),
	})
}

// periodicJobs are the scheduled jobs as River runs them.
func periodicJobs() []*river.PeriodicJob {
	out := make([]*river.PeriodicJob, len(periodic))
	for i, p := range periodic {
		out[i] = river.NewPeriodicJob(river.PeriodicInterval(p.interval), p.args, &river.PeriodicJobOpts{RunOnStart: true})
	}
	return out
}
