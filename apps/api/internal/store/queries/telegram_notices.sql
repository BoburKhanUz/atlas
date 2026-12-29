-- The bot's messages to the linked users (docs/plan/TG-telegram-bot.md, "TG3
-- design"; migration 00029): what is due is found in the rows that already
-- exist, kept once per user and key, then sent (internal/notices).

-- name: AddLinkedNotice :exec
-- A word to the Telegram account that was just linked.
INSERT INTO "TelegramNotice" ("userId", kind, key, "expiresAt")
VALUES (sqlc.arg(user_id), 'linked', sqlc.arg(key), atlas_now() + interval '1 hour');
