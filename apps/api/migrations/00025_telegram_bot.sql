-- TG1 (docs/plan/TG-telegram-bot.md, ADR 0026): Lookly's Telegram bot, as a
-- Super Admin connects it in the admin panel. The CHECK on id keeps
-- "TelegramBot" to one row: a server has one bot, and none until one is
-- connected.
--
-- "token" is the bot's token, sealed (internal/sealing): the database alone
-- does not give it. "webhookSecretHash" is the SHA-256 of the random secret
-- Telegram sends with each update, and "webhookSecret" the secret itself,
-- sealed: a new token of the same bot keeps it. "testCodeHash" is the SHA-256 of the
-- one-time code in the link an admin opens to receive test messages, and
-- "testChatId"/"testChatName" the chat that opened it.
--
-- "TelegramUpdate" holds the numbers of the updates handled, so one that
-- Telegram sends again is not handled twice; the cleanup removes them after
-- two days (Telegram gives up after one). Nothing of a message is stored.

-- +goose Up
SET LOCAL lock_timeout = '5s';
CREATE TABLE public."TelegramBot" (
    id smallint DEFAULT 1 NOT NULL,
    "botId" bigint NOT NULL,
    username text NOT NULL,
    name text NOT NULL,
    token text NOT NULL,
    "webhookSecretHash" bytea NOT NULL,
    "webhookSecret" text NOT NULL,
    "connectedAt" timestamp(3) without time zone DEFAULT atlas_now() NOT NULL,
    "lastUpdateAt" timestamp(3) without time zone,
    "testCodeHash" bytea,
    "testCodeExpiresAt" timestamp(3) without time zone,
    "testChatId" bigint,
    "testChatName" text,
    CONSTRAINT "TelegramBot_pkey" PRIMARY KEY (id),
    CONSTRAINT "TelegramBot_id_check" CHECK (id = 1),
    CONSTRAINT "TelegramBot_botId_check" CHECK ("botId" > 0),
    CONSTRAINT "TelegramBot_username_check" CHECK (username ~ '^[A-Za-z0-9_]{4,32}$'),
    CONSTRAINT "TelegramBot_name_check" CHECK (char_length(name) <= 200),
    CONSTRAINT "TelegramBot_token_check" CHECK (token LIKE 'v1.%' AND char_length(token) <= 1000),
    CONSTRAINT "TelegramBot_webhookSecretHash_check" CHECK (octet_length("webhookSecretHash") = 32),
    CONSTRAINT "TelegramBot_webhookSecret_check" CHECK ("webhookSecret" LIKE 'v1.%' AND char_length("webhookSecret") <= 1000),
    CONSTRAINT "TelegramBot_testCode_check" CHECK (("testCodeHash" IS NULL) = ("testCodeExpiresAt" IS NULL)
        AND ("testCodeHash" IS NULL OR octet_length("testCodeHash") = 32)),
    CONSTRAINT "TelegramBot_testChat_check" CHECK (("testChatId" IS NULL) = ("testChatName" IS NULL)
        AND ("testChatName" IS NULL OR char_length("testChatName") <= 200))
);

CREATE TABLE public."TelegramUpdate" (
    "botId" bigint NOT NULL,
    "updateId" bigint NOT NULL,
    "receivedAt" timestamp(3) without time zone DEFAULT atlas_now() NOT NULL,
    CONSTRAINT "TelegramUpdate_pkey" PRIMARY KEY ("botId", "updateId")
);
CREATE INDEX "TelegramUpdate_receivedAt_idx" ON public."TelegramUpdate" USING btree ("receivedAt");

-- +goose Down
-- The bot must be connected again after this: its token goes with the table.
SET LOCAL lock_timeout = '5s';
DROP TABLE public."TelegramUpdate";
DROP TABLE public."TelegramBot";
