-- name: InsertAiCall :exec
-- One AI provider call (B8.4): no user and no text (least data). atlas_now()
-- is the UTC wall clock; "at" is timestamptz, so it is read as UTC whatever
-- the session's time zone.
INSERT INTO "AiCall" ("at", "feature", "provider", "model", "outcome", "errorCode", "latencyMs", "inputTokens", "outputTokens", "costUsd")
VALUES (atlas_now() AT TIME ZONE 'UTC', sqlc.arg(feature), sqlc.arg(provider), sqlc.arg(model), sqlc.arg(outcome), sqlc.narg(error_code),
        sqlc.arg(latency_ms), sqlc.narg(input_tokens), sqlc.narg(output_tokens), sqlc.narg(cost_usd)::text::numeric);
