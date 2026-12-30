-- The stylist's choice among a generation's outfits, asked by a job
-- (docs/plan/B12-2.md; migrations/00016_outfit_pick.sql). atlas_now() is the
-- UTC wall clock; "at" is timestamptz, so it is read as UTC.

-- name: InsertOutfitPick :exec
-- A generation that answered with outfits and asks the stylist for its
-- choice: the record (B8.5) with the choice pending, what the stylist is
-- asked and the day of the unit it holds.
INSERT INTO "OutfitGeneration" ("at", "userId", "occasion", "outfits", "pickId", "pickState", "pickAsk", "chargedDay")
VALUES (atlas_now() AT TIME ZONE 'UTC', sqlc.arg(user_id), sqlc.narg(occasion), sqlc.arg(outfits),
        sqlc.arg(pick_id), 'pending', sqlc.arg(pick_ask)::jsonb, sqlc.arg(charged_day));

-- name: CountPendingPicksOfUser :one
-- How many of the user's choices wait for the stylist (the caller holds the
-- user's lock).
SELECT count(*)::int FROM "OutfitGeneration"
 WHERE "userId" = sqlc.arg(user_id) AND "pickState" = 'pending';

-- name: PickToMake :one
-- A choice still pending, with whose it is and what the stylist is asked.
SELECT g."pickId", g."userId", g."pickAsk" FROM "OutfitGeneration" g
 WHERE g."pickId" = sqlc.arg(pick_id) AND g."pickState" = 'pending';

-- name: LockPickToMake :one
-- The choice, still pending, locked until the transaction ends.
SELECT g."chargedDay", g."refusedAnswer" FROM "OutfitGeneration" g
 WHERE g."pickId" = sqlc.arg(pick_id) AND g."pickState" = 'pending'
   FOR UPDATE;

-- name: MarkPickAnswerRefused :exec
-- An attempt got an answer the server refused and the job goes on: the unit
-- goes back within the day's bound, however the job ends.
UPDATE "OutfitGeneration" SET "refusedAnswer" = true
 WHERE "pickId" = sqlc.arg(pick_id) AND "pickState" = 'pending';

-- name: EndPick :exec
-- The choice's end: done with the chosen outfit (and its explanation, when
-- it may be shown), or none with its reason. What the stylist was asked is
-- removed, and the unit is no longer held.
UPDATE "OutfitGeneration"
   SET "pickState" = sqlc.arg(state)::text, "pickReason" = sqlc.narg(reason), "pickTempId" = sqlc.narg(temp_id),
       "pickExplanation" = sqlc.narg(explanation), "pickAsk" = NULL, "chargedDay" = NULL
 WHERE "pickId" = sqlc.arg(pick_id);

-- name: PickOfUser :one
-- A choice of the user's, from a generation of the last day.
SELECT g."pickState", g."pickTempId", g."pickExplanation" FROM "OutfitGeneration" g
 WHERE g."pickId" = sqlc.arg(pick_id) AND g."userId" = sqlc.arg(user_id)
   AND g."at" > (atlas_now() AT TIME ZONE 'UTC') - interval '1 day';

-- name: AbandonedPicks :many
-- Choices still pending after_seconds after their generation that have no
-- job left that can still run, at most row_limit, oldest first. A job still
-- marked running whose attempt began more than after_seconds ago (by the
-- database's own clock, River's) cannot run: its worker stopped during it.
SELECT g."pickId", g."userId" FROM "OutfitGeneration" g
 WHERE g."pickState" = 'pending'
   AND g."at" < (atlas_now() AT TIME ZONE 'UTC') - make_interval(secs => sqlc.arg(after_seconds)::double precision)
   AND NOT EXISTS (
     SELECT 1 FROM river.river_job j
      WHERE j.kind = 'outfit_pick' AND j.args->>'pickId' = g."pickId"
        AND j.state IN ('available', 'pending', 'retryable', 'running', 'scheduled')
        AND NOT (j.state = 'running' AND j.attempted_at < now() - make_interval(secs => sqlc.arg(after_seconds)::double precision)))
 ORDER BY g."at"
 LIMIT sqlc.arg(row_limit);

-- name: PickStillAbandoned :one
-- Whether the choice, locked by the caller, is still pending with no job
-- that can still run (as AbandonedPicks reads it).
SELECT EXISTS (
  SELECT 1 FROM "OutfitGeneration" g
   WHERE g."pickId" = sqlc.arg(pick_id) AND g."pickState" = 'pending'
     AND g."at" < (atlas_now() AT TIME ZONE 'UTC') - make_interval(secs => sqlc.arg(after_seconds)::double precision)
     AND NOT EXISTS (
       SELECT 1 FROM river.river_job j
        WHERE j.kind = 'outfit_pick' AND j.args->>'pickId' = g."pickId"
          AND j.state IN ('available', 'pending', 'retryable', 'running', 'scheduled')
          AND NOT (j.state = 'running' AND j.attempted_at < now() - make_interval(secs => sqlc.arg(after_seconds)::double precision))))::boolean;
