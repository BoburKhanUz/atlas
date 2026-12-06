package admin

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"testing/synctest"
	"time"

	"lookly/internal/apppolicy"
	"lookly/internal/appsettings"
)

// storageCheck is a storage check that answers when told to (with err), and
// counts its calls.
type storageCheck struct {
	calls  atomic.Int32
	answer chan error
}

func newStorageCheck() *storageCheck { return &storageCheck{answer: make(chan error)} }

// check ignores its context, as a hung disk does.
func (c *storageCheck) check(context.Context) error {
	c.calls.Add(1)
	return <-c.answer
}

// lockedBuffer is a log both the check and the test touch.
type lockedBuffer struct {
	mu  sync.Mutex
	buf bytes.Buffer
}

func (b *lockedBuffer) Write(p []byte) (int, error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.Write(p)
}

func (b *lockedBuffer) String() string {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.String()
}

func statusOver(check func(context.Context) error, log *lockedBuffer) *SystemStatus {
	return NewSystemStatus(SystemStatusConfig{Storage: check, Log: slog.New(slog.NewTextHandler(log, nil))})
}

func checkMs(s StorageStatus) any {
	if s.CheckMs == nil {
		return nil
	}
	return *s.CheckMs
}

// The time inside synctest's bubble starts at 2000-01-01 00:00 UTC.
var bubbleStart = time.Date(2000, 1, 1, 0, 0, 0, 0, time.UTC)

// Two requests at once make one check, and both take its result; the next
// 60 seconds take it too.
func TestTheStorageCheckRunsOnceForEveryoneWaiting(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		c := newStorageCheck()
		s := statusOver(c.check, &lockedBuffer{})
		results := make(chan StorageStatus, 2)
		for range 2 {
			go func() { results <- s.checkStorage(t.Context()) }()
		}
		synctest.Wait()
		if n := c.calls.Load(); n != 1 {
			t.Fatalf("checks while one runs: %d, want 1", n)
		}
		time.Sleep(2 * time.Second)
		c.answer <- nil
		for range 2 {
			if got := <-results; got.State != StateOK || checkMs(got) != int64(2000) || !got.CheckedAt.Equal(bubbleStart) {
				t.Errorf("a waiting request: %+v (checkMs %v), want ok, 2000 ms, checked at the start", got, checkMs(got))
			}
		}
		time.Sleep(57 * time.Second)
		if got := s.checkStorage(t.Context()); got.State != StateOK || c.calls.Load() != 1 {
			t.Errorf("59 s after the check began: %+v after %d checks, want the kept ok", got, c.calls.Load())
		}
	})
}

// A request that goes away stops waiting (unknown); the check goes on, and
// the next request takes its result.
func TestARequestThatGoesAwayStopsWaitingForTheStorageCheck(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		c := newStorageCheck()
		s := statusOver(c.check, &lockedBuffer{})
		ctx, cancel := context.WithCancel(t.Context())
		gone := make(chan StorageStatus, 1)
		go func() { gone <- s.checkStorage(ctx) }()
		synctest.Wait()
		cancel()
		if got := <-gone; got.State != StateUnknown || got.CheckMs != nil {
			t.Errorf("the request that went away: %+v, want unknown", got)
		}
		time.Sleep(time.Second)
		c.answer <- nil
		synctest.Wait()
		if got := s.checkStorage(t.Context()); got.State != StateOK || checkMs(got) != int64(1000) || c.calls.Load() != 1 {
			t.Errorf("the next request: %+v (checkMs %v) after %d checks, want the finished check's ok", got, checkMs(got), c.calls.Load())
		}
	})
}

// A storage that does not answer in 10 s is down, and logged; while that
// call hangs no other is made, and the checks after 60 s are down at once.
// Once it answers, a check calls the storage again.
func TestAStorageThatDoesNotAnswerIsDownAndCalledOnce(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		c := newStorageCheck()
		log := &lockedBuffer{}
		s := statusOver(c.check, log)
		start := time.Now()
		got := s.checkStorage(t.Context())
		if waited := time.Since(start); got.State != StateDown || got.CheckMs != nil || waited != storageCheckLimit {
			t.Errorf("a hung storage: %+v after %s, want down after 10 s", got, waited)
		}
		if !strings.Contains(log.String(), "the storage check failed") || !strings.Contains(log.String(), "no answer in 10s") {
			t.Errorf("the log: %q", log.String())
		}
		time.Sleep(storageKept)
		start = time.Now()
		if got := s.checkStorage(t.Context()); got.State != StateDown || time.Since(start) != 0 || c.calls.Load() != 1 {
			t.Errorf("while the call still hangs: %+v after %s and %d calls, want down at once, one call", got, time.Since(start), c.calls.Load())
		}
		if !strings.Contains(log.String(), "has not answered the last check yet") {
			t.Errorf("the log: %q", log.String())
		}
		c.answer <- nil
		synctest.Wait()
		time.Sleep(storageKept)
		results := make(chan StorageStatus, 1)
		go func() { results <- s.checkStorage(t.Context()) }()
		synctest.Wait()
		c.answer <- nil
		if got := <-results; got.State != StateOK || c.calls.Load() != 2 {
			t.Errorf("once the storage answers again: %+v after %d calls, want ok, a second call", got, c.calls.Load())
		}
	})
}

// A failing check is down with its cause logged.
func TestAFailingStorageCheckIsLogged(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		log := &lockedBuffer{}
		s := statusOver(func(context.Context) error { return errors.New("access denied") }, log)
		if got := s.checkStorage(t.Context()); got.State != StateDown || got.CheckMs != nil {
			t.Errorf("a failing check: %+v, want down", got)
		}
		if !strings.Contains(log.String(), "the storage check failed") || !strings.Contains(log.String(), "access denied") {
			t.Errorf("the log: %q", log.String())
		}
	})
}

func TestTheAppPolicyCardIsDownUnlessThePolicyInForceIsTheStoredOne(t *testing.T) {
	t.Parallel()
	read := appsettings.PolicyFrom(map[string]string{appsettings.KeyLatestVersion: "1.2.0"})
	bad := appsettings.PolicyFrom(map[string]string{appsettings.KeyLatestVersion: "1.2"})
	for _, c := range []struct {
		name string
		snap apppolicy.Snapshot
		want string
	}{
		{"read", apppolicy.Snapshot{Policy: read, State: apppolicy.OK}, StateOK},
		{"a stored value ignored", apppolicy.Snapshot{Policy: bad, State: apppolicy.OK}, StateSlow},
		{"the last read failed: the last good policy in force", apppolicy.Snapshot{Policy: read, State: apppolicy.Stale}, StateDown},
		{"never read: nothing in force", apppolicy.Snapshot{State: apppolicy.Unavailable}, StateDown},
		{"stale wins over an ignored value", apppolicy.Snapshot{Policy: bad, State: apppolicy.Stale}, StateDown},
	} {
		if got := AppPolicyState(c.snap); got != c.want {
			t.Errorf("%s: %s, want %s", c.name, got, c.want)
		}
	}
}
