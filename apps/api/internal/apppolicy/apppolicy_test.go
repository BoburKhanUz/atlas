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
	l.reads.Add(1)
	if err := ctx.Err(); err != nil { // as the database driver does
		return appsettings.Policy{}, err
	}
	if l.gate != nil {
		<-l.gate
	}
	l.mu.Lock()
	defer l.mu.Unlock()
	return l.policy, l.err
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
