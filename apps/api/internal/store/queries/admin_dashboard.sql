-- The admin panel's dashboard (B8.5, docs/plan/B8.md: Boshqaruv paneli):
-- counts computed on request, bounded by the period. Times are instants;
-- the old tables hold the UTC wall clock ("timestamp without time zone"),
-- so the bounds are turned into it for them. Counts only: no user, no text.

-- name: AdminDashboardCounts :one
-- The counts of [from, to) and of the period before, [prev_from, prev_to).
-- A user is active when a session of theirs started in the period (a
-- sign-in or a refresh writes one). An item is analysed when its analysis
-- ran; corrected when the user corrected it since. An outfit has no time
-- of saving: the saved outfits are those stored in the period that are
-- saved now. "users_total" is every account, so it reads the whole table.
WITH b AS (
  SELECT sqlc.arg(from_at)::timestamptz AT TIME ZONE 'UTC' AS f, sqlc.arg(to_at)::timestamptz AT TIME ZONE 'UTC' AS t,
         sqlc.arg(prev_from_at)::timestamptz AT TIME ZONE 'UTC' AS pf, sqlc.arg(prev_to_at)::timestamptz AT TIME ZONE 'UTC' AS pt
)
SELECT (SELECT count(*) FROM "User")::int AS users_total,
       (SELECT count(*) FROM "User" u, b WHERE u."createdAt" >= b.f AND u."createdAt" < b.t)::int AS users_new,
       (SELECT count(*) FROM "User" u, b WHERE u."createdAt" >= b.pf AND u."createdAt" < b.pt)::int AS users_new_previous,
       (SELECT count(DISTINCT s."userId") FROM "Session" s, b WHERE s."createdAt" >= b.f AND s."createdAt" < b.t)::int AS users_active,
       (SELECT count(DISTINCT s."userId") FROM "Session" s, b WHERE s."createdAt" >= b.pf AND s."createdAt" < b.pt)::int AS users_active_previous,
       i.added AS items_added, i.analysed AS items_analysed, i.corrected AS items_corrected,
       (SELECT COALESCE(sum(g."outfits"), 0) FROM "OutfitGeneration" g
         WHERE g."at" >= sqlc.arg(from_at)::timestamptz AND g."at" < sqlc.arg(to_at)::timestamptz)::int AS candidates_shown,
       (SELECT count(*) FROM "Outfit" o, b WHERE o."createdAt" >= b.f AND o."createdAt" < b.t AND o."isSaved")::int AS saved_outfits,
       (SELECT count(*) FROM "AiMessage" m, b WHERE m."createdAt" >= b.f AND m."createdAt" < b.t AND m."role" = 'user')::int AS stylist_messages
  FROM (SELECT count(*)::int AS added,
               (count(*) FILTER (WHERE w."analyzedAt" IS NOT NULL))::int AS analysed,
               (count(*) FILTER (WHERE w."analyzedAt" IS NOT NULL AND w."wasCorrected"))::int AS corrected
          FROM "WardrobeItem" w, b WHERE w."createdAt" >= b.f AND w."createdAt" < b.t) i;

-- name: AdminDashboardNewUsers :many
-- Accounts created in [from, to) per bucket: bucket n starts n buckets
-- after from (buckets of bucket_seconds; Tashkent has no daylight saving,
-- so its hours and days are of fixed length).
SELECT floor(extract(epoch FROM (u."createdAt" AT TIME ZONE 'UTC' - sqlc.arg(from_at)::timestamptz)) / sqlc.arg(bucket_seconds)::int)::int AS bucket,
       count(*)::int AS users
  FROM "User" u
 WHERE u."createdAt" >= sqlc.arg(from_at)::timestamptz AT TIME ZONE 'UTC' AND u."createdAt" < sqlc.arg(to_at)::timestamptz AT TIME ZONE 'UTC'
 GROUP BY 1;

-- name: AdminDashboardAiCalls :many
-- AI calls in [from, to) per bucket (as above) and part.
SELECT floor(extract(epoch FROM (r."at" - sqlc.arg(from_at)::timestamptz)) / sqlc.arg(bucket_seconds)::int)::int AS bucket,
       r."feature", count(*)::int AS calls
  FROM "AiCall" r
 WHERE r."at" >= sqlc.arg(from_at)::timestamptz AND r."at" < sqlc.arg(to_at)::timestamptz
 GROUP BY 1, 2;
