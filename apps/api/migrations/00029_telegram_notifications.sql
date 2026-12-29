-- TG3 (docs/plan/TG-telegram-bot.md, "TG3 design"): the Telegram account
-- linked in the profile, and the bot's notifications.
--
-- "TelegramAccount" gains what its user chose to receive, and "blockedAt":
-- since when the bot cannot write to them, NULL while it can: the user
-- blocked it, or ("notStarted") never pressed Start in it, as everyone who
-- linked their account before another bot was connected.
-- "byNumber" is false for a link made in the profile, which stands on a
-- signed-in session and not on the number's proof. The defaults are those
-- of a new link, so an older server goes on linking; the links made before
-- get them too, and nothing is sent before the owner turns a kind on.
-- "morningMinute" is the time of the morning outfit in minutes of the
-- Tashkent day, "morningCity" the id of one of the app's cities, kept only
-- while the morning outfit was chosen.
--
-- "TelegramLink" is a user's one attempt to link an account in the profile,
-- begun in the session family "familyId". "startHash" is the SHA-256 of the
-- random id in the link; the bot's code is derived from "id" and not stored.
--
-- "TelegramNotice" is a message the bot is to send, or sent. "key" names
-- what it is about and is unique for its user, so one thing is told once.
-- "data" holds dates and counts, never a text, a name or a number.
-- "telegramId" is whom it goes to when that is no longer to be read from the
-- link: a Telegram account that lost it. It is cleared when the message is over. The
-- states: waiting, sending (Telegram may have it already, so it is never
-- sent again), then sent, dropped (not wanted, or too late) or unsure (its
-- answer never came).
--
-- "TelegramBot"."sendAfter": Telegram asked to send nothing before it.
--
-- "SubscriptionEvent".paid: a payment arrived with this event. A store also
-- moves the end of a period while the charge fails (the grace period), so
-- "renewed" alone does not say it. "charge" is the store's own id of its last
-- successful charge, as it was at the event: a renewal is paid when it is
-- another one than before. The events there, and those of an older server,
-- say nothing of either.
--
-- The three indexes find what is new without reading whole tables; building
-- them locks writes to the tables for as long as that takes.
--
-- The server's transactions take these tables in more than one order, so the
-- migration first takes them all at once or, for up to half a minute, none:
-- it never holds one while it waits for another, and cannot deadlock.

-- +goose Up
SET LOCAL lock_timeout = '5s';
-- +goose StatementBegin
DO $$
BEGIN
    FOR try IN 1..600 LOOP
        BEGIN
            LOCK TABLE public."SessionFamily", public."User", public."WardrobeUpload" IN SHARE ROW EXCLUSIVE MODE NOWAIT;
            LOCK TABLE public."SubscriptionEvent", public."TelegramBot", public."TelegramAccount" IN ACCESS EXCLUSIVE MODE NOWAIT;
            RETURN;
        EXCEPTION WHEN lock_not_available THEN
            PERFORM pg_sleep(0.05);
        END;
    END LOOP;
    RAISE lock_not_available USING MESSAGE = 'the tables are in use: run the migration again';
END $$;
-- +goose StatementEnd
ALTER TABLE public."TelegramAccount"
    ADD COLUMN "blockedAt" timestamp(3) without time zone,
    ADD COLUMN "notStarted" boolean DEFAULT false NOT NULL,
    ADD COLUMN "byNumber" boolean DEFAULT true NOT NULL,
    ADD COLUMN "newSignIn" boolean DEFAULT true NOT NULL,
    ADD COLUMN premium boolean DEFAULT true NOT NULL,
    ADD COLUMN "garmentAnalysis" boolean DEFAULT false NOT NULL,
    ADD COLUMN "morningOutfit" boolean DEFAULT false NOT NULL,
    ADD COLUMN "morningMinute" integer DEFAULT 480 NOT NULL,
    ADD COLUMN "morningCity" text,
    ADD CONSTRAINT "TelegramAccount_notStarted_check" CHECK (NOT "notStarted" OR "blockedAt" IS NOT NULL),
    ADD CONSTRAINT "TelegramAccount_morningMinute_check" CHECK ("morningMinute" BETWEEN 300 AND 720 AND "morningMinute" % 30 = 0),
    ADD CONSTRAINT "TelegramAccount_morningCity_check" CHECK ("morningOutfit" = ("morningCity" IS NOT NULL));

CREATE TABLE public."TelegramLink" (
    "userId" text NOT NULL,
    id text NOT NULL,
    "familyId" text NOT NULL,
    "startHash" bytea NOT NULL,
    language text NOT NULL,
    "openUntil" timestamp(3) without time zone NOT NULL,
    "telegramId" bigint,
    "codeExpiresAt" timestamp(3) without time zone,
    attempts integer DEFAULT 0 NOT NULL,
    CONSTRAINT "TelegramLink_pkey" PRIMARY KEY ("userId"),
    CONSTRAINT "TelegramLink_startHash_check" CHECK (octet_length("startHash") = 32),
    CONSTRAINT "TelegramLink_language_check" CHECK (language IN ('uz', 'en', 'ru')),
    CONSTRAINT "TelegramLink_code_check" CHECK (("telegramId" IS NULL) = ("codeExpiresAt" IS NULL)),
    CONSTRAINT "TelegramLink_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE
);
CREATE UNIQUE INDEX "TelegramLink_id_key" ON public."TelegramLink" USING btree (id);
CREATE UNIQUE INDEX "TelegramLink_startHash_key" ON public."TelegramLink" USING btree ("startHash");

CREATE TABLE public."TelegramNotice" (
    id bigint GENERATED ALWAYS AS IDENTITY,
    "userId" text NOT NULL,
    kind text NOT NULL,
    key text NOT NULL,
    data jsonb DEFAULT '{}'::jsonb NOT NULL,
    "telegramId" bigint,
    state text DEFAULT 'waiting' NOT NULL,
    tries integer DEFAULT 0 NOT NULL,
    "createdAt" timestamp(3) without time zone DEFAULT atlas_now() NOT NULL,
    "dueAt" timestamp(3) without time zone DEFAULT atlas_now() NOT NULL,
    "expiresAt" timestamp(3) without time zone NOT NULL,
    "endedAt" timestamp(3) without time zone,
    CONSTRAINT "TelegramNotice_pkey" PRIMARY KEY (id),
    CONSTRAINT "TelegramNotice_kind_check" CHECK (kind IN ('linked', 'unlinked', 'sign_in', 'payment', 'premium_end', 'morning', 'analysis')),
    CONSTRAINT "TelegramNotice_state_check" CHECK (state IN ('waiting', 'sending', 'sent', 'dropped', 'unsure')
        AND ("endedAt" IS NULL) = (state IN ('waiting', 'sending'))),
    CONSTRAINT "TelegramNotice_telegramId_check" CHECK ("telegramId" IS NULL OR "endedAt" IS NULL),
    CONSTRAINT "TelegramNotice_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE
);
CREATE UNIQUE INDEX "TelegramNotice_userId_key_key" ON public."TelegramNotice" USING btree ("userId", key);
CREATE INDEX "TelegramNotice_open_dueAt_idx" ON public."TelegramNotice" USING btree ("dueAt") WHERE ("endedAt" IS NULL);
CREATE INDEX "TelegramNotice_endedAt_idx" ON public."TelegramNotice" USING btree ("endedAt") WHERE ("endedAt" IS NOT NULL);

ALTER TABLE public."TelegramBot" ADD COLUMN "sendAfter" timestamp(3) without time zone;
ALTER TABLE public."SubscriptionEvent" ADD COLUMN paid boolean DEFAULT false NOT NULL, ADD COLUMN charge text;

CREATE INDEX "SessionFamily_createdAt_idx" ON public."SessionFamily" USING btree ("createdAt");
CREATE INDEX "SubscriptionEvent_at_idx" ON public."SubscriptionEvent" USING btree (at);
CREATE INDEX "WardrobeUpload_ended_updatedAt_idx" ON public."WardrobeUpload" USING btree ("updatedAt") WHERE (state <> 'analysing'::text);

-- +goose Down
-- The links stay and go on signing in, those made in the profile too. What
-- their users chose to receive goes, and who blocked the bot; the messages
-- not sent yet are never sent.
SET LOCAL lock_timeout = '5s';
-- +goose StatementBegin
DO $$
BEGIN
    FOR try IN 1..600 LOOP
        BEGIN
            LOCK TABLE public."SessionFamily", public."User", public."WardrobeUpload", public."SubscriptionEvent", public."TelegramBot", public."TelegramAccount",
                public."TelegramLink", public."TelegramNotice" IN ACCESS EXCLUSIVE MODE NOWAIT;
            RETURN;
        EXCEPTION WHEN lock_not_available THEN
            PERFORM pg_sleep(0.05);
        END;
    END LOOP;
    RAISE lock_not_available USING MESSAGE = 'the tables are in use: run the migration again';
END $$;
-- +goose StatementEnd
DROP INDEX public."WardrobeUpload_ended_updatedAt_idx";
DROP INDEX public."SubscriptionEvent_at_idx";
ALTER TABLE public."SubscriptionEvent" DROP COLUMN paid, DROP COLUMN charge;
DROP INDEX public."SessionFamily_createdAt_idx";
ALTER TABLE public."TelegramBot" DROP COLUMN "sendAfter";
DROP TABLE public."TelegramNotice";
DROP TABLE public."TelegramLink";
ALTER TABLE public."TelegramAccount"
    DROP COLUMN "blockedAt",
    DROP COLUMN "notStarted",
    DROP COLUMN "byNumber",
    DROP COLUMN "newSignIn",
    DROP COLUMN premium,
    DROP COLUMN "garmentAnalysis",
    DROP COLUMN "morningOutfit",
    DROP COLUMN "morningMinute",
    DROP COLUMN "morningCity";
