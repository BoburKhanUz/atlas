package jobs

import (
	"context"
	"errors"
	"log/slog"
	"testing"
	"time"

	"github.com/riverqueue/river"
	"github.com/riverqueue/river/rivertype"
)

type tidyPart struct {
	limit int
	err   error
}

func (p *tidyPart) RemoveRejected(_ context.Context, limit int) (int, error) {
	p.limit = limit
	return 0, p.err
}

func (p *tidyPart) EndAbandoned(_ context.Context, limit int) (int, error) {
	p.limit = limit
	return 0, p.err
}

func (p *tidyPart) RemoveExpiredChecks(_ context.Context, limit int) (int, error) {
	p.limit = limit
	return 0, p.err
}

// The hourly tidying runs every part (the uploads' and the purchase
// checks'), each with the run's limit, and fails with every part's error,
// so that one failing part never stops the others.
func TestTheHourlyTidyingRunsEveryPart(t *testing.T) {
	t.Parallel()
	failed := errors.New("part failed")
	for failing := -1; failing < 4; failing++ {
		parts := []*tidyPart{{}, {}, {}, {}}
		if failing >= 0 {
			parts[failing].err = failed
		}
		w := &rejectedUploadsWorker{
			abandoned: parts[0], remover: parts[1], abandonedChecks: parts[2], checks: parts[3], log: slog.New(slog.DiscardHandler),
		}
		err := w.Work(context.Background(), &river.Job[RejectedUploadsArgs]{JobRow: &rivertype.JobRow{ID: 1}})
		for i, p := range parts {
			if p.limit != rejectedUploadsPerRun {
				t.Errorf("failing %d: part %d ran with limit %d", failing, i, p.limit)
			}
		}
		if (failing >= 0) != errors.Is(err, failed) || (failing < 0 && err != nil) {
			t.Errorf("failing %d: error %v", failing, err)
		}
	}
}

// A purchase check's analysis is tried three times over about a minute
// (docs/plan/BA2.md): 15 s, then 45 s between the attempts.
func TestAPurchaseCheckIsTriedThreeTimesInAMinute(t *testing.T) {
	t.Parallel()
	if got := (AnalysePurchaseCheckArgs{}).InsertOpts(); got.MaxAttempts != 3 || got.Queue != AnalysisQueue {
		t.Fatalf("insert options %+v", got)
	}
	total := time.Duration(0)
	for attempt := 1; attempt < checkMaxAttempts; attempt++ {
		total += checkRetryWait(attempt)
	}
	if checkRetryWait(1) != 15*time.Second || checkRetryWait(2) != 45*time.Second || total != time.Minute {
		t.Fatalf("waits %v, %v (total %v)", checkRetryWait(1), checkRetryWait(2), total)
	}
	if checkRetryWait(9) != 45*time.Second || checkRetryWait(0) != 15*time.Second {
		t.Fatal("a wait out of range is not the nearest")
	}
}
