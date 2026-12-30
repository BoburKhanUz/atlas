package jobs

import (
	"context"
	"errors"
	"testing"
	"time"
)

type payxAsker struct {
	runs int
	err  error
}

func (a *payxAsker) CheckPayX(context.Context) error { a.runs++; return a.err }

// A run is one try, every minute: the next one goes on where it stopped.
func TestThePayXCheckRunsEveryMinuteOnce(t *testing.T) {
	t.Parallel()
	for _, want := range []error{nil, errors.New("no answer")} {
		a := &payxAsker{err: want}
		if err := (&payxCheckWorker{checker: a}).Work(context.Background(), nil); !errors.Is(err, want) || a.runs != 1 {
			t.Errorf("%v: %v, %d runs", want, err, a.runs)
		}
	}
	for _, p := range periodic {
		if args, opts := p.args(); args.Kind() == "payx_check" {
			if opts.MaxAttempts != 1 || opts.Queue != PayXQueue || p.interval != time.Minute {
				t.Errorf("queued as %+v every %s", opts, p.interval)
			}
			return
		}
	}
	t.Error("no periodic job asks PayX")
}
