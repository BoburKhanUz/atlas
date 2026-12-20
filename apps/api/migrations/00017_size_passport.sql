-- BA1, the size passport (docs/plan/BA1.md; owner acceptance of 2026-12-20):
-- the people whose sizes a user keeps (the user and up to seven others) and
-- their body measurements. Sizes are worked out on read (internal/sizes),
-- never stored. Measurements are whole centimetres, the foot millimetres;
-- each may be unknown. At most one "self" per user. The rows go with the
-- account.

-- +goose Up
SET LOCAL lock_timeout = '5s';
CREATE TABLE public."SizePerson" (
    id text NOT NULL,
    "userId" text NOT NULL,
    name text NOT NULL,
    relation text NOT NULL,
    body text NOT NULL,
    "heightCm" integer,
    "chestCm" integer,
    "waistCm" integer,
    "hipsCm" integer,
    "insideLegCm" integer,
    "footMm" integer,
    "createdAt" timestamp(3) without time zone DEFAULT public.atlas_now() NOT NULL,
    "updatedAt" timestamp(3) without time zone DEFAULT public.atlas_now() NOT NULL,
    CONSTRAINT "SizePerson_pkey" PRIMARY KEY (id),
    CONSTRAINT "SizePerson_userId_fkey" FOREIGN KEY ("userId") REFERENCES public."User"(id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT "SizePerson_name_check" CHECK (char_length(name) BETWEEN 1 AND 40),
    CONSTRAINT "SizePerson_relation_check" CHECK (relation IN ('self', 'spouse', 'child', 'parent', 'other')),
    CONSTRAINT "SizePerson_body_check" CHECK (body IN ('woman', 'man', 'girl', 'boy')),
    CONSTRAINT "SizePerson_heightCm_check" CHECK ("heightCm" BETWEEN 45 AND 230),
    CONSTRAINT "SizePerson_chestCm_check" CHECK ("chestCm" BETWEEN 40 AND 180),
    CONSTRAINT "SizePerson_waistCm_check" CHECK ("waistCm" BETWEEN 35 AND 180),
    CONSTRAINT "SizePerson_hipsCm_check" CHECK ("hipsCm" BETWEEN 40 AND 190),
    CONSTRAINT "SizePerson_insideLegCm_check" CHECK ("insideLegCm" BETWEEN 20 AND 110),
    CONSTRAINT "SizePerson_footMm_check" CHECK ("footMm" BETWEEN 80 AND 350)
);
CREATE INDEX "SizePerson_userId_createdAt_idx" ON public."SizePerson" USING btree ("userId", "createdAt");
CREATE UNIQUE INDEX "SizePerson_userId_self_key" ON public."SizePerson" USING btree ("userId") WHERE relation = 'self';

-- +goose Down
-- Drops every user's size passport: never run in production without a
-- fresh backup and the owner's approval (ADR 0007).
SET LOCAL lock_timeout = '5s';
DROP TABLE public."SizePerson";
