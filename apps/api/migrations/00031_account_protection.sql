-- AP (docs/plan/AP-account-protection.md): whoever changes how an account is
-- signed in to proves first that one of its present ways in is theirs, and
-- the account's owner is told of the change.
--
-- "SessionFamily"."provenAt" is when that was last proven in the family: at
-- the sign-in that made it, by a code or through Telegram, or later by a code
-- to a number or an address the account has. NULL: not since. The families
-- made before, and those of an older server, prove it when they need it.
--
-- "MethodProof" is a family's one code for that. "sentTo" is the number or
-- the address it went to; "codeHash" its keyed hash, NULL until the job that
-- mails an e-mailed one has made it.
--
-- "AccountMail" is a mail that tells of such a change, until it is sent: a
-- job's arguments carry no address, and the address replaced is nowhere else
-- by then. "detail" is what the account has now, masked; "telegramUnlinked",
-- that the linked Telegram account went with the change.
--
-- "TelegramNotice" gains the messages of an added and of a
-- replaced address.

-- +goose Up
SET LOCAL lock_timeout = '5s';
-- +goose StatementBegin
DO $$
BEGIN
    FOR try IN 1..600 LOOP
        BEGIN
            LOCK TABLE public."SessionFamily", public."TelegramNotice" IN ACCESS EXCLUSIVE MODE NOWAIT;
            LOCK TABLE public."User" IN SHARE ROW EXCLUSIVE MODE NOWAIT;
            RETURN;
        EXCEPTION WHEN lock_not_available THEN
            PERFORM pg_sleep(0.05);
        END;
    END LOOP;
    RAISE lock_not_available USING MESSAGE = 'the tables are in use: run the migration again';
END $$;
-- +goose StatementEnd
ALTER TABLE public."SessionFamily" ADD COLUMN "provenAt" timestamp(3) without time zone;

CREATE TABLE public."MethodProof" (
    "familyId" text NOT NULL,
    id text NOT NULL,
    channel text NOT NULL,
    "sentTo" text NOT NULL,
    "codeHash" text,
    attempts integer DEFAULT 0 NOT NULL,
    "expiresAt" timestamp(3) without time zone NOT NULL,
    CONSTRAINT "MethodProof_pkey" PRIMARY KEY ("familyId"),
    CONSTRAINT "MethodProof_channel_check" CHECK (channel IN ('phone', 'email')),
    CONSTRAINT "MethodProof_familyId_fkey" FOREIGN KEY ("familyId") REFERENCES public."SessionFamily"(id) ON UPDATE CASCADE ON DELETE CASCADE
);
CREATE UNIQUE INDEX "MethodProof_id_key" ON public."MethodProof" USING btree (id);

CREATE TABLE public."AccountMail" (
    id text NOT NULL,
    "userId" text NOT NULL,
    kind text NOT NULL,
    "sendTo" text NOT NULL,
    detail text,
    "telegramUnlinked" boolean DEFAULT false NOT NULL,
    "createdAt" timestamp(3) without time zone DEFAULT atlas_now() NOT NULL,
    CONSTRAINT "AccountMail_pkey" PRIMARY KEY (id),
    CONSTRAINT "AccountMail_kind_check" CHECK (kind IN ('phone_added', 'phone_changed', 'email_changed', 'telegram_linked', 'telegram_unlinked')),
    CONSTRAINT "AccountMail_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE
);
CREATE INDEX "AccountMail_userId_idx" ON public."AccountMail" USING btree ("userId");

ALTER TABLE public."TelegramNotice"
    DROP CONSTRAINT "TelegramNotice_kind_check",
    ADD CONSTRAINT "TelegramNotice_kind_check" CHECK (kind IN ('linked', 'unlinked', 'email_added', 'email_changed', 'sign_in', 'payment', 'premium_end', 'morning', 'analysis'));

-- +goose Down
-- The mails not sent yet are never sent, and nothing has to be proven any
-- more.
SET LOCAL lock_timeout = '5s';
-- +goose StatementBegin
DO $$
BEGIN
    FOR try IN 1..600 LOOP
        BEGIN
            LOCK TABLE public."SessionFamily", public."User", public."TelegramNotice", public."MethodProof", public."AccountMail" IN ACCESS EXCLUSIVE MODE NOWAIT;
            RETURN;
        EXCEPTION WHEN lock_not_available THEN
            PERFORM pg_sleep(0.05);
        END;
    END LOOP;
    RAISE lock_not_available USING MESSAGE = 'the tables are in use: run the migration again';
END $$;
-- +goose StatementEnd
DELETE FROM public."TelegramNotice" WHERE kind IN ('email_added', 'email_changed');
ALTER TABLE public."TelegramNotice"
    DROP CONSTRAINT "TelegramNotice_kind_check",
    ADD CONSTRAINT "TelegramNotice_kind_check" CHECK (kind IN ('linked', 'unlinked', 'sign_in', 'payment', 'premium_end', 'morning', 'analysis'));
DROP TABLE public."AccountMail";
DROP TABLE public."MethodProof";
ALTER TABLE public."SessionFamily" DROP COLUMN "provenAt";
