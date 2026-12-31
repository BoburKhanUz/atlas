-- The admin panel's user analytics (P1.1, docs/plan/P1-admin-insights.md):
-- counts computed on request over Tashkent days, no user, no text. A user is
-- active on a day when they signed in or refreshed a session that day
-- (UserActiveDay, kept 62 days). "User"."createdAt" is the UTC wall clock:
-- + 5 hours is its Tashkent day (Tashkent has no daylight saving). The store
-- reviewers' demo accounts ("DemoAccount") are left out.

-- name: AdminAnalyticsActive :one
-- Users active today, in the 7 and the 30 days ending today, and the active
-- days of the 30 (one per user and day: their sum of daily active users).
SELECT (count(DISTINCT d."userId") FILTER (WHERE d.day = sqlc.arg(today)::date))::int AS today,
       (count(DISTINCT d."userId") FILTER (WHERE d.day >= sqlc.arg(today)::date - 6))::int AS week,
       count(DISTINCT d."userId")::int AS month,
       count(*)::int AS active_days
  FROM "UserActiveDay" d
 WHERE d.day >= sqlc.arg(today)::date - 29 AND d.day <= sqlc.arg(today)::date
   AND d."userId" NOT IN (SELECT "userId" FROM "DemoAccount");

-- name: AdminAnalyticsActiveDays :many
-- The users active on each day of [from_day, today].
SELECT d.day, count(*)::int AS users
  FROM "UserActiveDay" d
 WHERE d.day >= sqlc.arg(from_day)::date AND d.day <= sqlc.arg(today)::date
   AND d."userId" NOT IN (SELECT "userId" FROM "DemoAccount")
 GROUP BY 1;

-- name: AdminAnalyticsNewUsers :many
-- The accounts created on each Tashkent day of [from_day, today].
SELECT (u."createdAt" + interval '5 hours')::date AS day, count(*)::int AS users
  FROM "User" u
 WHERE u."createdAt" >= sqlc.arg(from_day)::date - interval '5 hours'
   AND u."createdAt" < sqlc.arg(today)::date + 1 - interval '5 hours'
   AND u."id" NOT IN (SELECT "userId" FROM "DemoAccount")
 GROUP BY 1;

-- name: AdminAnalyticsRetention :many
-- The accounts created on the Tashkent days of [first_day, last_day] in
-- weekly cohorts (cohort n starts 7n days after first_day), and how many of
-- each were active exactly 1, 7 and 30 days after their sign-up day.
WITH u AS (
  SELECT u.id, (u."createdAt" + interval '5 hours')::date AS d
    FROM "User" u
   WHERE u."createdAt" >= sqlc.arg(first_day)::date - interval '5 hours'
     AND u."createdAt" < sqlc.arg(last_day)::date + 1 - interval '5 hours'
     AND u."id" NOT IN (SELECT "userId" FROM "DemoAccount")
)
SELECT ((u.d - sqlc.arg(first_day)::date) / 7)::int AS cohort, count(*)::int AS size,
       (count(*) FILTER (WHERE EXISTS (SELECT 1 FROM "UserActiveDay" a WHERE a."userId" = u.id AND a.day = u.d + 1)))::int AS day1,
       (count(*) FILTER (WHERE EXISTS (SELECT 1 FROM "UserActiveDay" a WHERE a."userId" = u.id AND a.day = u.d + 7)))::int AS day7,
       (count(*) FILTER (WHERE EXISTS (SELECT 1 FROM "UserActiveDay" a WHERE a."userId" = u.id AND a.day = u.d + 30)))::int AS day30
  FROM u
 GROUP BY 1;

-- name: AdminAnalyticsClients :one
-- The users who signed in or refreshed through the website and through the
-- mobile app since from_at: a session created then, by its family's client.
-- Sessions are deleted 30 days after they are replaced, so the table stays
-- small and is read whole.
SELECT (count(DISTINCT s."userId") FILTER (WHERE f."clientType" = 'web'))::int AS web,
       (count(DISTINCT s."userId") FILTER (WHERE f."clientType" = 'mobile'))::int AS mobile
  FROM "Session" s
  JOIN "SessionFamily" f ON f.id = s."familyId"
 WHERE s."createdAt" >= sqlc.arg(from_at)::timestamptz AT TIME ZONE 'UTC'
   AND s."userId" NOT IN (SELECT "userId" FROM "DemoAccount");

-- name: AdminAnalyticsFunnel :one
-- The accounts created on the Tashkent days since from_day, and how many of
-- them have a profile, a wardrobe item, an outfit generation, a saved outfit
-- and a message to the stylist (each counted by itself).
WITH u AS (
  SELECT u.id FROM "User" u WHERE u."createdAt" >= sqlc.arg(from_day)::date - interval '5 hours'
     AND u."id" NOT IN (SELECT "userId" FROM "DemoAccount")
)
SELECT count(*)::int AS registered,
       (count(*) FILTER (WHERE EXISTS (SELECT 1 FROM "UserProfile" p WHERE p."userId" = u.id)))::int AS profile,
       (count(*) FILTER (WHERE EXISTS (SELECT 1 FROM "WardrobeItem" w WHERE w."userId" = u.id)))::int AS wardrobe,
       (count(*) FILTER (WHERE EXISTS (SELECT 1 FROM "OutfitGeneration" g WHERE g."userId" = u.id)))::int AS outfit,
       (count(*) FILTER (WHERE EXISTS (SELECT 1 FROM "Outfit" o WHERE o."userId" = u.id AND o."savedAt" IS NOT NULL)))::int AS saved,
       (count(*) FILTER (WHERE EXISTS (SELECT 1 FROM "AiConversation" c JOIN "AiMessage" m ON m."conversationId" = c.id
                                       WHERE c."userId" = u.id AND m.role = 'user')))::int AS stylist
  FROM u;

-- name: AdminAnalyticsPurchaseChecks :many
-- The buying advisor's checks made on each Tashkent day of [from_day,
-- today] ("PurchaseCheck_createdAt_idx"), those analysed, and those added
-- to the wardrobe since. Checks are kept 7 days, so the caller asks for 7
-- days at most.
SELECT (c."createdAt" + interval '5 hours')::date AS day, count(*)::int AS checks,
       (count(*) FILTER (WHERE c.state = 'ready'))::int AS ready,
       (count(*) FILTER (WHERE c."boughtAt" IS NOT NULL))::int AS added
  FROM "PurchaseCheck" c
 WHERE c."createdAt" >= sqlc.arg(from_day)::date - interval '5 hours'
   AND c."createdAt" < sqlc.arg(today)::date + 1 - interval '5 hours'
   AND c."userId" NOT IN (SELECT "userId" FROM "DemoAccount")
 GROUP BY 1;
