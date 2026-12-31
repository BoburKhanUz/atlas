-- The admin panel's view of users (B8.3, docs/plan/B8.md stories 9 and 10):
-- counts and dates only, never pictures, clothes, messages, the colour
-- profile's result or birth date.

-- name: ListAdminUsers :many
-- A page of users, newest first. "search" is part of the e-mail in lower
-- case or of the phone number (strpos: the admin's text is not a LIKE
-- pattern; an account without an e-mail or a number does not match on it); "joined_days" is
-- the sign-up period in Tashkent calendar days, today included (0: any
-- time), on the database clock that stamped "createdAt". The page is taken
-- first, so the last session is looked up for its rows only; that session
-- (the latest started or refreshed) gives the last activity.
SELECT p."id", p."email", p."phone", p."name", p."createdAt", p.blocked, p.items, p.saved_outfits,
       EXISTS (SELECT 1 FROM "DemoAccount" d WHERE d."userId" = p."id")::boolean AS demo,
       ls."lastUsedAt" AS last_used_at, ls."createdAt" AS last_session_at
  FROM (SELECT u."id", u."email", u."phone", u."name", u."createdAt", (u."blockedAt" IS NOT NULL)::boolean AS blocked,
               (SELECT count(*) FROM "WardrobeItem" w WHERE w."userId" = u."id")::int AS items,
               (SELECT count(*) FROM "Outfit" o WHERE o."userId" = u."id" AND o."isSaved")::int AS saved_outfits
          FROM "User" u
         WHERE (sqlc.narg(search)::text IS NULL OR strpos(lower(u."email"), sqlc.narg(search)::text) > 0
                OR strpos(u."phone", sqlc.narg(phone_search)::text) > 0)
           AND (sqlc.narg(blocked)::boolean IS NULL OR (u."blockedAt" IS NOT NULL) = sqlc.narg(blocked)::boolean)
           AND (sqlc.arg(joined_days)::int = 0
                OR u."createdAt" >= ((atlas_now() + interval '5 hours')::date - (sqlc.arg(joined_days)::int - 1)) - interval '5 hours')
         ORDER BY u."createdAt" DESC, u."id" DESC
         LIMIT sqlc.arg(page_size)::int OFFSET sqlc.arg(page_offset)::int) p
  LEFT JOIN "Session" ls ON ls."id" = (
        SELECT s."id" FROM "Session" s
         WHERE s."userId" = p."id"
         ORDER BY COALESCE(s."lastUsedAt", s."createdAt") DESC, s."id" DESC
         LIMIT 1)
 ORDER BY p."createdAt" DESC, p."id" DESC;

-- name: CountAdminUsers :one
-- How many users the same filters match.
SELECT count(*)::int AS total
  FROM "User" u
 WHERE (sqlc.narg(search)::text IS NULL OR strpos(lower(u."email"), sqlc.narg(search)::text) > 0
                OR strpos(u."phone", sqlc.narg(phone_search)::text) > 0)
   AND (sqlc.narg(blocked)::boolean IS NULL OR (u."blockedAt" IS NOT NULL) = sqlc.narg(blocked)::boolean)
   AND (sqlc.arg(joined_days)::int = 0
        OR u."createdAt" >= ((atlas_now() + interval '5 hours')::date - (sqlc.arg(joined_days)::int - 1)) - interval '5 hours');

-- name: AdminUserCard :one
-- A user's card: the account, its counts, the block and the last session.
SELECT u."id", u."email", u."phone", u."name", u."createdAt",
       u."blockedAt", u."blockedReason", u."blockedNote", a."email" AS blocked_by,
       (SELECT count(*) FROM "WardrobeItem" w WHERE w."userId" = u."id")::int AS items,
       (SELECT count(*) FROM "Outfit" o WHERE o."userId" = u."id" AND o."isSaved")::int AS saved_outfits,
       (SELECT COALESCE(sum(g."outfits"), 0) FROM "OutfitGeneration" g WHERE g."userId" = u."id")::int AS candidates_shown,
       (SELECT count(*) FROM "AiConversation" c WHERE c."userId" = u."id")::int AS conversations,
       EXISTS (SELECT 1 FROM "ColorProfile" p WHERE p."userId" = u."id") AS color_profile,
       ls."lastUsedAt" AS last_used_at, ls."createdAt" AS last_session_at, lf."clientType" AS last_client
  FROM "User" u
  LEFT JOIN "AdminUser" a ON a."id" = u."blockedBy"
  LEFT JOIN "Session" ls ON ls."id" = (
        SELECT s."id" FROM "Session" s
         WHERE s."userId" = u."id"
         ORDER BY COALESCE(s."lastUsedAt", s."createdAt") DESC, s."id" DESC
         LIMIT 1)
  LEFT JOIN "SessionFamily" lf ON lf."id" = ls."familyId"
 WHERE u."id" = sqlc.arg(id);

-- name: AdminUserAIUse :many
-- A user's AI calls per feature: today and the last 30 days, today
-- included, in Uzbekistan's calendar (UTC+5, as ChargeAIUsage counts them).
WITH clock AS (SELECT (atlas_now() + interval '5 hours')::date AS today)
SELECT g."feature",
       COALESCE(sum(g."count") FILTER (WHERE g."day" = clock.today), 0)::int AS today,
       COALESCE(sum(g."count"), 0)::int AS last_30_days
  FROM "AiUsage" g, clock
 WHERE g."userId" = sqlc.arg(user_id) AND g."day" > clock.today - 30
 GROUP BY g."feature";

-- name: LockUserForAdmin :one
-- The user an admin acts on, locked until the transaction ends (after the
-- user's session families, as every transaction that touches sessions).
-- NO KEY UPDATE: block and unblock change no key, so the user's own writes
-- to rows that refer to them (sessions, usage) do not wait (a deletion
-- takes the stronger lock itself).
SELECT u."id", u."email", u."phone", u."blockedAt" FROM "User" u WHERE u."id" = sqlc.arg(id) FOR NO KEY UPDATE;

-- name: BlockUser :exec
UPDATE "User"
   SET "blockedAt" = sqlc.arg(at), "blockedBy" = sqlc.arg(admin_id), "blockedReason" = sqlc.arg(reason), "blockedNote" = sqlc.narg(note)
 WHERE "id" = sqlc.arg(id);

-- name: UnblockUser :exec
UPDATE "User"
   SET "blockedAt" = NULL, "blockedBy" = NULL, "blockedReason" = NULL, "blockedNote" = NULL
 WHERE "id" = sqlc.arg(id);
