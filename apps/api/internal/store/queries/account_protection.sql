-- Proof before the ways to sign in change, and the mails that tell of a
-- change (docs/plan/AP-account-protection.md; migration 00031). "MethodProof"
-- is taken after its session family and the user's row.

-- name: SignInMethods :one
-- What the account of a session can prove itself with, and whether its
-- family has, in the last proof_seconds. A number or an address counts once
-- its owner proved it, Telegram once linked. No row: the account is gone, or
-- the family ended.
SELECT u.phone, u."phoneProven", u.email, (u."emailVerifiedAt" IS NOT NULL)::boolean AS "emailConfirmed",
       EXISTS (SELECT 1 FROM "TelegramAccount" t WHERE t."userId" = u.id) AS telegram,
       coalesce(f."provenAt" > atlas_now() - make_interval(secs => sqlc.arg(proof_seconds)::double precision), false)::boolean AS proven
  FROM "User" u JOIN "Session" s ON s."userId" = u.id JOIN "SessionFamily" f ON f.id = s."familyId"
 WHERE u.id = sqlc.arg(user_id) AND s.id = sqlc.arg(session_id) AND f."revokedAt" IS NULL;

-- name: PutPhoneProof :one
-- The family's code sent by SMS, in place of an earlier one of either kind.
INSERT INTO "MethodProof" AS p ("familyId", id, channel, "sentTo", "codeHash", "expiresAt")
VALUES (sqlc.arg(family_id), sqlc.arg(id), 'phone', sqlc.arg(sent_to), sqlc.arg(code_hash)::text,
        atlas_now() + make_interval(secs => sqlc.arg(ttl_seconds)::double precision))
ON CONFLICT ("familyId") DO UPDATE
   SET channel = EXCLUDED.channel, "sentTo" = EXCLUDED."sentTo", "codeHash" = EXCLUDED."codeHash", attempts = 0, "expiresAt" = EXCLUDED."expiresAt"
RETURNING p.id;

-- name: AskEmailProof :one
-- The family's row for an e-mailed code, for the job to put the code in, as
-- AskLinkEmailCode: a code sent to the same address works until then.
INSERT INTO "MethodProof" AS p ("familyId", id, channel, "sentTo", "expiresAt")
VALUES (sqlc.arg(family_id), sqlc.arg(id), 'email', sqlc.arg(sent_to), atlas_now())
ON CONFLICT ("familyId") DO UPDATE
   SET "codeHash" = CASE WHEN p."sentTo" = EXCLUDED."sentTo" THEN p."codeHash" END,
       attempts = CASE WHEN p."sentTo" = EXCLUDED."sentTo" THEN p.attempts ELSE 0 END,
       channel = EXCLUDED.channel, "sentTo" = EXCLUDED."sentTo", "expiresAt" = GREATEST(p."expiresAt", atlas_now())
RETURNING p.id;

-- name: EmailProof :one
-- An e-mailed code's row (its job's argument).
SELECT "familyId", "sentTo" FROM "MethodProof" WHERE id = $1 AND channel = 'email';

-- name: PutEmailProof :execrows
-- The job's code. None when the row is gone, or asks for another address by
-- now.
UPDATE "MethodProof" SET "codeHash" = sqlc.arg(code_hash)::text, attempts = 0,
       "expiresAt" = atlas_now() + make_interval(secs => sqlc.arg(ttl_seconds)::double precision)
 WHERE id = sqlc.arg(id) AND channel = 'email' AND "sentTo" = sqlc.arg(sent_to);

-- name: ClearUnsentProof :exec
-- The code of a send that failed, unless a newer code replaced it meanwhile.
UPDATE "MethodProof" SET "codeHash" = NULL WHERE id = sqlc.arg(id) AND "codeHash" = sqlc.arg(code_hash)::text;

-- name: LockProof :one
SELECT channel, "sentTo", "codeHash", attempts, ("codeHash" IS NULL OR "expiresAt" <= atlas_now())::boolean AS expired
  FROM "MethodProof" WHERE "familyId" = $1 FOR UPDATE;

-- name: CountProofTry :one
UPDATE "MethodProof" SET attempts = attempts + 1 WHERE "familyId" = $1 RETURNING attempts;

-- name: EndProof :exec
-- The code stops working; the row stays for a job that may still put a newer
-- code in it.
UPDATE "MethodProof" SET "codeHash" = NULL WHERE "familyId" = $1;

-- name: DeleteProof :exec
DELETE FROM "MethodProof" WHERE "familyId" = $1;

-- name: ProveSessionFamily :exec
-- The caller holds the family.
UPDATE "SessionFamily" SET "provenAt" = atlas_now() WHERE id = $1;

-- name: EmailConfirmed :one
-- Whether the account's address was ever confirmed. The caller holds the
-- account's families, as whatever confirms or removes an address does.
SELECT ("emailVerifiedAt" IS NOT NULL)::boolean FROM "User" WHERE id = $1;

-- name: AddAccountMail :one
-- A mail about a change of the account: to send_to, or else to the address it
-- has, if that is confirmed. No row: there is nobody to tell.
INSERT INTO "AccountMail" (id, "userId", kind, "sendTo", detail, "telegramUnlinked")
SELECT sqlc.arg(id), u.id, sqlc.arg(kind), coalesce(sqlc.narg(send_to)::text, u.email), sqlc.narg(detail), sqlc.arg(telegram_unlinked)
  FROM "User" u
 WHERE u.id = sqlc.arg(user_id) AND (sqlc.narg(send_to)::text IS NOT NULL OR (u.email IS NOT NULL AND u."emailVerifiedAt" IS NOT NULL))
RETURNING id;

-- name: AccountMail :one
SELECT m.kind, m."sendTo", m.detail, m."telegramUnlinked", coalesce(p.language, 'uz')::text AS language
  FROM "AccountMail" m LEFT JOIN "UserPreferences" p ON p."userId" = m."userId"
 WHERE m.id = $1;

-- name: DeleteAccountMail :exec
DELETE FROM "AccountMail" WHERE id = $1;
