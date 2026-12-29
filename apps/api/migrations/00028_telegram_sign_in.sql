-- TG2 (docs/plan/TG-telegram-bot.md, "TG2 design"): sign-in through the
-- Telegram bot.
--
-- "TelegramAccount" links a Telegram account to the one user it signs in,
-- and a user to one Telegram account. The Telegram id is all that is kept
-- of it. The link rests on the user's number: the server removes it when
-- the number goes or changes.
--
-- "TelegramSignIn" is one attempt, and is deleted the moment it is over (the
-- hourly cleanup removes the ones left to expire). "startHash" is the
-- SHA-256 of the random id in the link, "secretHash" of the secret only the
-- app holds. The Telegram account that opened the link and the number it
-- shared are here only while the attempt lasts. The bot's code is not
-- stored in any form: it is derived from "id" with a key of the server's.
-- "smsCodeHash" is the keyed hash of the SMS proof's code. The attempt's
-- deadlines follow each other: "openUntil" until the code is sent, then
-- "codeExpiresAt", then "provenUntil".
--
-- "User"."phoneProven" is false while nobody has proven the account's number
-- by SMS: the bot made the account for a number a Telegram account keeps,
-- which may be another person's by now. The first SMS proof secures the
-- account for whoever proves it and sets it. An account without a number has
-- nothing to prove and keeps true; so do the accounts made before, whose
-- numbers all came by SMS, and those an older server makes.
--
-- "TelegramBot"."webhookWorks" is what Telegram last said of the webhook;
-- the app is offered the sign-in only while it is true. A server older than
-- this migration never writes it, and a bot it connects is checked by the
-- new one's job within minutes.

-- +goose Up
SET LOCAL lock_timeout = '5s';
ALTER TABLE public."User" ADD COLUMN "phoneProven" boolean DEFAULT true NOT NULL;

CREATE TABLE public."TelegramAccount" (
    "telegramId" bigint NOT NULL,
    "userId" text NOT NULL,
    "linkedAt" timestamp(3) without time zone DEFAULT atlas_now() NOT NULL,
    CONSTRAINT "TelegramAccount_pkey" PRIMARY KEY ("telegramId"),
    CONSTRAINT "TelegramAccount_telegramId_check" CHECK ("telegramId" > 0),
    CONSTRAINT "TelegramAccount_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE
);
CREATE UNIQUE INDEX "TelegramAccount_userId_key" ON public."TelegramAccount" USING btree ("userId");

CREATE TABLE public."TelegramSignIn" (
    id text NOT NULL,
    "startHash" bytea NOT NULL,
    "secretHash" bytea NOT NULL,
    language text NOT NULL,
    "openUntil" timestamp(3) without time zone NOT NULL,
    "telegramId" bigint,
    phone text,
    "codeExpiresAt" timestamp(3) without time zone,
    attempts integer DEFAULT 0 NOT NULL,
    "provenUntil" timestamp(3) without time zone,
    "smsCodeHash" text,
    "smsExpiresAt" timestamp(3) without time zone,
    "smsAttempts" integer DEFAULT 0 NOT NULL,
    CONSTRAINT "TelegramSignIn_pkey" PRIMARY KEY (id),
    CONSTRAINT "TelegramSignIn_hashes_check" CHECK (octet_length("startHash") = 32 AND octet_length("secretHash") = 32),
    CONSTRAINT "TelegramSignIn_language_check" CHECK (language IN ('uz', 'en', 'ru')),
    CONSTRAINT "TelegramSignIn_phone_check" CHECK (phone ~ '^\+998[0-9]{9}$'),
    CONSTRAINT "TelegramSignIn_steps_check" CHECK (
        (phone IS NULL OR "codeExpiresAt" IS NOT NULL)
        AND ("codeExpiresAt" IS NULL OR "telegramId" IS NOT NULL)
        AND ("provenUntil" IS NULL OR phone IS NOT NULL)
        AND ("smsCodeHash" IS NULL OR "provenUntil" IS NOT NULL)
        AND ("smsCodeHash" IS NULL) = ("smsExpiresAt" IS NULL))
);
CREATE UNIQUE INDEX "TelegramSignIn_startHash_key" ON public."TelegramSignIn" USING btree ("startHash");
CREATE INDEX "TelegramSignIn_telegramId_idx" ON public."TelegramSignIn" USING btree ("telegramId");

ALTER TABLE public."TelegramBot" ADD COLUMN "webhookWorks" boolean DEFAULT false NOT NULL;

-- +goose Down
-- The links go: whoever signed in through the bot signs in with their
-- number by SMS, and links the bot again after the next migration up. That
-- one takes every number for proven: write down first whose is not
-- ("phoneProven" false), and set it again after it.
SET LOCAL lock_timeout = '5s';
ALTER TABLE public."TelegramBot" DROP COLUMN "webhookWorks";
DROP TABLE public."TelegramSignIn";
DROP TABLE public."TelegramAccount";
ALTER TABLE public."User" DROP COLUMN "phoneProven";
