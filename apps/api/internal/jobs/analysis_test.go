package jobs

import (
	"context"
	"errors"
	"log/slog"
	"testing"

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

// The hourly tidying runs both parts, each with the run's limit, and fails
// with every part's error, so that one failing part never stops the other.
func TestTheHourlyTidyingRunsBothParts(t *testing.T) {
	t.Parallel()
	endFailed, removeFailed := errors.New("end failed"), errors.New("remove failed")
	for _, tc := range []struct {
		name              string
		endErr, removeErr error
	}{
		{"both work", nil, nil},
		{"the end fails", endFailed, nil},
		{"the removal fails", nil, removeFailed},
		{"both fail", endFailed, removeFailed},
	} {
		t.Run(tc.name, func(t *testing.T) {
			t.Parallel()
			ender, remover := &tidyPart{err: tc.endErr}, &tidyPart{err: tc.removeErr}
			w := &rejectedUploadsWorker{remover: remover, abandoned: ender, log: slog.New(slog.DiscardHandler)}
			err := w.Work(context.Background(), &river.Job[RejectedUploadsArgs]{JobRow: &rivertype.JobRow{ID: 1}})
			if ender.limit != rejectedUploadsPerRun || remover.limit != rejectedUploadsPerRun {
				t.Fatalf("limits: end %d, remove %d", ender.limit, remover.limit)
			}
			for _, want := range []error{tc.endErr, tc.removeErr} {
				if want != nil && !errors.Is(err, want) {
					t.Errorf("error %v does not carry %v", err, want)
				}
			}
			if tc.endErr == nil && tc.removeErr == nil && err != nil {
				t.Errorf("error %v", err)
			}
		})
	}
}
