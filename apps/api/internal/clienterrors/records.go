package clienterrors

import (
	"context"
	"log/slog"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/database"
	"lookly/internal/store"
)

// writeTimeout bounds the write of one request's reports.
const writeTimeout = 2 * time.Second

// Records stores the reports for the admin panel's error statistics (P1.3,
// docs/plan/P1-admin-insights.md): the texts of the log line, no stack, no
// user. The cleanup deletes them after 90 days.
type Records struct {
	pool *pgxpool.Pool
	log  *slog.Logger
}

// NewRecords is a Records.
func NewRecords(pool *pgxpool.Pool, log *slog.Logger) *Records {
	return &Records{pool: pool, log: log}
}

// stored is what is kept of a report: the log line's fields (clean), the
// stack left out.
func stored(r Report) store.InsertClientErrorParams {
	c := clean(r)
	return store.InsertClientErrorParams{
		Platform: c.Platform, Kind: c.Kind, Fatal: c.Fatal, AppVersion: c.AppVersion, OsVersion: c.OSVersion,
		ErrorType: c.ErrorType, Message: c.Message, Route: c.Route, OccurredAt: c.OccurredAt,
	}
}

// StoreReports writes one request's reports in one transaction. They were
// logged already, so the write does not stop when the request's context
// does; it waits at most writeTimeout, and a write that fails is logged and
// the request goes on.
func (r *Records) StoreReports(ctx context.Context, reports []Report) {
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), writeTimeout)
	defer cancel()
	err := pgx.BeginTxFunc(ctx, r.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		q := store.New(tx)
		for _, report := range reports {
			if err := q.InsertClientError(ctx, stored(report)); err != nil {
				return err
			}
		}
		return nil
	})
	if err != nil {
		r.log.ErrorContext(ctx, "client error reports could not be stored", "reports", len(reports), "err", database.Describe(err))
	}
}
