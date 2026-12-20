-- BA1, the size passport (docs/plan/BA1.md; owner decisions of 2026-12-20):
-- the user's own body measurements, one passport per account. Sizes are
-- worked out on read (internal/sizes), never stored. Measurements are whole
-- centimetres, the foot millimetres; each may be unknown. The row goes with
-- the account.

-- +goose Up
SET LOCAL lock_timeout = '5s';
CREATE TABLE public."SizePassport" (
    "userId" text NOT NULL,
    body text NOT NULL,
    "heightCm" integer,
    "chestCm" integer,
    "waistCm" integer,
    "hipsCm" integer,
    "insideLegCm" integer,
    "footMm" integer,
    "createdAt" timestamp(3) without time zone DEFAULT public.atlas_now() NOT NULL,
    "updatedAt" timestamp(3) without time zone DEFAULT public.atlas_now() NOT NULL,
    CONSTRAINT "SizePassport_pkey" PRIMARY KEY ("userId"),
    CONSTRAINT "SizePassport_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT "SizePassport_body_check" CHECK (body IN ('woman', 'man')),
    CONSTRAINT "SizePassport_heightCm_check" CHECK ("heightCm" BETWEEN 100 AND 230),
    CONSTRAINT "SizePassport_chestCm_check" CHECK ("chestCm" BETWEEN 60 AND 180),
    CONSTRAINT "SizePassport_waistCm_check" CHECK ("waistCm" BETWEEN 45 AND 180),
    CONSTRAINT "SizePassport_hipsCm_check" CHECK ("hipsCm" BETWEEN 60 AND 190),
    CONSTRAINT "SizePassport_insideLegCm_check" CHECK ("insideLegCm" BETWEEN 50 AND 110),
    CONSTRAINT "SizePassport_footMm_check" CHECK ("footMm" BETWEEN 150 AND 350)
);

-- +goose Down
-- Drops every user's size passport: never run in production without a
-- fresh backup and the owner's approval (ADR 0007).
SET LOCAL lock_timeout = '5s';
DROP TABLE public."SizePassport";
