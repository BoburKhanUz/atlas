-- App settings (internal/appsettings): values the owner edits in the admin
-- panel (B8), keyed by names the server fixes. A key without a row is not
-- set.

-- name: AppSettings :many
-- The rows of the given keys (a bounded list the caller names); keys without
-- a row are left out.
SELECT key, value FROM "AppSetting" WHERE key = ANY(sqlc.arg(keys)::text[]) ORDER BY key;
