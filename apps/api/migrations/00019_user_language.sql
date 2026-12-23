-- B10, the user's language (docs/plan/B10.md): "UserPreferences"."language"
-- (Prisma's column, default 'uz') is the language of the e-mails the server
-- sends a user and the one the profile shows. Only uz, en and ru are
-- languages of the app: any other value a client stored before (the
-- Next.js API took any text) becomes uz, and a CHECK keeps it so.
--
-- The UPDATE and the CHECK's scan lock the table (fast: one small row per
-- user); the lock timeout makes the migration fail rather than queue every
-- profile change behind a long transaction.

-- +goose Up
SET LOCAL lock_timeout = '5s';
UPDATE public."UserPreferences" SET language = 'uz', "updatedAt" = public.atlas_now()
 WHERE language NOT IN ('uz', 'en', 'ru');
ALTER TABLE public."UserPreferences" ADD CONSTRAINT "UserPreferences_language_check" CHECK (language IN ('uz', 'en', 'ru'));

-- +goose Down
-- The values made uz are not brought back: they were never a language of
-- the app.
SET LOCAL lock_timeout = '5s';
ALTER TABLE public."UserPreferences" DROP CONSTRAINT "UserPreferences_language_check";
