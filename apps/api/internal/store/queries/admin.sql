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

-- name: CreateAdminSession :exec
INSERT INTO "AdminSession" (id, "adminId", "tokenHash", stage, "createdAt", "lastSeenAt", "expiresAt", ip)
VALUES (sqlc.arg(id), sqlc.arg(admin_id), sqlc.arg(token_hash), sqlc.arg(stage), sqlc.arg(now), sqlc.arg(now),
        sqlc.arg(expires_at), sqlc.narg(ip));

-- Lock order: a transaction that changes an admin and their sessions locks
-- the AdminUser row first (AdminUserByIDForUpdate, or an UPDATE of it), then
-- the AdminSession rows; so a step that starts from a token finds the session
-- without a lock (AdminSessionByToken), locks its admin, then the session.
-- name: AdminSessionByIDForUpdate :one
SELECT * FROM "AdminSession" WHERE id = sqlc.arg(id) FOR UPDATE;

-- name: AdminSessionByToken :one
SELECT sqlc.embed(s), sqlc.embed(a)
FROM "AdminSession" s JOIN "AdminUser" a ON a.id = s."adminId"
WHERE s."tokenHash" = sqlc.arg(token_hash);

-- name: TouchAdminSession :exec
UPDATE "AdminSession" SET "lastSeenAt" = sqlc.arg(now) WHERE id = sqlc.arg(id) AND "lastSeenAt" < sqlc.arg(now);

-- name: CountAdminSessionCode :one
UPDATE "AdminSession" SET "codeAttempts" = "codeAttempts" + 1 WHERE id = sqlc.arg(id) RETURNING "codeAttempts";

-- name: RevokeAdminSession :exec
UPDATE "AdminSession" SET "revokedAt" = sqlc.arg(now) WHERE id = sqlc.arg(id) AND "revokedAt" IS NULL;

-- name: RevokeOtherAdminSessions :execrows
UPDATE "AdminSession" SET "revokedAt" = sqlc.arg(now)
WHERE "adminId" = sqlc.arg(admin_id) AND id <> sqlc.arg(keep_id) AND "revokedAt" IS NULL;

-- An authenticator being added (not yet confirmed) replaces an earlier
-- unconfirmed one.
-- name: SetAdminPendingTotp :exec
UPDATE "AdminUser" SET "totpSecret" = sqlc.arg(secret), "totpLastStep" = NULL
WHERE id = sqlc.arg(id) AND "totpConfirmedAt" IS NULL;

-- name: ConfirmAdminTotp :execrows
UPDATE "AdminUser" SET "totpConfirmedAt" = sqlc.arg(now), "totpLastStep" = sqlc.arg(step)
WHERE id = sqlc.arg(id) AND "totpConfirmedAt" IS NULL AND "totpSecret" IS NOT NULL;

-- A code's step is used once: only a later step than the last moves it.
-- name: UseAdminTotpStep :execrows
UPDATE "AdminUser" SET "totpLastStep" = sqlc.arg(step)
WHERE id = sqlc.arg(id) AND "totpConfirmedAt" IS NOT NULL AND ("totpLastStep" IS NULL OR "totpLastStep" < sqlc.arg(step));

-- name: ResealAdminTotp :exec
UPDATE "AdminUser" SET "totpSecret" = sqlc.arg(secret) WHERE id = sqlc.arg(id);

-- name: SetAdminLastLogin :exec
UPDATE "AdminUser" SET "lastLoginAt" = sqlc.arg(now) WHERE id = sqlc.arg(id);

-- name: SetAdminPassword :exec
UPDATE "AdminUser" SET "passwordHash" = sqlc.arg(password_hash) WHERE id = sqlc.arg(id);

-- name: AdminUserByIDForUpdate :one
SELECT * FROM "AdminUser" WHERE id = sqlc.arg(id) FOR UPDATE;
