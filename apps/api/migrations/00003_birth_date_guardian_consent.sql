-- B9, brought forward on 2026-12-03 (owner decisions of 2026-11-27 and
-- 2026-12-03; docs/plan/README.md):
-- * the user's birth date, optional (registration and the profile), with no
--   minimum age. It is personal data: never logged, never sent to an AI
--   provider, and deleted with the account (its row). The API takes dates
--   from 1900-01-01 to today in Tashkent; the database holds the lower
--   bound too ("today" moves, so it is the API's alone).
-- * the consent box that replaced "I am 18 or older": the terms, the
--   privacy policy and, for a minor, a parent's or guardian's consent.
--   Consents recorded before it keep false (they confirmed being 18 or
--   older instead: "ageConfirmed").
-- Both columns are added without rewriting the tables (a NULL column, and a
-- constant default).

-- Adding the check locks the User table and reads it (fast: it is small);
-- the lock timeout makes the migration fail rather than queue every
-- sign-in behind a long transaction. 'infinity' is a date to PostgreSQL but
-- not to Go, so the check refuses it too.

-- +goose Up
SET LOCAL lock_timeout = '5s';
ALTER TABLE public."User" ADD COLUMN "birthDate" date;
ALTER TABLE public."User" ADD CONSTRAINT "User_birthDate_check"
    CHECK ("birthDate" >= DATE '1900-01-01' AND isfinite("birthDate"));
ALTER TABLE public."LegalConsent" ADD COLUMN "guardianConsent" boolean DEFAULT false NOT NULL;

-- +goose Down
-- Drops every stored birth date and the record of which consents a
-- guardian covered: never run in production without a fresh backup and
-- the owner's approval (ADR 0007).
ALTER TABLE public."LegalConsent" DROP COLUMN "guardianConsent";
ALTER TABLE public."User" DROP CONSTRAINT "User_birthDate_check";
ALTER TABLE public."User" DROP COLUMN "birthDate";
