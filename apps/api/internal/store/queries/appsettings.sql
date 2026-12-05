-- App settings (internal/appsettings): values the owner edits in the admin
-- panel (B8), keyed by names the server fixes. A key without a row is not
-- set.

-- name: AppSettings :many
-- The rows of the given keys (a bounded list the caller names); keys without
-- a row are left out.
SELECT key, value FROM "AppSetting" WHERE key = ANY(sqlc.arg(keys)::text[]) ORDER BY key;

-- name: LockAppSettingsForChange :exec
-- Serializes the saves (B8.6), so each one's audit entry names the value it
-- replaced; reads are not blocked.
LOCK TABLE "AppSetting" IN SHARE ROW EXCLUSIVE MODE;

-- name: PutAppSetting :exec
INSERT INTO "AppSetting" (key, value) VALUES (sqlc.arg(key), sqlc.arg(value))
ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, "updatedAt" = now();

-- name: DeleteAppSetting :exec
DELETE FROM "AppSetting" WHERE key = sqlc.arg(key);
