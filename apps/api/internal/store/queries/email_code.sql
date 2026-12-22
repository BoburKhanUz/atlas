-- The e-mail codes (B9, docs/plan/B9-email.md): registration and the
-- password reset by code. Only a keyed hash of a code is stored, by the job
-- that mails it. Times are on the database clock (atlas_now(), UTC), as the
-- rate limiter's.

-- name: AskRegisterCode :one
-- The address's registration code row, made when there is none, for the
-- job to put a code in (and keep the one there until then): its id is the
-- job's argument, so the address is never in the queue. A new row has no
-- code yet ("expiresAt" now: nothing works); an existing one keeps its code
-- and gets the asking address.
INSERT INTO "EmailCode" AS c ("id", "purpose", "email", "userId", "codeHash", "attempts", "expiresAt", "ip")
VALUES (sqlc.arg(id), 'register', sqlc.arg(email), NULL, NULL, 0, atlas_now(), sqlc.narg(ip))
ON CONFLICT ("purpose", "email") DO UPDATE
   SET "ip" = EXCLUDED."ip", "expiresAt" = GREATEST(c."expiresAt", atlas_now())
RETURNING c."id";

-- name: RegisterCodeEmail :one
-- The address of a registration code row (its job's argument).
SELECT "email" FROM "EmailCode" WHERE "id" = $1 AND "purpose" = 'register';

-- name: PutRegisterCode :one
-- The job's code for the row: a new hash, no tries yet, valid ttl_seconds
-- from now, replacing the earlier code. Nothing when the row is gone.
UPDATE "EmailCode"
   SET "codeHash" = sqlc.arg(code_hash)::text, "attempts" = 0, "sentAt" = atlas_now(),
       "expiresAt" = atlas_now() + make_interval(secs => sqlc.arg(ttl_seconds)::double precision)
 WHERE "id" = sqlc.arg(id) AND "purpose" = 'register'
RETURNING "email";

-- name: PutResetCode :one
-- The account's reset code (made by the job), replacing an earlier one.
INSERT INTO "EmailCode" AS c ("id", "purpose", "email", "userId", "codeHash", "attempts", "sentAt", "expiresAt")
VALUES (sqlc.arg(id), 'reset', sqlc.arg(email), sqlc.arg(user_id)::text, sqlc.arg(code_hash)::text, 0, atlas_now(),
        atlas_now() + make_interval(secs => sqlc.arg(ttl_seconds)::double precision))
ON CONFLICT ("purpose", "email") DO UPDATE
   SET "userId" = EXCLUDED."userId", "codeHash" = EXCLUDED."codeHash", "attempts" = 0, "sentAt" = EXCLUDED."sentAt",
       "expiresAt" = EXCLUDED."expiresAt"
RETURNING c."id";

-- name: ClearUnsentEmailCode :exec
-- The code of a send that failed, unless a newer code replaced it meanwhile.
UPDATE "EmailCode" SET "codeHash" = NULL WHERE "id" = sqlc.arg(id) AND "codeHash" = sqlc.arg(code_hash)::text;

-- name: LockEmailCode :one
-- The address's code for the purpose, locked until the transaction ends:
-- tries on one code go one at a time. A row without a code counts as
-- expired.
SELECT "id", "userId", "codeHash", "attempts",
       ("codeHash" IS NULL OR "expiresAt" <= atlas_now())::boolean AS expired
  FROM "EmailCode" WHERE "purpose" = sqlc.arg(purpose) AND "email" = sqlc.arg(email) FOR UPDATE;

-- name: CountEmailCodeTry :one
-- One more try on the code, counted before the code is compared.
UPDATE "EmailCode" SET "attempts" = "attempts" + 1 WHERE "id" = $1 RETURNING "attempts";

-- name: EndEmailCode :exec
-- The code stops working (the fifth wrong try); the row stays for a job
-- that may still put a newer code in it.
UPDATE "EmailCode" SET "codeHash" = NULL WHERE "id" = $1;

-- name: DeleteEmailCode :exec
DELETE FROM "EmailCode" WHERE "id" = $1;

-- name: DeleteResetCodesOfUser :exec
DELETE FROM "EmailCode" WHERE "purpose" = 'reset' AND "userId" = sqlc.arg(user_id)::text;

-- name: EmailTaken :one
SELECT EXISTS (SELECT 1 FROM "User" WHERE "email" = sqlc.arg(email)::text) AS taken;

-- name: LockUserPassword :one
-- The account's row and password hash, locked as LockUser locks it, after
-- the account's session families (a password change).
SELECT "passwordHash" FROM "User" WHERE "id" = $1 FOR NO KEY UPDATE;

-- name: UserPassword :one
SELECT "email", "passwordHash" FROM "User" WHERE "id" = $1;
