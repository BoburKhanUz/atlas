package jobs

import (
	"context"
	"errors"
	"testing"
	"time"

	"github.com/riverqueue/river"
	"github.com/riverqueue/river/rivertype"
)

type pickCall struct {
	pickID string
	last   bool
}

type fakePicks struct {
	calls []pickCall
	err   error
	limit int
	ended int
}

func (f *fakePicks) Pick(_ context.Context, pickID string, last bool) error {
	f.calls = append(f.calls, pickCall{pickID, last})
	return f.err
}

func (f *fakePicks) EndAbandonedPicks(_ context.Context, limit int) (int, error) {
	f.limit = limit
	return f.ended, f.err
}

// The choice's job runs in its own queue with two attempts, tells the picker
// which attempt is its last, and passes a failure on for River to try again.
func TestTheChoicesJobNamesItsLastAttempt(t *testing.T) {
	t.Parallel()
	if got := (OutfitPickArgs{}).InsertOpts(); got.MaxAttempts != 2 || got.Queue != PickQueue {
		t.Fatalf("insert options %+v", got)
	}
	if (OutfitPickArgs{}).Kind() != "outfit_pick" {
		t.Fatalf("kind %q: the end of abandoned choices reads this name", (OutfitPickArgs{}).Kind())
	}
	for _, tc := range []struct {
		attempt, max int
		last         bool
	}{{1, 2, false}, {2, 2, true}, {3, 2, true}} {
		picks := &fakePicks{}
		w := &outfitPickWorker{picks: picks, timeout: time.Minute}
		job := &river.Job[OutfitPickArgs]{JobRow: &rivertype.JobRow{ID: 1, Attempt: tc.attempt, MaxAttempts: tc.max}, Args: OutfitPickArgs{PickID: "p1"}}
		if err := w.Work(context.Background(), job); err != nil {
			t.Fatal(err)
		}
		if len(picks.calls) != 1 || picks.calls[0] != (pickCall{"p1", tc.last}) {
			t.Errorf("attempt %d of %d: %+v", tc.attempt, tc.max, picks.calls)
		}
		if w.Timeout(job) != time.Minute {
			t.Errorf("timeout %s", w.Timeout(job))
		}
	}
	failed := errors.New("provider down")
	w := &outfitPickWorker{picks: &fakePicks{err: failed}}
	if err := w.Work(context.Background(), &river.Job[OutfitPickArgs]{JobRow: &rivertype.JobRow{ID: 1, Attempt: 1, MaxAttempts: 2}}); !errors.Is(err, failed) {
		t.Errorf("error %v", err)
	}
	if got := PickTimeout(25 * time.Second); got != 35*time.Second {
		t.Errorf("an attempt's bound for a 25 s budget: %s", got)
	}
}
