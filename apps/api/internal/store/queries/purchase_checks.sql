-- Purchase checks (internal/wardrobe, docs/plan/BA2.md): a garment the user
-- thinks of buying, until "Sotib oldim" or 7 days. "chargedDay" is set only
-- while a check is analysing: the day of the purchase-check unit given back
-- if the analysis does not use it; every end of an analysis clears it, in
-- the transaction that gives the unit back.

-- name: InsertPurchaseCheck :exec
INSERT INTO "PurchaseCheck" ("id", "userId", "state", "storageKey", "displayKey", "thumbnailKey", "width", "height",
                             "mimeType", "bytes", "sha256", "sample", "hintName", "chargedDay")
VALUES (sqlc.arg(id), sqlc.arg(user_id), 'analysing', sqlc.arg(storage_key), sqlc.arg(display_key), sqlc.arg(thumbnail_key),
        sqlc.arg(width), sqlc.arg(height), sqlc.arg(mime_type), sqlc.arg(bytes), sqlc.arg(sha256), sqlc.arg(sample),
        sqlc.arg(hint_name), sqlc.narg(charged_day));

-- name: PurchaseCheckOfUser :one
SELECT * FROM "PurchaseCheck" WHERE "id" = sqlc.arg(id) AND "userId" = sqlc.arg(user_id);

-- name: LockPurchaseCheckOfUser :one
-- The same, locked until the transaction ends.
SELECT * FROM "PurchaseCheck" WHERE "id" = sqlc.arg(id) AND "userId" = sqlc.arg(user_id) FOR UPDATE;

-- name: ListPurchaseChecksOfUser :many
-- The user's checks made since the given time, newest first
-- ("PurchaseCheck_userId_createdAt_id_idx").
SELECT * FROM "PurchaseCheck"
 WHERE "userId" = sqlc.arg(user_id) AND "createdAt" >= sqlc.arg(since)
 ORDER BY "createdAt" DESC, "id" DESC
 LIMIT sqlc.arg(row_limit);

-- name: CountAnalysingPurchaseChecksOfUser :one
SELECT count(*) FROM "PurchaseCheck" WHERE "userId" = $1 AND "state" = 'analysing';

-- name: PurchaseCheckToAnalyse :one
-- The check an analysis job is for, while it is still analysing.
SELECT * FROM "PurchaseCheck" WHERE "id" = $1 AND "state" = 'analysing';

-- name: LockPurchaseCheckToAnalyse :one
-- The same, locked until the transaction ends.
SELECT * FROM "PurchaseCheck" WHERE "id" = $1 AND "state" = 'analysing' FOR UPDATE;

-- name: ReadyPurchaseCheck :exec
-- The analysis's attributes, who made them, and the check ready. The unit's
-- day is cleared.
UPDATE "PurchaseCheck"
   SET "state" = 'ready', "reason" = NULL, "chargedDay" = NULL,
       "category" = sqlc.arg(category), "subcategory" = sqlc.narg(subcategory), "colors" = sqlc.arg(colors),
       "pattern" = sqlc.narg(pattern), "material" = sqlc.narg(material), "sleeveLength" = sqlc.narg(sleeve_length),
       "fit" = sqlc.narg(fit), "style" = sqlc.narg(style), "season" = sqlc.arg(season), "gender" = sqlc.narg(gender),
       "formality" = sqlc.narg(formality), "confidences" = sqlc.arg(confidences),
       "analysisProvider" = sqlc.arg(analysis_provider), "analysisModel" = sqlc.arg(analysis_model),
       "analysisVersion" = sqlc.arg(analysis_version), "analysisRawConfidences" = sqlc.narg(analysis_raw_confidences),
       "analyzedAt" = atlas_now(), "updatedAt" = atlas_now()
 WHERE "id" = sqlc.arg(id);

-- name: EndPurchaseCheck :exec
-- An analysis that ended without attributes: rejected (no single garment)
-- or failed (the AI, after its retries). The unit's day is cleared.
UPDATE "PurchaseCheck"
   SET "state" = sqlc.arg(state), "reason" = sqlc.arg(reason), "chargedDay" = NULL, "updatedAt" = atlas_now()
 WHERE "id" = sqlc.arg(id);

-- name: RestartPurchaseCheck :exec
-- A failed check analysing again, holding the unit taken for it (none for
-- the mock).
UPDATE "PurchaseCheck"
   SET "state" = 'analysing', "reason" = NULL, "chargedDay" = sqlc.narg(charged_day), "updatedAt" = atlas_now()
 WHERE "id" = sqlc.arg(id);

-- name: CorrectPurchaseCheck :one
-- A correction of the garment's attributes (the item's rules): the values
-- given, the log, marked corrected.
UPDATE "PurchaseCheck"
   SET "category" = sqlc.arg(category), "subcategory" = sqlc.narg(subcategory), "colors" = sqlc.arg(colors),
       "pattern" = sqlc.narg(pattern), "correctionLog" = sqlc.arg(correction_log), "wasCorrected" = true,
       "updatedAt" = atlas_now()
 WHERE "id" = sqlc.arg(id)
RETURNING *;

-- name: MarkPurchaseCheckBought :exec
UPDATE "PurchaseCheck"
   SET "boughtAt" = atlas_now(), "addedItemId" = sqlc.arg(item_id), "updatedAt" = atlas_now()
 WHERE "id" = sqlc.arg(id);

-- name: DeletePurchaseCheck :exec
DELETE FROM "PurchaseCheck" WHERE "id" = $1;

-- name: DeleteExpiredPurchaseChecks :many
-- The checks made before the given time, at most row_limit of them, oldest
-- first ("PurchaseCheck_createdAt_idx"); a check another transaction holds
-- is left for the next run. A check still analysing is left to its job (or
-- to the end of abandoned analyses).
DELETE FROM "PurchaseCheck"
 WHERE "id" IN (SELECT c."id" FROM "PurchaseCheck" c
                 WHERE c."createdAt" < sqlc.arg(before) AND c."state" <> 'analysing'
                 ORDER BY c."createdAt"
                 LIMIT sqlc.arg(row_limit)
                   FOR UPDATE SKIP LOCKED)
RETURNING "id", "userId", "storageKey", "displayKey", "thumbnailKey", "boughtAt";

-- name: AbandonedPurchaseChecks :many
-- Checks still analysing that were sent (or retried) before the given time
-- and have no analysis job left that can still run, at most row_limit,
-- oldest first.
SELECT c.* FROM "PurchaseCheck" c
 WHERE c."state" = 'analysing' AND c."updatedAt" < sqlc.arg(before)
   AND NOT EXISTS (
     SELECT 1 FROM river.river_job j
      WHERE j.kind = 'purchase_check_analyse' AND j.args->>'checkId' = c."id"
        AND j.state IN ('available', 'pending', 'retryable', 'running', 'scheduled'))
 ORDER BY c."updatedAt"
 LIMIT sqlc.arg(row_limit);

-- name: PurchaseCheckStillAbandoned :one
-- Whether the check, locked by the caller, is still analysing since before
-- the given time with no analysis job that can still run.
SELECT EXISTS (
  SELECT 1 FROM "PurchaseCheck" c
   WHERE c."id" = sqlc.arg(id) AND c."state" = 'analysing' AND c."updatedAt" < sqlc.arg(before)
     AND NOT EXISTS (
       SELECT 1 FROM river.river_job j
        WHERE j.kind = 'purchase_check_analyse' AND j.args->>'checkId' = c."id"
          AND j.state IN ('available', 'pending', 'retryable', 'running', 'scheduled')))::boolean;

-- name: InsertBoughtWardrobeItem :one
-- The item "Sotib oldim" makes of a ready check: its attributes as analysed
-- and corrected, its corrections as the item's log, who analysed it and
-- when.
INSERT INTO "WardrobeItem" ("id", "userId", "category", "subcategory", "colors", "pattern", "material", "sleeveLength", "fit", "style",
                            "season", "gender", "formality", "confidences", "wasCorrected", "correctionLog",
                            "analysisProvider", "analysisModel", "analysisVersion", "analyzedAt", "analysisRawConfidences",
                            "createdAt", "updatedAt")
SELECT sqlc.arg(item_id), c."userId", c."category", c."subcategory", c."colors", c."pattern", c."material", c."sleeveLength",
       c."fit", c."style", c."season", c."gender", c."formality", c."confidences", c."wasCorrected", c."correctionLog",
       c."analysisProvider", c."analysisModel", c."analysisVersion", c."analyzedAt", c."analysisRawConfidences",
       atlas_now(), atlas_now()
  FROM "PurchaseCheck" c
 WHERE c."id" = sqlc.arg(check_id) AND c."state" = 'ready'
RETURNING *;
