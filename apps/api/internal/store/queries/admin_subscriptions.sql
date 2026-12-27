-- The admin panel's "Obuna va to‘lovlar" (B11, docs/plan/B11.md): the
-- grants of Premium, newest change first, with whose they are. A grant's
-- state for the panel: trial (a running trial), active (a paid grant that
-- has not ended, a queued one included), expired, refunded (taken back).

-- name: AdminSubscriptions :many
SELECT s.id, s."userId", u."email", u."phone", s.source, s.plan, s."startsAt", s."endsAt", s."autoRenew", s."updatedAt", s.environment,
       (CASE WHEN s.state = 'revoked' THEN 'refunded'
             WHEN s."endsAt" <= (atlas_now() AT TIME ZONE 'UTC') THEN 'expired'
             WHEN s.source = 'trial' THEN 'trial'
             ELSE 'active' END)::text AS shown_state
  FROM "Subscription" s JOIN "User" u ON u."id" = s."userId"
 WHERE (sqlc.narg(source)::text IS NULL OR s.source = sqlc.narg(source)::text)
   AND (sqlc.narg(shown_state)::text IS NULL OR sqlc.narg(shown_state)::text =
        (CASE WHEN s.state = 'revoked' THEN 'refunded'
              WHEN s."endsAt" <= (atlas_now() AT TIME ZONE 'UTC') THEN 'expired'
              WHEN s.source = 'trial' THEN 'trial'
              ELSE 'active' END))
 ORDER BY s."updatedAt" DESC, s.id DESC
 LIMIT sqlc.arg(row_limit) OFFSET sqlc.arg(row_offset);

-- name: CountAdminSubscriptions :one
SELECT count(*)::int FROM "Subscription" s
 WHERE (sqlc.narg(source)::text IS NULL OR s.source = sqlc.narg(source)::text)
   AND (sqlc.narg(shown_state)::text IS NULL OR sqlc.narg(shown_state)::text =
        (CASE WHEN s.state = 'revoked' THEN 'refunded'
              WHEN s."endsAt" <= (atlas_now() AT TIME ZONE 'UTC') THEN 'expired'
              WHEN s.source = 'trial' THEN 'trial'
              ELSE 'active' END));

-- name: AdminPremiumCounts :one
-- The users Premium holds for now, those in a trial among them (a user with
-- a paid grant is not counted as in a trial), and the grants taken back.
-- Test purchases' grants count nowhere (ADR 0023).
SELECT count(DISTINCT s."userId") FILTER (WHERE s.state = 'active' AND s."startsAt" <= (atlas_now() AT TIME ZONE 'UTC')
                                          AND s."endsAt" > (atlas_now() AT TIME ZONE 'UTC'))::int AS premium_users,
       count(DISTINCT s."userId") FILTER (WHERE s.source = 'trial' AND s.state = 'active'
                                          AND s."endsAt" > (atlas_now() AT TIME ZONE 'UTC')
                                          AND NOT EXISTS (SELECT 1 FROM "Subscription" p
                                                           WHERE p."userId" = s."userId" AND p.source <> 'trial' AND p.state = 'active' AND p.environment = 'production'
                                                             AND p."startsAt" <= (atlas_now() AT TIME ZONE 'UTC')
                                                             AND p."endsAt" > (atlas_now() AT TIME ZONE 'UTC')))::int AS trial_users,
       count(*) FILTER (WHERE s.state = 'revoked')::int AS refunded
  FROM "Subscription" s
 WHERE s.environment = 'production';

-- name: AdminTestAccounts :many
-- Which of the ids are users, with their contacts (the payments' test
-- accounts).
SELECT "id", "email", "phone" FROM "User" WHERE "id" = ANY(sqlc.arg(ids)::text[]);
