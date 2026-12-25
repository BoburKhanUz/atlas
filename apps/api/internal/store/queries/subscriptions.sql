-- Premium subscriptions (B11, docs/plan/B11.md): the grants of Premium, the
-- store token of each account and the history. Times are on the database
-- clock (atlas_now(), UTC).

-- name: SubscriptionNow :one
SELECT (atlas_now() AT TIME ZONE 'UTC')::timestamptz AS now;

-- name: SubscriptionsOfUser :many
-- The user's grants, the latest ending first: what decides the user's state
-- (a user has a few: one per website payment, one per store subscription,
-- one trial).
SELECT * FROM "Subscription" WHERE "userId" = sqlc.arg(user_id)::text
 ORDER BY "endsAt" DESC, id DESC
 LIMIT 200;

-- name: UserIsPremium :one
-- Whether a grant of the user's holds now: read on every AI charge, every
-- upload and every Premium feature while payments are on.
SELECT EXISTS (
    SELECT 1 FROM "Subscription"
     WHERE "userId" = sqlc.arg(user_id)::text AND state = 'active'
       AND "startsAt" <= (atlas_now() AT TIME ZONE 'UTC') AND "endsAt" > (atlas_now() AT TIME ZONE 'UTC')
)::boolean AS premium;

-- name: LatestPremiumEnd :one
-- The end of the user's last active grant that has not ended: a website
-- payment made meanwhile starts there. Null when none.
SELECT max("endsAt")::timestamptz AS ends_at FROM "Subscription"
 WHERE "userId" = sqlc.arg(user_id)::text AND state = 'active' AND "endsAt" > (atlas_now() AT TIME ZONE 'UTC');

-- name: InsertSubscription :one
INSERT INTO "Subscription" (id, "userId", source, plan, state, "startsAt", "endsAt", "autoRenew", "externalId", "productId",
                            "storeState", "storeSignedAt", "revokedAt", "createdAt", "updatedAt")
VALUES (sqlc.arg(id), sqlc.arg(user_id), sqlc.arg(source), sqlc.arg(plan), sqlc.arg(state), sqlc.arg(starts_at), sqlc.arg(ends_at),
        sqlc.arg(auto_renew), sqlc.narg(external_id), sqlc.narg(product_id), sqlc.narg(store_state), sqlc.narg(store_signed_at),
        sqlc.narg(revoked_at), atlas_now() AT TIME ZONE 'UTC', atlas_now() AT TIME ZONE 'UTC')
RETURNING *;

-- name: SubscriptionByExternal :one
-- The grant a purchase or an order made, locked until the transaction ends.
SELECT * FROM "Subscription" WHERE source = sqlc.arg(source) AND "externalId" = sqlc.arg(external_id) FOR UPDATE;

-- name: UpdateStoreSubscription :one
-- A store's word on a grant: its period, renewal, state and when the store
-- said it (a newer word, or a late refund that keeps the recorded stamp).
UPDATE "Subscription"
   SET plan = sqlc.arg(plan), state = sqlc.arg(state), "startsAt" = sqlc.arg(starts_at), "endsAt" = sqlc.arg(ends_at),
       "autoRenew" = sqlc.arg(auto_renew), "productId" = sqlc.narg(product_id), "storeState" = sqlc.narg(store_state),
       "storeSignedAt" = sqlc.narg(store_signed_at), "revokedAt" = sqlc.narg(revoked_at),
       "updatedAt" = atlas_now() AT TIME ZONE 'UTC'
 WHERE id = sqlc.arg(id)
RETURNING *;

-- name: RevokeSubscription :one
-- Takes a grant back (a refund): it gives no Premium from now on.
UPDATE "Subscription"
   SET state = 'revoked', "revokedAt" = atlas_now() AT TIME ZONE 'UTC', "autoRenew" = false,
       "updatedAt" = atlas_now() AT TIME ZONE 'UTC'
 WHERE id = sqlc.arg(id) AND state = 'active'
RETURNING *;

-- name: InsertSubscriptionEvent :exec
INSERT INTO "SubscriptionEvent" (id, "userId", "subscriptionId", kind, source, "endsAt", at)
VALUES (sqlc.arg(id), sqlc.arg(user_id), sqlc.narg(subscription_id), sqlc.arg(kind), sqlc.arg(source), sqlc.narg(ends_at),
        atlas_now() AT TIME ZONE 'UTC');

-- name: SubscriptionEventsOfUser :many
-- The user's history, newest first.
SELECT id, "subscriptionId", kind, source, "endsAt", at FROM "SubscriptionEvent"
 WHERE "userId" = sqlc.arg(user_id)::text
 ORDER BY at DESC, id DESC
 LIMIT sqlc.arg(row_limit);

-- name: EnsureSubscriptionAccount :exec
-- The user's store token, made at the first read.
INSERT INTO "SubscriptionAccount" ("userId", "storeToken", "createdAt")
VALUES (sqlc.arg(user_id), sqlc.arg(store_token), atlas_now() AT TIME ZONE 'UTC')
ON CONFLICT ("userId") DO NOTHING;

-- name: StoreTokenOfUser :one
SELECT "storeToken" FROM "SubscriptionAccount" WHERE "userId" = sqlc.arg(user_id)::text;

-- name: UserOfStoreToken :one
SELECT "userId" FROM "SubscriptionAccount" WHERE "storeToken" = sqlc.arg(store_token);

-- name: RunningWebsiteSubscriptionsOfUser :many
-- The user's website-paid grants (Click, Payme) that give Premium now or
-- later, locked until the transaction ends.
SELECT * FROM "Subscription"
 WHERE "userId" = sqlc.arg(user_id)::text AND source IN ('click', 'payme') AND state = 'active'
   AND "endsAt" > (atlas_now() AT TIME ZONE 'UTC')
 ORDER BY "startsAt", id
   FOR UPDATE;

-- name: UserHadTrial :one
-- Whether the account had its trial (however many grants it has since).
SELECT EXISTS (SELECT 1 FROM "Subscription" WHERE "userId" = sqlc.arg(user_id)::text AND source = 'trial')::boolean AS had;
