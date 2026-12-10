-- F1.2, performance (docs/plan/F1.md): the wardrobe list (newest first,
-- by "createdAt" then "id") and the outfit engine's reads (by "id") name
-- one user. With their parameters known the planner reads that user's rows
-- through a "userId" index and sorts them; but a prepared statement may
-- switch to its generic plan after five runs, and that plan walks the
-- "createdAt" index or the primary key over every user's items and filters
-- them (the measurement's EXPLAIN (GENERIC_PLAN) shows it). These indexes
-- give both orders within one user's rows. The table is small when this
-- runs (before the store release), so the indexes are built in the
-- migration's transaction; lock_timeout keeps a long wait for the table
-- from holding the others.

-- +goose Up
SET LOCAL lock_timeout = '5s';
CREATE INDEX "WardrobeItem_userId_createdAt_id_idx" ON public."WardrobeItem" USING btree ("userId", "createdAt", id);
CREATE INDEX "WardrobeItem_userId_id_idx" ON public."WardrobeItem" USING btree ("userId", id);

-- +goose Down
SET LOCAL lock_timeout = '5s';
DROP INDEX public."WardrobeItem_userId_id_idx";
DROP INDEX public."WardrobeItem_userId_createdAt_id_idx";
