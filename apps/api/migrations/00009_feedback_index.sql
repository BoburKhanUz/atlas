-- The admin panel's outfit statistics (B8.5, docs/plan/B8.md: Obrazlar
-- statistikasi) count the feedback given in a period by its time. Without
-- this index each count reads the whole table; with it a period reads only
-- its own rows. The table is small when this runs (before the first
-- release), so the index is built in the migration's transaction;
-- lock_timeout keeps a long wait for the table from holding the others.

-- +goose Up
SET LOCAL lock_timeout = '5s';
CREATE INDEX "OutfitFeedback_createdAt_idx" ON public."OutfitFeedback" USING btree ("createdAt");

-- +goose Down
SET LOCAL lock_timeout = '5s';
DROP INDEX public."OutfitFeedback_createdAt_idx";
