-- B8.5, the admin panel's statistics (docs/plan/B8.md: Obrazlar statistikasi,
-- Foydalanuvchi kartasi; owner decision of 2026-12-05):
-- * OutfitGeneration: one row per outfit generation that answered (the
--   outfits were made, or there were none to make): when, whose, the
--   occasion asked for (a catalog id, or none) and how many candidates
--   (generated outfits) it answered with. No text and nothing of the
--   candidates themselves: they are not stored unless the user saves one. The panel counts them across
--   users and per user (the user card's "Obraz takliflari"). A row is the
--   user's data: it goes with the account.
-- * AiConversation_userId_idx: the user card counts a user's stylist
--   conversations; without it that reads the whole table.
-- Both tables are small when this runs (the records start now; the
-- conversations are few before the first release), so the indexes are
-- built in the migration's transaction.

-- +goose Up
SET LOCAL lock_timeout = '5s';

CREATE TABLE public."OutfitGeneration" (
    id bigint GENERATED ALWAYS AS IDENTITY,
    at timestamp with time zone DEFAULT now() NOT NULL,
    "userId" text NOT NULL,
    occasion text,
    outfits integer NOT NULL,
    CONSTRAINT "OutfitGeneration_pkey" PRIMARY KEY (id),
    CONSTRAINT "OutfitGeneration_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT "OutfitGeneration_outfits_check" CHECK (outfits >= 0)
);
CREATE INDEX "OutfitGeneration_at_idx" ON public."OutfitGeneration" USING btree (at);
CREATE INDEX "OutfitGeneration_userId_idx" ON public."OutfitGeneration" USING btree ("userId");

CREATE INDEX "AiConversation_userId_idx" ON public."AiConversation" USING btree ("userId");

-- +goose Down
-- Drops the generation records (the outfit statistics lose their
-- candidates up to then): never run in production without a fresh backup and
-- the owner's approval (ADR 0007).
SET LOCAL lock_timeout = '5s';
DROP INDEX public."AiConversation_userId_idx";
DROP TABLE public."OutfitGeneration";
