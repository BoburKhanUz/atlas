-- The session protocol (docs/architecture/sessions.md), run by
-- internal/session in one read-committed transaction per request. Lock
-- order, always: the family, then the session, then its successor.

-- name: SessionNow :one
-- The request time: the database clock, read before any lock wait.
SELECT atlas_now()::timestamp(3) AS now;

-- name: FindSessionByTokenHash :one
-- No lock: this only finds the family to lock first.
SELECT "id", "familyId" FROM "Session" WHERE "tokenHash" = $1;

-- name: FindSessionFamilyOfUser :one
-- Sign-out by an access token's session id, scoped to its user.
SELECT "familyId" FROM "Session" WHERE "id" = $1 AND "userId" = $2;

-- name: LockSessionFamily :one
SELECT "id", "userId", "clientType", "absoluteExpiresAt", "revokedAt"
  FROM "SessionFamily" WHERE "id" = $1 FOR UPDATE;

-- name: LockSession :one
SELECT "id", "userId", "familyId", "tokenHash", "expiresAt", "revokedAt", "replacedById",
       "rotatedAt", "rotatedAtSource", "successorTokenEnc", "userAgent", "deviceName"
  FROM "Session" WHERE "id" = $1 FOR UPDATE;

-- name: LegacyCutoverAt :one
SELECT "value" FROM "SystemMarker" WHERE "key" = 'legacyCutoverAt';

-- name: SessionUser :one
SELECT "id", "email", "phone", "name" FROM "User" WHERE "id" = $1;

-- name: CreateSessionFamily :exec
-- proven: the sign-in was by a code or through Telegram
-- (docs/plan/AP-account-protection.md).
INSERT INTO "SessionFamily" ("id", "userId", "clientType", "createdAt", "absoluteExpiresAt", "provenAt")
VALUES (sqlc.arg(id), sqlc.arg(user_id), sqlc.arg(client_type), sqlc.arg(created_at)::timestamp, sqlc.arg(absolute_expires_at),
        CASE WHEN sqlc.arg(proven)::boolean THEN sqlc.arg(created_at)::timestamp END);

-- name: CreateSession :exec
INSERT INTO "Session" ("id", "userId", "familyId", "tokenHash", "createdAt", "lastUsedAt", "expiresAt", "userAgent", "deviceName")
VALUES (sqlc.arg(id), sqlc.arg(user_id), sqlc.arg(family_id), sqlc.arg(token_hash), sqlc.arg(at), sqlc.arg(at), sqlc.arg(expires_at),
        sqlc.narg(user_agent), sqlc.narg(device_name));

-- name: RecordActiveDay :exec
-- The user used the app at "at" (a new session: a sign-in or a refresh):
-- the Tashkent day is recorded once, with its first time (B8.5, the
-- dashboard's active users; kept 62 days).
INSERT INTO "UserActiveDay" ("userId", "day", "firstAt")
VALUES (sqlc.arg(user_id), (sqlc.arg(at)::timestamp + interval '5 hours')::date, sqlc.arg(at)::timestamp AT TIME ZONE 'UTC')
ON CONFLICT ("userId", "day") DO NOTHING;

-- name: MarkSessionRotated :exec
-- The presented session becomes a rotated one: revoked, pointing at its
-- successor, holding the successor's token encrypted for a grace replay.
UPDATE "Session"
   SET "revokedAt" = sqlc.arg(at)::timestamp, "rotatedAt" = sqlc.arg(at)::timestamp, "rotatedAtSource" = 'db',
       "lastUsedAt" = sqlc.arg(at)::timestamp,
       "replacedById" = sqlc.arg(successor_id)::text, "successorTokenEnc" = sqlc.arg(successor_token_enc)::text
 WHERE "id" = sqlc.arg(id);

-- name: RevokeSessionFamily :exec
-- The caller holds the family lock. The first reason stays.
UPDATE "SessionFamily" SET "revokedAt" = sqlc.arg(at)::timestamp, "revokeReason" = sqlc.arg(reason)::text
 WHERE "id" = sqlc.arg(id) AND "revokedAt" IS NULL;

-- name: RevokeSessionsOfFamily :exec
-- Every live session of a revoked family is stamped, so session rows alone
-- are always enough to enforce the revocation.
UPDATE "Session" SET "revokedAt" = sqlc.arg(at)::timestamp WHERE "familyId" = sqlc.arg(family_id) AND "revokedAt" IS NULL;

-- name: ClearSuccessorCiphertextsOfFamily :exec
UPDATE "Session" SET "successorTokenEnc" = NULL WHERE "familyId" = $1 AND "successorTokenEnc" IS NOT NULL;

-- name: LockSessionFamiliesOfUser :many
-- Every family of the user, live or not, in id order: what changes all of a
-- user's sessions (a password reset, the account's deletion) takes these
-- locks first, as a refresh takes its family's lock first.
SELECT "id" FROM "SessionFamily" WHERE "userId" = $1 ORDER BY "id" FOR UPDATE;

-- name: SharePhoneForSignIn :one
-- The account's number, held FOR SHARE while a sign-in by its SMS code
-- makes its family: the number may have been taken off the account since
-- the code was checked (ConfirmEmailTakeover, another number linked).
SELECT "phone" FROM "User" WHERE "id" = $1 FOR SHARE;

-- name: LockPasswordForSignIn :one
-- The account's password hash, held FOR SHARE while a sign-in makes its
-- family: a password change or reset (which locks the row FOR NO KEY
-- UPDATE) waits for the family to exist and then revokes it, or has
-- committed already and this read sees the new hash.
SELECT "passwordHash" FROM "User" WHERE "id" = $1 FOR SHARE;

-- name: LockLiveSessionFamiliesOfUser :many
-- In id order, so two revocations of one user's families never deadlock.
SELECT "id" FROM "SessionFamily" WHERE "userId" = $1 AND "revokedAt" IS NULL ORDER BY "id" FOR UPDATE;

-- name: SessionIsAlive :one
-- Whether an access token's session still stands, checked on every
-- authenticated request: its family is not revoked (sign-out, reuse, expiry,
-- password reset, block), and the session itself is live or was only
-- rotated. A rotated session's access token stays good until it expires, so
-- requests in flight during a refresh are not refused. A blocked user has no
-- live session, even one a sign-in started while the block was committed
-- (only the mark is checked: an account deleted mid-request is the
-- handlers' "not found", not a dead session).
SELECT EXISTS (
  SELECT 1
    FROM "Session" s
    JOIN "SessionFamily" f ON f."id" = s."familyId"
   WHERE s."id" = sqlc.arg(id) AND s."userId" = sqlc.arg(user_id)
     AND f."revokedAt" IS NULL
     AND NOT EXISTS (SELECT 1 FROM "User" u WHERE u."id" = s."userId" AND u."blockedAt" IS NOT NULL)
     AND (s."revokedAt" IS NULL OR s."replacedById" IS NOT NULL)
) AS alive;
