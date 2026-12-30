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
	"lookly/internal/i18n"
	"lookly/internal/mail"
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

// codeMailMaxAttempts bounds the attempts at one e-mail code: River's
// backoff puts the fourth about two minutes after the first, inside the
// time a code works (accounts.EmailCodeRequestMaxAge).
const codeMailMaxAttempts = 4

// RegisterCodeMailArgs is the job that makes a registration code and
// e-mails it (B9, docs/plan/B9-email.md). It carries the id of the
// address's code row, never the address, and never the code: the job makes
// the code and stores only its hash. Language is the request's (B10); a
// job queued before it has none and mails in Uzbek.
type RegisterCodeMailArgs struct {
	CodeID   string `json:"codeId"`
	Language string `json:"language,omitempty"`
}

// Kind names the job in River's tables.
func (RegisterCodeMailArgs) Kind() string { return "register_code_mail" }

// InsertOpts are the job's own defaults.
func (RegisterCodeMailArgs) InsertOpts() river.InsertOpts {
	return river.InsertOpts{MaxAttempts: codeMailMaxAttempts}
}

type registerCodeMailWorker struct {
	river.WorkerDefaults[RegisterCodeMailArgs]
	mailer *accounts.CodeMailer
}

// Work makes and sends one code. An error makes River retry it with
// backoff, except a recipient the mail server refused for good.
func (w *registerCodeMailWorker) Work(ctx context.Context, job *river.Job[RegisterCodeMailArgs]) error {
	return codeMailOutcome(w.mailer.SendRegisterCode(ctx, job.Args.CodeID, i18n.Lang(job.Args.Language), job.CreatedAt))
}

// codeMailOutcome cancels a code job whose recipient the mail server
// refused for good (a 5xx reply to RCPT): each retry would make another
// code for an address that cannot receive it.
func codeMailOutcome(err error) error {
	if err != nil && mail.RecipientRefusedForGood(err) {
		return river.JobCancel(err)
	}
	return err
}

// Timeout bounds one attempt (River cancels it after this).
func (w *registerCodeMailWorker) Timeout(*river.Job[RegisterCodeMailArgs]) time.Duration {
	return time.Minute
}

// ResetCodeMailArgs is the job that makes a password reset code and
// e-mails it (B9). Like ResetMailArgs it carries the user's id, never an
// address: an address without an account is queued with no id, and that
// job does nothing.
type ResetCodeMailArgs struct {
	UserID string `json:"userId"`
}

// Kind names the job in River's tables.
func (ResetCodeMailArgs) Kind() string { return "password_reset_code_mail" }

// InsertOpts are the job's own defaults.
func (ResetCodeMailArgs) InsertOpts() river.InsertOpts {
	return river.InsertOpts{MaxAttempts: codeMailMaxAttempts}
}

type resetCodeMailWorker struct {
	river.WorkerDefaults[ResetCodeMailArgs]
	mailer *accounts.CodeMailer
}

// Work makes and sends one code, as registerCodeMailWorker does.
func (w *resetCodeMailWorker) Work(ctx context.Context, job *river.Job[ResetCodeMailArgs]) error {
	return codeMailOutcome(w.mailer.SendResetCode(ctx, job.Args.UserID, job.CreatedAt))
}

// Timeout bounds one attempt (River cancels it after this).
func (w *resetCodeMailWorker) Timeout(*river.Job[ResetCodeMailArgs]) time.Duration {
	return time.Minute
}

// SignInCodeMailArgs is the job that makes the code of a sign-in or link
// code row and e-mails it (AU, docs/plan/AU-one-sign-in.md). Like
// RegisterCodeMailArgs it carries the row's id and the request's language,
// never the address or the code; which of the two the code is for is in the
// row.
type SignInCodeMailArgs struct {
	CodeID   string `json:"codeId"`
	Language string `json:"language"`
}

// Kind names the job in River's tables.
func (SignInCodeMailArgs) Kind() string { return "sign_in_code_mail" }

// InsertOpts are the job's own defaults.
func (SignInCodeMailArgs) InsertOpts() river.InsertOpts {
	return river.InsertOpts{MaxAttempts: codeMailMaxAttempts}
}

type signInCodeMailWorker struct {
	river.WorkerDefaults[SignInCodeMailArgs]
	mailer *accounts.CodeMailer
}

// Work makes and sends one code, as registerCodeMailWorker does.
func (w *signInCodeMailWorker) Work(ctx context.Context, job *river.Job[SignInCodeMailArgs]) error {
	return codeMailOutcome(w.mailer.SendSignInCode(ctx, job.Args.CodeID, i18n.Lang(job.Args.Language), job.CreatedAt))
}

// Timeout bounds one attempt (River cancels it after this).
func (w *signInCodeMailWorker) Timeout(*river.Job[SignInCodeMailArgs]) time.Duration {
	return time.Minute
}

// ProofCodeMailArgs is the job that makes the e-mailed code of a proof's row
// and mails it (AP, docs/plan/AP-account-protection.md), as
// SignInCodeMailArgs.
type ProofCodeMailArgs struct {
	ProofID  string `json:"proofId"`
	Language string `json:"language"`
}

// Kind names the job in River's tables.
func (ProofCodeMailArgs) Kind() string { return "proof_code_mail" }

// InsertOpts are the job's own defaults.
func (ProofCodeMailArgs) InsertOpts() river.InsertOpts {
	return river.InsertOpts{MaxAttempts: codeMailMaxAttempts}
}

type proofCodeMailWorker struct {
	river.WorkerDefaults[ProofCodeMailArgs]
	mailer *accounts.CodeMailer
}

// Work makes and sends one code, as registerCodeMailWorker does.
func (w *proofCodeMailWorker) Work(ctx context.Context, job *river.Job[ProofCodeMailArgs]) error {
	return codeMailOutcome(w.mailer.SendProofCode(ctx, job.Args.ProofID, i18n.Lang(job.Args.Language), job.CreatedAt))
}

// Timeout bounds one attempt (River cancels it after this).
func (w *proofCodeMailWorker) Timeout(*river.Job[ProofCodeMailArgs]) time.Duration {
	return time.Minute
}

// accountMailMaxAttempts bounds the attempts at one mail about a change of an
// account: River's backoff puts the tenth about four hours after the first,
// inside the day its row is kept.
const accountMailMaxAttempts = 10

// AccountMailArgs is the job that mails an account's owner that a way to sign
// in changed (AP). It carries the id of the mail's row, never the address.
type AccountMailArgs struct {
	MailID string `json:"mailId"`
}

// Kind names the job in River's tables.
func (AccountMailArgs) Kind() string { return "account_mail" }

// InsertOpts are the job's own defaults.
func (AccountMailArgs) InsertOpts() river.InsertOpts {
	return river.InsertOpts{MaxAttempts: accountMailMaxAttempts}
}

type accountMailWorker struct {
	river.WorkerDefaults[AccountMailArgs]
	mailer *accounts.CodeMailer
}

// Work sends one mail. An error makes River retry it with backoff, except a
// recipient the mail server refused for good.
func (w *accountMailWorker) Work(ctx context.Context, job *river.Job[AccountMailArgs]) error {
	return codeMailOutcome(w.mailer.SendAccountMail(ctx, job.Args.MailID))
}

// Timeout bounds one attempt (River cancels it after this).
func (w *accountMailWorker) Timeout(*river.Job[AccountMailArgs]) time.Duration { return time.Minute }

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

// RegisterCodeMailTx queues, inside tx, the making and sending of the
// registration code of a code row in lang: the job exists if and only if
// tx commits.
func (q *Queue) RegisterCodeMailTx(ctx context.Context, tx pgx.Tx, codeID string, lang i18n.Lang) error {
	_, err := q.client.InsertTx(ctx, tx, RegisterCodeMailArgs{CodeID: codeID, Language: string(lang)}, nil)
	return explain(err)
}

// ResetCodeMail queues the making and sending of a password reset code for
// the user ("" for nobody).
func (q *Queue) ResetCodeMail(ctx context.Context, userID string) error {
	_, err := q.client.Insert(ctx, ResetCodeMailArgs{UserID: userID}, nil)
	return explain(err)
}

// SignInCodeMailTx queues, inside tx, the making and sending of the code of
// a sign-in or link code row in lang: the job exists if and only if tx
// commits.
func (q *Queue) SignInCodeMailTx(ctx context.Context, tx pgx.Tx, codeID string, lang i18n.Lang) error {
	_, err := q.client.InsertTx(ctx, tx, SignInCodeMailArgs{CodeID: codeID, Language: string(lang)}, nil)
	return explain(err)
}

// ProofCodeMailTx queues, inside tx, the making and sending of the e-mailed
// code of a proof's row in lang: the job exists if and only if tx commits.
func (q *Queue) ProofCodeMailTx(ctx context.Context, tx pgx.Tx, proofID string, lang i18n.Lang) error {
	_, err := q.client.InsertTx(ctx, tx, ProofCodeMailArgs{ProofID: proofID, Language: string(lang)}, nil)
	return explain(err)
}

// AccountMailTx queues, inside tx, the sending of a mail about a changed way
// to sign in: the job exists if and only if tx commits.
func (q *Queue) AccountMailTx(ctx context.Context, tx pgx.Tx, mailID string) error {
	_, err := q.client.InsertTx(ctx, tx, AccountMailArgs{MailID: mailID}, nil)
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
