-- The size passport (docs/plan/BA1.md).

-- name: SizePeopleOfUser :many
-- The user's people: self first, then oldest first. The service never stores
-- more than sizepassport.MaxPeople; the limit is a bound, not a page.
SELECT * FROM "SizePerson" WHERE "userId" = sqlc.arg(user_id)
 ORDER BY (relation = 'self') DESC, "createdAt", id
 LIMIT sqlc.arg(max_people);

-- name: SizePersonOfUser :one
SELECT * FROM "SizePerson" WHERE id = sqlc.arg(id) AND "userId" = sqlc.arg(user_id);

-- name: SizePassportState :one
-- How many people the user has and whether one is self. Read after the
-- user's row is locked (LockUser), in a statement of its own, so that under
-- READ COMMITTED it sees the people an add that held the lock committed.
SELECT count(*)::int AS people, COALESCE(bool_or(relation = 'self'), false)::bool AS has_self
  FROM "SizePerson" WHERE "userId" = sqlc.arg(user_id);

-- name: InsertSizePerson :one
INSERT INTO "SizePerson" (id, "userId", name, relation, body, "heightCm", "chestCm", "waistCm", "hipsCm", "insideLegCm", "footMm")
VALUES (sqlc.arg(id), sqlc.arg(user_id), sqlc.arg(name), sqlc.arg(relation), sqlc.arg(body),
        sqlc.narg(height_cm), sqlc.narg(chest_cm), sqlc.narg(waist_cm), sqlc.narg(hips_cm), sqlc.narg(inside_leg_cm), sqlc.narg(foot_mm))
RETURNING *;

-- name: UpdateSizePerson :one
-- Writes the person as the service merged it with the change.
UPDATE "SizePerson"
   SET name = sqlc.arg(name), relation = sqlc.arg(relation), body = sqlc.arg(body),
       "heightCm" = sqlc.narg(height_cm), "chestCm" = sqlc.narg(chest_cm), "waistCm" = sqlc.narg(waist_cm),
       "hipsCm" = sqlc.narg(hips_cm), "insideLegCm" = sqlc.narg(inside_leg_cm), "footMm" = sqlc.narg(foot_mm),
       "updatedAt" = atlas_now()
 WHERE id = sqlc.arg(id) AND "userId" = sqlc.arg(user_id)
RETURNING *;

-- name: LockSizePerson :one
SELECT * FROM "SizePerson" WHERE id = sqlc.arg(id) AND "userId" = sqlc.arg(user_id) FOR UPDATE;

-- name: DeleteSizePerson :execrows
DELETE FROM "SizePerson" WHERE id = sqlc.arg(id) AND "userId" = sqlc.arg(user_id);
