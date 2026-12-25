// Package heartbeat is the worker's sign of life (P0-A, docs/plan/H1-P0.md):
// `lookly worker` writes one row every 30 seconds from a goroutine of its
// own, apart from River, and `lookly health --worker` (the worker
// container's health check) fails when that row is missing or older than
// 120 seconds. Both times are the database's clock (atlas_now()), so the
// containers' clocks do not matter.
package heartbeat

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"lookly/internal/database"
	"lookly/internal/store"
)

const (
	// Interval is how often the worker beats.
	Interval = 30 * time.Second
	// MaxAge is the oldest beat of a live worker: four intervals, so one
	// or two beats lost to a busy database do not mark it down.
	MaxAge = 120 * time.Second
	// writeTimeout bounds one beat.
	writeTimeout = 10 * time.Second
	// maxVersion is the column's limit (WorkerHeartbeat_version_check).
	maxVersion = 100
)

var (
	// ErrMissing: no worker has beaten on this database yet.
	ErrMissing = errors.New("the worker has not written a heartbeat")
	// ErrStale: the last beat is older than MaxAge.
	ErrStale = errors.New("the worker's last heartbeat is too old")
)

// Config is what the heartbeat writes and where.
type Config struct {
	// DB is the database (the worker's pool).
	DB store.DBTX
	// Version is the worker's build, cut to 100 characters.
	Version string
	// Every is the time between beats; 0: Interval.
	Every time.Duration
	// Timeout bounds one beat; 0: 10 seconds.
	Timeout time.Duration
	// Log hears why a beat failed (required).
	Log *slog.Logger
}

// Start beats at once, then every cfg.Every, from a goroutine of its own
// until ctx ends. The channel closes when that goroutine has returned: the
// caller waits for it before closing the database. A beat that fails is
// logged and the next one is tried at its time.
func Start(ctx context.Context, cfg Config) <-chan struct{} {
	if cfg.Every <= 0 {
		cfg.Every = Interval
	}
	if cfg.Timeout <= 0 {
		cfg.Timeout = writeTimeout
	}
	if v := []rune(cfg.Version); len(v) > maxVersion {
		cfg.Version = string(v[:maxVersion])
	}
	done := make(chan struct{})
	go func() {
		defer close(done)
		ticker := time.NewTicker(cfg.Every)
		defer ticker.Stop()
		for ctx.Err() == nil {
			beat(ctx, cfg)
			select {
			case <-ctx.Done():
			case <-ticker.C:
			}
		}
	}()
	return done
}

// beat writes the row once within the timeout.
func beat(ctx context.Context, cfg Config) {
	ctx, cancel := context.WithTimeout(ctx, cfg.Timeout)
	defer cancel()
	if err := store.New(cfg.DB).WriteWorkerHeartbeat(ctx, cfg.Version); err != nil && !errors.Is(context.Cause(ctx), context.Canceled) {
		cfg.Log.Warn("the worker's heartbeat was not written", "err", database.Describe(err))
	}
}

// Beat is the last beat: when, by which build, and how long ago by the
// database's clock.
type Beat struct {
	At      time.Time
	Version string
	Age     time.Duration
}

// Read returns the last beat; ErrMissing when there is none.
func Read(ctx context.Context, db store.DBTX) (Beat, error) {
	rows, err := store.New(db).ReadWorkerHeartbeat(ctx)
	if err != nil {
		return Beat{}, fmt.Errorf("read the worker's heartbeat: %s", database.Describe(err))
	}
	if len(rows) == 0 {
		return Beat{}, ErrMissing
	}
	r := rows[0]
	return Beat{At: r.BeatAt.UTC(), Version: r.Version, Age: time.Duration(r.AgeMs) * time.Millisecond}, nil
}

// Check returns the last beat, and ErrStale with it when it is older than
// MaxAge (ErrMissing with none).
func Check(ctx context.Context, db store.DBTX) (Beat, error) {
	b, err := Read(ctx, db)
	if err != nil {
		return Beat{}, err
	}
	if b.Age > MaxAge {
		return b, fmt.Errorf("%w: written %s ago, by version %s", ErrStale, b.Age.Round(time.Second), b.Version)
	}
	return b, nil
}
