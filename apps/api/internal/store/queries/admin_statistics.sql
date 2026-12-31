-- The admin panel's wardrobe and outfit statistics (B8.5, docs/plan/B8.md:
-- Garderob statistikasi, Obrazlar statistikasi): counts computed on
-- request. Times are instants; the old tables hold the UTC wall clock
-- ("timestamp without time zone"), so the bounds are turned into it for
-- them. Counts only: no user, no picture, no text. The store reviewers' demo
-- accounts ("DemoAccount") are left out.

-- name: AdminWardrobeCounts :one
-- All items and their owners now, and the items added in [from, to) and in
-- the period before, [prev_from, prev_to).
WITH b AS (
  SELECT sqlc.arg(from_at)::timestamptz AT TIME ZONE 'UTC' AS f, sqlc.arg(to_at)::timestamptz AT TIME ZONE 'UTC' AS t,
         sqlc.arg(prev_from_at)::timestamptz AT TIME ZONE 'UTC' AS pf, sqlc.arg(prev_to_at)::timestamptz AT TIME ZONE 'UTC' AS pt
)
SELECT (SELECT count(*) FROM "WardrobeItem" w WHERE w."userId" NOT IN (SELECT "userId" FROM "DemoAccount"))::int AS items_total,
       (SELECT count(DISTINCT w."userId") FROM "WardrobeItem" w WHERE w."userId" NOT IN (SELECT "userId" FROM "DemoAccount"))::int AS owners,
       (SELECT count(*) FROM "WardrobeItem" w, b WHERE w."createdAt" >= b.f AND w."createdAt" < b.t AND w."userId" NOT IN (SELECT "userId" FROM "DemoAccount"))::int AS added,
       (SELECT count(*) FROM "WardrobeItem" w, b WHERE w."createdAt" >= b.pf AND w."createdAt" < b.pt AND w."userId" NOT IN (SELECT "userId" FROM "DemoAccount"))::int AS added_previous;

-- name: AdminWardrobeCategories :many
-- All items now per category.
SELECT w."category", count(*)::int AS items FROM "WardrobeItem" w
 WHERE w."userId" NOT IN (SELECT "userId" FROM "DemoAccount") GROUP BY 1;

-- name: AdminWardrobeMainColors :many
-- All items now per main colour: the first of the item's colours (JSON
-- text), the one the outfit engine treats as dominant; empty for an item
-- without a colour. Text that is not a JSON array is read as no colour,
-- as the outfit engine reads it, so one bad row cannot fail the page.
SELECT COALESCE(CASE WHEN w."colors" IS JSON ARRAY THEN w."colors"::jsonb ->> 0 END, '')::text AS color, count(*)::int AS items FROM "WardrobeItem" w
 WHERE w."userId" NOT IN (SELECT "userId" FROM "DemoAccount") GROUP BY 1;

-- name: AdminWardrobeCorrections :many
-- Per category, the items added in [from, to) that were analysed and those
-- of them the user corrected since (the dashboard's corrections).
SELECT w."category",
       (count(*) FILTER (WHERE w."analyzedAt" IS NOT NULL))::int AS analysed,
       (count(*) FILTER (WHERE w."analyzedAt" IS NOT NULL AND w."wasCorrected"))::int AS corrected
  FROM "WardrobeItem" w
 WHERE w."createdAt" >= sqlc.arg(from_at)::timestamptz AT TIME ZONE 'UTC' AND w."createdAt" < sqlc.arg(to_at)::timestamptz AT TIME ZONE 'UTC'
   AND w."userId" NOT IN (SELECT "userId" FROM "DemoAccount")
 GROUP BY 1;

-- name: AdminWardrobeAdded :many
-- Items added in [from, to) per bucket: bucket n starts n buckets after
-- from (buckets of bucket_seconds; Tashkent has no daylight saving).
SELECT floor(extract(epoch FROM (w."createdAt" AT TIME ZONE 'UTC' - sqlc.arg(from_at)::timestamptz)) / sqlc.arg(bucket_seconds)::int)::int AS bucket,
       count(*)::int AS items
  FROM "WardrobeItem" w
 WHERE w."createdAt" >= sqlc.arg(from_at)::timestamptz AT TIME ZONE 'UTC' AND w."createdAt" < sqlc.arg(to_at)::timestamptz AT TIME ZONE 'UTC'
   AND w."userId" NOT IN (SELECT "userId" FROM "DemoAccount")
 GROUP BY 1;

-- name: AdminOutfitCounts :one
-- The candidates the generations of [from, to) and of the period before
-- answered with; the outfits last saved in each period and saved now; and
-- the outfits that got each kind of feedback in [from, to), each outfit
-- once per kind. The candidates and the saved outfits are counted as the
-- dashboard's AdminDashboardCounts counts them (candidates_shown,
-- saved_outfits): change both or neither.
WITH b AS (
  SELECT sqlc.arg(from_at)::timestamptz AT TIME ZONE 'UTC' AS f, sqlc.arg(to_at)::timestamptz AT TIME ZONE 'UTC' AS t
)
SELECT (SELECT COALESCE(sum(g."outfits"), 0) FROM "OutfitGeneration" g
         WHERE g."at" >= sqlc.arg(from_at)::timestamptz AND g."at" < sqlc.arg(to_at)::timestamptz AND g."userId" NOT IN (SELECT "userId" FROM "DemoAccount"))::int AS candidates,
       (SELECT COALESCE(sum(g."outfits"), 0) FROM "OutfitGeneration" g
         WHERE g."at" >= sqlc.arg(prev_from_at)::timestamptz AND g."at" < sqlc.arg(prev_to_at)::timestamptz AND g."userId" NOT IN (SELECT "userId" FROM "DemoAccount"))::int AS candidates_previous,
       (SELECT count(*) FROM "Outfit" o
         WHERE o."savedAt" >= sqlc.arg(from_at)::timestamptz AND o."savedAt" < sqlc.arg(to_at)::timestamptz AND o."userId" NOT IN (SELECT "userId" FROM "DemoAccount"))::int AS saved,
       (SELECT count(*) FROM "Outfit" o
         WHERE o."savedAt" >= sqlc.arg(prev_from_at)::timestamptz AND o."savedAt" < sqlc.arg(prev_to_at)::timestamptz AND o."userId" NOT IN (SELECT "userId" FROM "DemoAccount"))::int AS saved_previous,
       f.liked, f.disliked, f.saved_feedback, f.rejected
  FROM (SELECT (count(DISTINCT x."outfitId") FILTER (WHERE x."feedback" = 'liked'))::int AS liked,
               (count(DISTINCT x."outfitId") FILTER (WHERE x."feedback" = 'disliked'))::int AS disliked,
               (count(DISTINCT x."outfitId") FILTER (WHERE x."feedback" = 'saved'))::int AS saved_feedback,
               (count(DISTINCT x."outfitId") FILTER (WHERE x."feedback" = 'rejected'))::int AS rejected
          FROM "OutfitFeedback" x, b WHERE x."createdAt" >= b.f AND x."createdAt" < b.t AND x."userId" NOT IN (SELECT "userId" FROM "DemoAccount")) f;

-- name: AdminOutfitOccasions :many
-- The candidates of the generations of [from, to) per occasion asked for
-- (NULL: none).
SELECT g."occasion", COALESCE(sum(g."outfits"), 0)::int AS candidates
  FROM "OutfitGeneration" g
 WHERE g."at" >= sqlc.arg(from_at)::timestamptz AND g."at" < sqlc.arg(to_at)::timestamptz
   AND g."userId" NOT IN (SELECT "userId" FROM "DemoAccount")
 GROUP BY 1;

-- name: AdminOutfitCandidates :many
-- The candidates of the generations of [from, to) per bucket (as above).
SELECT floor(extract(epoch FROM (g."at" - sqlc.arg(from_at)::timestamptz)) / sqlc.arg(bucket_seconds)::int)::int AS bucket,
       COALESCE(sum(g."outfits"), 0)::int AS candidates
  FROM "OutfitGeneration" g
 WHERE g."at" >= sqlc.arg(from_at)::timestamptz AND g."at" < sqlc.arg(to_at)::timestamptz
   AND g."userId" NOT IN (SELECT "userId" FROM "DemoAccount")
 GROUP BY 1;

-- name: AdminOutfitSaved :many
-- The outfits last saved in [from, to) and saved now, per bucket.
SELECT floor(extract(epoch FROM (o."savedAt" - sqlc.arg(from_at)::timestamptz)) / sqlc.arg(bucket_seconds)::int)::int AS bucket,
       count(*)::int AS outfits
  FROM "Outfit" o
 WHERE o."savedAt" >= sqlc.arg(from_at)::timestamptz AND o."savedAt" < sqlc.arg(to_at)::timestamptz
   AND o."userId" NOT IN (SELECT "userId" FROM "DemoAccount")
 GROUP BY 1;
