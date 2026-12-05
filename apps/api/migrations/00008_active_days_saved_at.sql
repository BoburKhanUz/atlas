-- B8.5, the dashboard (docs/plan/B8.md: Boshqaruv paneli; owner decision of
-- 2026-12-05: active users are compared over every period, 30 kun
-- included; a saved outfit counts in the period it was saved in):
-- * UserActiveDay: one row per user and Tashkent day the user used the app
--   (a sign-in or a refresh wrote a session), with the day's first time.
--   The sessions themselves are deleted 30 days after they are replaced, so
--   they cannot say who was active in the 30 days before 30 kun; these rows
--   are kept 62 days (the cleanup deletes older ones) and go with the
--   account. Because every period starts at a Tashkent midnight, a user was
--   active in [from, to) exactly when a first time of theirs is in it. The
--   rows start with what the sessions still hold.
-- * Outfit.savedAt: when the outfit was last saved (NULL while it is not),
--   so a saved outfit is counted in the period it was saved in. The outfits
--   saved before this migration take the time they were stored (the best
--   time known).
-- * The creation-time indexes of 00007 on "Session" and "Outfit" are no
--   longer read by the dashboard and go.
-- The tables are small when this runs (before the first release), so it all
-- happens in the migration's transaction.

-- +goose Up
SET LOCAL lock_timeout = '5s';

CREATE TABLE public."UserActiveDay" (
    "userId" text NOT NULL,
    day date NOT NULL,
    "firstAt" timestamp with time zone NOT NULL,
    CONSTRAINT "UserActiveDay_pkey" PRIMARY KEY ("userId", day),
    CONSTRAINT "UserActiveDay_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE
);
CREATE INDEX "UserActiveDay_firstAt_idx" ON public."UserActiveDay" USING btree ("firstAt");
CREATE INDEX "UserActiveDay_day_idx" ON public."UserActiveDay" USING btree (day);
INSERT INTO public."UserActiveDay" ("userId", day, "firstAt")
SELECT s."userId", (s."createdAt" + interval '5 hours')::date, min(s."createdAt") AT TIME ZONE 'UTC'
  FROM public."Session" s
 GROUP BY 1, 2;

ALTER TABLE public."Outfit" ADD COLUMN "savedAt" timestamp with time zone;
UPDATE public."Outfit" SET "savedAt" = "createdAt" AT TIME ZONE 'UTC' WHERE "isSaved";
ALTER TABLE public."Outfit" ADD CONSTRAINT "Outfit_savedAt_check" CHECK ("isSaved" = ("savedAt" IS NOT NULL));
CREATE INDEX "Outfit_savedAt_idx" ON public."Outfit" USING btree ("savedAt");

DROP INDEX public."Outfit_createdAt_idx";
DROP INDEX public."Session_createdAt_idx";

-- +goose Down
-- Drops the active days and the outfits' save times (the dashboard loses
-- them): never run in production without a fresh backup and the owner's
-- approval (ADR 0007).
SET LOCAL lock_timeout = '5s';
CREATE INDEX "Session_createdAt_idx" ON public."Session" USING btree ("createdAt");
CREATE INDEX "Outfit_createdAt_idx" ON public."Outfit" USING btree ("createdAt");
DROP INDEX public."Outfit_savedAt_idx";
ALTER TABLE public."Outfit" DROP CONSTRAINT "Outfit_savedAt_check";
ALTER TABLE public."Outfit" DROP COLUMN "savedAt";
DROP TABLE public."UserActiveDay";
