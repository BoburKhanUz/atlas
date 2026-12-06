-- The admin panel's AI centre (B8.4, docs/plan/B8.md: AI markazi, AI
-- figures from the records): figures computed on request from the AI call
-- records. A failed call is outcome timeout or error, except the error code
-- cancelled (the user left) and a colour analysis's invalid_request or error
-- (a selfie or picture that could not be used); the same rule is in both
-- queries below and in StatusOpenAICalls (system_status.sql), which a test
-- ties to the AI centre's count.

-- name: AdminAiNow :one
-- The database clock (atlas_now() is the UTC wall clock), as an instant.
SELECT (atlas_now() AT TIME ZONE 'UTC')::timestamptz AS now;

-- name: AdminAiFigures :many
-- The records of [from, to) per part (level 3), per provider and model
-- (level 4) and in all (level 7: always one row, zeros when empty).
-- unpriced counts the successful calls of a real provider that carry no
-- cost (its prices are not configured, or it reported no token counts):
-- while any exist the cost is unknown.
WITH c AS (
  SELECT r."feature", r."provider", r."model", r."latencyMs", r."inputTokens", r."outputTokens", r."costUsd",
         r."errorCode" IS NOT DISTINCT FROM 'cancelled' AS cancelled,
         (r."outcome" <> 'ok' AND r."errorCode" IS DISTINCT FROM 'cancelled'
          AND NOT (r."feature" = 'color_analysis' AND r."errorCode" IN ('invalid_request', 'error'))) AS failed,
         (r."outcome" = 'ok' AND r."provider" <> 'deterministic' AND r."costUsd" IS NULL) AS unpriced
    FROM "AiCall" r
   WHERE r."at" >= sqlc.arg(from_at)::timestamptz AND r."at" < sqlc.arg(to_at)::timestamptz
)
SELECT GROUPING(c."feature", c."provider", c."model")::int AS level,
       COALESCE(c."feature", '')::text AS feature, COALESCE(c."provider", '')::text AS provider, COALESCE(c."model", '')::text AS model,
       count(*)::int AS calls,
       (count(*) FILTER (WHERE c.failed))::int AS failures,
       (count(*) FILTER (WHERE c.cancelled))::int AS cancelled,
       COALESCE(sum(c."latencyMs") FILTER (WHERE NOT c.cancelled), 0)::bigint AS latency_ms_sum,
       COALESCE(sum(c."inputTokens"), 0)::bigint AS input_tokens,
       COALESCE(sum(c."outputTokens"), 0)::bigint AS output_tokens,
       COALESCE(sum(c."costUsd"), 0)::text AS cost_usd,
       (count(*) FILTER (WHERE c.unpriced))::int AS unpriced
  FROM c
 GROUP BY GROUPING SETS ((c."feature"), (c."provider", c."model"), ())
 ORDER BY level, calls DESC, feature, provider, model;

-- name: AdminAiRecentFailures :many
-- The last 20 failed calls, any time, newest first.
SELECT r."at", r."feature", r."provider", r."model", r."outcome", COALESCE(r."errorCode", '')::text AS error_code, r."latencyMs"
  FROM "AiCall" r
 WHERE r."outcome" <> 'ok' AND r."errorCode" IS DISTINCT FROM 'cancelled'
   AND NOT (r."feature" = 'color_analysis' AND r."errorCode" IN ('invalid_request', 'error'))
 ORDER BY r."at" DESC, r."id" DESC
 LIMIT 20;

-- name: AdminAiLatency :many
-- The successful calls of [from, to) per part: their number and the median
-- and 95th percentile of their latency (P1.2, docs/plan/P1-admin-insights.md).
SELECT r."feature", count(*)::int AS calls,
       (percentile_disc(0.5) WITHIN GROUP (ORDER BY r."latencyMs"))::int AS p50_ms,
       (percentile_disc(0.95) WITHIN GROUP (ORDER BY r."latencyMs"))::int AS p95_ms
  FROM "AiCall" r
 WHERE r."at" >= sqlc.arg(from_at)::timestamptz AND r."at" < sqlc.arg(to_at)::timestamptz AND r."outcome" = 'ok'
 GROUP BY r."feature";

-- name: AdminAiErrorCodes :many
-- The failed calls of [from, to) (the failure rule above) per part, outcome
-- and error code, most frequent first, at most 10.
SELECT r."feature", r."outcome", COALESCE(r."errorCode", 'unknown')::text AS error_code, count(*)::int AS calls
  FROM "AiCall" r
 WHERE r."at" >= sqlc.arg(from_at)::timestamptz AND r."at" < sqlc.arg(to_at)::timestamptz
   AND r."outcome" <> 'ok' AND r."errorCode" IS DISTINCT FROM 'cancelled'
   AND NOT (r."feature" = 'color_analysis' AND r."errorCode" IN ('invalid_request', 'error'))
 GROUP BY 1, 2, 3
 ORDER BY calls DESC, 1, 2, 3
 LIMIT 10;
