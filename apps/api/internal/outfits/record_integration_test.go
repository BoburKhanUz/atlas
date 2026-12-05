//go:build integration

package outfits

import (
	"bytes"
	"context"
	"log/slog"
	"strings"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/dbtest"
	"lookly/migrations"
)

// recordWorld is a migrated database with the test clock at at, one user,
// and a Service that logs to log.
func recordWorld(t *testing.T, at time.Time) (*pgxpool.Pool, *Service, *bytes.Buffer) {
	t.Helper()
	ctx := context.Background()
	pool := dbtest.Empty(t)
	if err := migrations.Apply(ctx, pool); err != nil {
		t.Fatal(err)
	}
	dbtest.InstallTestClock(t, pool)
	dbtest.SetClock(t, pool, at)
	if _, err := pool.Exec(ctx, `INSERT INTO "User" (id, email, "passwordHash", "updatedAt") VALUES ('u1', 'u1@test.local', 'x', now())`); err != nil {
		t.Fatal(err)
	}
	var log bytes.Buffer
	return pool, &Service{pool: pool, log: slog.New(slog.NewJSONHandler(&log, nil))}, &log
}

// The candidates were made whatever became of the request: a request that
// ended (the user left) still leaves its record, at the database clock's
// instant whatever time zone the session reads clocks in.
func TestARecordIsWrittenAfterTheRequestEndsAtTheDatabaseClock(t *testing.T) {
	t.Parallel()
	at := time.Date(2026, 12, 5, 7, 30, 0, 0, time.UTC)
	pool, _, log := recordWorld(t, at)
	cfg, err := pgxpool.ParseConfig(dbtest.URL(pool))
	if err != nil {
		t.Fatal(err)
	}
	cfg.ConnConfig.RuntimeParams["timezone"] = "Asia/Tashkent"
	tashkent, err := pgxpool.NewWithConfig(context.Background(), cfg)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(tashkent.Close)
	s := &Service{pool: tashkent, log: slog.New(slog.NewJSONHandler(log, nil))}

	ended, cancel := context.WithCancel(context.Background())
	cancel()
	work := "work"
	s.record(ended, "u1", &work, 3)
	var got time.Time
	var occasion string
	var n int
	if err := pool.QueryRow(context.Background(), `SELECT at, occasion, outfits FROM "OutfitGeneration"`).Scan(&got, &occasion, &n); err != nil {
		t.Fatalf("no record after the request ended: %v (log: %s)", err, log.String())
	}
	if !got.Equal(at) || occasion != "work" || n != 3 {
		t.Errorf("record at %s, %s, %d; want %s, work, 3", got.UTC(), occasion, n, at)
	}
}

// A write the database holds up gives up after about 2 s, logged, so the
// user's request is not held longer.
func TestAHeldUpRecordGivesUp(t *testing.T) {
	t.Parallel()
	pool, s, log := recordWorld(t, time.Date(2026, 12, 5, 7, 30, 0, 0, time.UTC))
	ctx := context.Background()
	tx, err := pool.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = tx.Rollback(ctx) }()
	// Should the write not give up, the lock is let go after 6 s and the
	// test fails on the time taken instead of hanging.
	release := time.AfterFunc(6*time.Second, func() { _ = tx.Rollback(ctx) })
	defer release.Stop()
	if _, err := tx.Exec(ctx, `LOCK TABLE "OutfitGeneration" IN ACCESS EXCLUSIVE MODE`); err != nil {
		t.Fatal(err)
	}
	started := time.Now()
	s.record(ctx, "u1", nil, 2)
	if took := time.Since(started); took < 1500*time.Millisecond || took > 4*time.Second {
		t.Errorf("the held-up write took %s, want about 2 s", took)
	}
	if !strings.Contains(log.String(), "outfit generation record could not be written") || !strings.Contains(log.String(), `"err":"timed out"`) {
		t.Errorf("not logged:\n%s", log.String())
	}
}
