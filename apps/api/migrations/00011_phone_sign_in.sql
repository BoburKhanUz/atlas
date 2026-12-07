-- B9, sign-in with a phone number and an SMS code (owner decisions of
-- 2026-12-07; docs/plan/B9.md):
-- * the user's phone number, optional and unique, stored as +998 and 9
--   digits (Uzbek numbers only). An account made by phone sign-in has no
--   e-mail and no password, so both become optional, together: an account
--   has an e-mail and a password, or neither; and it has an e-mail or a
--   phone number or both. Existing accounts keep theirs.
-- * the SMS codes: one per number for sign-in, one per account for linking
--   a number, replaced by a newer one. Only a keyed hash of the code is
--   stored (HMAC-SHA256 with a key derived from the server's secret), never
--   the code. Times are on the database clock (atlas_now(), UTC), as the
--   rate limiter's. "ip" is the address the code was asked from, for abuse
--   investigation; the row goes away with the cleanup a day after it
--   expired, or with the account (link codes).
--
-- Adding the checks and the unique index reads the User table under a lock
-- (fast: it is small); the lock timeout makes the migration fail rather
-- than queue every sign-in behind a long transaction.

-- +goose Up
SET LOCAL lock_timeout = '5s';
ALTER TABLE public."User" ALTER COLUMN email DROP NOT NULL;
ALTER TABLE public."User" ALTER COLUMN "passwordHash" DROP NOT NULL;
ALTER TABLE public."User" ADD COLUMN phone text;
ALTER TABLE public."User" ADD CONSTRAINT "User_phone_check" CHECK (phone ~ '^\+998[0-9]{9}$');
ALTER TABLE public."User" ADD CONSTRAINT "User_identity_check" CHECK (email IS NOT NULL OR phone IS NOT NULL);
ALTER TABLE public."User" ADD CONSTRAINT "User_password_check" CHECK ((email IS NULL) = ("passwordHash" IS NULL));
CREATE UNIQUE INDEX "User_phone_key" ON public."User" USING btree (phone);

CREATE TABLE public."PhoneCode" (
    id text NOT NULL,
    purpose text NOT NULL,
    phone text NOT NULL,
    "userId" text,
    "codeHash" text NOT NULL,
    attempts integer DEFAULT 0 NOT NULL,
    "sentAt" timestamp(3) without time zone NOT NULL,
    "expiresAt" timestamp(3) without time zone NOT NULL,
    ip text,
    CONSTRAINT "PhoneCode_pkey" PRIMARY KEY (id),
    CONSTRAINT "PhoneCode_purpose_check" CHECK (purpose IN ('sign_in', 'link')),
    CONSTRAINT "PhoneCode_phone_check" CHECK (phone ~ '^\+998[0-9]{9}$'),
    CONSTRAINT "PhoneCode_user_check" CHECK ((purpose = 'link') = ("userId" IS NOT NULL)),
    CONSTRAINT "PhoneCode_attempts_check" CHECK (attempts >= 0),
    CONSTRAINT "PhoneCode_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE
);
CREATE UNIQUE INDEX "PhoneCode_sign_in_key" ON public."PhoneCode" USING btree (phone) WHERE purpose = 'sign_in';
CREATE UNIQUE INDEX "PhoneCode_link_key" ON public."PhoneCode" USING btree ("userId") WHERE purpose = 'link';
CREATE INDEX "PhoneCode_expiresAt_idx" ON public."PhoneCode" USING btree ("expiresAt");

-- +goose Down
-- Drops every stored phone number and the codes. It fails while an account
-- without an e-mail (made by phone sign-in) exists: such accounts cannot go
-- back to a schema where an e-mail is required, and deleting them is the
-- owner's decision. Never run in production without a fresh backup and the
-- owner's approval (ADR 0007).
SET LOCAL lock_timeout = '5s';
DROP TABLE public."PhoneCode";
DROP INDEX public."User_phone_key";
ALTER TABLE public."User" DROP CONSTRAINT "User_password_check";
ALTER TABLE public."User" DROP CONSTRAINT "User_identity_check";
ALTER TABLE public."User" DROP CONSTRAINT "User_phone_check";
ALTER TABLE public."User" DROP COLUMN phone;
ALTER TABLE public."User" ALTER COLUMN "passwordHash" SET NOT NULL;
ALTER TABLE public."User" ALTER COLUMN email SET NOT NULL;
