//go:build integration

package heartbeat_test

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/dbtest"
	"lookly/internal/heartbeat"
	"lookly/migrations"
)

func migrated(t *testing.T) *pgxpool.Pool {
	t.Helper()
	pool := dbtest.Empty(t)
	if err := migrations.Apply(context.Background(), pool); err != nil {
		t.Fatal(err)
	}
	dbtest.InstallTestClock(t, pool)
	return pool
}

// stored is the row as it is: its time and version, ok false with none.
func stored(t *testing.T, pool *pgxpool.Pool) (time.Time, string, bool) {
	t.Helper()
	var at time.Time
	var version string
	err := pool.QueryRow(context.Background(), `SELECT "beatAt", version FROM "WorkerHeartbeat"`).Scan(&at, &version)
	if err != nil {
		return time.Time{}, "", false
	}
	return at.UTC(), version, true
}

func waitFor(t *testing.T, what string, cond func() bool) {
	t.Helper()
	deadline := time.Now().Add(10 * time.Second)
	for !cond() {
		if time.Now().After(deadline) {
			t.Fatalf("timed out waiting for %s", what)
		}
		time.Sleep(10 * time.Millisecond)
	}
}

func stopped(t *testing.T, done <-chan struct{}) {
	t.Helper()
	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("the heartbeat did not stop with its context")
	}
}

var t0 = time.Date(2026, 12, 25, 10, 0, 0, 0, time.UTC)

func TestTheWorkerBeatsAtOnceAndThenEveryInterval(t *testing.T) {
	t.Parallel()
	pool := migrated(t)
	dbtest.SetClock(t, pool, t0)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	done := heartbeat.Start(ctx, heartbeat.Config{DB: pool, Version: "1.4.0+abc123", Every: 20 * time.Millisecond, Log: slog.New(slog.DiscardHandler)})
	waitFor(t, "the first beat", func() bool {
		at, version, ok := stored(t, pool)
		return ok && at.Equal(t0) && version == "1.4.0+abc123"
	})
	// The next beats move the same row on.
	later := t0.Add(31 * time.Second)
	dbtest.SetClock(t, pool, later)
	waitFor(t, "a later beat", func() bool {
		at, _, ok := stored(t, pool)
		return ok && at.Equal(later)
	})
	var rows int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM "WorkerHeartbeat"`).Scan(&rows); err != nil || rows != 1 {
		t.Errorf("%d rows, %v; want 1", rows, err)
	}
	cancel()
	stopped(t, done)
}

// The column counts characters (char_length): a version is cut to 100 of
// them, whatever their size in bytes.
func TestAVersionLongerThanTheColumnStillBeats(t *testing.T) {
	t.Parallel()
	for name, c := range map[string]struct{ version, stored string }{
		"ASCII":       {strings.Repeat("v", 150), strings.Repeat("v", 100)},
		"two bytes":   {strings.Repeat("ö", 150), strings.Repeat("ö", 100)},
		"four bytes":  {strings.Repeat("😀", 101), strings.Repeat("😀", 100)},
		"exactly 100": {strings.Repeat("ў", 100), strings.Repeat("ў", 100)},
	} {
		t.Run(name, func(t *testing.T) {
			t.Parallel()
			pool := migrated(t)
			ctx, cancel := context.WithCancel(context.Background())
			defer cancel()
			done := heartbeat.Start(ctx, heartbeat.Config{DB: pool, Version: c.version, Every: time.Hour, Log: slog.New(slog.DiscardHandler)})
			waitFor(t, "the beat", func() bool {
				_, version, ok := stored(t, pool)
				return ok && version == c.stored
			})
			cancel()
			stopped(t, done)
		})
	}
}

func TestCheckTellsAFreshBeatFromAStaleOrMissingOne(t *testing.T) {
	t.Parallel()
	pool := migrated(t)
	ctx := context.Background()

	if _, err := heartbeat.Check(ctx, pool); !errors.Is(err, heartbeat.ErrMissing) {
		t.Fatalf("no beat yet: %v, want ErrMissing", err)
	}

	if _, err := pool.Exec(ctx, `INSERT INTO "WorkerHeartbeat" ("beatAt", version) VALUES ($1, 'v9')`, t0); err != nil {
		t.Fatal(err)
	}
	for _, c := range []struct {
		name  string
		now   time.Time
		age   time.Duration
		stale bool
	}{
		{"just written", t0, 0, false},
		{"one interval old", t0.Add(30 * time.Second), 30 * time.Second, false},
		{"exactly 120 s old", t0.Add(120 * time.Second), 120 * time.Second, false},
		{"120.001 s old", t0.Add(120*time.Second + time.Millisecond), 120*time.Second + time.Millisecond, true},
		{"a day old", t0.Add(24 * time.Hour), 24 * time.Hour, true},
	} {
		dbtest.SetClock(t, pool, c.now)
		beat, err := heartbeat.Check(ctx, pool)
		if got := errors.Is(err, heartbeat.ErrStale); got != c.stale || (!c.stale && err != nil) {
			t.Errorf("%s: %v, want stale %v", c.name, err, c.stale)
		}
		if beat.Age != c.age || !beat.At.Equal(t0) || beat.Version != "v9" {
			t.Errorf("%s: %+v, want age %s at %s, version v9", c.name, beat, c.age, t0)
		}
	}
}

func TestCheckFailsWhenTheDatabaseCannotBeReached(t *testing.T) {
	t.Parallel()
	pool, err := pgxpool.New(context.Background(), "postgresql://nobody@127.0.0.1:1/none?sslmode=disable&connect_timeout=2")
	if err != nil {
		t.Fatal(err)
	}
	defer pool.Close()
	_, err = heartbeat.Check(context.Background(), pool)
	if err == nil || errors.Is(err, heartbeat.ErrMissing) || errors.Is(err, heartbeat.ErrStale) {
		t.Fatalf("%v, want a read error", err)
	}
}

func TestAFailedBeatIsLoggedAndTheNextOneIsWritten(t *testing.T) {
	t.Parallel()
	pool := migrated(t)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	// The table is locked: the beat waits for its timeout, then fails.
	holder, err := pool.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	// Released on a failure too, so the pool can close.
	defer func() { _ = holder.Rollback(context.Background()) }() // moot once rolled back below
	if _, err := holder.Exec(ctx, `LOCK TABLE "WorkerHeartbeat" IN ACCESS EXCLUSIVE MODE`); err != nil {
		t.Fatal(err)
	}
	var log syncBuffer
	done := heartbeat.Start(ctx, heartbeat.Config{
		DB: pool, Version: "v1", Every: 20 * time.Millisecond, Timeout: 50 * time.Millisecond, Log: slog.New(slog.NewJSONHandler(&log, nil)),
	})
	waitFor(t, "the failure in the log", func() bool { return strings.Contains(log.String(), "the worker's heartbeat was not written") })
	if err := holder.Rollback(ctx); err != nil {
		t.Fatal(err)
	}
	waitFor(t, "a beat once the table is free", func() bool { _, _, ok := stored(t, pool); return ok })
	cancel()
	stopped(t, done)
}

type syncBuffer struct {
	mu sync.Mutex
	b  bytes.Buffer
}

func (s *syncBuffer) Write(p []byte) (int, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.b.Write(p)
}

func (s *syncBuffer) String() string {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.b.String()
}
