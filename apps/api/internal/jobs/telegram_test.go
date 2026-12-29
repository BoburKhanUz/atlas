package jobs

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"reflect"
	"testing"
	"time"

	"github.com/riverqueue/river"
	"github.com/riverqueue/river/rivertype"

	"lookly/internal/notices"
	"lookly/internal/telegram"
)

type botMessenger struct {
	sent    []string
	checked int
	err     error
}

func (m *botMessenger) SendSignIn(_ context.Context, id string, step telegram.Step) error {
	m.sent = append(m.sent, id+":"+string(step))
	return m.err
}

func (m *botMessenger) CheckWebhook(context.Context) error { m.checked++; return m.err }

// A message Telegram may still take is tried again, no sooner than Telegram
// asks; one it never will is given up at once.
func TestASignInMessageIsTriedAgainOnlyWhenThatCanHelp(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		err       error
		cancelled bool
		later     time.Duration
	}{
		{nil, false, 0}, {telegram.ErrUnavailable, false, 0}, {errors.New("the database"), false, 0},
		{telegram.ErrChat, true, 0}, {telegram.ErrToken, true, 0}, {telegram.ErrSealed, true, 0}, {telegram.ErrTooLate, true, 0},
		{&telegram.LaterError{After: 42 * time.Second}, false, 42 * time.Second},
	} {
		m := &botMessenger{}
		if c.err != nil {
			m.err = fmt.Errorf("send: %w", c.err)
		}
		w := &telegramSignInWorker{messenger: m, log: slog.New(slog.DiscardHandler)}
		err := w.Work(context.Background(), &river.Job[TelegramSignInArgs]{
			JobRow: &rivertype.JobRow{ID: 1}, Args: TelegramSignInArgs{AttemptID: "a1", Step: telegram.StepCode},
		})
		var cancel *river.JobCancelError
		var snooze *river.JobSnoozeError
		if errors.As(err, &snooze) != (c.later > 0) || (c.later > 0 && snooze.Duration != c.later) {
			t.Errorf("%v: %v, want it %s later", c.err, err, c.later)
		}
		if errors.As(err, &cancel) != c.cancelled || (c.later == 0 && !errors.Is(err, c.err)) {
			t.Errorf("%v: %v", c.err, err)
		}
		if !reflect.DeepEqual(m.sent, []string{"a1:code"}) {
			t.Errorf("sent %v", m.sent)
		}
		m.sent = nil
		if err := (&telegramCheckWorker{messenger: m}).Work(context.Background(), nil); !errors.Is(err, c.err) || m.checked != 1 {
			t.Errorf("the check: %v, asked %d times", err, m.checked)
		}
	}
}

type botNotifier struct {
	runs int
	err  error
}

func (n *botNotifier) Run(context.Context) error { n.runs++; return n.err }

// A run of the notifications is one try, given more time than it picks
// messages for.
func TestTheNotificationsJobRunsOnce(t *testing.T) {
	t.Parallel()
	for _, want := range []error{nil, errors.New("the database")} {
		n := &botNotifier{err: want}
		w := &telegramNoticesWorker{notifier: n}
		if err := w.Work(context.Background(), nil); !errors.Is(err, want) || n.runs != 1 {
			t.Errorf("%v: %v, %d runs", want, err, n.runs)
		}
		if w.Timeout(nil) <= notices.RunTime {
			t.Error("the job ends before the run does")
		}
	}
	for _, p := range periodic {
		if args, opts := p.args(); args.Kind() == "telegram_notices" {
			if opts.MaxAttempts != 1 || opts.Queue != NoticesQueue || p.interval != time.Minute {
				t.Errorf("queued as %+v every %s", opts, p.interval)
			}
			return
		}
	}
	t.Error("no periodic job sends the notifications")
}
