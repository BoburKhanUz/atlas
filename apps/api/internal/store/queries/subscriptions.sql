-- Premium subscriptions (B11, docs/plan/B11.md): the grants of Premium, the
-- store token of each account and the history. Times are on the database
-- clock (atlas_now(), UTC).

-- name: SubscriptionNow :one
SELECT (atlas_now() AT TIME ZONE 'UTC')::timestamptz AS now;

-- name: SubscriptionsOfUser :many
-- The user's grants, the latest ending first: what decides the user's state
-- (a user has a few: one per website payment, one per store subscription,
-- one trial). A test purchase's grant is left out unless with_sandbox: it
-- counts only while the account is one of the test accounts (ADR 0023).
SELECT * FROM "Subscription" WHERE "userId" = sqlc.arg(user_id)::text
   AND (environment = 'production' OR sqlc.arg(with_sandbox)::boolean)
 ORDER BY "endsAt" DESC, id DESC
 LIMIT 200;

-- name: UserIsPremium :one
-- Whether a grant of the user's holds now: read on every AI charge, every
-- upload and every Premium feature while payments are on. with_sandbox as
-- in SubscriptionsOfUser.
SELECT EXISTS (
    SELECT 1 FROM "Subscription"
     WHERE "userId" = sqlc.arg(user_id)::text AND state = 'active'
       AND "startsAt" <= (atlas_now() AT TIME ZONE 'UTC') AND "endsAt" > (atlas_now() AT TIME ZONE 'UTC')
       AND (environment = 'production' OR sqlc.arg(with_sandbox)::boolean)
)::boolean AS premium;

-- name: LatestPremiumEnd :one
-- The end of the user's last active grant that has not ended: a website
-- payment made meanwhile starts there. Null when none. A test purchase's is
-- left out: a period paid for never waits for a test one to end.
SELECT max("endsAt")::timestamptz AS ends_at FROM "Subscription"
 WHERE "userId" = sqlc.arg(user_id)::text AND state = 'active' AND "endsAt" > (atlas_now() AT TIME ZONE 'UTC')
   AND environment = 'production';

-- name: InsertSubscription :one
INSERT INTO "Subscription" (id, "userId", source, plan, state, "startsAt", "endsAt", "autoRenew", "externalId", "productId",
                            "storeState", "storeSignedAt", "revokedAt", environment, "storePurchasedAt", "storeOrderedAt", "storePurchasedSignedAt", "createdAt", "updatedAt")
VALUES (sqlc.arg(id), sqlc.arg(user_id), sqlc.arg(source), sqlc.arg(plan), sqlc.arg(state), sqlc.arg(starts_at), sqlc.arg(ends_at),
        sqlc.arg(auto_renew), sqlc.narg(external_id), sqlc.narg(product_id), sqlc.narg(store_state), sqlc.narg(store_signed_at),
        sqlc.narg(revoked_at), sqlc.arg(environment), sqlc.narg(store_purchased_at), sqlc.narg(store_ordered_at), sqlc.narg(store_purchased_signed_at), atlas_now() AT TIME ZONE 'UTC', atlas_now() AT TIME ZONE 'UTC')
RETURNING *;

-- name: SubscriptionByExternal :one
-- The grant a purchase or an order made, locked until the transaction ends.
SELECT * FROM "Subscription"
 WHERE source = sqlc.arg(source) AND environment = sqlc.arg(environment) AND "externalId" = sqlc.arg(external_id)
   FOR UPDATE;

-- name: UpdateStoreSubscription :one
-- A store's word on a grant: its period, renewal, state and when the store
-- said it (a newer word, or a late refund that keeps the recorded stamp).
UPDATE "Subscription"
   SET plan = sqlc.arg(plan), state = sqlc.arg(state), "startsAt" = sqlc.arg(starts_at), "endsAt" = sqlc.arg(ends_at),
       "autoRenew" = sqlc.arg(auto_renew), "productId" = sqlc.narg(product_id), "storeState" = sqlc.narg(store_state),
       "storeSignedAt" = sqlc.narg(store_signed_at), "revokedAt" = sqlc.narg(revoked_at),
       "storePurchasedAt" = sqlc.narg(store_purchased_at), "storeOrderedAt" = sqlc.narg(store_ordered_at),
       "storePurchasedSignedAt" = sqlc.narg(store_purchased_signed_at),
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
-- paid: a payment arrived with it; charge: the store's id of its last
-- successful charge, when it says one.
INSERT INTO "SubscriptionEvent" (id, "userId", "subscriptionId", kind, source, "endsAt", at, paid, charge)
VALUES (sqlc.arg(id), sqlc.arg(user_id), sqlc.narg(subscription_id), sqlc.arg(kind), sqlc.arg(source), sqlc.narg(ends_at),
        atlas_now() AT TIME ZONE 'UTC', sqlc.arg(paid), sqlc.narg(charge));

-- name: IsNewCharge :one
-- Whether the store's charge is another than those the grant's history
-- knows; also false when it knows none, which leaves it unknown.
SELECT coalesce(bool_and(charge <> sqlc.arg(charge)::text), false)::boolean
  FROM "SubscriptionEvent" WHERE "subscriptionId" = sqlc.arg(subscription_id)::text AND charge IS NOT NULL;

-- name: LastChargeOfGrant :one
-- The charge of the grant's last history entry: the App Store transaction
-- it was last recorded from. "" when that entry has none (made before the
-- charges were kept).
SELECT coalesce(charge, '')::text FROM "SubscriptionEvent"
 WHERE "subscriptionId" = sqlc.arg(subscription_id)::text
 ORDER BY at DESC, id DESC
 LIMIT 1;

-- name: SubscriptionEventsOfUser :many
-- The user's history, newest first; test says the grant is a test
-- purchase's.
SELECT e.id, e."subscriptionId", e.kind, e.source, e."endsAt", e.at, coalesce(s.environment = 'sandbox', false)::boolean AS test
  FROM "SubscriptionEvent" e LEFT JOIN "Subscription" s ON s.id = e."subscriptionId"
 WHERE e."userId" = sqlc.arg(user_id)::text
 ORDER BY e.at DESC, e.id DESC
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
-- The user's website-paid grants (Click, Payme, PayX) that give Premium now or
-- later, locked until the transaction ends.
SELECT * FROM "Subscription"
 WHERE "userId" = sqlc.arg(user_id)::text AND source IN ('click', 'payme', 'payx') AND state = 'active'
   AND "endsAt" > (atlas_now() AT TIME ZONE 'UTC')
 ORDER BY "startsAt", id
   FOR UPDATE;

-- name: UserHadTrial :one
-- Whether the account had its trial (however many grants it has since).
SELECT EXISTS (SELECT 1 FROM "Subscription" WHERE "userId" = sqlc.arg(user_id)::text AND source = 'trial')::boolean AS had;
