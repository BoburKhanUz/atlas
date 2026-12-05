// Package aicalls keeps a record of every AI provider call and every colour
// analysis (B8.4, docs/plan/B8.md): time, part, provider, model, outcome,
// error code, time taken, tokens and cost. No user and no text (least data). The AI centre
// and the budget read them. They are kept 13 months (the scheduled cleanup
// of B8.7). The mock is no provider and leaves none.
package aicalls

import (
	"context"
	"errors"
	"log/slog"
	"math"
	"strconv"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/ai"
	"lookly/internal/database"
	"lookly/internal/store"
)

// writeTimeout bounds the write of one record.
const writeTimeout = 2 * time.Second

// Recorder writes one record per call it is told of (an ai.Recorder).
type Recorder struct {
	pool *pgxpool.Pool
	log  *slog.Logger
}

// New is a Recorder.
func New(pool *pgxpool.Pool, log *slog.Logger) *Recorder {
	return &Recorder{pool: pool, log: log}
}

// Outcomes of a record: the call succeeded, ran past its time limit, or
// failed otherwise (the error code says how).
const (
	OutcomeOK      = "ok"
	OutcomeTimeout = "timeout"
	OutcomeError   = "error"
)

// RecordCall writes the call's record. The call happened whatever became
// of the request, so the write does not stop when the request's context
// does; it waits at most writeTimeout (it runs inside the request), and a
// write that fails is logged and the request goes on.
func (r *Recorder) RecordCall(ctx context.Context, record ai.CallRecord) {
	fields := record.Fields()
	params := store.InsertAiCallParams{
		Feature: string(record.Feature), Provider: record.Provider, Model: record.Model, Outcome: OutcomeOK,
		LatencyMs:   int32(min(fields.LatencyMs, math.MaxInt32)),
		InputTokens: tokens(record.Usage.InputTokens), OutputTokens: tokens(record.Usage.OutputTokens),
	}
	if !fields.Success {
		params.Outcome = OutcomeError
		code := fields.ErrorCode
		// The provider client calls any ended context "cancelled"; one a time
		// limit of ours ended (the feature's or the request's) is a timeout,
		// not the user leaving. The monitoring's line keeps the client's word.
		if code == string(ai.Cancelled) && errors.Is(ctx.Err(), context.DeadlineExceeded) {
			code = string(ai.Timeout)
		}
		if code == string(ai.Timeout) {
			params.Outcome = OutcomeTimeout
		}
		params.ErrorCode = &code
	}
	if cost := fields.CostUSD; cost != nil {
		text := strconv.FormatFloat(*cost, 'f', 6, 64)
		params.CostUsd = &text
	}
	ctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), writeTimeout)
	defer cancel()
	if err := store.New(r.pool).InsertAiCall(ctx, params); err != nil {
		r.log.ErrorContext(ctx, "ai call record could not be written", "feature", params.Feature, "outcome", params.Outcome, "err", database.Describe(err))
	}
}

// tokens is a token count as stored: nil when not reported, else rounded
// and held to the column's range.
func tokens(n *float64) *int32 {
	if n == nil || math.IsNaN(*n) || *n < 0 {
		return nil
	}
	v := int32(min(math.Round(*n), math.MaxInt32))
	return &v
}
