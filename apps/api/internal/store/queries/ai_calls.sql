-- name: InsertAiCall :exec
-- One AI provider call (B8.4): no user and no text (least data).
INSERT INTO "AiCall" ("at", "feature", "provider", "model", "outcome", "errorCode", "latencyMs", "inputTokens", "outputTokens", "costUsd")
VALUES (atlas_now(), sqlc.arg(feature), sqlc.arg(provider), sqlc.arg(model), sqlc.arg(outcome), sqlc.narg(error_code),
        sqlc.arg(latency_ms), sqlc.narg(input_tokens), sqlc.narg(output_tokens), sqlc.narg(cost_usd)::text::numeric);
