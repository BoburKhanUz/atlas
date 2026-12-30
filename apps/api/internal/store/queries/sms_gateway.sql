-- The SMS gateway connected in the admin panel (docs/plan/SP-sms-panel.md,
-- migration 00032).

-- name: LockSmsGatewayChange :exec
-- Serializes connecting, changing and disconnecting the gateway.
SELECT pg_advisory_xact_lock(hashtextextended('lookly:sms-gateway', 0));

-- name: SmsGateway :one
SELECT * FROM "SmsGateway" WHERE id = 1;

-- name: PutSmsGateway :exec
INSERT INTO "SmsGateway" (key, "perDay") VALUES (sqlc.arg(key), sqlc.arg(per_day))
ON CONFLICT (id) DO UPDATE SET key = EXCLUDED.key, "perDay" = EXCLUDED."perDay", "connectedAt" = atlas_now();

-- name: SetSmsGatewayPerDay :exec
UPDATE "SmsGateway" SET "perDay" = sqlc.arg(per_day) WHERE id = 1;

-- name: DeleteSmsGateway :exec
DELETE FROM "SmsGateway" WHERE id = 1;

-- name: ResealSmsGateway :exec
-- The same key under the active session key; not when it was replaced
-- meanwhile.
UPDATE "SmsGateway" SET key = sqlc.arg(key) WHERE id = 1 AND key = sqlc.arg(stored);
