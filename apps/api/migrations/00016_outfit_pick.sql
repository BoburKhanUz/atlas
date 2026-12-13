-- B12 part 2, the stylist's choice among generated outfits in the worker
-- (docs/plan/B12-2.md; owner decisions of 2026-12-13): the outfits are
-- answered at once in the engine's order and texts, and a job asks the
-- stylist which one it recommends and why. The choice is kept with the
-- generation's record:
-- * "pickId": the id the user reads the choice by (none when no choice was
--   asked for: the AI not used, the day's limit reached, no outfits).
-- * "pickState": pending (its job asks the stylist), done (the chosen
--   outfit's "pickTempId", and "pickExplanation" when its wording follows the
--   output policy, else none: only the label is shown) or none (the AI
--   failed after the job's attempts, or the AI was switched off meanwhile;
--   "pickReason" says which).
-- * "pickAsk": what the stylist is asked (the candidates as the prompt
--   describes them, and their ids in order); removed when the job ends.
-- * "chargedDay": the day of the outfit-explanation quota unit a pending
--   choice holds, cleared when it ends: used by a choice, given back by a
--   failure.
-- The rows before this migration asked for no choice. The pending choices
-- are few at any time (each ends within minutes), so the guard's index is
-- built in the migration's transaction, as is the id's: the table is small.

-- +goose Up
SET LOCAL lock_timeout = '5s';
ALTER TABLE public."OutfitGeneration"
    ADD COLUMN "pickId" text,
    ADD COLUMN "pickState" text,
    ADD COLUMN "pickReason" text,
    ADD COLUMN "pickTempId" text,
    ADD COLUMN "pickExplanation" text,
    ADD COLUMN "pickAsk" jsonb,
    ADD COLUMN "chargedDay" date;
-- "IS NOT NULL" keeps a missing value from making a check unknown, which
-- PostgreSQL lets through.
ALTER TABLE public."OutfitGeneration"
    ADD CONSTRAINT "OutfitGeneration_pick_check" CHECK (
        ("pickId" IS NULL AND "pickState" IS NULL AND "pickReason" IS NULL AND "pickTempId" IS NULL
            AND "pickExplanation" IS NULL AND "pickAsk" IS NULL AND "chargedDay" IS NULL)
        OR ("pickId" IS NOT NULL AND "pickState" IS NOT NULL AND (
            ("pickState" = 'pending' AND "pickReason" IS NULL AND "pickTempId" IS NULL AND "pickExplanation" IS NULL
                AND "pickAsk" IS NOT NULL AND "chargedDay" IS NOT NULL)
            OR ("pickState" = 'done' AND "pickReason" IS NULL AND "pickTempId" IS NOT NULL
                AND "pickAsk" IS NULL AND "chargedDay" IS NULL)
            OR ("pickState" = 'none' AND "pickReason" IS NOT NULL AND "pickReason" IN ('ai_unavailable', 'outfit_disabled')
                AND "pickTempId" IS NULL AND "pickExplanation" IS NULL AND "pickAsk" IS NULL AND "chargedDay" IS NULL)))
    );
CREATE UNIQUE INDEX "OutfitGeneration_pickId_key" ON public."OutfitGeneration" USING btree ("pickId");
CREATE INDEX "OutfitGeneration_pending_at_idx" ON public."OutfitGeneration" USING btree (at) WHERE ("pickState" = 'pending');
-- The hourly cleanup clears an ended choice a day after its generation
-- (store/queries/maintenance.sql ClearOldOutfitPicks); a record leaves this
-- index then.
CREATE INDEX "OutfitGeneration_pick_ended_at_idx" ON public."OutfitGeneration" USING btree (at) WHERE ("pickState" IN ('done', 'none'));

-- +goose Down
-- Forgets every choice (a choice still pending then holds its unit for good):
-- never run in production without a fresh backup and the owner's approval
-- (ADR 0007).
SET LOCAL lock_timeout = '5s';
DROP INDEX public."OutfitGeneration_pick_ended_at_idx";
DROP INDEX public."OutfitGeneration_pending_at_idx";
DROP INDEX public."OutfitGeneration_pickId_key";
ALTER TABLE public."OutfitGeneration"
    DROP CONSTRAINT "OutfitGeneration_pick_check",
    DROP COLUMN "chargedDay",
    DROP COLUMN "pickAsk",
    DROP COLUMN "pickExplanation",
    DROP COLUMN "pickTempId",
    DROP COLUMN "pickReason",
    DROP COLUMN "pickState",
    DROP COLUMN "pickId";
