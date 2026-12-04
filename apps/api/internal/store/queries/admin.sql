-- The admin panel's accounts, sessions and audit log (B8, docs/plan/B8.md).

-- name: CreateAdminUser :exec
INSERT INTO "AdminUser" (id, email, name, role, "passwordHash")
VALUES (sqlc.arg(id), sqlc.arg(email), sqlc.arg(name), sqlc.arg(role), sqlc.narg(password_hash));

-- name: AdminUserByEmail :one
SELECT * FROM "AdminUser" WHERE email = sqlc.arg(email);

-- name: AdminUserByID :one
SELECT * FROM "AdminUser" WHERE id = sqlc.arg(id);

-- The server command's recovery: a new password, the authenticator to be
-- set again at the next sign-in, no pending invite, enabled.
-- name: ResetAdminUser :one
UPDATE "AdminUser"
SET "passwordHash" = sqlc.arg(password_hash), "totpSecret" = NULL, "totpConfirmedAt" = NULL, "totpLastStep" = NULL,
    "inviteHash" = NULL, "inviteExpiresAt" = NULL, "disabledAt" = NULL
WHERE email = sqlc.arg(email)
RETURNING *;

-- name: RevokeAdminSessions :execrows
UPDATE "AdminSession" SET "revokedAt" = sqlc.arg(now)
WHERE "adminId" = sqlc.arg(admin_id) AND "revokedAt" IS NULL;

-- name: InsertAdminAudit :exec
INSERT INTO "AdminAuditLog" (at, "adminId", "adminEmail", action, "targetType", "targetId", "targetLabel", details, ip)
VALUES (sqlc.arg(at), sqlc.narg(admin_id), sqlc.arg(admin_email), sqlc.arg(action), sqlc.narg(target_type),
        sqlc.narg(target_id), sqlc.narg(target_label), sqlc.arg(details), sqlc.narg(ip));
