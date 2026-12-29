-- Sign-in with a phone number and an SMS code, and linking a number to an
-- account (B9, docs/plan/B9.md). Only a keyed hash of a code is stored.
-- Times are on the database clock (atlas_now(), UTC), as the rate limiter's.

-- name: PhoneClock :one
-- The database clock: the Tashkent day of the SMS limits is taken from it.
SELECT atlas_now()::timestamp(3) AS now;

-- name: PutSignInCode :one
-- The number's sign-in code, replacing an earlier one: new hash, no tries
-- yet, valid ttl_seconds from now.
INSERT INTO "PhoneCode" AS c ("id", "purpose", "phone", "userId", "codeHash", "attempts", "sentAt", "expiresAt", "ip")
VALUES (sqlc.arg(id), 'sign_in', sqlc.arg(phone), NULL, sqlc.arg(code_hash), 0, atlas_now(),
        atlas_now() + make_interval(secs => sqlc.arg(ttl_seconds)::double precision), sqlc.narg(ip))
ON CONFLICT ("phone") WHERE "purpose" = 'sign_in' DO UPDATE
   SET "codeHash" = EXCLUDED."codeHash", "attempts" = 0, "sentAt" = EXCLUDED."sentAt",
       "expiresAt" = EXCLUDED."expiresAt", "ip" = EXCLUDED."ip"
RETURNING c."id";

-- name: PutLinkCode :one
-- The account's code for linking a number, replacing an earlier one (for
-- this or another number).
INSERT INTO "PhoneCode" AS c ("id", "purpose", "phone", "userId", "codeHash", "attempts", "sentAt", "expiresAt", "ip")
VALUES (sqlc.arg(id), 'link', sqlc.arg(phone), sqlc.arg(user_id)::text, sqlc.arg(code_hash), 0, atlas_now(),
        atlas_now() + make_interval(secs => sqlc.arg(ttl_seconds)::double precision), sqlc.narg(ip))
ON CONFLICT ("userId") WHERE "purpose" = 'link' DO UPDATE
   SET "phone" = EXCLUDED."phone", "codeHash" = EXCLUDED."codeHash", "attempts" = 0, "sentAt" = EXCLUDED."sentAt",
       "expiresAt" = EXCLUDED."expiresAt", "ip" = EXCLUDED."ip"
RETURNING c."id";

-- name: LockSignInCode :one
-- The number's sign-in code, locked until the transaction ends: tries on
-- one code go one at a time.
SELECT "id", "codeHash", "attempts", ("expiresAt" <= atlas_now())::boolean AS expired
  FROM "PhoneCode" WHERE "purpose" = 'sign_in' AND "phone" = $1 FOR UPDATE;

-- name: LockPhoneLinkUser :one
-- The account's row, locked before its link code: an account deletion
-- takes the user's row before the codes its cascade removes, so a link
-- that took the code first could deadlock with it
-- (docs/architecture/sessions.md, lock order). FOR UPDATE, not NO KEY:
-- linking changes the number, a unique key, and that update takes the row
-- FOR UPDATE; a weaker lock strengthened there could deadlock with a
-- transaction that holds a row referring to the user (its foreign key's
-- KEY SHARE) and then locks the user's row. A deletion's DELETE takes the
-- same lock.
SELECT "id" FROM "User" WHERE "id" = $1 FOR UPDATE;

-- name: LockLinkCode :one
-- The account's link code, locked as above (after the account's row).
SELECT "id", "phone", "codeHash", "attempts", ("expiresAt" <= atlas_now())::boolean AS expired
  FROM "PhoneCode" WHERE "purpose" = 'link' AND "userId" = sqlc.arg(user_id)::text FOR UPDATE;

-- name: CountPhoneCodeTry :one
-- One more try on the code, counted before the code is compared.
UPDATE "PhoneCode" SET "attempts" = "attempts" + 1 WHERE "id" = $1 RETURNING "attempts";

-- name: DeletePhoneCode :exec
DELETE FROM "PhoneCode" WHERE "id" = $1;

-- name: DeleteUnsentPhoneCode :exec
-- The code of a send that failed, unless a newer code replaced it meanwhile.
DELETE FROM "PhoneCode" WHERE "id" = sqlc.arg(id) AND "codeHash" = sqlc.arg(code_hash);

-- name: UserByPhone :one
-- The number's account, for whoever proved the number. No lock: it only
-- tells which locks the sign-in takes next.
SELECT "id", "email", "phone", "name", "blockedAt", "phoneProven" FROM "User" WHERE "phone" = sqlc.arg(phone)::text;

-- name: LockNumberUser :one
-- The account of a number just proven by SMS, after its session families.
-- FOR UPDATE, as LockEmailUser and for its reason: the e-mail address may go
-- (SecureByNumber).
SELECT "id", "email", "phone", "name", "blockedAt", "phoneProven" FROM "User" WHERE "id" = $1 FOR UPDATE;

-- name: SecureByNumber :exec
-- The first SMS proof of an account's number: the bot made the account for
-- whoever's Telegram account keeps the number, who may not be the one that
-- has it, so what else could sign in to it goes
-- (docs/architecture/sessions.md).
UPDATE "User" SET "phoneProven" = true, "passwordHash" = NULL, "email" = NULL, "emailVerifiedAt" = NULL, "updatedAt" = atlas_now()
 WHERE "id" = $1;

-- name: UserPhone :one
SELECT "phone" FROM "User" WHERE "id" = $1;

-- name: PhoneTakenByOther :one
-- Whether another account has the number.
SELECT EXISTS (SELECT 1 FROM "User" WHERE "phone" = sqlc.arg(phone)::text AND "id" <> sqlc.arg(user_id)) AS taken;

-- name: CreatePhoneUser :exec
-- An account made for a number: no e-mail, no password, no name. proven:
-- the number was proven by SMS, not only shared with the Telegram bot.
INSERT INTO "User" ("id", "phone", "phoneProven", "createdAt", "updatedAt")
VALUES (sqlc.arg(id), sqlc.arg(phone)::text, sqlc.arg(proven), atlas_now(), atlas_now());

-- name: SetUserPhone :exec
-- The number its owner proved by SMS.
UPDATE "User" SET "phone" = sqlc.arg(phone)::text, "phoneProven" = true, "updatedAt" = atlas_now() WHERE "id" = sqlc.arg(id);
