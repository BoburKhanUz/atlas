package jobs

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"reflect"
	"testing"

	"github.com/riverqueue/river"
	"github.com/riverqueue/river/rivertype"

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

// A message Telegram may still take is tried again; one it never will is
// given up at once.
func TestASignInMessageIsTriedAgainOnlyWhenThatCanHelp(t *testing.T) {
	t.Parallel()
	for _, c := range []struct {
		err       error
		cancelled bool
	}{
		{nil, false}, {telegram.ErrUnavailable, false}, {errors.New("the database"), false},
		{telegram.ErrChat, true}, {telegram.ErrToken, true}, {telegram.ErrSealed, true},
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
		if errors.As(err, &cancel) != c.cancelled || !errors.Is(err, c.err) {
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
