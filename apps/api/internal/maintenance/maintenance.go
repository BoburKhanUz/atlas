// Package maintenance removes data nothing needs any more, on a schedule
// (the worker runs Cleanup hourly). The rules are the manual Node script's
// (docs/architecture/sessions.md "Operations"), plus expired idempotency keys,
// weather cache rows, rate-limit windows, old active days, SMS and e-mail
// codes a day after they expired (docs/plan/B9.md, B9-email.md), the admin panel's old records
// (docs/plan/B8.md), AI content reports a year after their review
// (docs/plan/R4.md), the numbers of the Telegram bot's updates, the sign-ins
// through it and links to it that were left to expire, and its messages a
// week after they ended (docs/plan/TG-telegram-bot.md); the queries are in
// internal/store/queries.
package maintenance

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/store"
)

// DefaultLockTimeout bounds how long a run waits for a table someone else
// holds: a busy table makes the run give up (and try again next hour)
// instead of blocking sign-ins behind it.
const DefaultLockTimeout = 5 * time.Second

// Report counts what one run removed.
type Report struct {
	SuccessorCiphertextsCleared int64
	RotatedSessionsDeleted      int64
	FamiliesDeleted             int64
	FamilySessionsDeleted       int64
	ExpiredResetLinksDeleted    int64
	OldPhoneCodes               int64
	OldEmailCodes               int64
	ExpiredMethodProofs         int64
	UnsentAccountMails          int64
	ExpiredIdempotencyKeys      int64
	ExpiredWeatherRows          int64
	ExpiredRateLimitBuckets     int64
	OldActiveDays               int64
	OldAuditEntries             int64
	OldAICalls                  int64
	OldClientErrors             int64
	OldOutfitPicksCleared       int64
	OldAiReports                int64
	OldTelegramUpdates          int64
	ExpiredTelegramSignIns      int64
	ExpiredTelegramLinks        int64
	OldTelegramNotices          int64
	EndedAdminSessions          int64
	StalePayXTransactions       int64
	StalePaymentOrders          int64
}

// LogValue writes the counts as one log group.
func (r Report) LogValue() slog.Value {
	return slog.GroupValue(
		slog.Int64("successorCiphertextsCleared", r.SuccessorCiphertextsCleared),
		slog.Int64("rotatedSessionsDeleted", r.RotatedSessionsDeleted),
		slog.Int64("familiesDeleted", r.FamiliesDeleted),
		slog.Int64("familySessionsDeleted", r.FamilySessionsDeleted),
		slog.Int64("expiredResetLinksDeleted", r.ExpiredResetLinksDeleted),
		slog.Int64("oldPhoneCodes", r.OldPhoneCodes),
		slog.Int64("oldEmailCodes", r.OldEmailCodes),
		slog.Int64("expiredMethodProofs", r.ExpiredMethodProofs),
		slog.Int64("unsentAccountMails", r.UnsentAccountMails),
		slog.Int64("expiredIdempotencyKeys", r.ExpiredIdempotencyKeys),
		slog.Int64("expiredWeatherRows", r.ExpiredWeatherRows),
		slog.Int64("expiredRateLimitBuckets", r.ExpiredRateLimitBuckets),
		slog.Int64("oldActiveDays", r.OldActiveDays),
		slog.Int64("oldAuditEntries", r.OldAuditEntries),
		slog.Int64("oldAICalls", r.OldAICalls),
		slog.Int64("oldClientErrors", r.OldClientErrors),
		slog.Int64("oldOutfitPicksCleared", r.OldOutfitPicksCleared),
		slog.Int64("oldAiReports", r.OldAiReports),
		slog.Int64("oldTelegramUpdates", r.OldTelegramUpdates),
		slog.Int64("expiredTelegramSignIns", r.ExpiredTelegramSignIns),
		slog.Int64("expiredTelegramLinks", r.ExpiredTelegramLinks),
		slog.Int64("oldTelegramNotices", r.OldTelegramNotices),
		slog.Int64("endedAdminSessions", r.EndedAdminSessions),
		slog.Int64("stalePayXTransactions", r.StalePayXTransactions),
		slog.Int64("stalePaymentOrders", r.StalePaymentOrders),
	)
}

// Service runs the cleanup.
type Service struct {
	pool        *pgxpool.Pool
	lockTimeout time.Duration
}

// Option configures a Service.
type Option func(*Service)

// WithLockTimeout replaces DefaultLockTimeout (tests use a short one).
func WithLockTimeout(d time.Duration) Option { return func(s *Service) { s.lockTimeout = d } }

// New returns a Service over the pool.
func New(pool *pgxpool.Pool, opts ...Option) *Service {
	s := &Service{pool: pool, lockTimeout: DefaultLockTimeout}
	for _, o := range opts {
		o(s)
	}
	return s
}

// Cleanup runs every rule in one read-committed transaction: either all of
// it happens or, on any error (a lock timeout included), none of it. It
// locks the dead families first, in id order, as the session protocol locks
// a family before its sessions.
func (s *Service) Cleanup(ctx context.Context) (Report, error) {
	var r Report
	err := pgx.BeginTxFunc(ctx, s.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		// SET LOCAL takes no parameters; the value is a duration we format.
		if _, err := tx.Exec(ctx, fmt.Sprintf("SET LOCAL lock_timeout = '%dms'", s.lockTimeout.Milliseconds())); err != nil {
			return fmt.Errorf("set lock timeout: %w", err)
		}
		q := store.New(tx)
		steps := []struct {
			name string
			run  func() error
		}{
			{"lock dead families", func() error { return q.LockDeadFamilies(ctx) }},
			{"clear successor ciphertexts", func() (err error) {
				r.SuccessorCiphertextsCleared, err = q.ClearStaleSuccessorCiphertexts(ctx)
				return err
			}},
			{"delete rotated sessions", func() (err error) {
				r.RotatedSessionsDeleted, err = q.DeleteOldRotatedSessions(ctx)
				return err
			}},
			{"count sessions of dead families", func() (err error) {
				r.FamilySessionsDeleted, err = q.CountSessionsOfDeadFamilies(ctx)
				return err
			}},
			{"delete dead families", func() (err error) {
				r.FamiliesDeleted, err = q.DeleteDeadFamilies(ctx)
				return err
			}},
			{"delete expired reset links", func() (err error) {
				r.ExpiredResetLinksDeleted, err = q.DeleteExpiredResetTokens(ctx)
				return err
			}},
			{"delete old SMS codes", func() (err error) {
				r.OldPhoneCodes, err = q.DeleteOldPhoneCodes(ctx)
				return err
			}},
			{"delete old e-mail codes", func() (err error) {
				r.OldEmailCodes, err = q.DeleteOldEmailCodes(ctx)
				return err
			}},
			{"delete expired method proofs", func() (err error) {
				r.ExpiredMethodProofs, err = q.DeleteExpiredMethodProofs(ctx)
				return err
			}},
			{"delete unsent account mails", func() (err error) {
				r.UnsentAccountMails, err = q.DeleteUnsentAccountMails(ctx)
				return err
			}},
			{"delete expired idempotency keys", func() (err error) {
				r.ExpiredIdempotencyKeys, err = q.DeleteExpiredIdempotencyKeys(ctx)
				return err
			}},
			{"delete expired weather rows", func() (err error) {
				r.ExpiredWeatherRows, err = q.DeleteExpiredWeatherCache(ctx)
				return err
			}},
			{"delete old active days", func() (err error) {
				r.OldActiveDays, err = q.DeleteOldActiveDays(ctx)
				return err
			}},
			{"delete old admin audit entries", func() (err error) {
				r.OldAuditEntries, err = q.DeleteOldAdminAuditEntries(ctx)
				return err
			}},
			{"delete old AI call records", func() (err error) {
				r.OldAICalls, err = q.DeleteOldAICalls(ctx)
				return err
			}},
			{"delete old client error reports", func() (err error) {
				r.OldClientErrors, err = q.DeleteOldClientErrors(ctx)
				return err
			}},
			{"clear old outfit choices", func() (err error) {
				r.OldOutfitPicksCleared, err = q.ClearOldOutfitPicks(ctx)
				return err
			}},
			{"delete old AI content reports", func() (err error) {
				r.OldAiReports, err = q.DeleteOldAiReports(ctx)
				return err
			}},
			{"delete old Telegram updates", func() (err error) {
				r.OldTelegramUpdates, err = q.DeleteOldTelegramUpdates(ctx)
				return err
			}},
			{"delete expired Telegram sign-ins", func() (err error) {
				r.ExpiredTelegramSignIns, err = q.DeleteExpiredTelegramSignIns(ctx)
				return err
			}},
			{"delete expired Telegram links", func() (err error) {
				r.ExpiredTelegramLinks, err = q.DeleteExpiredTelegramLinks(ctx)
				return err
			}},
			{"delete old Telegram notices", func() (err error) {
				r.OldTelegramNotices, err = q.DeleteOldTelegramNotices(ctx)
				return err
			}},
			{"delete ended admin sessions", func() (err error) {
				r.EndedAdminSessions, err = q.DeleteEndedAdminSessions(ctx)
				return err
			}},
			// Before the orders: an order with a transaction stays.
			{"delete stale PayX transactions", func() (err error) {
				r.StalePayXTransactions, err = q.DeleteStalePayXTransactions(ctx)
				return err
			}},
			{"delete stale payment orders", func() (err error) {
				r.StalePaymentOrders, err = q.DeleteStalePaymentOrders(ctx)
				return err
			}},
			// Last: the buckets it locks stay locked until the commit, and a
			// sign-in may be waiting for one.
			{"delete expired rate-limit buckets", func() (err error) {
				r.ExpiredRateLimitBuckets, err = q.DeleteExpiredRateLimitBuckets(ctx)
				return err
			}},
		}
		for _, step := range steps {
			if err := step.run(); err != nil {
				return fmt.Errorf("%s: %w", step.name, describe(err))
			}
		}
		return nil
	})
	if err != nil {
		return Report{}, fmt.Errorf("cleanup: %w", err)
	}
	return r, nil
}

// describe names a lock timeout plainly (SQLSTATE 55P03).
func describe(err error) error {
	var pg *pgconn.PgError
	if errors.As(err, &pg) && pg.Code == "55P03" {
		return fmt.Errorf("lock timeout (a table is busy; the next run retries): %w", err)
	}
	return err
}
