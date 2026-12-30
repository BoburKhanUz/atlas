-- The payment ways' keys connected in the admin panel
-- (docs/plan/PX-payment-keys.md, migration 00033).

-- name: LockPaymentKeysChange :exec
-- Serializes connecting and disconnecting the payment ways.
SELECT pg_advisory_xact_lock(hashtextextended('lookly:payment-keys', 0));

-- name: PaymentKeys :many
SELECT * FROM "PaymentKeys" ORDER BY provider;

-- name: PutPaymentKeys :exec
INSERT INTO "PaymentKeys" (provider, keys) VALUES (sqlc.arg(provider), sqlc.arg(keys))
ON CONFLICT (provider) DO UPDATE SET keys = EXCLUDED.keys, "connectedAt" = atlas_now();

-- name: DeletePaymentKeys :execrows
DELETE FROM "PaymentKeys" WHERE provider = sqlc.arg(provider);

-- name: ResealPaymentKeys :exec
-- The same keys under the active session key; not when they were replaced
-- meanwhile.
UPDATE "PaymentKeys" SET keys = sqlc.arg(keys) WHERE provider = sqlc.arg(provider) AND keys = sqlc.arg(stored);
