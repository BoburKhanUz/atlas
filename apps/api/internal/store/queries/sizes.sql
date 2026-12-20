-- The size passport (docs/plan/BA1.md): one row per user.

-- name: SizePassportOfUser :one
SELECT * FROM "SizePassport" WHERE "userId" = sqlc.arg(user_id);

-- name: UpsertSizePassport :one
-- Replaces the whole passport, or creates it. The primary key on "userId"
-- makes two saves at once land one after the other; the later one wins.
INSERT INTO "SizePassport" ("userId", body, "heightCm", "chestCm", "waistCm", "hipsCm", "insideLegCm", "footMm")
VALUES (sqlc.arg(user_id), sqlc.arg(body),
        sqlc.narg(height_cm), sqlc.narg(chest_cm), sqlc.narg(waist_cm), sqlc.narg(hips_cm), sqlc.narg(inside_leg_cm), sqlc.narg(foot_mm))
ON CONFLICT ("userId") DO UPDATE
   SET body = EXCLUDED.body, "heightCm" = EXCLUDED."heightCm", "chestCm" = EXCLUDED."chestCm",
       "waistCm" = EXCLUDED."waistCm", "hipsCm" = EXCLUDED."hipsCm", "insideLegCm" = EXCLUDED."insideLegCm",
       "footMm" = EXCLUDED."footMm", "updatedAt" = atlas_now()
RETURNING *;

-- name: DeleteSizePassport :exec
DELETE FROM "SizePassport" WHERE "userId" = sqlc.arg(user_id);
