-- The consents for each purpose (A1, docs/plan/A1-adults-and-consents.md).
-- A row is open while it is neither withdrawn nor replaced; a user has at
-- most one open row of a kind.

-- name: AccountStanding :one
-- What decides whether an account may be used, and whether its data may be
-- sent anywhere: its birth date, its block and the versions of the legal
-- texts it accepted, the newest first, at most "limit" of them.
SELECT u."birthDate", (u."blockedAt" IS NOT NULL)::boolean AS "blocked",
       ARRAY(SELECT l."version" FROM "LegalConsent" l WHERE l."userId" = u."id"
              ORDER BY l."acceptedAt" DESC, l."id" DESC LIMIT sqlc.arg('limit')::integer)::text[] AS "acceptedVersions"
  FROM "User" u WHERE u."id" = sqlc.arg(user_id);

-- name: OpenConsentVersion :one
-- The version the user's open consent of the kind was given to.
SELECT "version" FROM "UserConsent"
 WHERE "userId" = sqlc.arg(user_id) AND "kind" = sqlc.arg(kind) AND "withdrawnAt" IS NULL AND "replacedAt" IS NULL;

-- name: LastConsents :many
-- The user's last consent of each kind: the open one, or the one given last.
SELECT DISTINCT ON ("kind") "kind", "version", "grantedAt", "withdrawnAt" FROM "UserConsent"
 WHERE "userId" = sqlc.arg(user_id)
 ORDER BY "kind", ("withdrawnAt" IS NULL AND "replacedAt" IS NULL) DESC, "grantedAt" DESC, "id" DESC;

-- name: ReplaceOpenConsent :exec
-- Ends the open consent because the same one is given to a newer version.
UPDATE "UserConsent" SET "replacedAt" = atlas_now()
 WHERE "userId" = sqlc.arg(user_id) AND "kind" = sqlc.arg(kind) AND "withdrawnAt" IS NULL AND "replacedAt" IS NULL;

-- name: CreateUserConsent :exec
INSERT INTO "UserConsent" ("id", "userId", "kind", "version", "grantedAt", "grantedVia", "grantedAppVersion")
VALUES (sqlc.arg(id), sqlc.arg(user_id), sqlc.arg(kind), sqlc.arg(version), atlas_now(), sqlc.arg(via), sqlc.narg(app_version));

-- name: WithdrawOpenConsent :exec
UPDATE "UserConsent" SET "withdrawnAt" = atlas_now(), "withdrawnVia" = sqlc.arg(via)::text, "withdrawnAppVersion" = sqlc.narg(app_version)
 WHERE "userId" = sqlc.arg(user_id) AND "kind" = sqlc.arg(kind) AND "withdrawnAt" IS NULL AND "replacedAt" IS NULL;
