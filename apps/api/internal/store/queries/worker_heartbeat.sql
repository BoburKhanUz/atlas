-- The worker's heartbeat (P0-A, migrations/00022_worker_heartbeat.sql): one
-- row, written by `lookly worker` and read by `lookly health --worker` and
-- the system status. Times are the database's clock (atlas_now()), so the
-- worker's and the checker's clocks never disagree.

-- name: WriteWorkerHeartbeat :exec
INSERT INTO "WorkerHeartbeat" (id, "beatAt", version)
VALUES (1, atlas_now(), sqlc.arg(version))
ON CONFLICT (id) DO UPDATE SET "beatAt" = EXCLUDED."beatAt", version = EXCLUDED.version;

-- name: ReadWorkerHeartbeat :many
-- The last beat (no row: none yet) and its age in milliseconds by the
-- database's clock.
SELECT "beatAt", version,
       floor(extract(epoch FROM (atlas_now() - "beatAt")) * 1000)::bigint AS age_ms
  FROM "WorkerHeartbeat"
 WHERE id = 1;
