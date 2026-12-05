package jobs

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/riverqueue/river"
	"github.com/riverqueue/river/riverdriver/riverpgxv5"

	"lookly/internal/accounts"
	"lookly/internal/admin"
)

// resetMailMaxAttempts bounds the attempts at one reset mail: River's
// backoff puts the fourth about two minutes after the first, well inside
// the time a request stays worth answering (accounts.ResetRequestMaxAge).
const resetMailMaxAttempts = 4

// ResetMailArgs is the job that makes a password reset link and e-mails
// it. It carries the user's id, never an address: an address without an
// account is queued with no id, and that job does nothing.
type ResetMailArgs struct {
	UserID string `json:"userId"`
}

// Kind names the job in River's tables.
func (ResetMailArgs) Kind() string { return "password_reset_mail" }

// InsertOpts are the job's own defaults.
func (ResetMailArgs) InsertOpts() river.InsertOpts {
	return river.InsertOpts{MaxAttempts: resetMailMaxAttempts}
}

type resetMailWorker struct {
	river.WorkerDefaults[ResetMailArgs]
	mailer *accounts.ResetMailer
}

// Work makes and sends one link. An error makes River retry it with backoff.
func (w *resetMailWorker) Work(ctx context.Context, job *river.Job[ResetMailArgs]) error {
	return w.mailer.Send(ctx, job.Args.UserID, job.CreatedAt)
}

// Timeout bounds one attempt (River cancels it after this).
func (w *resetMailWorker) Timeout(*river.Job[ResetMailArgs]) time.Duration { return time.Minute }

// inviteMailMaxAttempts bounds the attempts at one invite e-mail, as the
// reset mail's: an invite that cannot leave in a few minutes is better
// sent again from the Adminlar page than late.
const inviteMailMaxAttempts = 4

// InviteMailArgs is the job that makes an admin's invite link and e-mails
// it (B8.7e). It carries the admin's id only: the link is made by the job
// and never stored in the queue.
type InviteMailArgs struct {
	AdminID string `json:"adminId"`
}

// Kind names the job in River's tables.
func (InviteMailArgs) Kind() string { return "admin_invite_mail" }

// InsertOpts are the job's own defaults.
func (InviteMailArgs) InsertOpts() river.InsertOpts {
	return river.InsertOpts{MaxAttempts: inviteMailMaxAttempts}
}

type inviteMailWorker struct {
	river.WorkerDefaults[InviteMailArgs]
	mailer *admin.InviteMailer
}

// Work makes and sends one link. An error makes River retry it with backoff.
func (w *inviteMailWorker) Work(ctx context.Context, job *river.Job[InviteMailArgs]) error {
	return w.mailer.Send(ctx, job.Args.AdminID)
}

// Timeout bounds one attempt (River cancels it after this).
func (w *inviteMailWorker) Timeout(*river.Job[InviteMailArgs]) time.Duration { return time.Minute }

// PurgeImagesArgs is the job that removes everything stored for a user
// whose account was deleted. It is queued in the deletion's transaction and
// tried until it succeeds (River's default: 25 attempts over about three
// weeks, then it is kept as discarded for the operator to see).
type PurgeImagesArgs struct {
	UserID string `json:"userId"`
}

// Kind names the job in River's tables.
func (PurgeImagesArgs) Kind() string { return "account_purge_images" }

// OwnerPurger removes everything stored for an owner (the storage driver).
type OwnerPurger interface {
	DeleteOwner(ctx context.Context, owner string) error
}

type purgeImagesWorker struct {
	river.WorkerDefaults[PurgeImagesArgs]
	storage OwnerPurger
	log     *slog.Logger
}

// Work removes the user's images. Repeating it is harmless.
func (w *purgeImagesWorker) Work(ctx context.Context, job *river.Job[PurgeImagesArgs]) error {
	if err := w.storage.DeleteOwner(ctx, job.Args.UserID); err != nil {
		return err
	}
	w.log.InfoContext(ctx, "images of a deleted account removed", "jobId", job.ID, "userId", job.Args.UserID)
	return nil
}

// Timeout bounds one attempt (River cancels it after this).
func (w *purgeImagesWorker) Timeout(*river.Job[PurgeImagesArgs]) time.Duration {
	return 5 * time.Minute
}

// Queue puts jobs into the queue. The API server uses it: it works no jobs
// itself (`lookly worker` does).
type Queue struct {
	client *river.Client[pgx.Tx]
}

// NewQueue returns a Queue over the pool. River's tables must exist
// (`lookly migrate river`) by the time a job is queued.
func NewQueue(pool *pgxpool.Pool, log *slog.Logger) (*Queue, error) {
	client, err := river.NewClient(riverpgxv5.New(pool), &river.Config{Schema: Schema, Logger: log})
	if err != nil {
		return nil, err
	}
	return &Queue{client: client}, nil
}

// ResetMail queues the making and sending of a reset link for the user
// ("" for nobody).
func (q *Queue) ResetMail(ctx context.Context, userID string) error {
	_, err := q.client.Insert(ctx, ResetMailArgs{UserID: userID}, nil)
	return explain(err)
}

// PurgeImagesTx queues, inside tx, the removal of everything stored for the
// user: the job exists if and only if tx commits.
func (q *Queue) PurgeImagesTx(ctx context.Context, tx pgx.Tx, userID string) error {
	_, err := q.client.InsertTx(ctx, tx, PurgeImagesArgs{UserID: userID}, nil)
	return explain(err)
}

// InviteMailTx queues, inside tx, the making and sending of an admin's
// invite link: the job exists if and only if tx commits.
func (q *Queue) InviteMailTx(ctx context.Context, tx pgx.Tx, adminID string) error {
	_, err := q.client.InsertTx(ctx, tx, InviteMailArgs{AdminID: adminID}, nil)
	return explain(err)
}

// explain says what to run when a job could not be queued because River's
// tables are not there: the server starts without them (and without the
// database), so this is where the operator learns of it.
func explain(err error) error {
	var pg *pgconn.PgError
	if errors.As(err, &pg) && (pg.Code == "42P01" || pg.Code == "3F000") { // undefined table, undefined schema
		return fmt.Errorf("river's tables are missing: run `lookly migrate river` first: %w", err)
	}
	return err
}
