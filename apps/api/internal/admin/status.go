package admin

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"sync"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/apppolicy"
	"lookly/internal/store"
)

// The states of the system status's cards (AdminStatusState), worded
// "Ishlayapti", "Sekin", "Ishlamayapti" and "Ma’lumot yo‘q" by the panel.
const (
	StateOK      = "ok"
	StateSlow    = "slow"
	StateDown    = "down"
	StateUnknown = "unknown"
)

// The thresholds of the system status (docs/plan/B8.md: Tizim holati).
const (
	pingLimit         = 2 * time.Second
	pingSlow          = 200 * time.Millisecond
	storageCheckLimit = 10 * time.Second
	storageSlow       = 2 * time.Second
	storageKept       = 60 * time.Second
	leaderGrace       = 2 * time.Minute
	jobGraceAtLeast   = 5 * time.Minute
	openAIWindow      = 15 * time.Minute
	openAISlow        = 15 * time.Second
	openAIDownAtLeast = 3
	failedWindow      = 24 * time.Hour
)

// ScheduledJob is a job the worker runs on a schedule.
type ScheduledJob struct {
	Kind     string
	Interval time.Duration
}

// Pinger answers when the database does (pgxpool.Pool is one).
type Pinger interface {
	Ping(ctx context.Context) error
}

// SystemStatusConfig is what the system status reads.
type SystemStatusConfig struct {
	Pool *pgxpool.Pool
	// Ping is the database ping; nil: the pool's.
	Ping Pinger
	// Storage checks the image storage (storage.CheckOf); nil: it cannot
	// be checked, and its state is unknown.
	Storage func(context.Context) error
	// Jobs are the worker's scheduled jobs.
	Jobs []ScheduledJob
	// Version is the server's build; StartedAt, when it started.
	Version   string
	StartedAt time.Time
	// MinAppVersion is the oldest mobile app version served; "": every one.
	MinAppVersion string
	// Clock times the ping and the storage check and keeps the check's
	// result; nil: time.Now.
	Clock func() time.Time
	// Log hears why the ping or the storage check failed (required).
	Log *slog.Logger
}

// SystemStatus reads the system status.
type SystemStatus struct {
	cfg SystemStatusConfig
	mu  sync.Mutex
	// checked: last is the storage check's last result, which ran at lastAt
	// (with the monotonic reading, so a clock set back keeps no result).
	checked bool
	last    StorageStatus
	lastAt  time.Time
	// flight is the check running now, which every request waits for.
	flight *storageFlight
	// calling: the storage has not answered a call yet, even past the
	// check's limit.
	calling bool
}

// storageFlight is one storage check; result is set before done closes.
type storageFlight struct {
	done   chan struct{}
	result StorageStatus
}

// NewSystemStatus returns the system status over cfg.
func NewSystemStatus(cfg SystemStatusConfig) *SystemStatus {
	if cfg.Ping == nil {
		cfg.Ping = cfg.Pool
	}
	if cfg.Clock == nil {
		cfg.Clock = time.Now
	}
	return &SystemStatus{cfg: cfg}
}

// Status is the system status at one moment.
type Status struct {
	CheckedAt time.Time
	API       APIStatus
	Database  DatabaseStatus
	Worker    WorkerStatus
	Storage   StorageStatus
	OpenAI    OpenAIStatus
	Jobs      []JobStatus
	Queue     QueueStatus
	Versions  Versions
}

// APIStatus is the API's card: always ok, since it answered.
type APIStatus struct {
	State, Version string
	StartedAt      time.Time
}

// DatabaseStatus is the database's card; PingMs is nil when it failed.
type DatabaseStatus struct {
	State  string
	PingMs *int64
}

// WorkerStatus is the worker's card; LeaderUntil is when River's leader's
// lease ends, nil with no leader; BeatAt is the worker's last heartbeat
// (P0-A), nil before any. The heartbeat does not change the state.
type WorkerStatus struct {
	State       string
	LeaderUntil *time.Time
	BeatAt      *time.Time
}

// StorageStatus is the image storage's card; CheckMs is nil when the check
// failed or there is none.
type StorageStatus struct {
	State     string
	CheckMs   *int64
	CheckedAt time.Time
}

// OpenAIStatus is OpenAI's card, from its recent calls; MedianMs is nil
// with none.
type OpenAIStatus struct {
	State         string
	Calls, Failed int
	MedianMs      *int64
}

// JobStatus is a scheduled job's row.
type JobStatus struct {
	Kind        string
	Interval    time.Duration
	LastSuccess *time.Time
	State       string
}

// QueueStatus counts the jobs waiting, waiting to retry, and failed for
// good in the last 24 hours.
type QueueStatus struct{ Waiting, Retrying, Failed int }

// Versions are the server's build, the last applied migration and the
// oldest app version served (nil: every one).
type Versions struct {
	Server string
	Schema int64
	MinApp *string
}

// Read checks everything once. The database is pinged; the rest of it is
// read in one snapshot, and an error there fails the read (the admin's
// session is read from it too).
func (s *SystemStatus) Read(ctx context.Context) (Status, error) {
	out := Status{
		API:      APIStatus{State: StateOK, Version: s.cfg.Version, StartedAt: s.cfg.StartedAt.UTC()},
		Database: s.ping(ctx),
		Storage:  s.checkStorage(ctx),
		Versions: Versions{Server: s.cfg.Version},
	}
	if s.cfg.MinAppVersion != "" {
		v := s.cfg.MinAppVersion
		out.Versions.MinApp = &v
	}
	kinds := make([]string, len(s.cfg.Jobs))
	for i, j := range s.cfg.Jobs {
		kinds[i] = j.Kind
	}
	err := snapshot(ctx, s.cfg.Pool, func(q *store.Queries, now time.Time) error {
		out.CheckedAt = now.UTC()
		leaders, err := q.StatusLeader(ctx)
		if err != nil {
			return fmt.Errorf("read the worker's leader: %w", err)
		}
		successes, err := q.StatusLastSuccesses(ctx, kinds)
		if err != nil {
			return fmt.Errorf("read the scheduled jobs: %w", err)
		}
		queue, err := q.StatusQueue(ctx, instant(now.Add(-failedWindow)))
		if err != nil {
			return fmt.Errorf("read the queue: %w", err)
		}
		calls, err := q.StatusOpenAICalls(ctx, instant(now.Add(-openAIWindow)))
		if err != nil {
			return fmt.Errorf("read the OpenAI calls: %w", err)
		}
		if out.Versions.Schema, err = q.StatusSchemaVersion(ctx); err != nil {
			return fmt.Errorf("read the schema version: %w", err)
		}
		var leader *store.StatusLeaderRow
		if len(leaders) > 0 {
			leader = &leaders[0]
		}
		out.Jobs = jobStates(s.cfg.Jobs, successes, leader, now)
		out.Worker = workerState(leader, out.Jobs, now)
		beats, err := q.ReadWorkerHeartbeat(ctx)
		if err != nil {
			return fmt.Errorf("read the worker's heartbeat: %w", err)
		}
		if len(beats) > 0 {
			at := beats[0].BeatAt.UTC()
			out.Worker.BeatAt = &at
		}
		out.Queue = QueueStatus{Waiting: int(queue.Waiting), Retrying: int(queue.Retrying), Failed: int(queue.Failed)}
		out.OpenAI = openAIState(int(calls.Calls), int(calls.Failed), int64(calls.MedianMs))
		return nil
	})
	if err != nil {
		return Status{}, err
	}
	return out, nil
}

// ping times the database's answer: over 200 ms slow, failing (or no
// answer in 2 s) down.
func (s *SystemStatus) ping(ctx context.Context) DatabaseStatus {
	ctx, cancel := context.WithTimeout(ctx, pingLimit)
	defer cancel()
	start := s.cfg.Clock()
	if err := s.cfg.Ping.Ping(ctx); err != nil {
		s.cfg.Log.Warn("system status: the database ping failed", "err", err.Error())
		return DatabaseStatus{State: StateDown}
	}
	took := s.cfg.Clock().Sub(start)
	state := StateOK
	if took > pingSlow {
		state = StateSlow
	}
	ms := took.Milliseconds()
	return DatabaseStatus{State: state, PingMs: &ms}
}

// checkStorage gives the storage check's result of the last 60 seconds, or
// waits for a new one. One check runs at a time, so the page cannot flood
// the storage; it runs on its own, not cut short when a request goes away,
// and its result is kept for the next ones. A request that goes away stops
// waiting (unknown).
func (s *SystemStatus) checkStorage(ctx context.Context) StorageStatus {
	s.mu.Lock()
	now := s.cfg.Clock()
	if s.checked && now.Sub(s.lastAt) < storageKept {
		defer s.mu.Unlock()
		return s.last
	}
	f := s.flight
	if f == nil {
		f = &storageFlight{done: make(chan struct{})}
		s.flight = f
		go s.runCheck(context.WithoutCancel(ctx), f, now)
	}
	s.mu.Unlock()
	select {
	case <-f.done:
		return f.result
	case <-ctx.Done():
		return StorageStatus{State: StateUnknown, CheckedAt: now.UTC()}
	}
}

// runCheck checks the storage once from start: failing, or no answer in
// 10 s, is down (checkMs null); over 2 s slow. With no check: unknown.
func (s *SystemStatus) runCheck(ctx context.Context, f *storageFlight, start time.Time) {
	result := StorageStatus{State: StateUnknown, CheckedAt: start.UTC()}
	if s.cfg.Storage != nil {
		err := s.callStorage(ctx)
		took := s.cfg.Clock().Sub(start)
		if err == nil && took > storageCheckLimit {
			err = fmt.Errorf("the storage answered after %s, over its limit of %s", took, storageCheckLimit)
		}
		switch {
		case err != nil:
			result.State = StateDown
			s.cfg.Log.Warn("system status: the storage check failed", "err", err.Error())
		case took > storageSlow:
			result.State = StateSlow
		default:
			result.State = StateOK
		}
		if err == nil {
			ms := took.Milliseconds()
			result.CheckMs = &ms
		}
	}
	f.result = result
	s.mu.Lock()
	s.checked, s.last, s.lastAt, s.flight = true, result, start, nil
	s.mu.Unlock()
	close(f.done)
}

// callStorage calls the storage within the check's limit. A call that has
// not answered by then is left to end on its own, and no other is made
// while it runs, so a hung storage holds one call at most.
func (s *SystemStatus) callStorage(ctx context.Context) error {
	s.mu.Lock()
	if s.calling {
		s.mu.Unlock()
		return errors.New("the storage has not answered the last check yet")
	}
	s.calling = true
	s.mu.Unlock()
	ctx, cancel := context.WithTimeout(ctx, storageCheckLimit)
	defer cancel()
	answered := make(chan error, 1)
	go func() {
		err := s.cfg.Storage(ctx)
		s.mu.Lock()
		s.calling = false
		s.mu.Unlock()
		answered <- err
	}()
	select {
	case err := <-answered:
		return err
	case <-ctx.Done():
		return fmt.Errorf("no answer in %s: %w", storageCheckLimit, ctx.Err())
	}
}

// lateAfter is how long after its last success a job is down: twice its
// interval, and not less than jobGraceAtLeast, so that one failed run of a
// job that runs each minute is no alarm.
func lateAfter(interval time.Duration) time.Duration { return max(2*interval, jobGraceAtLeast) }

// jobStates: a job is ok when it succeeded within lateAfter its interval;
// with no success recorded, unknown while the leader was elected less than
// that ago (the worker just started); else down.
func jobStates(jobs []ScheduledJob, successes []store.StatusLastSuccessesRow, leader *store.StatusLeaderRow, now time.Time) []JobStatus {
	last := map[string]time.Time{}
	for _, r := range successes {
		if r.LastSuccess.Valid {
			last[r.Kind] = r.LastSuccess.Time.UTC()
		}
	}
	out := make([]JobStatus, 0, len(jobs))
	for _, j := range jobs {
		row := JobStatus{Kind: j.Kind, Interval: j.Interval, State: StateDown}
		at, ok := last[j.Kind]
		switch {
		case ok && now.Sub(at) <= lateAfter(j.Interval):
			row.State = StateOK
		case !ok && leader != nil && now.Sub(leader.ElectedAt) < lateAfter(j.Interval):
			row.State = StateUnknown
		}
		if ok {
			row.LastSuccess = &at
		}
		out = append(out, row)
	}
	return out
}

// workerState: down when no leader holds a lease that ended less than
// 2 minutes ago, or a scheduled job is down; else ok.
func workerState(leader *store.StatusLeaderRow, jobs []JobStatus, now time.Time) WorkerStatus {
	out := WorkerStatus{State: StateOK}
	if leader != nil {
		until := leader.ExpiresAt.UTC()
		out.LeaderUntil = &until
	}
	if leader == nil || now.Sub(leader.ExpiresAt) >= leaderGrace {
		out.State = StateDown
	}
	for _, j := range jobs {
		if j.State == StateDown {
			out.State = StateDown
		}
	}
	return out
}

// openAIState: no call unknown; all of at least 3 failed down; over 20%
// failed or a median over 15 s slow.
func openAIState(calls, failed int, medianMs int64) OpenAIStatus {
	out := OpenAIStatus{State: StateOK, Calls: calls, Failed: failed}
	if calls == 0 {
		out.State = StateUnknown
		return out
	}
	out.MedianMs = &medianMs
	switch {
	case calls >= openAIDownAtLeast && failed == calls:
		out.State = StateDown
	case failed*5 > calls || time.Duration(medianMs)*time.Millisecond > openAISlow:
		out.State = StateSlow
	}
	return out
}

// AppPolicyState is the state of the Ilova siyosati card
// (docs/plan/P0-app-policy.md): down while the policy in force is not the
// stored one (stale or unavailable: nothing more is refused than before,
// and maintenance may not be in force); slow while a stored setting is not
// valid and is ignored; ok otherwise.
func AppPolicyState(snap apppolicy.Snapshot) string {
	switch {
	case snap.State != apppolicy.OK:
		return StateDown
	case len(snap.Policy.Invalid) > 0:
		return StateSlow
	}
	return StateOK
}
