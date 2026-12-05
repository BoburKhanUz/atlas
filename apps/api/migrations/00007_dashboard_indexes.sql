-- The admin panel's dashboard (B8.5, docs/plan/B8.md: Boshqaruv paneli)
-- counts the rows of a period by their creation time: accounts, sessions
-- (active users), items, outfits and the stylist's messages. Without these
-- indexes each count reads the whole table; with them a period reads only
-- its own rows. The users' list (sign-up period, newest first) uses
-- "User_createdAt_idx" too. The tables are small when this runs (before the
-- first release), so the indexes are built in the migration's transaction;
-- lock_timeout keeps a long wait for a table from holding the others.

-- +goose Up
SET LOCAL lock_timeout = '5s';
CREATE INDEX "User_createdAt_idx" ON public."User" USING btree ("createdAt");
CREATE INDEX "Session_createdAt_idx" ON public."Session" USING btree ("createdAt");
CREATE INDEX "WardrobeItem_createdAt_idx" ON public."WardrobeItem" USING btree ("createdAt");
CREATE INDEX "Outfit_createdAt_idx" ON public."Outfit" USING btree ("createdAt");
CREATE INDEX "AiMessage_createdAt_idx" ON public."AiMessage" USING btree ("createdAt");

-- +goose Down
SET LOCAL lock_timeout = '5s';
DROP INDEX public."AiMessage_createdAt_idx";
DROP INDEX public."Outfit_createdAt_idx";
DROP INDEX public."WardrobeItem_createdAt_idx";
DROP INDEX public."Session_createdAt_idx";
DROP INDEX public."User_createdAt_idx";
