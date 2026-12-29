-- The Telegram account linked in the profile and what its user chose to
-- receive (docs/plan/TG-telegram-bot.md, "TG3 design"; migration 00029).
-- The user's row is held before "TelegramLink" and "TelegramAccount".

-- name: TelegramProfile :one
-- What the profile shows. No row: the account is gone.
SELECT (u.phone IS NOT NULL AND u."phoneProven")::boolean AS "phoneProven", (u.email IS NOT NULL AND u."emailVerifiedAt" IS NOT NULL)::boolean AS "emailConfirmed",
       t."linkedAt", (t."blockedAt" IS NOT NULL)::boolean AS blocked,
       coalesce(t."newSignIn", false)::boolean AS "newSignIn", coalesce(t.premium, false)::boolean AS premium,
       coalesce(t."garmentAnalysis", false)::boolean AS "garmentAnalysis", coalesce(t."morningOutfit", false)::boolean AS "morningOutfit",
       coalesce(t."morningMinute", 0)::integer AS "morningMinute", t."morningCity"
  FROM "User" u LEFT JOIN "TelegramAccount" t ON t."userId" = u.id
 WHERE u.id = $1;

-- name: PutTelegramLink :exec
-- The user's attempt to link, in place of an earlier one.
INSERT INTO "TelegramLink" ("userId", id, "familyId", "startHash", language, "openUntil")
VALUES (sqlc.arg(user_id), sqlc.arg(id), sqlc.arg(family_id), sqlc.arg(start_hash), sqlc.arg(language),
        atlas_now() + make_interval(secs => sqlc.arg(open_seconds)::double precision))
ON CONFLICT ("userId") DO UPDATE SET id = EXCLUDED.id, "familyId" = EXCLUDED."familyId", "startHash" = EXCLUDED."startHash",
    language = EXCLUDED.language, "openUntil" = EXCLUDED."openUntil", "telegramId" = NULL, "codeExpiresAt" = NULL, attempts = 0;

-- name: LockTelegramLinkOfUser :one
SELECT id, "familyId", "telegramId", attempts, (coalesce("codeExpiresAt", "openUntil") <= atlas_now())::boolean AS expired
  FROM "TelegramLink" WHERE "userId" = $1 FOR UPDATE;

-- name: LockTelegramLinkToOpen :one
-- The attempt of a link that was opened in the bot.
SELECT id, language, "telegramId", (coalesce("codeExpiresAt", "openUntil") <= atlas_now())::boolean AS expired
  FROM "TelegramLink" WHERE "startHash" = $1 FOR UPDATE;

-- name: OpenTelegramLink :exec
-- The Telegram account that opened the link has the attempt, and its code.
UPDATE "TelegramLink" SET "telegramId" = sqlc.arg(telegram_id)::bigint,
       "codeExpiresAt" = atlas_now() + make_interval(secs => sqlc.arg(ttl_seconds)::double precision)
 WHERE id = sqlc.arg(id);

-- name: TelegramLinkMessage :one
-- What the message with the code needs, while the code works.
SELECT "telegramId"::bigint AS "telegramId", language, extract(epoch FROM "codeExpiresAt" - atlas_now())::double precision AS "secondsLeft"
  FROM "TelegramLink" WHERE id = $1 AND "codeExpiresAt" > atlas_now();

-- name: CountTelegramLinkTry :one
UPDATE "TelegramLink" SET attempts = attempts + 1 WHERE "userId" = $1 RETURNING attempts;

-- name: DeleteTelegramLinkOfUser :exec
DELETE FROM "TelegramLink" WHERE "userId" = $1;

-- name: LinkTelegramInProfile :exec
-- The caller holds the user's row, which has no link.
INSERT INTO "TelegramAccount" ("telegramId", "userId", "byNumber") VALUES (sqlc.arg(telegram_id), sqlc.arg(user_id), false);

-- name: LinkedTelegram :one
-- The user's link. The caller holds the user's row.
SELECT * FROM "TelegramAccount" WHERE "userId" = $1;

-- name: SetTelegramNotifications :exec
UPDATE "TelegramAccount" SET "newSignIn" = sqlc.arg(new_sign_in), premium = sqlc.arg(premium), "garmentAnalysis" = sqlc.arg(garment_analysis),
       "morningOutfit" = sqlc.arg(morning_outfit), "morningMinute" = sqlc.arg(morning_minute), "morningCity" = sqlc.narg(morning_city)
 WHERE "userId" = sqlc.arg(user_id);

-- name: MarkTelegramBlocked :exec
-- The Telegram account blocked the bot, or its messages come back;
-- not_started: because it never started this bot.
UPDATE "TelegramAccount" SET "blockedAt" = coalesce("blockedAt", atlas_now()), "notStarted" = sqlc.arg(not_started)
 WHERE "telegramId" = sqlc.arg(telegram_id) AND ("blockedAt" IS NULL OR ("notStarted" AND NOT sqlc.arg(not_started)));

-- name: UnmarkTelegramBlocked :exec
UPDATE "TelegramAccount" SET "blockedAt" = NULL, "notStarted" = false WHERE "telegramId" = $1 AND "blockedAt" IS NOT NULL;

-- name: ForgetTelegramBlocks :exec
-- Another bot is connected: who blocked the one before did not block it.
UPDATE "TelegramAccount" SET "blockedAt" = NULL, "notStarted" = false WHERE "blockedAt" IS NOT NULL;

-- name: CountBlockedTelegramAccounts :one
-- Who blocked the bot, without those who never started it.
SELECT count(*) FROM "TelegramAccount" WHERE "blockedAt" IS NOT NULL AND NOT "notStarted";
