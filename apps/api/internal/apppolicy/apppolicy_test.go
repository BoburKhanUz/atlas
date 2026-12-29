package apppolicy_test

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"lookly/internal/apppolicy"
	"lookly/internal/appsettings"
)

// loader answers what it is told to and counts the reads.
type loader struct {
	mu     sync.Mutex
	policy appsettings.Policy
	err    error
	reads  atomic.Int32
	gate   chan struct{} // when set, a read waits for it
}

func (l *loader) Policy(ctx context.Context) (appsettings.Policy, error) {
	if err := ctx.Err(); err != nil { // as the database driver does
		l.reads.Add(1)
		return appsettings.Policy{}, err
	}
	// What is stored when the read starts is what it answers, as a database
	// query's snapshot would; the read is counted once it has taken it.
	l.mu.Lock()
	policy, err := l.policy, l.err
	gate := l.gate
	l.mu.Unlock()
	l.reads.Add(1)
	if gate != nil {
		<-gate
	}
	return policy, err
}

func (l *loader) set(p appsettings.Policy, err error) {
	l.mu.Lock()
	defer l.mu.Unlock()
	l.policy, l.err = p, err
}

// clock is a test clock.
type clock struct {
	mu  sync.Mutex
	now time.Time
}

func (c *clock) Now() time.Time {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.now
}

func (c *clock) advance(d time.Duration) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.now = c.now.Add(d)
}

func policyWithLatest(s string) appsettings.Policy {
	return appsettings.PolicyFrom(map[string]string{appsettings.KeyLatestVersion: s})
}

func latest(s apppolicy.Snapshot) string {
	if s.Policy.LatestVersion == nil {
		return "<none>"
	}
	return s.Policy.LatestVersion.String()
}

func setup(l *loader) (*apppolicy.Cache, *clock, *bytes.Buffer) {
	c := &clock{now: time.Date(2026, 12, 10, 21, 0, 0, 0, time.UTC)}
	var logs bytes.Buffer
	cache := apppolicy.New(apppolicy.Config{Loader: l, Now: c.Now, Log: slog.New(slog.NewJSONHandler(&logs, nil))})
	return cache, c, &logs
}

func TestTheSnapshotIsReadAgainOnlyAfterItsLifetime(t *testing.T) {
	t.Parallel()
	l := &loader{policy: policyWithLatest("1.0.0")}
	cache, clk, _ := setup(l)
	ctx := context.Background()
	if s := cache.Current(ctx); s.State != apppolicy.OK || latest(s) != "1.0.0" || l.reads.Load() != 1 {
		t.Fatalf("first: %v %s, %d reads", s.State, latest(s), l.reads.Load())
	}
	l.set(policyWithLatest("1.1.0"), nil)
	clk.advance(apppolicy.DefaultLifetime - time.Second)
	if s := cache.Current(ctx); latest(s) != "1.0.0" || l.reads.Load() != 1 {
		t.Fatalf("within the lifetime: %s, %d reads; want the snapshot, no read", latest(s), l.reads.Load())
	}
	clk.advance(time.Second)
	if s := cache.Current(ctx); latest(s) != "1.1.0" || l.reads.Load() != 2 {
		t.Fatalf("after the lifetime: %s, %d reads", latest(s), l.reads.Load())
	}
}

func TestARefreshAfterASaveIsReadAtOnce(t *testing.T) {
	t.Parallel()
	l := &loader{policy: policyWithLatest("1.0.0")}
	cache, _, _ := setup(l)
	ctx := context.Background()
	cache.Current(ctx)
	l.set(policyWithLatest("2.0.0"), nil)
	cache.Refresh(ctx)
	if s := cache.Current(ctx); latest(s) != "2.0.0" {
		t.Fatalf("after Refresh: %s", latest(s))
	}
}

func TestAFailedReadKeepsTheLastGoodPolicyAndSaysSo(t *testing.T) {
	t.Parallel()
	l := &loader{policy: policyWithLatest("1.0.0")}
	cache, clk, logs := setup(l)
	ctx := context.Background()
	first := cache.Current(ctx)
	l.set(appsettings.Policy{}, errors.New("database down"))
	clk.advance(apppolicy.DefaultLifetime)
	s := cache.Current(ctx)
	if s.State != apppolicy.Stale || latest(s) != "1.0.0" || !s.Since.Equal(clk.Now()) {
		t.Fatalf("after a failed read: %v %s since %v", s.State, latest(s), s.Since)
	}
	if first.Since.Equal(s.Since) {
		t.Error("the stale state should start when the read failed")
	}
	// A second failure is not logged again.
	clk.advance(apppolicy.DefaultLifetime)
	cache.Current(ctx)
	if n := strings.Count(logs.String(), "app policy unavailable"); n != 1 {
		t.Errorf("logged %d times; want once per change of state:\n%s", n, logs)
	}
	l.set(policyWithLatest("1.1.0"), nil)
	clk.advance(apppolicy.DefaultLifetime)
	s = cache.Current(ctx)
	if s.State != apppolicy.OK || latest(s) != "1.1.0" || !strings.Contains(logs.String(), "app policy restored") {
		t.Fatalf("after recovery: %v %s\n%s", s.State, latest(s), logs)
	}
}

func TestWithoutAnyGoodReadNothingIsEnforced(t *testing.T) {
	t.Parallel()
	l := &loader{err: errors.New("database down")}
	cache, clk, logs := setup(l)
	ctx := context.Background()
	s := cache.Current(ctx)
	if s.State != apppolicy.Unavailable || !s.Since.IsZero() || s.Policy.EnforcedMinimum(appsettings.Android) != nil || s.Policy.Maintenance.Enabled {
		t.Fatalf("unavailable from the start: %+v", s)
	}
	if !strings.Contains(logs.String(), `"state":"unavailable"`) {
		t.Errorf("not logged: %s", logs)
	}
	// It is tried again after the lifetime, not on every request.
	cache.Current(ctx)
	if l.reads.Load() != 1 {
		t.Errorf("%d reads within the lifetime", l.reads.Load())
	}
	clk.advance(apppolicy.DefaultLifetime)
	cache.Current(ctx)
	if l.reads.Load() != 2 {
		t.Errorf("%d reads after the lifetime", l.reads.Load())
	}
}

func TestInvalidStoredSettingsAreLoggedOnceWhenTheyChange(t *testing.T) {
	t.Parallel()
	bad := appsettings.PolicyFrom(map[string]string{appsettings.KeyLatestVersion: "1.2"})
	l := &loader{policy: bad}
	cache, clk, logs := setup(l)
	ctx := context.Background()
	cache.Current(ctx)
	clk.advance(apppolicy.DefaultLifetime)
	cache.Current(ctx)
	if n := strings.Count(logs.String(), "stored settings are not valid"); n != 1 || !strings.Contains(logs.String(), appsettings.KeyLatestVersion) {
		t.Errorf("logged %d times:\n%s", n, logs)
	}
}

func TestConcurrentRequestsShareOneRead(t *testing.T) {
	t.Parallel()
	l := &loader{policy: policyWithLatest("1.0.0"), gate: make(chan struct{})}
	cache, clk, _ := setup(l)
	ctx := context.Background()
	// The first read of all: everyone waits for it and sees its result.
	var wg sync.WaitGroup
	results := make([]string, 20)
	for i := range results {
		wg.Add(1)
		go func() {
			defer wg.Done()
			results[i] = latest(cache.Current(ctx))
		}()
	}
	for l.reads.Load() == 0 {
		time.Sleep(time.Millisecond)
	}
	close(l.gate)
	wg.Wait()
	for i, r := range results {
		if r != "1.0.0" {
			t.Errorf("request %d saw %s; want the first read's policy", i, r)
		}
	}
	if n := l.reads.Load(); n != 1 {
		t.Errorf("%d reads; want one", n)
	}
	// Later reads: while one request reads, the others go on with the
	// current snapshot.
	l.gate = make(chan struct{})
	l.set(policyWithLatest("2.0.0"), nil)
	clk.advance(apppolicy.DefaultLifetime)
	reading := make(chan struct{})
	go func() {
		defer close(reading)
		cache.Current(ctx)
	}()
	for l.reads.Load() < 2 {
		time.Sleep(time.Millisecond)
	}
	if s := cache.Current(ctx); latest(s) != "1.0.0" {
		t.Errorf("during a read: %s; want the current snapshot without waiting", latest(s))
	}
	close(l.gate)
	<-reading
	if s := cache.Current(ctx); latest(s) != "2.0.0" || l.reads.Load() != 2 {
		t.Errorf("after the read: %s, %d reads", latest(s), l.reads.Load())
	}
}

func TestACancelledRequestDoesNotSpoilTheRead(t *testing.T) {
	t.Parallel()
	l := &loader{policy: policyWithLatest("1.0.0")}
	cache, _, _ := setup(l)
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if s := cache.Current(ctx); s.State != apppolicy.OK || latest(s) != "1.0.0" {
		t.Fatalf("a read for a cancelled request: %v %s", s.State, latest(s))
	}
}

func TestWhenTheSnapshotExpiresOnlyOneRequestWaitsForTheRead(t *testing.T) {
	t.Parallel()
	l := &loader{policy: policyWithLatest("1.0.0")}
	cache, clk, _ := setup(l)
	ctx := context.Background()
	cache.Current(ctx)
	l.gate = make(chan struct{})
	clk.advance(apppolicy.DefaultLifetime)
	// Many requests at once after the lifetime: one reads; the others are
	// answered with the current snapshot without waiting for the read.
	const n = 30
	start := make(chan struct{})
	var answered atomic.Int32
	var wg sync.WaitGroup
	for range n {
		wg.Add(1)
		go func() {
			defer wg.Done()
			<-start
			cache.Current(ctx)
			answered.Add(1)
		}()
	}
	close(start)
	deadline := time.Now().Add(5 * time.Second)
	for answered.Load() < n-1 && time.Now().Before(deadline) {
		time.Sleep(time.Millisecond)
	}
	if got := answered.Load(); got != n-1 {
		t.Errorf("%d of %d requests answered while the read waits; want all but the reader", got, n)
	}
	close(l.gate)
	wg.Wait()
	if reads := l.reads.Load(); reads != 2 {
		t.Errorf("%d reads; want the first and one more", reads)
	}
}

// panicky panics on its first read.
type panicky struct{ calls atomic.Int32 }

func (p *panicky) Policy(context.Context) (appsettings.Policy, error) {
	if p.calls.Add(1) == 1 {
		panic("driver bug")
	}
	return policyWithLatest("1.0.0"), nil
}

func TestALoaderThatPanicsIsAFailedReadNotAStuckCache(t *testing.T) {
	t.Parallel()
	l := &panicky{}
	c := &clock{now: time.Date(2026, 12, 10, 21, 0, 0, 0, time.UTC)}
	var logs bytes.Buffer
	cache := apppolicy.New(apppolicy.Config{Loader: l, Now: c.Now, Log: slog.New(slog.NewJSONHandler(&logs, nil))})
	ctx := context.Background()
	if s := cache.Current(ctx); s.State != apppolicy.Unavailable || !strings.Contains(logs.String(), "panic: driver bug") {
		t.Fatalf("after a panic: %v\n%s", s.State, logs.String())
	}
	cache.Refresh(ctx) // not stuck: a new read is made
	if s := cache.Current(ctx); s.State != apppolicy.OK || latest(s) != "1.0.0" {
		t.Fatalf("after the next read: %v %s", s.State, latest(s))
	}
}

// The colour profile needs both the server's flag and the admin panel's
// switch, and is off while the policy could not be read (owner decision of
// 2026-12-28).
func TestTheColourProfileNeedsTheServersFlagAndTheSwitch(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	stored := func(v string) appsettings.Policy {
		return appsettings.PolicyFrom(map[string]string{appsettings.KeyFeatureColorProfile: v})
	}
	for _, c := range []struct {
		name  string
		flag  bool
		value string
		want  bool
	}{
		{"both", true, "true", true},
		{"the switch alone", false, "true", false},
		{"the flag alone", true, "false", false},
		{"a value that is not valid", true, "yes", false},
		{"neither", false, "false", false},
	} {
		cache := apppolicy.New(apppolicy.Config{Loader: &loader{policy: stored(c.value)}, Log: slog.New(slog.DiscardHandler), ColorProfile: c.flag})
		if got := cache.ColorProfileAllowed(ctx); got != c.want {
			t.Errorf("%s: allowed %v, want %v", c.name, got, c.want)
		}
		// Every reader of the snapshot sees the same.
		if got := cache.Current(ctx).Policy.Features.ColorProfileOn; got != c.want {
			t.Errorf("%s: in the snapshot %v, want %v", c.name, got, c.want)
		}
	}
	unread := apppolicy.New(apppolicy.Config{Loader: &loader{err: errors.New("no database")}, Log: slog.New(slog.DiscardHandler), ColorProfile: true})
	if unread.ColorProfileAllowed(ctx) {
		t.Error("allowed while no policy could be read")
	}
	// Nor on an earlier read once the policy cannot be read any more: a
	// switch turned off meanwhile would not be known. It is back with the
	// next good read.
	l := &loader{policy: stored("true")}
	failing := apppolicy.New(apppolicy.Config{Loader: l, Log: slog.New(slog.DiscardHandler), ColorProfile: true})
	if !failing.ColorProfileAllowed(ctx) {
		t.Fatal("not allowed after a good read")
	}
	l.set(appsettings.Policy{}, errors.New("database down"))
	failing.Refresh(ctx)
	if failing.ColorProfileAllowed(ctx) {
		t.Error("allowed while the policy cannot be read")
	}
	l.set(stored("true"), nil)
	failing.Refresh(ctx)
	if !failing.ColorProfileAllowed(ctx) {
		t.Error("not allowed again after a good read")
	}
}

func TestARefreshForACancelledSaveStillReads(t *testing.T) {
	t.Parallel()
	l := &loader{policy: policyWithLatest("1.0.0")}
	cache, clk, _ := setup(l)
	cache.Current(context.Background())
	// A read is in progress when the save's request is cancelled.
	l.gate = make(chan struct{})
	clk.advance(apppolicy.DefaultLifetime)
	go cache.Current(context.Background())
	for l.reads.Load() < 2 {
		time.Sleep(time.Millisecond)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	done := make(chan struct{})
	go func() {
		defer close(done)
		cache.Refresh(ctx)
	}()
	l.set(policyWithLatest("2.0.0"), nil)
	// Give the refresh time to reach its wait for the read in progress (the
	// code under test passes either way; a refresh that gave up when its
	// request was cancelled fails only once it is waiting).
	time.Sleep(50 * time.Millisecond)
	close(l.gate)
	<-done
	if s := cache.Current(context.Background()); latest(s) != "2.0.0" {
		t.Errorf("after the cancelled save's refresh: %s; want what was saved", latest(s))
	}
}

// The admin panel's AI switches (P1.4) as the vision analyzer and the outfit
// ranker read them: each its own key, on unless turned off, and on while no
// policy could be read.
func TestTheAISwitchesReadTheirOwnKeyAndFailOpen(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	vision, _, _ := setup(&loader{policy: appsettings.PolicyFrom(map[string]string{appsettings.KeyFeatureVisionAI: "false"})})
	if vision.VisionAIAllowed(ctx) || !vision.OutfitAIAllowed(ctx) {
		t.Error("vision off: the switches read the wrong key")
	}
	outfit, _, _ := setup(&loader{policy: appsettings.PolicyFrom(map[string]string{appsettings.KeyFeatureOutfitAI: "false"})})
	if !outfit.VisionAIAllowed(ctx) || outfit.OutfitAIAllowed(ctx) {
		t.Error("outfit off: the switches read the wrong key")
	}
	unread, _, _ := setup(&loader{err: errors.New("database down")})
	if !unread.VisionAIAllowed(ctx) || !unread.OutfitAIAllowed(ctx) {
		t.Error("no policy read: an AI switch turned off")
	}
}
