-- The admin panel's dashboard (B8.5, docs/plan/B8.md: Boshqaruv paneli):
-- counts computed on request, bounded by the period. Times are instants;
-- the old tables hold the UTC wall clock ("timestamp without time zone"),
-- so the bounds are turned into it for them. Counts only: no user, no text.
-- The store reviewers' demo accounts ("DemoAccount") are nobody's use of the
-- app: they and what they hold are left out, but not their AI calls, which
-- cost what any other does.

-- name: AdminDashboardCounts :one
-- The counts of [from, to) and of the period before, [prev_from, prev_to).
-- A user is active when a first time of a day of theirs is in the period
-- (a sign-in or a refresh records it; every period starts at a Tashkent
-- midnight, so that is exactly "used the app in the period"). An item is
-- analysed when its analysis ran; corrected when the user corrected it
-- since. A saved outfit counts in
-- the period it was last saved in. The outfit statistics'
-- AdminOutfitCounts counts the candidates and saved outfits the same way:
-- change both or neither. "users_total" is every account, so it
-- reads the whole table.
WITH b AS (
  SELECT sqlc.arg(from_at)::timestamptz AT TIME ZONE 'UTC' AS f, sqlc.arg(to_at)::timestamptz AT TIME ZONE 'UTC' AS t,
         sqlc.arg(prev_from_at)::timestamptz AT TIME ZONE 'UTC' AS pf, sqlc.arg(prev_to_at)::timestamptz AT TIME ZONE 'UTC' AS pt
)
SELECT (SELECT count(*) FROM "User" u WHERE u."id" NOT IN (SELECT "userId" FROM "DemoAccount"))::int AS users_total,
       (SELECT count(*) FROM "User" u, b WHERE u."createdAt" >= b.f AND u."createdAt" < b.t AND u."id" NOT IN (SELECT "userId" FROM "DemoAccount"))::int AS users_new,
       (SELECT count(*) FROM "User" u, b WHERE u."createdAt" >= b.pf AND u."createdAt" < b.pt AND u."id" NOT IN (SELECT "userId" FROM "DemoAccount"))::int AS users_new_previous,
       (SELECT count(DISTINCT d."userId") FROM "UserActiveDay" d
         WHERE d."firstAt" >= sqlc.arg(from_at)::timestamptz AND d."firstAt" < sqlc.arg(to_at)::timestamptz
           AND d."userId" NOT IN (SELECT "userId" FROM "DemoAccount"))::int AS users_active,
       (SELECT count(DISTINCT d."userId") FROM "UserActiveDay" d
         WHERE d."firstAt" >= sqlc.arg(prev_from_at)::timestamptz AND d."firstAt" < sqlc.arg(prev_to_at)::timestamptz
           AND d."userId" NOT IN (SELECT "userId" FROM "DemoAccount"))::int AS users_active_previous,
       i.added AS items_added, i.analysed AS items_analysed, i.corrected AS items_corrected,
       (SELECT COALESCE(sum(g."outfits"), 0) FROM "OutfitGeneration" g
         WHERE g."at" >= sqlc.arg(from_at)::timestamptz AND g."at" < sqlc.arg(to_at)::timestamptz
           AND g."userId" NOT IN (SELECT "userId" FROM "DemoAccount"))::int AS candidates_shown,
       (SELECT count(*) FROM "Outfit" o
         WHERE o."savedAt" >= sqlc.arg(from_at)::timestamptz AND o."savedAt" < sqlc.arg(to_at)::timestamptz
           AND o."userId" NOT IN (SELECT "userId" FROM "DemoAccount"))::int AS saved_outfits,
       (SELECT count(*) FROM "AiMessage" m JOIN "AiConversation" c ON c."id" = m."conversationId", b
         WHERE m."createdAt" >= b.f AND m."createdAt" < b.t AND m."role" = 'user' AND c."userId" NOT IN (SELECT "userId" FROM "DemoAccount"))::int AS stylist_messages
  FROM (SELECT count(*)::int AS added,
               (count(*) FILTER (WHERE w."analyzedAt" IS NOT NULL))::int AS analysed,
               (count(*) FILTER (WHERE w."analyzedAt" IS NOT NULL AND w."wasCorrected"))::int AS corrected
          FROM "WardrobeItem" w, b WHERE w."createdAt" >= b.f AND w."createdAt" < b.t
           AND w."userId" NOT IN (SELECT "userId" FROM "DemoAccount")) i;

-- name: AdminDashboardNewUsers :many
-- Accounts created in [from, to) per bucket: bucket n starts n buckets
-- after from (buckets of bucket_seconds; Tashkent has no daylight saving,
-- so its hours and days are of fixed length).
SELECT floor(extract(epoch FROM (u."createdAt" AT TIME ZONE 'UTC' - sqlc.arg(from_at)::timestamptz)) / sqlc.arg(bucket_seconds)::int)::int AS bucket,
       count(*)::int AS users
  FROM "User" u
 WHERE u."createdAt" >= sqlc.arg(from_at)::timestamptz AT TIME ZONE 'UTC' AND u."createdAt" < sqlc.arg(to_at)::timestamptz AT TIME ZONE 'UTC'
   AND u."id" NOT IN (SELECT "userId" FROM "DemoAccount")
 GROUP BY 1;

-- name: AdminDashboardAiCalls :many
-- AI calls in [from, to) per bucket (as above) and part.
SELECT floor(extract(epoch FROM (r."at" - sqlc.arg(from_at)::timestamptz)) / sqlc.arg(bucket_seconds)::int)::int AS bucket,
       r."feature", count(*)::int AS calls
  FROM "AiCall" r
 WHERE r."at" >= sqlc.arg(from_at)::timestamptz AND r."at" < sqlc.arg(to_at)::timestamptz
 GROUP BY 1, 2;
