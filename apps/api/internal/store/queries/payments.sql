-- The website's payments (B11, docs/plan/B11.md; PayX, PX-payment-keys.md):
-- orders and the Click, Payme and PayX transactions that pay them. Money is integer tiyin; the times the
-- providers read back are milliseconds since 1970 on the database clock.

-- name: PaymentNowMillis :one
SELECT (extract(epoch FROM atlas_now()) * 1000)::bigint AS now_ms;

-- name: InsertPaymentOrder :one
INSERT INTO "PaymentOrder" (id, "userId", plan, provider, "amountTiyin", state, "createdAt", "expiresAt")
VALUES (sqlc.arg(id), sqlc.arg(user_id), sqlc.arg(plan), sqlc.arg(provider), sqlc.arg(amount_tiyin), 'pending',
        atlas_now() AT TIME ZONE 'UTC', (atlas_now() AT TIME ZONE 'UTC') + make_interval(mins => sqlc.arg(lifetime_minutes)::int))
RETURNING *;

-- name: PaymentOrderOfUser :one
-- One of the user's orders, whether a pending one has expired, and the end
-- of the Premium it paid for while that grant runs (null otherwise).
SELECT o.*, (o.state = 'pending' AND o."expiresAt" <= (atlas_now() AT TIME ZONE 'UTC'))::boolean AS expired,
       s."endsAt" AS premium_ends_at
  FROM "PaymentOrder" o
  LEFT JOIN "Subscription" s ON s.id = o."subscriptionId" AND s.state = 'active'
       AND s."endsAt" > (atlas_now() AT TIME ZONE 'UTC')
 WHERE o.id = sqlc.arg(id) AND o."userId" = sqlc.arg(user_id)::text;

-- name: LockPaymentOrder :one
-- An order a provider is paying, locked until the transaction ends, with
-- whether a pending one has expired.
SELECT o.*, (o.state = 'pending' AND o."expiresAt" <= (atlas_now() AT TIME ZONE 'UTC'))::boolean AS expired
  FROM "PaymentOrder" o
 WHERE o.id = sqlc.arg(id)
   FOR UPDATE;

-- name: MarkPaymentOrderPaid :exec
UPDATE "PaymentOrder" SET state = 'paid', "paidAt" = atlas_now() AT TIME ZONE 'UTC', "subscriptionId" = sqlc.narg(subscription_id)
 WHERE id = sqlc.arg(id) AND state = 'pending';

-- name: MarkPaymentOrderCancelled :exec
-- A refund: the order, paid or not, is cancelled.
UPDATE "PaymentOrder" SET state = 'cancelled', "cancelledAt" = atlas_now() AT TIME ZONE 'UTC'
 WHERE id = sqlc.arg(id) AND state <> 'cancelled';

-- name: MarkPendingPaymentOrderCancelled :exec
-- A transaction cancelled before it was performed: only an order still
-- pending is cancelled; a paid order is never overwritten.
UPDATE "PaymentOrder" SET state = 'cancelled', "cancelledAt" = atlas_now() AT TIME ZONE 'UTC'
 WHERE id = sqlc.arg(id) AND state = 'pending';

-- name: InsertPaymentTransaction :one
INSERT INTO "PaymentTransaction" (provider, "externalId", "orderId", "amountTiyin", state, "providerTime", "createTime")
VALUES (sqlc.arg(provider), sqlc.arg(external_id), sqlc.arg(order_id), sqlc.arg(amount_tiyin), 1, sqlc.narg(provider_time),
        sqlc.arg(create_time))
RETURNING *;

-- name: LockPaymentTransaction :one
-- A provider's transaction by the provider's id, locked until the
-- transaction ends.
SELECT * FROM "PaymentTransaction" WHERE provider = sqlc.arg(provider) AND "externalId" = sqlc.arg(external_id) FOR UPDATE;

-- name: PaymentTransactionByExternal :one
-- A provider's transaction by the provider's id, without a lock.
SELECT * FROM "PaymentTransaction" WHERE provider = sqlc.arg(provider) AND "externalId" = sqlc.arg(external_id);

-- name: LockPaymentTransactionByID :one
SELECT * FROM "PaymentTransaction" WHERE id = sqlc.arg(id) FOR UPDATE;

-- name: LivePaymentTransactionOfOrder :one
-- The order's attempt in progress or done (state 1 or 2), when there is one.
SELECT * FROM "PaymentTransaction" WHERE "orderId" = sqlc.arg(order_id) AND state IN (1, 2);

-- name: PerformPaymentTransaction :one
UPDATE "PaymentTransaction" SET state = 2, "performTime" = sqlc.arg(perform_time)
 WHERE id = sqlc.arg(id) AND state = 1
RETURNING *;

-- name: CancelPaymentTransaction :one
-- Cancels an attempt: -1 before it was performed, -2 after.
UPDATE "PaymentTransaction"
   SET state = CASE WHEN state = 2 THEN -2 ELSE -1 END, "cancelTime" = sqlc.arg(cancel_time), reason = sqlc.narg(reason)
 WHERE id = sqlc.arg(id) AND state IN (1, 2)
RETURNING *;

-- name: PaymeStatement :many
-- Payme's GetStatement: the Payme transactions whose Payme time is in the
-- range, oldest first, with the order each pays. Bounded: Payme asks for a
-- day or so at a time.
SELECT t.*, o.id AS order_ref
  FROM "PaymentTransaction" t JOIN "PaymentOrder" o ON o.id = t."orderId"
 WHERE t.provider = 'payme' AND t."providerTime" BETWEEN sqlc.arg(from_ms)::bigint AND sqlc.arg(to_ms)::bigint
 ORDER BY t."providerTime", t.id
 LIMIT 5000;

-- name: ClaimPayXCheckOfOrder :one
-- The invoice of an order not known to be paid, when PayX was not asked
-- about it in the last ten seconds: the one caller that gets it asks. Not
-- about one older than three days, as the worker.
UPDATE "PaymentTransaction" SET "checkTime" = (extract(epoch FROM atlas_now()) * 1000)::bigint
 WHERE provider = 'payx' AND state = 1 AND "orderId" = sqlc.arg(order_id)
   AND "createTime" > (extract(epoch FROM atlas_now()) * 1000)::bigint - 3 * 86400000::bigint
   AND ("checkTime" IS NULL OR "checkTime" <= (extract(epoch FROM atlas_now()) * 1000)::bigint - 10000)
RETURNING "externalId";

-- name: ClaimNextPayXCheck :one
-- The newest invoice of the last three days that is due to be asked about,
-- for the worker: the longer ago it was made, the more seldom (an eighth of
-- its age, at least a minute, after the last time).
UPDATE "PaymentTransaction" t SET "checkTime" = n.now_ms
  FROM (SELECT (extract(epoch FROM atlas_now()) * 1000)::bigint AS now_ms) n
 WHERE t.id = (
       SELECT d.id FROM "PaymentTransaction" d
        WHERE d.provider = 'payx' AND d.state = 1 AND d."createTime" > n.now_ms - 3 * 86400000::bigint
          AND coalesce(d."checkTime", d."createTime") + greatest(60000, (n.now_ms - d."createTime") / 8) <= n.now_ms
        ORDER BY d."createTime" DESC, d.id
        LIMIT 1
          FOR UPDATE SKIP LOCKED)
RETURNING t."externalId";

-- name: DeleteStalePayXTransactions :execrows
-- PayX invoices nobody paid, a month after they were made: with PayX every
-- checkout makes one. Their orders go next (DeleteStalePaymentOrders).
DELETE FROM "PaymentTransaction"
 WHERE provider = 'payx' AND state = 1 AND "createTime" < (extract(epoch FROM atlas_now() - interval '30 days') * 1000)::bigint;

-- name: DeleteStalePaymentOrders :execrows
-- Unpaid orders without a provider's transaction, a month after they were
-- made.
DELETE FROM "PaymentOrder" o
 WHERE o.state = 'pending' AND o."createdAt" < (atlas_now() AT TIME ZONE 'UTC') - interval '30 days'
   AND NOT EXISTS (SELECT 1 FROM "PaymentTransaction" t WHERE t."orderId" = o.id);
