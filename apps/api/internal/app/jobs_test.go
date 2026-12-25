package app

import (
	"context"
	"errors"
	"log/slog"
	"sync/atomic"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"

	"lookly/internal/heartbeat"
)

// beatsDB counts the heartbeat's writes. With slow set, a write takes a
// few milliseconds and, once its context ends, 20 ms more before it
// returns, so a caller that does not wait for the heartbeat returns while
// a write is still in flight; finished counts the writes that returned.
type beatsDB struct {
	writes   atomic.Int32
	finished atomic.Int32
	slow     bool
}

func (d *beatsDB) Exec(ctx context.Context, _ string, _ ...any) (pgconn.CommandTag, error) {
	d.writes.Add(1)
	defer d.finished.Add(1)
	if d.slow {
		select {
		case <-time.After(3 * time.Millisecond):
		case <-ctx.Done():
			time.Sleep(20 * time.Millisecond)
			return pgconn.CommandTag{}, ctx.Err()
		}
	}
	return pgconn.CommandTag{}, nil
}

func (d *beatsDB) Query(context.Context, string, ...any) (pgx.Rows, error) {
	return nil, errors.New("not used")
}

func (d *beatsDB) QueryRow(context.Context, string, ...any) pgx.Row { return nil }

// fakeJobs is River's client: Start takes 50 ms (River pings the
// database first), then fails with startErr; started and stopped say what
// was called; beatsAtStart is how many beats there were when Start
// returned.
type fakeJobs struct {
	db           *beatsDB
	startErr     error
	beatsAtStart int32
	started      atomic.Bool
	stopped      atomic.Bool
}

func (f *fakeJobs) Start(context.Context) error {
	time.Sleep(50 * time.Millisecond)
	f.beatsAtStart = f.db.writes.Load()
	f.started.Store(true)
	return f.startErr
}

func (f *fakeJobs) Stop(context.Context) error {
	f.stopped.Store(true)
	return nil
}

func (f *fakeJobs) StopAndCancel(context.Context) error { return nil }

func beatConfig(db *beatsDB) heartbeat.Config {
	return heartbeat.Config{DB: db, Version: "v1", Every: time.Millisecond, Log: slog.New(slog.DiscardHandler)}
}

// A worker whose job queue does not start never beats: restarted in a
// loop by Compose, it must not look healthy.
func TestAWorkerWhoseJobsDoNotStartWritesNoHeartbeat(t *testing.T) {
	t.Parallel()
	db := &beatsDB{}
	jobs := &fakeJobs{db: db, startErr: errors.New("error making initial connection to database")}
	if code := runJobs(context.Background(), jobs, beatConfig(db), time.Second, slog.New(slog.DiscardHandler)); code != exitFailure {
		t.Fatalf("exit %d, want %d", code, exitFailure)
	}
	// runJobs has returned: the heartbeat, if any, has stopped.
	if n := db.writes.Load(); n != 0 {
		t.Errorf("%d beats though the jobs never started", n)
	}
}

// The heartbeat starts once the jobs did, and has stopped when runJobs
// returns (the worker closes the database after it).
func TestTheHeartbeatStartsAfterTheJobsAndStopsBeforeRunJobsReturns(t *testing.T) {
	t.Parallel()
	db := &beatsDB{slow: true}
	jobs := &fakeJobs{db: db}
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan int, 1)
	go func() { done <- runJobs(ctx, jobs, beatConfig(db), time.Second, slog.New(slog.DiscardHandler)) }()
	deadline := time.Now().Add(5 * time.Second)
	for db.writes.Load() < 3 {
		if time.Now().After(deadline) {
			t.Fatalf("%d beats in 5 s", db.writes.Load())
		}
		time.Sleep(time.Millisecond)
	}
	cancel()
	var code int
	select {
	case code = <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("runJobs did not return after the stop signal")
	}
	if code != 0 || !jobs.started.Load() || !jobs.stopped.Load() {
		t.Errorf("exit %d, started %v, stopped %v", code, jobs.started.Load(), jobs.stopped.Load())
	}
	if jobs.beatsAtStart != 0 {
		t.Errorf("%d beats before the jobs started", jobs.beatsAtStart)
	}
	if started, finished := db.writes.Load(), db.finished.Load(); started != finished {
		t.Errorf("runJobs returned with %d beat(s) still writing", started-finished)
	}
	n := db.writes.Load()
	time.Sleep(20 * time.Millisecond)
	if after := db.writes.Load(); after != n {
		t.Errorf("%d beats after runJobs returned", after-n)
	}
}
