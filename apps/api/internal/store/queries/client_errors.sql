-- The stored client error reports (P1.3, docs/plan/P1-admin-insights.md):
-- written by POST /api/v1/client-errors, read by the admin panel, deleted
-- after 90 days by the cleanup. No user, no stack.

-- name: InsertClientError :exec
-- One report (a request's reports are written in one transaction), received
-- now: atlas_now() is the UTC wall clock, read as UTC into timestamptz.
INSERT INTO "ClientError" ("at", platform, kind, fatal, "appVersion", "osVersion", "errorType", message, route, "occurredAt")
VALUES (atlas_now() AT TIME ZONE 'UTC', sqlc.arg(platform), sqlc.arg(kind), sqlc.arg(fatal), sqlc.arg(app_version), sqlc.narg(os_version), sqlc.arg(error_type),
        sqlc.arg(message), sqlc.narg(route), sqlc.narg(occurred_at));

-- name: AdminClientErrorCounts :one
-- The reports of [from, to) and of [prev_from, prev_to), and the fatal ones
-- of [from, to).
SELECT (count(*) FILTER (WHERE e."at" >= sqlc.arg(from_at)::timestamptz AND e."at" < sqlc.arg(to_at)::timestamptz))::int AS reports,
       (count(*) FILTER (WHERE e."at" >= sqlc.arg(prev_from_at)::timestamptz AND e."at" < sqlc.arg(prev_to_at)::timestamptz))::int AS reports_previous,
       (count(*) FILTER (WHERE e."at" >= sqlc.arg(from_at)::timestamptz AND e."at" < sqlc.arg(to_at)::timestamptz AND e.fatal))::int AS fatal
  FROM "ClientError" e
 WHERE e."at" >= LEAST(sqlc.arg(from_at)::timestamptz, sqlc.arg(prev_from_at)::timestamptz);

-- name: AdminClientErrorPlatforms :many
SELECT e.platform, count(*)::int AS reports
  FROM "ClientError" e
 WHERE e."at" >= sqlc.arg(from_at)::timestamptz AND e."at" < sqlc.arg(to_at)::timestamptz
 GROUP BY 1;

-- name: AdminClientErrorAppVersions :many
-- The 10 app versions with the most reports in [from, to).
SELECT e."appVersion" AS app_version, count(*)::int AS reports
  FROM "ClientError" e
 WHERE e."at" >= sqlc.arg(from_at)::timestamptz AND e."at" < sqlc.arg(to_at)::timestamptz
 GROUP BY 1
 ORDER BY reports DESC, 1
 LIMIT 10;

-- name: AdminClientErrorBuckets :many
-- The reports of [from, to) per bucket (bucket n starts n buckets after from).
SELECT floor(extract(epoch FROM (e."at" - sqlc.arg(from_at)::timestamptz)) / sqlc.arg(bucket_seconds)::int)::int AS bucket,
       count(*)::int AS reports
  FROM "ClientError" e
 WHERE e."at" >= sqlc.arg(from_at)::timestamptz AND e."at" < sqlc.arg(to_at)::timestamptz
 GROUP BY 1;

-- name: AdminClientErrorGroups :many
-- The 20 groups (platform, kind, error type, the message's first 200
-- characters) with the most reports in [from, to): their fatal reports, and
-- the time and app version of the last one received (latest "at", then id).
WITH e AS (
  SELECT e.id, e."at", e.platform, e.kind, e."errorType" AS error_type, left(e.message, 200) AS message, e.fatal, e."appVersion"
    FROM "ClientError" e
   WHERE e."at" >= sqlc.arg(from_at)::timestamptz AND e."at" < sqlc.arg(to_at)::timestamptz
), g AS (
  SELECT e.platform, e.kind, e.error_type, e.message, count(*)::int AS reports, (count(*) FILTER (WHERE e.fatal))::int AS fatal
    FROM e
   GROUP BY 1, 2, 3, 4
), last AS (
  SELECT DISTINCT ON (e.platform, e.kind, e.error_type, e.message)
         e.platform, e.kind, e.error_type, e.message, e."at" AS last_at, e."appVersion" AS app_version, e.id AS last_id
    FROM e
   ORDER BY e.platform, e.kind, e.error_type, e.message, e."at" DESC, e.id DESC
)
SELECT g.platform, g.kind, g.error_type, g.message, g.reports, g.fatal, l.last_at, l.app_version
  FROM g
  JOIN last l USING (platform, kind, error_type, message)
 ORDER BY g.reports DESC, l.last_at DESC, l.last_id DESC
 LIMIT 20;
