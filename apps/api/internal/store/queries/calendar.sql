-- The outfit calendar (docs/plan/G3.md).

-- name: CalendarDaysOfUser :many
-- The user's days from first to last that have an outfit, oldest first.
SELECT "day", "outfitId", "worn" FROM "OutfitDay"
 WHERE "userId" = sqlc.arg(user_id) AND "day" >= sqlc.arg(first) AND "day" <= sqlc.arg(last)
 ORDER BY "day";

-- name: OutfitsOfUserByID :many
-- The user's outfits of those named, in no particular order.
SELECT * FROM "Outfit" WHERE "userId" = sqlc.arg(user_id) AND "id" = ANY(sqlc.arg(ids)::text[]);

-- name: LockCalendarDayOutfit :one
-- The outfit on the user's day, locked until the transaction ends.
SELECT "outfitId" FROM "OutfitDay"
 WHERE "userId" = sqlc.arg(user_id) AND "day" = sqlc.arg(day)
   FOR UPDATE;

-- name: SetCalendarDay :exec
-- Puts the outfit on the user's day, replacing the day's outfit.
INSERT INTO "OutfitDay" ("userId", "day", "outfitId", "worn")
VALUES (sqlc.arg(user_id), sqlc.arg(day), sqlc.arg(outfit_id), sqlc.arg(worn))
ON CONFLICT ("userId", "day") DO UPDATE
   SET "outfitId" = EXCLUDED."outfitId", "worn" = EXCLUDED."worn", "updatedAt" = atlas_now();

-- name: DeleteCalendarDay :exec
DELETE FROM "OutfitDay" WHERE "userId" = sqlc.arg(user_id) AND "day" = sqlc.arg(day);
