//go:build integration

package app_test

import (
	"bytes"
	"context"
	"strings"
	"testing"
	"time"

	"lookly/internal/app"
	"lookly/internal/config/configtest"
	"lookly/internal/dbtest"
)

// The worker's heartbeat (P0-A): the worker writes it, `lookly health
// --worker` reads it.

func TestTheWorkerWritesItsHeartbeatAndStopsWithIt(t *testing.T) {
	t.Parallel()
	pool := schemaDB(t)
	migrateRiver(t, pool)
	w := startWorker(t, pool, nil)
	waitFor(t, "the worker's first beat", func() bool {
		return count(t, pool, `SELECT count(*) FROM "WorkerHeartbeat" WHERE version = 'dev' AND "beatAt" > atlas_now() - interval '1 minute'`) == 1
	})
	if code := workerHealth(t, appEnv(pool, nil), nil); code != 0 {
		t.Errorf("health --worker on a running worker: exit %d", code)
	}
	if code, _ := w.stopAndWait(t); code != 0 {
		t.Fatalf("exit %d:\n%s", code, w.stdout.String())
	}
}

// workerHealth runs `lookly health --worker` and returns its exit code;
// stderr, when given, gets what it printed there.
func workerHealth(t *testing.T, getenv func(string) (string, bool), stderr *bytes.Buffer) int {
	t.Helper()
	if stderr == nil {
		stderr = &bytes.Buffer{}
	}
	return app.Run(context.Background(), []string{"health", "--worker"}, getenv, &bytes.Buffer{}, stderr)
}

func TestHealthWorkerFailsWithoutAFreshBeat(t *testing.T) {
	t.Parallel()
	pool := schemaDB(t)
	dbtest.InstallTestClock(t, pool)
	at := time.Date(2026, 12, 25, 9, 0, 0, 0, time.UTC)
	dbtest.SetClock(t, pool, at)
	vars := appEnv(pool, nil)

	var stderr bytes.Buffer
	if code := workerHealth(t, vars, &stderr); code != 1 || !strings.Contains(stderr.String(), "unhealthy: the worker has not written a heartbeat") {
		t.Errorf("no beat: exit %d, stderr %q", code, stderr.String())
	}
	if _, err := pool.Exec(context.Background(), `INSERT INTO "WorkerHeartbeat" ("beatAt", version) VALUES ($1, '1.2.3')`, at); err != nil {
		t.Fatal(err)
	}
	for _, c := range []struct {
		age  time.Duration
		exit int
	}{{0, 0}, {119 * time.Second, 0}, {120 * time.Second, 0}, {121 * time.Second, 1}, {time.Hour, 1}} {
		dbtest.SetClock(t, pool, at.Add(c.age))
		stderr.Reset()
		code := workerHealth(t, vars, &stderr)
		if code != c.exit {
			t.Errorf("a beat %s old: exit %d, want %d (%s)", c.age, code, c.exit, stderr.String())
		}
		if c.exit == 1 && !strings.Contains(stderr.String(), "unhealthy: the worker's last heartbeat is too old") {
			t.Errorf("a beat %s old: stderr %q", c.age, stderr.String())
		}
	}
}

func TestHealthWorkerFailsFastWhenTheDatabaseCannotBeReached(t *testing.T) {
	t.Parallel()
	// Something accepts and never answers: the check gives up within its
	// own limit, below the image's 5 s health check timeout.
	addr, _ := blackhole(t)
	vars := env(configtest.Env(map[string]string{"DATABASE_URL": "postgresql://lookly:secret-pw@" + addr + "/lookly?sslmode=disable"}))
	var stderr bytes.Buffer
	started := time.Now()
	code := workerHealth(t, vars, &stderr)
	if took := time.Since(started); took > 4500*time.Millisecond {
		t.Errorf("took %s", took)
	}
	if code != 1 || !strings.Contains(stderr.String(), "unhealthy:") || strings.Contains(stderr.String(), "secret-pw") {
		t.Errorf("exit %d, stderr %q", code, stderr.String())
	}
	// Nothing listening at all.
	stderr.Reset()
	vars = env(configtest.Env(map[string]string{"DATABASE_URL": "postgresql://lookly@" + freeAddr(t) + "/lookly?sslmode=disable"}))
	if code := workerHealth(t, vars, &stderr); code != 1 || !strings.Contains(stderr.String(), "unhealthy:") {
		t.Errorf("nothing listening: exit %d, stderr %q", code, stderr.String())
	}
}

func TestHealthWorkerRefusesAnInvalidConfiguration(t *testing.T) {
	t.Parallel()
	var stderr bytes.Buffer
	if code := workerHealth(t, env(map[string]string{"LOOKLY_ENV": "test"}), &stderr); code != 2 || !strings.Contains(stderr.String(), "DATABASE_URL") {
		t.Errorf("exit %d, stderr %q", code, stderr.String())
	}
}
