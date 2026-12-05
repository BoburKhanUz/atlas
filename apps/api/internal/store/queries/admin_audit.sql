-- The admin panel's audit log (B8.7b, docs/plan/B8.md: Audit jurnali). The
-- filters are optional: a NULL leaves its condition out. Times are instants
-- (the log's columns are timestamptz): [from, to) of the period, either end
-- open when NULL.

-- name: CountAdminAudit :one
SELECT count(*)::int
  FROM "AdminAuditLog" l
 WHERE (sqlc.narg(admin_id)::text IS NULL OR l."adminId" = sqlc.narg(admin_id)::text)
   AND (sqlc.narg(action)::text IS NULL OR l.action = sqlc.narg(action)::text)
   AND (sqlc.narg(target)::text IS NULL OR l."targetLabel" = sqlc.narg(target)::text)
   AND (sqlc.narg(from_at)::timestamptz IS NULL OR l.at >= sqlc.narg(from_at)::timestamptz)
   AND (sqlc.narg(to_at)::timestamptz IS NULL OR l.at < sqlc.narg(to_at)::timestamptz);

-- name: ListAdminAudit :many
-- A page, newest first (ties by id, so a page never repeats or skips one),
-- with the maker's current name when the maker is an admin.
SELECT l.id, l.at, l."adminId", l."adminEmail", l.action, l."targetType", l."targetId", l."targetLabel", l.details, l.ip,
       a.name AS admin_name
  FROM "AdminAuditLog" l
  LEFT JOIN "AdminUser" a ON a.id = l."adminId"
 WHERE (sqlc.narg(admin_id)::text IS NULL OR l."adminId" = sqlc.narg(admin_id)::text)
   AND (sqlc.narg(action)::text IS NULL OR l.action = sqlc.narg(action)::text)
   AND (sqlc.narg(target)::text IS NULL OR l."targetLabel" = sqlc.narg(target)::text)
   AND (sqlc.narg(from_at)::timestamptz IS NULL OR l.at >= sqlc.narg(from_at)::timestamptz)
   AND (sqlc.narg(to_at)::timestamptz IS NULL OR l.at < sqlc.narg(to_at)::timestamptz)
 ORDER BY l.at DESC, l.id DESC
 LIMIT sqlc.arg(page_size)::int OFFSET sqlc.arg(page_offset)::int;

-- name: ListAdminsByName :many
-- Every admin, for the log's Admin filter. Admins are a handful; the limit
-- only bounds the answer.
SELECT id, name, email FROM "AdminUser" ORDER BY name, email, id LIMIT 1000;
