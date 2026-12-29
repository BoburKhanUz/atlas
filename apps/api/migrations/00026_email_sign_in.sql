-- AU, one sign-in for everybody (docs/plan/AU-one-sign-in.md; owner
-- decision of 2026-12-29): signing in with a code sent to an e-mail
-- address, and linking an address to an account.
-- * An account made by an e-mail code has an address and no password, so
--   the password becomes optional for an account with an e-mail. A password
--   still needs an e-mail: it is what the password sign-in asks for.
-- * Two purposes of an e-mail code: "sign_in", one per address, of no
--   account (the row says nothing about whether one exists), and "link",
--   one per account whatever address it asks for. Two accounts may ask to
--   link one address at the same time, so the unique (purpose, email) no
--   longer covers link codes; an upsert into it names the index's
--   condition.
--
-- The checks read the User and EmailCode tables under a lock (fast: they
-- are small); the lock timeout makes the migration fail rather than queue
-- every sign-in behind a long transaction. A server older than this
-- migration cannot store a registration or reset code after it (its upserts
-- do not name the index's condition): the two go out together, as every
-- deployment does.

-- +goose Up
SET LOCAL lock_timeout = '5s';
ALTER TABLE public."User" DROP CONSTRAINT "User_password_check";
ALTER TABLE public."User" ADD CONSTRAINT "User_password_check" CHECK ("passwordHash" IS NULL OR email IS NOT NULL);

ALTER TABLE public."EmailCode" DROP CONSTRAINT "EmailCode_purpose_check";
ALTER TABLE public."EmailCode" ADD CONSTRAINT "EmailCode_purpose_check" CHECK (purpose IN ('register', 'reset', 'sign_in', 'link'));
ALTER TABLE public."EmailCode" DROP CONSTRAINT "EmailCode_user_check";
ALTER TABLE public."EmailCode" ADD CONSTRAINT "EmailCode_user_check" CHECK ((purpose IN ('reset', 'link')) = ("userId" IS NOT NULL));
DROP INDEX public."EmailCode_purpose_email_key";
CREATE UNIQUE INDEX "EmailCode_purpose_email_key" ON public."EmailCode" USING btree (purpose, email) WHERE purpose <> 'link';
CREATE UNIQUE INDEX "EmailCode_link_key" ON public."EmailCode" USING btree ("userId") WHERE purpose = 'link';

-- +goose Down
-- Deletes the sign-in and link codes: the old schema has no place for them,
-- and they work for ten minutes at most, so their users only ask again.
-- It fails, and changes nothing, while an account with an e-mail and no
-- password exists (made by an e-mail code, or its password cleared when the
-- address was first confirmed): the old schema requires a password there,
-- none can be made up, and deleting accounts is the owner's decision. Never
-- run in production without a fresh backup and the owner's approval
-- (ADR 0007).
SET LOCAL lock_timeout = '5s';
ALTER TABLE public."User" DROP CONSTRAINT "User_password_check";
ALTER TABLE public."User" ADD CONSTRAINT "User_password_check" CHECK ((email IS NULL) = ("passwordHash" IS NULL));

DELETE FROM public."EmailCode" WHERE purpose IN ('sign_in', 'link');
DROP INDEX public."EmailCode_link_key";
DROP INDEX public."EmailCode_purpose_email_key";
CREATE UNIQUE INDEX "EmailCode_purpose_email_key" ON public."EmailCode" USING btree (purpose, email);
ALTER TABLE public."EmailCode" DROP CONSTRAINT "EmailCode_user_check";
ALTER TABLE public."EmailCode" ADD CONSTRAINT "EmailCode_user_check" CHECK ((purpose = 'reset') = ("userId" IS NOT NULL));
ALTER TABLE public."EmailCode" DROP CONSTRAINT "EmailCode_purpose_check";
ALTER TABLE public."EmailCode" ADD CONSTRAINT "EmailCode_purpose_check" CHECK (purpose IN ('register', 'reset'));
