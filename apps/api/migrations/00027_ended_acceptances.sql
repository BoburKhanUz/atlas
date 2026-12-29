-- AU (docs/plan/AU-one-sign-in.md): an acceptance of the texts can end.
-- When the owner of an account's address confirms it for the first time,
-- whoever accepted the texts before may not have been them, so the consent
-- step asks again. The row stays, as every consent record does (ADR 0024):
-- "endedAt" says since when it no longer counts. NULL: it counts, by the
-- version rule.

-- +goose Up
SET LOCAL lock_timeout = '5s';
ALTER TABLE public."LegalConsent" ADD COLUMN "endedAt" timestamp(3) without time zone;

-- +goose Down
-- The rows stay and an ended one counts again, because the older schema has
-- no way to say that it does not. An account whose birth date was taken off
-- with it is still held at the consent step until the date is given.
SET LOCAL lock_timeout = '5s';
ALTER TABLE public."LegalConsent" DROP COLUMN "endedAt";
