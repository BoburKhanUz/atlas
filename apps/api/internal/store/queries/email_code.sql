-- The e-mail codes: registration and the password reset by code (B9,
-- docs/plan/B9-email.md), sign-in and the linking of an address (AU,
-- docs/plan/AU-one-sign-in.md). Only a keyed hash of a code is stored, by
-- the job that mails it. One row per address and purpose, except link codes:
-- one per account (the unique indexes' conditions, named by the upserts). Times are on the database clock (atlas_now(), UTC), as the
-- rate limiter's.

-- name: AskEmailCode :one
-- The address's code row of a purpose without an account (register or
-- sign_in), made when there is none, for the job to put a code in (and keep the one there until then): its id is the
-- job's argument, so the address is never in the queue. A new row has no
-- code yet ("expiresAt" now: nothing works); an existing one keeps its code
-- and gets the asking address.
INSERT INTO "EmailCode" AS c ("id", "purpose", "email", "userId", "codeHash", "attempts", "expiresAt", "ip")
VALUES (sqlc.arg(id), sqlc.arg(purpose), sqlc.arg(email), NULL, NULL, 0, atlas_now(), sqlc.narg(ip))
ON CONFLICT ("purpose", "email") WHERE "purpose" <> 'link' DO UPDATE
   SET "ip" = EXCLUDED."ip", "expiresAt" = GREATEST(c."expiresAt", atlas_now())
RETURNING c."id";

-- name: AskLinkEmailCode :one
-- The account's link code row, made when there is none, for the job to put
-- a code in, as AskEmailCode. Asking for another address than the row's
-- ends the code there: it was mailed to the earlier address.
INSERT INTO "EmailCode" AS c ("id", "purpose", "email", "userId", "codeHash", "attempts", "expiresAt", "ip")
VALUES (sqlc.arg(id), 'link', sqlc.arg(email), sqlc.arg(user_id)::text, NULL, 0, atlas_now(), sqlc.narg(ip))
ON CONFLICT ("userId") WHERE "purpose" = 'link' DO UPDATE
   SET "codeHash" = CASE WHEN c."email" = EXCLUDED."email" THEN c."codeHash" END,
       "attempts" = CASE WHEN c."email" = EXCLUDED."email" THEN c."attempts" ELSE 0 END,
       "email" = EXCLUDED."email", "ip" = EXCLUDED."ip", "expiresAt" = GREATEST(c."expiresAt", atlas_now())
RETURNING c."id";

-- name: SignInEmailCode :one
-- A sign-in or link code row (its job's argument): who and what it is for.
SELECT "purpose", "email", "userId" FROM "EmailCode" WHERE "id" = $1 AND "purpose" IN ('sign_in', 'link');

-- name: PutSignInEmailCode :execrows
-- The job's code for a sign-in or link row, as PutRegisterCode. None when
-- the row is gone, or asks for another address by now: a code never gets
-- into the row of an address it was not mailed to.
UPDATE "EmailCode"
   SET "codeHash" = sqlc.arg(code_hash)::text, "attempts" = 0, "sentAt" = atlas_now(),
       "expiresAt" = atlas_now() + make_interval(secs => sqlc.arg(ttl_seconds)::double precision)
 WHERE "id" = sqlc.arg(id) AND "purpose" IN ('sign_in', 'link') AND "email" = sqlc.arg(email);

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
ON CONFLICT ("purpose", "email") WHERE "purpose" <> 'link' DO UPDATE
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

-- name: LockLinkEmailCode :one
-- The account's link code, locked as above, after the account's row
-- (LockEmailUser).
SELECT "id", "email", "codeHash", "attempts",
       ("codeHash" IS NULL OR "expiresAt" <= atlas_now())::boolean AS expired
  FROM "EmailCode" WHERE "purpose" = 'link' AND "userId" = sqlc.arg(user_id)::text FOR UPDATE;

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

-- name: DeleteLinkCodesOfUser :exec
-- The account's unused link codes, of an address and of a number: whoever
-- asked for them is signed out for good (see ConfirmEmailTakeover).
WITH phones AS (DELETE FROM "PhoneCode" WHERE "purpose" = 'link' AND "userId" = sqlc.arg(user_id)::text)
DELETE FROM "EmailCode" WHERE "purpose" = 'link' AND "userId" = sqlc.arg(user_id)::text;

-- name: EmailTaken :one
SELECT EXISTS (SELECT 1 FROM "User" WHERE "email" = sqlc.arg(email)::text) AS taken;

-- name: LockUserPassword :one
-- The account's row and password hash, locked as LockUser locks it, after
-- the account's session families (a password change).
SELECT "passwordHash" FROM "User" WHERE "id" = $1 FOR NO KEY UPDATE;

-- name: UserPassword :one
SELECT "email", "passwordHash" FROM "User" WHERE "id" = $1;

-- name: EmailSignInUser :one
-- The account of an address a right sign-in code was given for. No lock:
-- it only tells which locks the sign-in takes next.
SELECT "id", ("emailVerifiedAt" IS NOT NULL)::boolean AS verified FROM "User" WHERE "email" = sqlc.arg(email)::text;

-- name: ShareEmailUser :one
-- The account again, held FOR SHARE while its session is made: a block, a
-- password change or another address for it waits, then sees the session.
SELECT "id", "email", "phone", "name", "blockedAt", ("emailVerifiedAt" IS NOT NULL)::boolean AS verified
  FROM "User" WHERE "id" = $1 FOR SHARE;

-- name: LockEmailUser :one
-- The account's row for a transaction that changes its e-mail or number.
-- FOR UPDATE, as LockPhoneLinkUser and for its reason: both are unique
-- keys, and their update takes the row so.
SELECT "id", "email", "phone", "name", "blockedAt", ("emailVerifiedAt" IS NOT NULL)::boolean AS verified
  FROM "User" WHERE "id" = $1 FOR UPDATE;

-- name: ConfirmEmailTakeover :exec
-- The first confirmation of an account's address, by a sign-in or in the
-- profile: whoever made the account may not have been the one who confirms,
-- so what else could sign in to it goes (docs/architecture/sessions.md); the
-- number stays when another address than the registered one is confirmed.
UPDATE "User" SET "emailVerifiedAt" = atlas_now(), "passwordHash" = NULL, "updatedAt" = atlas_now(),
       "phone" = CASE WHEN sqlc.arg(keep_number)::boolean THEN "phone" END
 WHERE "id" = sqlc.arg(id);

-- name: CreateEmailUser :exec
-- An account made by e-mail sign-in: a confirmed address, no password, no
-- number, no name.
INSERT INTO "User" ("id", "email", "emailVerifiedAt", "createdAt", "updatedAt")
VALUES (sqlc.arg(id), sqlc.arg(email)::text, atlas_now(), atlas_now(), atlas_now());

-- name: EmailTakenByOther :one
-- Whether another account has the address.
SELECT EXISTS (SELECT 1 FROM "User" WHERE "email" = sqlc.arg(email)::text AND "id" <> sqlc.arg(user_id)) AS taken;

-- name: SetUserEmail :exec
-- The address its owner confirmed with a link code.
UPDATE "User" SET "email" = sqlc.arg(email)::text, "emailVerifiedAt" = atlas_now(), "updatedAt" = atlas_now() WHERE "id" = sqlc.arg(id);

-- name: UserEmail :one
SELECT "email", ("emailVerifiedAt" IS NOT NULL)::boolean AS verified FROM "User" WHERE "id" = $1;
