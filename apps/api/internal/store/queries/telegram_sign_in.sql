-- Sign-in through the Telegram bot (docs/plan/TG-telegram-bot.md, "TG2
-- design"; migration 00028). An attempt's row belongs to no account: it is
-- locked before any family or user (docs/architecture/sessions.md).

-- name: StartTelegramSignIn :exec
INSERT INTO "TelegramSignIn" (id, "startHash", "secretHash", language, "openUntil")
VALUES (sqlc.arg(id), sqlc.arg(start_hash), sqlc.arg(secret_hash), sqlc.arg(language),
        atlas_now() + make_interval(secs => sqlc.arg(open_seconds)::double precision));

-- name: LockTelegramSignInsToOpen :many
-- The attempt of a link and every other of the Telegram account that opens
-- it, locked in id order.
SELECT id, ("startHash" = sqlc.arg(start_hash))::boolean AS opened, "telegramId", language, ("codeExpiresAt" IS NOT NULL)::boolean AS coded,
       (coalesce("provenUntil", "codeExpiresAt", "openUntil") <= atlas_now())::boolean AS expired
  FROM "TelegramSignIn"
 WHERE "startHash" = sqlc.arg(start_hash) OR "telegramId" = sqlc.arg(telegram_id)::bigint
 ORDER BY id FOR UPDATE;

-- name: DeleteTelegramSignIns :exec
DELETE FROM "TelegramSignIn" WHERE id = ANY(sqlc.arg(ids)::text[]);

-- name: OpenTelegramSignIn :exec
-- The Telegram account that opened the link has the attempt.
UPDATE "TelegramSignIn" SET "telegramId" = sqlc.arg(telegram_id)::bigint WHERE id = sqlc.arg(id);

-- name: LockWaitingTelegramSignIn :one
-- The attempt of the Telegram account that waits for its number.
SELECT id, language FROM "TelegramSignIn"
 WHERE "telegramId" = sqlc.arg(telegram_id)::bigint AND "codeExpiresAt" IS NULL AND "openUntil" > atlas_now()
 ORDER BY id LIMIT 1 FOR UPDATE;

-- name: CodedTelegramSignIn :one
-- The language of the attempt of a Telegram account that has its code and
-- is not over.
SELECT language FROM "TelegramSignIn"
 WHERE "telegramId" = sqlc.arg(telegram_id)::bigint AND "codeExpiresAt" IS NOT NULL
   AND coalesce("provenUntil", "codeExpiresAt") > atlas_now()
 ORDER BY id LIMIT 1;

-- name: TelegramSignInSecondsLeft :one
-- How long a message of the attempt is still wanted.
SELECT extract(epoch FROM coalesce("codeExpiresAt", "openUntil") - atlas_now())::double precision AS seconds
  FROM "TelegramSignIn" WHERE id = $1;

-- name: GiveTelegramSignInCode :exec
-- From now the attempt has its code. phone is the number shared, NULL when
-- the Telegram account was linked and nothing was asked.
UPDATE "TelegramSignIn" SET phone = sqlc.narg(phone),
       "codeExpiresAt" = atlas_now() + make_interval(secs => sqlc.arg(ttl_seconds)::double precision)
 WHERE id = sqlc.arg(id);

-- name: TelegramSignInMessage :one
-- What a message of the attempt needs: whom it goes to and whether it is
-- still wanted.
SELECT "telegramId", language, ("codeExpiresAt" IS NULL AND "openUntil" > atlas_now())::boolean AS waiting,
       ("codeExpiresAt" IS NOT NULL AND "provenUntil" IS NULL AND "codeExpiresAt" > atlas_now())::boolean AS coded
  FROM "TelegramSignIn" WHERE id = $1;

-- name: LockTelegramSignIn :one
-- The attempt of a link, locked until the transaction ends: tries on one
-- attempt go one at a time, and a right code is used once.
SELECT id, "secretHash", language, "telegramId", phone, attempts, "smsCodeHash", "smsAttempts",
       ("codeExpiresAt" IS NOT NULL)::boolean AS coded, ("provenUntil" IS NOT NULL)::boolean AS proven,
       (coalesce("provenUntil", "codeExpiresAt", "openUntil") <= atlas_now())::boolean AS expired,
       coalesce("smsExpiresAt" <= atlas_now(), true)::boolean AS "smsExpired"
  FROM "TelegramSignIn" WHERE "startHash" = $1 FOR UPDATE;

-- name: CountTelegramSignInTry :one
UPDATE "TelegramSignIn" SET attempts = attempts + 1 WHERE id = $1 RETURNING attempts;

-- name: ProveTelegramSignIn :exec
-- The bot's code was right and the number has an account: the time for the
-- SMS proof starts. The code is not looked at again.
UPDATE "TelegramSignIn" SET "provenUntil" = atlas_now() + make_interval(secs => sqlc.arg(proof_seconds)::double precision)
 WHERE id = sqlc.arg(id);

-- name: PutTelegramSmsCode :one
-- The SMS proof's code, in place of an earlier one; it ends with the
-- attempt at the latest. No row: the attempt is over.
UPDATE "TelegramSignIn" SET "smsCodeHash" = sqlc.arg(code_hash)::text, "smsAttempts" = 0,
       "smsExpiresAt" = least("provenUntil", atlas_now() + make_interval(secs => sqlc.arg(ttl_seconds)::double precision))
 WHERE id = sqlc.arg(id) AND "provenUntil" > atlas_now()
RETURNING ceil(extract(epoch FROM "smsExpiresAt" - atlas_now()))::integer AS "expiresInSeconds";

-- name: ClearTelegramSmsCode :exec
-- A code that was not sent, or is used up; not one that replaced it.
UPDATE "TelegramSignIn" SET "smsCodeHash" = NULL, "smsExpiresAt" = NULL
 WHERE id = sqlc.arg(id) AND "smsCodeHash" = sqlc.arg(code_hash)::text;

-- name: CountTelegramSmsTry :one
UPDATE "TelegramSignIn" SET "smsAttempts" = "smsAttempts" + 1 WHERE id = $1 RETURNING "smsAttempts";

-- name: TelegramAccountUser :one
-- The user a Telegram account signs in.
SELECT "userId" FROM "TelegramAccount" WHERE "telegramId" = $1;

-- name: ShareTelegramUser :one
-- The account, held FOR SHARE while its session is made: a block, a change
-- of its number or its deletion waits, then sees the session.
SELECT id, email, phone, name, "blockedAt" FROM "User" WHERE id = $1 FOR SHARE;

-- name: TelegramOfUser :one
-- The Telegram account linked to a user. The caller holds the user's row.
SELECT "telegramId" FROM "TelegramAccount" WHERE "userId" = $1;

-- name: UnlinkTelegram :many
-- The caller holds the user's row, and tells the Telegram account
-- (accounts.tellUnlinked), as with the two queries below.
DELETE FROM "TelegramAccount" WHERE "userId" = $1 RETURNING *;

-- name: LinkTelegram :exec
-- The caller holds the user's row, and removed its earlier link.
INSERT INTO "TelegramAccount" ("telegramId", "userId") VALUES (sqlc.arg(telegram_id), sqlc.arg(user_id));

-- name: UnlinkTelegramOfOtherPhone :many
-- Before the user's number becomes phone: a link rests on the number it was
-- made with. The same number keeps it. The caller holds the user's row.
DELETE FROM "TelegramAccount" t USING "User" u
 WHERE t."userId" = sqlc.arg(user_id) AND u.id = t."userId" AND u.phone IS DISTINCT FROM sqlc.arg(phone)::text
RETURNING t.*;

-- name: CountTelegramAccounts :one
SELECT count(*) FROM "TelegramAccount";

-- name: RecordTelegramWebhook :exec
-- What Telegram said of the webhook, unless the bot or its token was
-- replaced since it was asked.
UPDATE "TelegramBot" SET "webhookWorks" = sqlc.arg(works)
 WHERE id = 1 AND "botId" = sqlc.arg(bot_id) AND "connectedAt" = sqlc.arg(connected_at) AND "webhookWorks" <> sqlc.arg(works);

-- name: UnlinkTelegramNotByNumber :many
-- Removes a link that does not stand on the account's number: one made in
-- the profile, or of an account without a number. The caller holds the
-- user's row.
DELETE FROM "TelegramAccount" t USING "User" u
 WHERE t."userId" = sqlc.arg(user_id) AND u.id = t."userId" AND (NOT t."byNumber" OR u.phone IS NULL)
RETURNING t.*;
