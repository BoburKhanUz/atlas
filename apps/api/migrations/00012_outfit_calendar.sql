-- G3, the outfit calendar (docs/plan/G3.md; owner decisions of 2026-12-10):
-- at most one outfit per user and day, planned or worn. "day" is the user's
-- calendar day as the app sends it (the windows are judged on the Tashkent
-- date). The row goes with its outfit or its account. Worn rows are what
-- later statistics count.

-- +goose Up
SET LOCAL lock_timeout = '5s';
CREATE TABLE public."OutfitDay" (
    "userId" text NOT NULL,
    day date NOT NULL,
    "outfitId" text NOT NULL,
    worn boolean NOT NULL,
    "updatedAt" timestamp(3) without time zone DEFAULT public.atlas_now() NOT NULL,
    CONSTRAINT "OutfitDay_pkey" PRIMARY KEY ("userId", day),
    CONSTRAINT "OutfitDay_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT "OutfitDay_outfitId_fkey" FOREIGN KEY ("outfitId") REFERENCES public."Outfit"(id) ON UPDATE CASCADE ON DELETE CASCADE
);
CREATE INDEX "OutfitDay_outfitId_idx" ON public."OutfitDay" USING btree ("outfitId");

-- +goose Down
-- Drops every user's calendar (plans and worn days): never run in production
-- without a fresh backup and the owner's approval (ADR 0007).
SET LOCAL lock_timeout = '5s';
DROP TABLE public."OutfitDay";
