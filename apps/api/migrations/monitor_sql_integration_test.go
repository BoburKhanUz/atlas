//go:build integration

package migrations_test

import (
	"context"
	"os"
	"testing"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/dbtest"
	"lookly/internal/jobs"
	"lookly/migrations"
)

// The server monitor (deploy/monitor/monitor.sh, docs/deploy/monitoring.md)
// runs deploy/monitor/jobs.sql with psql against the live database. This runs
// the same file against the real schema and River's tables, so a renamed
// table or column breaks here rather than as an alert on the server.

// monitorQuery is deploy/monitor/jobs.sql, read as the monitor reads it.
func monitorQuery(t *testing.T) string {
	t.Helper()
	sql, err := os.ReadFile("../../../deploy/monitor/jobs.sql")
	if err != nil {
		t.Fatal(err)
	}
	return string(sql)
}

type monitorRow struct{ size, leaders, waiting int64 }

func runMonitorQuery(t *testing.T, pool *pgxpool.Pool, sql string) monitorRow {
	t.Helper()
	var r monitorRow
	if err := pool.QueryRow(context.Background(), sql).Scan(&r.size, &r.leaders, &r.waiting); err != nil {
		t.Fatalf("jobs.sql: %v", err)
	}
	return r
}

func TestMonitorQueryReadsTheLeaderAndWaitingJobs(t *testing.T) {
	t.Parallel()
	ctx := context.Background()
	pool := dbtest.Empty(t)
	if err := migrations.Apply(ctx, pool); err != nil {
		t.Fatal(err)
	}
	if _, err := jobs.Migrate(ctx, pool); err != nil {
		t.Fatal(err)
	}
	sql := monitorQuery(t)
	exec := func(stmt string) {
		t.Helper()
		if _, err := pool.Exec(ctx, stmt); err != nil {
			t.Fatal(err)
		}
	}
	job := func(state, scheduledAgo string) {
		t.Helper()
		finalized := "NULL" // River requires it exactly for finished jobs
		if state == "completed" {
			finalized = "now()"
		}
		exec(`INSERT INTO river.river_job (kind, args, max_attempts, queue, state, scheduled_at, finalized_at)
			VALUES ('maintenance_cleanup', '{}', 1, 'default', '` + state + `', now() - interval '` + scheduledAgo + `', ` + finalized + `)`)
	}

	r := runMonitorQuery(t, pool, sql)
	if r.size <= 0 || r.leaders != 0 || r.waiting != 0 {
		t.Errorf("no leader, no job: got %+v, want size > 0, 0 leaders, 0 waiting", r)
	}

	// A lease that ended a minute ago still counts (the admin status page's
	// 2-minute grace); one that ended 3 minutes ago does not.
	exec(`INSERT INTO river.river_leader (elected_at, expires_at, leader_id, name)
		VALUES (now() - interval '10 minutes', now() - interval '3 minutes', 'old', 'default')`)
	if r := runMonitorQuery(t, pool, sql); r.leaders != 0 {
		t.Errorf("a lease that ended 3 minutes ago: %d leaders, want 0", r.leaders)
	}
	exec(`UPDATE river.river_leader SET expires_at = now() - interval '1 minute'`)
	if r := runMonitorQuery(t, pool, sql); r.leaders != 1 {
		t.Errorf("a lease that ended a minute ago: %d leaders, want 1", r.leaders)
	}
	exec(`UPDATE river.river_leader SET expires_at = now() + interval '30 seconds'`)
	if r := runMonitorQuery(t, pool, sql); r.leaders != 1 {
		t.Errorf("a live lease: %d leaders, want 1", r.leaders)
	}

	// Only available jobs due more than 15 minutes ago are waiting too long.
	job("available", "5 minutes")
	job("retryable", "30 minutes")
	job("completed", "30 minutes")
	if r := runMonitorQuery(t, pool, sql); r.waiting != 0 {
		t.Errorf("no job waiting over 15 minutes: %d waiting, want 0", r.waiting)
	}
	job("available", "20 minutes")
	job("available", "2 hours")
	if r := runMonitorQuery(t, pool, sql); r.waiting != 2 || r.leaders != 1 {
		t.Errorf("two jobs waiting over 15 minutes: got %+v, want 1 leader, 2 waiting", r)
	}
}
