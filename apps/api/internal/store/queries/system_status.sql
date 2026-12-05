-- The admin panel's system status (B8.7c, docs/plan/B8.md: Tizim holati).
-- River's and goose's tables are declared for sqlc in internal/store/foreign.

-- name: StatusLeader :many
-- River's leader, when one holds the lease (at most one row).
SELECT elected_at, expires_at FROM river.river_leader;

-- name: StatusLastSuccesses :many
-- Each listed job kind's last successful run that River still keeps.
SELECT kind, max(finalized_at)::timestamptz AS last_success
  FROM river.river_job
 WHERE state = 'completed' AND kind = ANY(sqlc.arg(kinds)::text[])
 GROUP BY kind;

-- name: StatusQueue :one
-- Jobs waiting, waiting to retry, and failed for good since a time.
SELECT count(*) FILTER (WHERE state = 'available')::int AS waiting,
       count(*) FILTER (WHERE state = 'retryable')::int AS retrying,
       count(*) FILTER (WHERE state = 'discarded' AND finalized_at >= sqlc.arg(failed_since)::timestamptz)::int AS failed
  FROM river.river_job
 WHERE state IN ('available', 'retryable', 'discarded');

-- name: StatusOpenAICalls :one
-- The OpenAI calls since a time, the cancelled ones left out: how many, how
-- many failed (as the AI centre's "Xatolar" counts a failure: the same rule
-- as admin_ai.sql, tied to it by a test) and their median time in
-- milliseconds, a half rounded up (-1 with none).
SELECT count(*)::int AS calls,
       count(*) FILTER (WHERE r."outcome" <> 'ok'
                        AND NOT (r."feature" = 'color_analysis' AND r."errorCode" IN ('invalid_request', 'error')))::int AS failed,
       COALESCE(round((percentile_cont(0.5) WITHIN GROUP (ORDER BY r."latencyMs"))::numeric), -1)::int AS median_ms
  FROM "AiCall" r
 WHERE r."provider" = 'openai' AND r."errorCode" IS DISTINCT FROM 'cancelled'
   AND r.at >= sqlc.arg(since)::timestamptz;

-- name: StatusSchemaVersion :one
-- The last applied migration's number.
SELECT COALESCE(max(version_id), 0)::bigint FROM goose_db_version WHERE is_applied;
