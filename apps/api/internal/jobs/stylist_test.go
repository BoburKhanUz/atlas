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

type answerCall struct {
	messageID string
	last      bool
}

type fakeAnswers struct {
	calls []answerCall
	err   error
	limit int
	ended int
}

func (f *fakeAnswers) Answer(_ context.Context, messageID string, last bool) error {
	f.calls = append(f.calls, answerCall{messageID, last})
	return f.err
}

func (f *fakeAnswers) EndAbandoned(_ context.Context, limit int) (int, error) {
	f.limit = limit
	return f.ended, f.err
}

// The answer's job tells the stylist which attempt is its last, so that a
// failure ends the message there instead of waiting for another attempt,
// and passes a failure on for River to try again.
func TestTheAnswersJobNamesItsLastAttempt(t *testing.T) {
	t.Parallel()
	if got := (StylistAnswerArgs{}).InsertOpts(); got.MaxAttempts != 3 || got.Queue != StylistQueue {
		t.Fatalf("insert options %+v", got)
	}
	for _, tc := range []struct {
		attempt, max int
		last         bool
	}{{1, 3, false}, {2, 3, false}, {3, 3, true}, {4, 3, true}} {
		answers := &fakeAnswers{}
		w := &stylistAnswerWorker{answers: answers, timeout: time.Minute}
		job := &river.Job[StylistAnswerArgs]{JobRow: &rivertype.JobRow{ID: 1, Attempt: tc.attempt, MaxAttempts: tc.max}, Args: StylistAnswerArgs{MessageID: "m1"}}
		if err := w.Work(context.Background(), job); err != nil {
			t.Fatal(err)
		}
		if len(answers.calls) != 1 || answers.calls[0] != (answerCall{"m1", tc.last}) {
			t.Errorf("attempt %d of %d: %+v", tc.attempt, tc.max, answers.calls)
		}
		if w.Timeout(job) != time.Minute {
			t.Errorf("timeout %s", w.Timeout(job))
		}
	}
	failed := errors.New("provider down")
	w := &stylistAnswerWorker{answers: &fakeAnswers{err: failed}}
	if err := w.Work(context.Background(), &river.Job[StylistAnswerArgs]{JobRow: &rivertype.JobRow{ID: 1, Attempt: 1, MaxAttempts: 3}}); !errors.Is(err, failed) {
		t.Errorf("error %v", err)
	}
	if got := AnswerTimeout(50 * time.Second); got != 80*time.Second {
		t.Errorf("an attempt's bound for a 50 s deadline: %s", got)
	}
}

// The guard ends a run's worth of abandoned answers and passes its failure on.
func TestTheAbandonedAnswersJobEndsARunsWorth(t *testing.T) {
	t.Parallel()
	failed := errors.New("database down")
	for _, tc := range []struct {
		ended int
		err   error
	}{{0, nil}, {2, nil}, {1, failed}} {
		ender, picks := &fakeAnswers{ended: tc.ended, err: tc.err}, &fakePicks{}
		w := &abandonedAnswersWorker{ender: ender, picks: picks, log: slog.New(slog.DiscardHandler)}
		err := w.Work(context.Background(), &river.Job[AbandonedAnswersArgs]{JobRow: &rivertype.JobRow{ID: 1}})
		if ender.limit != abandonedAnswersPerRun || !errors.Is(err, tc.err) {
			t.Errorf("ended %d: limit %d, error %v", tc.ended, ender.limit, err)
		}
		// The choices are ended even when the answers' end failed.
		if picks.limit != abandonedAnswersPerRun {
			t.Errorf("ended %d: the choices' limit %d", tc.ended, picks.limit)
		}
	}
}

// The guard ends the abandoned outfit choices too, and passes their failure
// on even when the answers' end succeeded.
func TestTheGuardEndsAbandonedChoices(t *testing.T) {
	t.Parallel()
	failed := errors.New("database down")
	picks := &fakePicks{ended: 2, err: failed}
	w := &abandonedAnswersWorker{ender: &fakeAnswers{}, picks: picks, log: slog.New(slog.DiscardHandler)}
	if err := w.Work(context.Background(), &river.Job[AbandonedAnswersArgs]{JobRow: &rivertype.JobRow{ID: 1}}); !errors.Is(err, failed) {
		t.Errorf("error %v", err)
	}
}
