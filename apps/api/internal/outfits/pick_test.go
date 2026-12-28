package outfits

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"sync"
	"testing"
	"time"

	"lookly/internal/ai"
	"lookly/internal/config"
	"lookly/internal/quota"
)

// model answers every request after a delay, with text, or with err.
type model struct {
	delay time.Duration
	text  string
	err   error
	mu    sync.Mutex
	asked int
}

func (m *model) TextProviderOf(ai.Feature) (string, string) { return config.AIOpenAI, "gpt-test" }

func (m *model) GenerateText(ctx context.Context, _ ai.Feature, r ai.TextRequest) (ai.TextResult, error) {
	if err := r.Permit.Check(ctx); err != nil {
		return ai.TextResult{}, err
	}
	m.mu.Lock()
	m.asked++
	m.mu.Unlock()
	select {
	case <-time.After(m.delay):
		return ai.TextResult{Text: m.text}, m.err
	case <-ctx.Done():
		return ai.TextResult{}, &ai.Error{Kind: ai.Cancelled, Provider: config.AIOpenAI}
	}
}

type charges struct{ charged int }

func (c *charges) Charge(context.Context, string, ai.Feature, string) (quota.Charge, error) {
	c.charged++
	return quota.Charge{Allowed: true}, nil
}
func (*charges) Refund(context.Context, quota.Charge, string) {}

type records struct {
	mu   sync.Mutex
	list []ai.RequestRecord
}

func (r *records) RecordRequest(_ context.Context, record ai.RequestRecord) {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.list = append(r.list, record)
}

func picker(m *model, seen *records, q Quotas, allowed ai.Allowed) *Picker {
	return NewPicker(PickerConfig{
		Client: m, Quotas: q, Monitor: seen,
		Route:   config.AIRoute{Provider: config.AIOpenAI, Model: "gpt-test", Timeout: 15 * time.Second},
		Rollout: config.AIRollout{Outfit: true, Percent: 100},
		Allowed: allowed, Consented: func(context.Context, string) (bool, error) { return true, nil },
		Log:    slog.New(slog.NewTextHandler(io.Discard, nil)),
		Budget: 25 * time.Second, Attempt: 15 * time.Second,
	})
}

var oneOutfit = pickAsk{Context: "the candidates", TempIDs: []string{"t1"}}

// failedFor is the reason of a choice not made, and whether it is worth
// asking again; it fails the test for any other outcome.
func failedFor(t *testing.T, err error) (string, bool) {
	t.Helper()
	var u *unchosen
	if !errors.As(err, &u) {
		t.Fatalf("not a choice not made: %v", err)
	}
	return u.reason, u.again
}

// The correction is not tried when the attempt's own time, shorter than the
// budget, leaves less than a second: "deadline", worth another attempt.
func TestTheAttemptsTimeBoundsTheCorrection(t *testing.T) {
	t.Parallel()
	m, seen := &model{delay: 700 * time.Millisecond, text: "not a ranking"}, &records{}
	ctx, cancel := context.WithTimeout(context.Background(), 1500*time.Millisecond)
	defer cancel()
	_, err := picker(m, seen, &charges{}, nil).choose(ctx, oneOutfit, config.AIOpenAI, "gpt-test", ai.NoUserData)
	if reason, again := failedFor(t, err); reason != "deadline" || !again || m.asked != 1 {
		t.Fatalf("reason %q, again %v, asked %d", reason, again, m.asked)
	}
	if len(seen.list) != 1 || seen.list[0].Reason != "deadline" || !*seen.list[0].Corrected {
		t.Fatalf("records: %+v", seen.list)
	}
}

// The attempt's time running out during a call is "deadline" too, not the
// interrupted call's own outcome.
func TestTheAttemptsTimeDuringACallIsTheReason(t *testing.T) {
	t.Parallel()
	m, seen := &model{delay: 5 * time.Second}, &records{}
	ctx, cancel := context.WithTimeout(context.Background(), 1200*time.Millisecond)
	defer cancel()
	_, err := picker(m, seen, &charges{}, nil).choose(ctx, oneOutfit, config.AIOpenAI, "gpt-test", ai.NoUserData)
	if reason, again := failedFor(t, err); reason != "deadline" || !again {
		t.Fatalf("reason %q, again %v", reason, again)
	}
}

// An attempt given up by River (not its time) stays a cancellation.
func TestACancelledAttemptIsNotADeadline(t *testing.T) {
	t.Parallel()
	m, seen := &model{delay: 5 * time.Second}, &records{}
	ctx, cancel := context.WithCancel(context.Background())
	time.AfterFunc(300*time.Millisecond, cancel)
	_, err := picker(m, seen, &charges{}, nil).choose(ctx, oneOutfit, config.AIOpenAI, "gpt-test", ai.NoUserData)
	if reason, _ := failedFor(t, err); reason != "provider_cancelled" {
		t.Fatalf("reason %q", reason)
	}
}

// A provider that answered with output that is not the ranking's JSON, or
// refused for its content, may have billed it: not asked again. A provider
// that could not be reached is.
func TestOnlyAFreeFailureIsWorthAnotherAttempt(t *testing.T) {
	t.Parallel()
	for _, tc := range []struct {
		kind  ai.Kind
		again bool
	}{{ai.MalformedResponse, false}, {ai.ContentFiltered, false}, {ai.Timeout, true}, {ai.Unavailable, true}} {
		m, seen := &model{err: &ai.Error{Kind: tc.kind, Provider: config.AIOpenAI}}, &records{}
		_, err := picker(m, seen, &charges{}, nil).choose(context.Background(), oneOutfit, config.AIOpenAI, "gpt-test", ai.NoUserData)
		if reason, again := failedFor(t, err); reason != "provider_"+string(tc.kind) || again != tc.again {
			t.Errorf("%s: reason %q, again %v", tc.kind, reason, again)
		}
	}
	// Invalid twice: the provider answered twice.
	m := &model{text: "not a ranking"}
	_, err := picker(m, &records{}, &charges{}, nil).choose(context.Background(), oneOutfit, config.AIOpenAI, "gpt-test", ai.NoUserData)
	if reason, again := failedFor(t, err); reason != "invalid_after_correction_not_json" || again || m.asked != 2 {
		t.Fatalf("reason %q, again %v, asked %d", reason, again, m.asked)
	}
}

// The owner's switch (P1.4): off, no unit is taken and no choice is asked
// for, the monitoring saying why; on, the unit is taken.
func TestTheOwnersSwitchAsksForNoChoice(t *testing.T) {
	t.Parallel()
	for _, allowed := range []bool{false, true} {
		q, seen := &charges{}, &records{}
		charge := picker(&model{}, seen, q, func(context.Context) bool { return allowed }).admit(context.Background(), "u1")
		if allowed {
			if charge == nil || q.charged != 1 {
				t.Errorf("on: charge %v, charged %d", charge, q.charged)
			}
			continue
		}
		if charge != nil || q.charged != 0 || len(seen.list) != 1 || seen.list[0].Outcome != "disabled" || seen.list[0].Reason != ai.AdminDisabled {
			t.Errorf("off: charge %v, charged %d, records %+v", charge, q.charged, seen.list)
		}
	}
}

// Without the user's AI consents, or without an answer about them, no unit
// is taken and no choice is asked for: the outfits stay the engine's.
func TestAUserWithoutTheAIConsentsIsAskedForNoChoice(t *testing.T) {
	t.Parallel()
	for name, c := range map[string]struct {
		consented       ai.Consented
		outcome, reason string
	}{
		"none given":          {func(_ context.Context, user string) (bool, error) { return user != "u1", nil }, "disabled", ai.ConsentMissing},
		"the look-up fails":   {func(context.Context, string) (bool, error) { return true, errors.New("the database is down") }, "fallback", "consent_error"},
		"no check configured": {nil, "fallback", "consent_error"},
	} {
		q, seen := &charges{}, &records{}
		p := picker(&model{}, seen, q, nil)
		p.c.Consented = c.consented
		charge := p.admit(context.Background(), "u1")
		if charge != nil || q.charged != 0 || len(seen.list) != 1 || seen.list[0].Outcome != c.outcome || seen.list[0].Reason != c.reason {
			t.Errorf("%s: charge %v, charged %d, records %+v", name, charge, q.charged, seen.list)
		}
	}
}

// The correction of an invalid answer is a request of its own: a consent
// that ended meanwhile stops it, for good; one that cannot be read stops it
// until the next attempt.
func TestTheCorrectionNeedsThePermitToo(t *testing.T) {
	t.Parallel()
	for name, c := range map[string]struct {
		permitted       bool
		err             error
		reason, outcome string
		again           bool
	}{
		"withdrawn": {false, nil, ai.ConsentMissing, "disabled", false},
		"unread":    {true, errors.New("the database is down"), ai.ConsentUnread, "fallback", true},
	} {
		m, seen, lookups := &model{text: "not a ranking"}, &records{}, 0
		permit := func(context.Context) (bool, error) {
			if lookups++; lookups == 1 {
				return true, nil
			}
			return c.permitted, c.err
		}
		_, err := picker(m, seen, &charges{}, nil).choose(context.Background(), oneOutfit, config.AIOpenAI, "gpt-test", permit)
		if reason, again := failedFor(t, err); reason != c.reason || again != c.again || m.asked != 1 {
			t.Errorf("%s: reason %q, again %v, asked %d", name, reason, again, m.asked)
		}
		if len(seen.list) != 1 || seen.list[0].Outcome != c.outcome || seen.list[0].Reason != c.reason || seen.list[0].Billable {
			t.Errorf("%s: records %+v", name, seen.list)
		}
	}
}
