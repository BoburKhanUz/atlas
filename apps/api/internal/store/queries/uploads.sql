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
