-- Uploads (internal/wardrobe, docs/plan/B12.md): an accepted upload until
-- its analysis is done. "chargedDay" is set only while it is analysing: the
-- day of the AI quota unit that is given back if the analysis does not use
-- it. Every end of an analysis clears it, in the transaction that gives the
-- unit back, so a unit is given back at most once.

-- name: InsertWardrobeUpload :exec
INSERT INTO "WardrobeUpload" ("id", "userId", "state", "storageKey", "displayKey", "thumbnailKey", "width", "height",
                              "mimeType", "bytes", "sha256", "sample", "hintName", "chargedDay")
VALUES (sqlc.arg(id), sqlc.arg(user_id), 'analysing', sqlc.arg(storage_key), sqlc.arg(display_key), sqlc.arg(thumbnail_key),
        sqlc.arg(width), sqlc.arg(height), sqlc.arg(mime_type), sqlc.arg(bytes), sqlc.arg(sha256), sqlc.arg(sample),
        sqlc.arg(hint_name), sqlc.narg(charged_day));

-- name: WardrobeUploadToAnalyse :one
-- The upload an analysis job is for, while it is still analysing.
SELECT * FROM "WardrobeUpload" WHERE "id" = $1 AND "state" = 'analysing';

-- name: LockWardrobeUploadToAnalyse :one
-- The same, locked until the transaction ends: the analysis's end and the
-- upload's removal go one at a time.
SELECT * FROM "WardrobeUpload" WHERE "id" = $1 AND "state" = 'analysing' FOR UPDATE;

-- name: DeleteWardrobeUpload :exec
DELETE FROM "WardrobeUpload" WHERE "id" = $1;

-- name: EndWardrobeUpload :exec
-- An analysis that ended without an item: rejected (no single garment) or
-- failed (the AI, after its retries). The unit's day is cleared.
UPDATE "WardrobeUpload"
   SET "state" = sqlc.arg(state), "reason" = sqlc.arg(reason), "chargedDay" = NULL, "updatedAt" = atlas_now()
 WHERE "id" = sqlc.arg(id);

-- name: WardrobeUploadOfUser :one
-- An upload of the user's, in any state.
SELECT * FROM "WardrobeUpload" WHERE "id" = sqlc.arg(id) AND "userId" = sqlc.arg(user_id);

-- name: LockWardrobeUploadOfUser :one
-- The same, locked until the transaction ends.
SELECT * FROM "WardrobeUpload" WHERE "id" = sqlc.arg(id) AND "userId" = sqlc.arg(user_id) FOR UPDATE;

-- name: ListWardrobeUploadsOfUser :many
-- The user's uploads, newest first ("WardrobeUpload_userId_createdAt_id_idx").
SELECT * FROM "WardrobeUpload"
 WHERE "userId" = sqlc.arg(user_id)
 ORDER BY "createdAt" DESC, "id" DESC
 LIMIT sqlc.arg(row_limit);

-- name: RestartWardrobeUpload :exec
-- A failed upload analysing again, holding the unit taken for it (none for
-- the mock).
UPDATE "WardrobeUpload"
   SET "state" = 'analysing', "reason" = NULL, "chargedDay" = sqlc.narg(charged_day), "updatedAt" = atlas_now()
 WHERE "id" = sqlc.arg(id);

-- name: AbandonedWardrobeUploads :many
-- Uploads still analysing that were sent (or retried) before the given
-- time and have no analysis job left that can still run, at most row_limit,
-- oldest first. The table holds only uploads that are not items yet, so this
-- reads few rows.
SELECT u.* FROM "WardrobeUpload" u
 WHERE u."state" = 'analysing' AND u."updatedAt" < sqlc.arg(before)
   AND NOT EXISTS (
     SELECT 1 FROM river.river_job j
      WHERE j.kind = 'wardrobe_analyse_upload' AND j.args->>'uploadId' = u."id"
        AND j.state IN ('available', 'pending', 'retryable', 'running', 'scheduled'))
 ORDER BY u."updatedAt"
 LIMIT sqlc.arg(row_limit);

-- name: WardrobeUploadStillAbandoned :one
-- Whether the upload, locked by the caller, is still analysing since before
-- the given time with no analysis job that can still run.
SELECT EXISTS (
  SELECT 1 FROM "WardrobeUpload" u
   WHERE u."id" = sqlc.arg(id) AND u."state" = 'analysing' AND u."updatedAt" < sqlc.arg(before)
     AND NOT EXISTS (
       SELECT 1 FROM river.river_job j
        WHERE j.kind = 'wardrobe_analyse_upload' AND j.args->>'uploadId' = u."id"
          AND j.state IN ('available', 'pending', 'retryable', 'running', 'scheduled')))::boolean;

-- name: CountAnalysingWardrobeUploadsOfUser :one
-- How many of the user's uploads are analysing now.
SELECT count(*) FROM "WardrobeUpload" WHERE "userId" = $1 AND "state" = 'analysing';

-- name: DeleteRejectedWardrobeUploads :many
-- The rejected uploads last changed before the given time, at most
-- row_limit of them, oldest first ("WardrobeUpload_rejected_updatedAt_idx");
-- an upload another transaction holds is left for the next run.
DELETE FROM "WardrobeUpload"
 WHERE "id" IN (SELECT up."id" FROM "WardrobeUpload" up
                 WHERE up."state" = 'rejected' AND up."updatedAt" < sqlc.arg(before)
                 ORDER BY up."updatedAt"
                 LIMIT sqlc.arg(row_limit)
                   FOR UPDATE SKIP LOCKED)
RETURNING "id", "userId", "storageKey", "displayKey", "thumbnailKey";
