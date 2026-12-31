-- Accounts (internal/accounts): registration, sign-in, the signed-in user.
-- Until B7 the ids and timestamps Prisma generated are written here: ids by
-- the caller, times from the database clock in UTC.

-- name: UserByEmail :one
SELECT "id", "email", "phone", "name", "passwordHash", "blockedAt" FROM "User" WHERE "email" = sqlc.arg(email)::text;

-- name: UserForResetByEmail :one
-- Whose password a mailed link or code may set: not a demo account's (RV),
-- which has none of its own and is changed by the server's command only.
SELECT u."id" FROM "User" u
 WHERE u."email" = sqlc.arg(email)::text
   AND NOT EXISTS (SELECT 1 FROM "DemoAccount" d WHERE d."userId" = u."id");

-- name: UserIsBlocked :one
-- Whether an account is blocked by an admin (B8); false for no account.
SELECT EXISTS (SELECT 1 FROM "User" WHERE "id" = $1 AND "blockedAt" IS NOT NULL) AS blocked;

-- name: UserByID :one
SELECT "id", "email", "phone", "name", "createdAt" FROM "User" WHERE "id" = $1;

-- name: CreateUser :exec
-- An account made by e-mail registration: it has an e-mail and a password.
-- email_verified: the address was confirmed with an e-mailed code (B9).
INSERT INTO "User" ("id", "email", "name", "passwordHash", "birthDate", "emailVerifiedAt", "createdAt", "updatedAt")
VALUES (sqlc.arg(id), sqlc.arg(email)::text, sqlc.narg(name), sqlc.arg(password_hash)::text, sqlc.narg(birth_date),
        CASE WHEN sqlc.arg(email_verified)::boolean THEN atlas_now() END, atlas_now(), atlas_now());

-- name: CreateUserProfile :exec
INSERT INTO "UserProfile" ("id", "userId", "createdAt", "updatedAt")
VALUES (sqlc.arg(id), sqlc.arg(user_id), atlas_now(), atlas_now());

-- name: CreateUserPreferences :exec
-- language: the one the user chose at registration (uz, en or ru).
INSERT INTO "UserPreferences" ("id", "userId", "preferredStyles", "dislikedStyles", "favoriteColors", "dislikedColors", "language", "createdAt", "updatedAt")
VALUES (sqlc.arg(id), sqlc.arg(user_id), '[]', '[]', '[]', '[]', sqlc.arg(language), atlas_now(), atlas_now());

-- name: UserLanguage :one
-- The user's language (B10): uz for an account without preferences.
-- No row: the account is gone.
SELECT COALESCE((SELECT p.language FROM "UserPreferences" p WHERE p."userId" = u.id), 'uz')::text AS language
FROM "User" u WHERE u.id = sqlc.arg(user_id);

-- name: CreateLegalConsent :exec
-- ageConfirmed: the user accepted the texts as someone of 18 or older;
-- guardianConsent: the box of the apps released from 2026-12-03 to
-- 2026-12-28, which also covered a guardian's agreement. At least one of
-- them is true (the request's rule).
INSERT INTO "LegalConsent" ("id", "userId", "version", "ageConfirmed", "guardianConsent", "acceptedAt")
VALUES (sqlc.arg(id), sqlc.arg(user_id), sqlc.arg(version), sqlc.arg(age_confirmed), sqlc.arg(guardian_consent), atlas_now());

-- name: ReplacePasswordHash :execrows
-- A stronger hash of the same password, after a successful sign-in. Only if
-- the stored hash is still the one that was verified: a password changed in
-- between is not overwritten.
UPDATE "User" SET "passwordHash" = sqlc.arg(new_hash)::text, "updatedAt" = atlas_now()
 WHERE "id" = sqlc.arg(id) AND "passwordHash" = sqlc.arg(old_hash)::text;

-- name: ConsentRecorded :one
-- Whether an acceptance of the version counts: an ended one is given again.
SELECT EXISTS (SELECT 1 FROM "LegalConsent" WHERE "userId" = sqlc.arg(user_id) AND "version" = sqlc.arg(version) AND "endedAt" IS NULL);

-- name: LockUser :one
-- The user's row, locked until the transaction ends: what changes an
-- account goes one request at a time (consent, profile, password reset),
-- and not while the account is being deleted. NO KEY: a session being
-- created for the user meanwhile (its foreign key) is not held up, so a
-- refresh in flight cannot deadlock with a password reset.
SELECT "id" FROM "User" WHERE "id" = $1 FOR NO KEY UPDATE;

-- Password reset links (password reset by e-mail). Only the hash of a
-- link's token is stored.

-- name: ResetTokenUser :one
SELECT "userId" FROM "PasswordResetToken" WHERE "tokenHash" = $1;

-- name: LockResetToken :one
SELECT "expiresAt" FROM "PasswordResetToken" WHERE "tokenHash" = $1 FOR UPDATE;

-- name: CreateResetToken :execrows
-- A link that works from now (the database clock) for ttl_seconds, made
-- only while the address it is mailed to is still the account's: replacing
-- the address (AU) ends the links made before it. KEY SHARE waits for a
-- replacement in flight and then sees its address.
INSERT INTO "PasswordResetToken" ("id", "userId", "tokenHash", "createdAt", "expiresAt")
SELECT sqlc.arg(id)::text, u."id", sqlc.arg(token_hash)::text, atlas_now(),
       atlas_now() + make_interval(secs => sqlc.arg(ttl_seconds)::double precision)
  FROM "User" u WHERE u."id" = sqlc.arg(user_id) AND u."email" = sqlc.arg(email)::text FOR KEY SHARE OF u;

-- name: DeleteEarlierResetTokens :exec
-- The user's links made before the given one (by time, then id), once that
-- one has left. A link made after it stays: two jobs for one user at the
-- same time must not end each other's link.
DELETE FROM "PasswordResetToken" AS earlier USING "PasswordResetToken" AS sent
 WHERE sent."tokenHash" = sqlc.arg(sent_token_hash) AND earlier."userId" = sent."userId"
   AND (earlier."createdAt", earlier."id") < (sent."createdAt", sent."id");

-- name: DeleteResetTokensOfUser :exec
DELETE FROM "PasswordResetToken" WHERE "userId" = $1;

-- name: DeleteResetToken :exec
DELETE FROM "PasswordResetToken" WHERE "tokenHash" = $1;

-- name: SetPasswordHash :exec
UPDATE "User" SET "passwordHash" = sqlc.arg(password_hash)::text, "updatedAt" = atlas_now() WHERE "id" = sqlc.arg(id);

-- name: DeleteUser :execrows
-- The schema completes it: every row the user owns goes with it (ON DELETE
-- CASCADE; a test walks the foreign keys).
DELETE FROM "User" WHERE "id" = $1;
