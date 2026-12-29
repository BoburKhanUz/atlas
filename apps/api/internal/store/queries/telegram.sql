-- The Telegram bot (docs/plan/TG-telegram-bot.md, migration 00025): the one
-- row of the connected bot and the numbers of the updates handled.

-- name: LockTelegramChange :exec
-- Serializes connecting, replacing and disconnecting the bot, each of which
-- talks to Telegram before it writes; the webhook is not blocked.
SELECT pg_advisory_xact_lock(hashtextextended('lookly:telegram-bot', 0));

-- name: TelegramBot :one
SELECT * FROM "TelegramBot" WHERE id = 1;

-- name: PutTelegramBot :exec
-- Connects a bot in place of the one there. The same bot (a new token) keeps
-- its test chat and its last update; an unused test link ends either way.
-- Telegram has just taken the webhook, so it works.
INSERT INTO "TelegramBot" ("botId", username, name, token, "webhookSecretHash", "webhookSecret", "webhookWorks")
VALUES (sqlc.arg(bot_id), sqlc.arg(username), sqlc.arg(name), sqlc.arg(token), sqlc.arg(webhook_secret_hash), sqlc.arg(webhook_secret), true)
ON CONFLICT (id) DO UPDATE SET
    "botId" = EXCLUDED."botId", username = EXCLUDED.username, name = EXCLUDED.name, token = EXCLUDED.token,
    "webhookSecretHash" = EXCLUDED."webhookSecretHash", "webhookSecret" = EXCLUDED."webhookSecret", "connectedAt" = atlas_now(),
    "webhookWorks" = true,
    "sendAfter" = CASE WHEN "TelegramBot"."botId" = EXCLUDED."botId" THEN "TelegramBot"."sendAfter" END,
    "testCodeHash" = NULL, "testCodeExpiresAt" = NULL,
    "lastUpdateAt" = CASE WHEN "TelegramBot"."botId" = EXCLUDED."botId" THEN "TelegramBot"."lastUpdateAt" END,
    "testChatId" = CASE WHEN "TelegramBot"."botId" = EXCLUDED."botId" THEN "TelegramBot"."testChatId" END,
    "testChatName" = CASE WHEN "TelegramBot"."botId" = EXCLUDED."botId" THEN "TelegramBot"."testChatName" END;

-- name: DeleteTelegramBot :exec
DELETE FROM "TelegramBot" WHERE id = 1;

-- name: ResealTelegramBot :exec
-- The same token and secret under the active key; not when they were
-- replaced meanwhile.
UPDATE "TelegramBot" SET token = sqlc.arg(token), "webhookSecret" = sqlc.arg(webhook_secret) WHERE id = 1 AND token = sqlc.arg(stored);

-- name: StartTelegramTest :execrows
-- A new test link for the bot that is connected; the one before it ends.
UPDATE "TelegramBot" SET "testCodeHash" = sqlc.arg(code_hash), "testCodeExpiresAt" = atlas_now() + interval '10 minutes'
 WHERE id = 1 AND "botId" = sqlc.arg(bot_id);

-- name: UseTelegramTestCode :execrows
-- The chat that opened the test link receives the test messages; the link
-- works once.
UPDATE "TelegramBot" SET "testChatId" = sqlc.arg(chat_id), "testChatName" = sqlc.arg(chat_name),
       "testCodeHash" = NULL, "testCodeExpiresAt" = NULL
 WHERE id = 1 AND "botId" = sqlc.arg(bot_id) AND "testCodeHash" = sqlc.arg(code_hash) AND "testCodeExpiresAt" > atlas_now();

-- name: ClearTelegramTestChat :execrows
UPDATE "TelegramBot" SET "testChatId" = NULL, "testChatName" = NULL
 WHERE id = 1 AND "botId" = sqlc.arg(bot_id) AND "testChatId" = sqlc.arg(chat_id);

-- name: RecordTelegramUpdate :execrows
-- 0 rows: the update was handled before.
INSERT INTO "TelegramUpdate" ("botId", "updateId") VALUES (sqlc.arg(bot_id), sqlc.arg(update_id)) ON CONFLICT DO NOTHING;

-- name: TouchTelegramBot :exec
UPDATE "TelegramBot" SET "lastUpdateAt" = atlas_now() WHERE id = 1 AND "botId" = sqlc.arg(bot_id);
