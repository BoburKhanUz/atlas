-- B9, the e-mail codes (docs/plan/B9-email.md; owner decisions of
-- 2026-11-25 and 2026-12-03):
-- * "emailVerifiedAt": when an account's address was confirmed with a code
--   at registration (the owner's switch "Emailni kod bilan tasdiqlash").
--   Accounts made before it, or while the switch is off, have none.
-- * the e-mail codes: one per address for registration, one per address
--   for the password reset by code (with its account: the code goes with
--   the account). Only a keyed hash of the code is stored (HMAC-SHA256 with
--   the phone codes' key), never the code; the job that mails a code makes
--   it and stores its hash. "codeHash" is NULL while no code works: a
--   request for registration waiting for its job, or a code that was ended
--   (five wrong tries, a send that failed). Times are on the database clock
--   (atlas_now(), UTC), as the rate limiter's. "ip" is the client address a
--   registration code was asked from, for abuse investigation; reset code
--   rows have none (their job carries only the account's id). A row goes
--   away with the cleanup a day after it expired, or with the account
--   (reset codes).
--
-- The column is added without rewriting the table (a NULL column); its
-- check reads the User table under a lock (fast: it is small), and the lock
-- timeout makes the migration fail rather than queue every sign-in behind
-- a long transaction.

-- +goose Up
SET LOCAL lock_timeout = '5s';
ALTER TABLE public."User" ADD COLUMN "emailVerifiedAt" timestamp(3) without time zone;
ALTER TABLE public."User" ADD CONSTRAINT "User_emailVerifiedAt_check" CHECK ("emailVerifiedAt" IS NULL OR email IS NOT NULL);

CREATE TABLE public."EmailCode" (
    id text NOT NULL,
    purpose text NOT NULL,
    email text NOT NULL,
    "userId" text,
    "codeHash" text,
    attempts integer DEFAULT 0 NOT NULL,
    "sentAt" timestamp(3) without time zone,
    "expiresAt" timestamp(3) without time zone NOT NULL,
    "createdAt" timestamp(3) without time zone DEFAULT public.atlas_now() NOT NULL,
    ip text,
    CONSTRAINT "EmailCode_pkey" PRIMARY KEY (id),
    CONSTRAINT "EmailCode_purpose_check" CHECK (purpose IN ('register', 'reset')),
    CONSTRAINT "EmailCode_email_check" CHECK (email <> '' AND email = lower(btrim(email))),
    CONSTRAINT "EmailCode_user_check" CHECK ((purpose = 'reset') = ("userId" IS NOT NULL)),
    CONSTRAINT "EmailCode_attempts_check" CHECK (attempts >= 0),
    CONSTRAINT "EmailCode_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE
);
CREATE UNIQUE INDEX "EmailCode_purpose_email_key" ON public."EmailCode" USING btree (purpose, email);
CREATE INDEX "EmailCode_userId_idx" ON public."EmailCode" USING btree ("userId");
CREATE INDEX "EmailCode_expiresAt_idx" ON public."EmailCode" USING btree ("expiresAt");

-- +goose Down
-- Drops the codes and the record of which addresses were confirmed: never
-- run in production without a fresh backup and the owner's approval
-- (ADR 0007).
SET LOCAL lock_timeout = '5s';
DROP TABLE public."EmailCode";
ALTER TABLE public."User" DROP CONSTRAINT "User_emailVerifiedAt_check";
ALTER TABLE public."User" DROP COLUMN "emailVerifiedAt";
