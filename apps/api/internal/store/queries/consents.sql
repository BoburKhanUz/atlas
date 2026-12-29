-- The consents for each purpose (A1, docs/plan/A1-adults-and-consents.md).
-- A row is open while it is neither withdrawn nor replaced; a user has at
-- most one open row of a kind.
--
-- The rows are dated by the clock at the moment they are written, on
-- atlas_now()'s clock: atlas_now() alone is when the transaction began, and
-- one that waited for the user's row would date a withdrawal before the
-- consent it ends. greatest() keeps the milliseconds' rounding from doing it.

-- name: AccountStanding :one
-- What decides whether an account may be used, and whether its data may be
-- sent to the AI service, in one snapshot: its birth date, its block, the
-- versions of the legal texts it accepted (an acceptance that ended does not
-- count), the newest first, at most "limit" of them, and its open consents (each kind beside its version).
SELECT u."birthDate", (u."blockedAt" IS NOT NULL)::boolean AS "blocked",
       ARRAY(SELECT l."version" FROM "LegalConsent" l WHERE l."userId" = u."id" AND l."endedAt" IS NULL
              ORDER BY l."acceptedAt" DESC, l."id" DESC LIMIT sqlc.arg('limit')::integer)::text[] AS "acceptedVersions",
       ARRAY(SELECT c."kind" FROM "UserConsent" c WHERE c."userId" = u."id" AND c."withdrawnAt" IS NULL AND c."replacedAt" IS NULL
              ORDER BY c."kind")::text[] AS "consentKinds",
       ARRAY(SELECT c."version" FROM "UserConsent" c WHERE c."userId" = u."id" AND c."withdrawnAt" IS NULL AND c."replacedAt" IS NULL
              ORDER BY c."kind")::text[] AS "consentVersions"
  FROM "User" u WHERE u."id" = sqlc.arg(user_id);

-- name: MadeByDemoSeed :one
-- Whether the demo seed made the account, or its wardrobe: a garment has the
-- seed's analysis, or a consent was given by the server.
SELECT (EXISTS (SELECT 1 FROM "WardrobeItem" w WHERE w."userId" = sqlc.arg(user_id) AND w."analysisProvider" = sqlc.arg(analysis_provider)::text)
     OR EXISTS (SELECT 1 FROM "UserConsent" c WHERE c."userId" = sqlc.arg(user_id) AND c."grantedVia" = sqlc.arg(via)::text))::boolean;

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
UPDATE "UserConsent" SET "replacedAt" = greatest(atlas_now() + (clock_timestamp() - now()), "grantedAt")
 WHERE "userId" = sqlc.arg(user_id) AND "kind" = sqlc.arg(kind) AND "withdrawnAt" IS NULL AND "replacedAt" IS NULL;

-- name: CreateUserConsent :exec
INSERT INTO "UserConsent" ("id", "userId", "kind", "version", "grantedAt", "grantedVia", "grantedAppVersion")
VALUES (sqlc.arg(id), sqlc.arg(user_id), sqlc.arg(kind), sqlc.arg(version), atlas_now() + (clock_timestamp() - now()), sqlc.arg(via), sqlc.narg(app_version));

-- name: WithdrawOpenConsent :exec
UPDATE "UserConsent" SET "withdrawnAt" = greatest(atlas_now() + (clock_timestamp() - now()), "grantedAt"),
       "withdrawnVia" = sqlc.arg(via)::text, "withdrawnAppVersion" = sqlc.narg(app_version)
 WHERE "userId" = sqlc.arg(user_id) AND "kind" = sqlc.arg(kind) AND "withdrawnAt" IS NULL AND "replacedAt" IS NULL;

-- name: EndLegalConsents :exec
-- The user's acceptances of the texts stop counting (legal.StartOver); the
-- rows stay.
UPDATE "LegalConsent" SET "endedAt" = greatest(atlas_now() + (clock_timestamp() - now()), "acceptedAt")
 WHERE "userId" = sqlc.arg(user_id) AND "endedAt" IS NULL;

-- name: ClearUserBirthDate :exec
UPDATE "User" SET "birthDate" = NULL, "updatedAt" = atlas_now() WHERE "id" = sqlc.arg(id);
