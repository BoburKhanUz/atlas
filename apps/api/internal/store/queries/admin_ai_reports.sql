-- The admin panel's "Shikoyatlar" (docs/plan/R4.md): the AI content
-- reports, newest first. The list reads no note and no copy; one report's
-- page reads both (the panel's one named privacy exception, audited).

-- name: AdminAiReports :many
-- A page of the reports: open (not reviewed), reviewed or all, of one kind
-- or every kind; with whose they are.
SELECT r."id", r."kind", r."reason", (r."note" IS NOT NULL)::boolean AS has_note, r."createdAt", r."reviewedAt",
       r."userId", u."email", u."phone"
  FROM "AiReport" r JOIN "User" u ON u."id" = r."userId"
 WHERE (sqlc.arg(status)::text = 'all' OR (sqlc.arg(status)::text = 'open') = (r."reviewedAt" IS NULL))
   AND (sqlc.narg(kind)::text IS NULL OR r."kind" = sqlc.narg(kind)::text)
 ORDER BY r."createdAt" DESC, r."id" DESC
 LIMIT sqlc.arg(row_limit) OFFSET sqlc.arg(row_offset);

-- name: CountAdminAiReports :one
SELECT count(*)::int FROM "AiReport" r
 WHERE (sqlc.arg(status)::text = 'all' OR (sqlc.arg(status)::text = 'open') = (r."reviewedAt" IS NULL))
   AND (sqlc.narg(kind)::text IS NULL OR r."kind" = sqlc.narg(kind)::text);

-- name: AdminAiReport :one
-- One report with its note and copy, whose it is and who reviewed it (null
-- when that admin's record is gone).
SELECT r."id", r."kind", r."reason", r."note", r."content", r."createdAt", r."reviewedAt",
       r."userId", u."email", u."phone", a."email" AS reviewer
  FROM "AiReport" r JOIN "User" u ON u."id" = r."userId"
  LEFT JOIN "AdminUser" a ON a."id" = r."reviewedBy"
 WHERE r."id" = sqlc.arg(id);

-- name: ReviewAiReport :execrows
-- The first review of a report, at the database clock (as the report's own
-- time and the yearly cleanup's cutoff); a reviewed one is left as it is. A
-- second admin's review waits for the first's row lock and then changes
-- nothing.
UPDATE "AiReport" SET "reviewedAt" = atlas_now() AT TIME ZONE 'UTC', "reviewedBy" = sqlc.arg(admin_id)::text
 WHERE "id" = sqlc.arg(id) AND "reviewedAt" IS NULL;
