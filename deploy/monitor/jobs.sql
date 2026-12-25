-- Read by deploy/monitor/monitor.sh (docs/deploy/monitoring.md) and run with
-- psql in the postgres container. One row, three numbers:
--   the database's size in bytes;
--   River's leaders whose lease is live, by the admin status page's rule
--   (internal/admin/status.go: a lease that ended under 2 minutes ago counts);
--   the jobs that have waited more than 15 minutes to start (monitor.sh's
--   job_wait_minutes names the same 15 in its alert).
-- apps/api/migrations/monitor_sql_integration_test.go runs this file against
-- the real schema and River's tables.
SELECT pg_database_size(current_database()),
       (SELECT count(*) FROM river.river_leader WHERE expires_at > now() - interval '2 minutes'),
       (SELECT count(*) FROM river.river_job WHERE state = 'available' AND scheduled_at < now() - interval '15 minutes')
