-- The AI centre's last failed calls (B8.4, docs/plan/B8.md: So‘nggi xatolar)
-- read the newest records that did not succeed. Failures are few among the
-- AI call records, so walking "AiCall_at_idx" backwards would read nearly
-- every record to find 20; this index holds only the calls that did not
-- succeed, in the order the list reads them. The table is small when it is
-- built (the records started in B8.4), so it is built in the migration's
-- transaction.

-- +goose Up
CREATE INDEX "AiCall_failed_at_idx" ON public."AiCall" USING btree (at DESC, id DESC) WHERE outcome <> 'ok';

-- +goose Down
DROP INDEX public."AiCall_failed_at_idx";
