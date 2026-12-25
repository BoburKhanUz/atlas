package heartbeat_test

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

// hangingDB is a database whose writes never answer until their context
// ends.
type hangingDB struct{ writes atomic.Int32 }

func (d *hangingDB) Exec(ctx context.Context, _ string, _ ...any) (pgconn.CommandTag, error) {
	d.writes.Add(1)
	<-ctx.Done()
	return pgconn.CommandTag{}, ctx.Err()
}

func (d *hangingDB) Query(context.Context, string, ...any) (pgx.Rows, error) {
	return nil, errors.New("not used")
}

func (d *hangingDB) QueryRow(context.Context, string, ...any) pgx.Row { return nil }

// The worker stops while a beat is still waiting for the database: the
// goroutine returns at once, not after the write's timeout.
func TestTheHeartbeatStopsWhileABeatHangs(t *testing.T) {
	t.Parallel()
	db := &hangingDB{}
	ctx, cancel := context.WithCancel(context.Background())
	done := heartbeat.Start(ctx, heartbeat.Config{DB: db, Version: "v1", Every: time.Hour, Timeout: time.Hour, Log: slog.New(slog.DiscardHandler)})
	deadline := time.Now().Add(5 * time.Second)
	for db.writes.Load() == 0 {
		if time.Now().After(deadline) {
			t.Fatal("no beat was started")
		}
		time.Sleep(time.Millisecond)
	}
	cancel()
	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("the heartbeat did not stop with its context")
	}
}

// A context that has already ended starts no beat at all.
func TestAnEndedContextStartsNoBeat(t *testing.T) {
	t.Parallel()
	db := &hangingDB{}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	done := heartbeat.Start(ctx, heartbeat.Config{DB: db, Version: "v1", Log: slog.New(slog.DiscardHandler)})
	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("the heartbeat did not stop")
	}
	if n := db.writes.Load(); n != 0 {
		t.Errorf("%d beats after the context ended", n)
	}
}

// countingDB answers every write at once and counts them.
type countingDB struct {
	hangingDB
	done atomic.Int32
}

func (d *countingDB) Exec(context.Context, string, ...any) (pgconn.CommandTag, error) {
	d.done.Add(1)
	return pgconn.CommandTag{}, nil
}

// Once stopped, the heartbeat writes nothing more. (A write the database
// already received may still complete there: that is the database's, not
// the heartbeat's.)
func TestAStoppedHeartbeatWritesNoMore(t *testing.T) {
	t.Parallel()
	db := &countingDB{}
	ctx, cancel := context.WithCancel(context.Background())
	done := heartbeat.Start(ctx, heartbeat.Config{DB: db, Version: "v1", Every: time.Millisecond, Log: slog.New(slog.DiscardHandler)})
	deadline := time.Now().Add(5 * time.Second)
	for db.done.Load() < 3 {
		if time.Now().After(deadline) {
			t.Fatalf("%d beats in 5 s at one a millisecond", db.done.Load())
		}
		time.Sleep(time.Millisecond)
	}
	cancel()
	select {
	case <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("the heartbeat did not stop with its context")
	}
	n := db.done.Load()
	time.Sleep(50 * time.Millisecond)
	if after := db.done.Load(); after != n {
		t.Errorf("%d beats after the heartbeat stopped", after-n)
	}
}
