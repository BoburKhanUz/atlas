# AI provider architecture (Phase 4.0; vision 4.1; stylist 4.2)

Lookly calls AI only from the backend. The mobile app calls the Lookly API; provider credentials exist only in the server's environment.

This design was first built in the Next.js server (`apps/web/src/lib/ai/`, Phases 4.0–5.0) and ported to Go in stage B6; since B7.6 the Go packages below are the only implementation (the TypeScript code is in git history at e57764f). Where a section below names a TypeScript function or file (`generateText`, `AiProviderError`, `providers/*.ts`, `*.test.ts`), it describes the rule as it was specified there; the Go code keeps it (golden request bodies: `apps/api/testdata/golden/ai-providers.json`; configuration vectors: `ai-config.json`).

```
Flutter ─▶ Lookly API (apps/api/internal/httpapi)
                    │
                    ▼
        AI application layer            apps/api/internal/
        ├─ stylist/                     stylist turn: context, prompt, answer validation, W-reference resolution
        ├─ engine/                      deterministic outfit engine (outfit-engine-v2; tables.json holds every constant)
        ├─ outfits/ (Picker)            the stylist's choice among the engine's candidates, made in the worker (B12-2)
        ├─ vision/                      garment analysis (real provider or mock): prompt, schema, check of the colour
        ├─ color/                       selfie colour profile (deterministic, in-process; color-analysis-v2)
        ├─ quota/                       daily limits per user and feature (AiUsage)
        └─ ai/rollout.go                feature switches, percentage, allowlist
                    │
                    ▼
        ai.Client (client.go) ── timeout · one safe retry (retry.go) · telemetry (ai.call)
                    │
                    ▼
        Provider layer                  apps/api/internal/ai/
        ├─ gemini.go   REST generateContent
        ├─ openai.go   REST chat/completions
        └─ mock.go     deterministic, development and tests
```

The application layer never builds an adapter. It calls `Client.GenerateText` or `Client.AnalyzeImage` (`internal/ai/client.go`) with a feature name; `ai.NewClient` builds, at start, the provider the configuration names for each role and never substitutes another.

## Provider registry and routes (multi-provider P0, P1)

- **Registry** (`providers/registry.ts`): one descriptor per provider (`mock`, `gemini`, `openai`) with its key variable and a factory per capability (`text`, `vision`). Adding a provider means one adapter and one descriptor; the services, quotas, rollout, database, OpenAPI contract and mobile app do not change.
- **Resolver**: builds the adapter a configuration names for a capability. An unknown provider or an unsupported capability is a configuration error. It never substitutes another provider.
- **Text routes**: each text feature has its own route in `AiConfig.text` (`stylist_chat`, `outfit_explanation`), built from `AI_STYLIST_*` / `AI_OUTFIT_*` when set, otherwise from `AI_LLM_*`. `getTextProvider(feature)` and `generateText(feature, …)` use only that route. A failing route fails; it never falls back to another route or provider.
- **Allowlist**: `AI_APPROVED_PROVIDERS` limits which real providers any role may use, in every environment. Unset, it is the legacy set (`gemini`, `openai`) in development and test and `openai` on a deployed server; a newly registered provider is never approved automatically.
- **OpenAI only where deployed** (owner decision, 2026-11-27): production and staging refuse Gemini in any role and in `AI_APPROVED_PROVIDERS`, because Gemini's terms forbid apps likely to be used by people under 18 and Lookly takes users from 13. Gemini stays available for development and the offline evaluation (`lookly eval`).
- **Transient statuses**: `postJson` accepts provider-specific overload statuses (e.g. 529) that classify as `unavailable`. None of the current adapters declares any, so their error classification is unchanged.

## Contracts (`providers/types.ts`)

- `LLMProvider.generate({ messages, temperature?, maxOutputTokens?, jsonSchema?, timeoutMs, signal? })` returns `{ text, metadata }`.
- `VisionProvider.analyzeImage({ image, mimeType, maxSide, instruction, jsonSchema?, maxOutputTokens?, options?, timeoutMs, signal? })` returns `{ output, metadata }`. `options` carries provider-specific image settings (Gemini `mediaResolution` and thinking level, OpenAI `detail`); each adapter reads only its own.
  - `output` is untrusted parsed JSON; the application layer validates it.
  - The image must be prepared first with `prepareVisionImage(bytes, maxSide)`, which decodes, rotates upright, strips EXIF and GPS, flattens transparency onto white, re-encodes as JPEG, fits the image inside `maxSide` (≤ 2048, never enlarged) and refuses a result over 4 MB.
  - Adapters refuse an image that is empty, over 4 MB, of another type, or has an out-of-range `maxSide`.
- `metadata` is `{ provider, model, usage: { inputTokens?, outputTokens?, totalTokens? } }`.
- Errors are `AiProviderError` with a `kind`. Messages carry the provider name, kind and HTTP status only, never a response body, prompt or key.

| Kind | Cause | Retried |
|---|---|---|
| `timeout` | per-attempt timeout | yes |
| `network` | no HTTP response | yes |
| `rate_limited` | HTTP 429 | yes, if Retry-After ≤ 3 s |
| `unavailable` | HTTP 500, 502, 503, 504 | yes |
| `auth` | HTTP 401, 403 | no |
| `invalid_request` | other HTTP 4xx, or an invalid request refused before sending | no |
| `malformed_response` | 2xx with an unexpected shape, empty output, or invalid JSON | no |
| `content_filtered` | blocked prompt, safety finish, or refusal | no |
| `provider_error` | any other status (e.g. 501) | no |
| `cancelled` | the caller aborted | no |
| `config` | missing key | no |

There is at most **one** retry, with a 400–800 ms jittered wait, or the Retry-After value for a 429. Provider calls have no side effects on ATLAS data, so a retry cannot duplicate anything.

## Adapters

| | Gemini | OpenAI |
|---|---|---|
| Endpoint | `POST /v1beta/models/{model}:generateContent` | `POST /v1/chat/completions` |
| Auth | `x-goog-api-key` header (never in the URL) | `Authorization: Bearer` |
| System messages | leading ones → `systemInstruction` (joined); a later one (a correction after the model's answer) → a `user` turn in place, so `contents` ends with the latest request (Phase 4.5) | `system` messages, in place |
| JSON output | `responseMimeType` + `responseJsonSchema` | `response_format` `json_schema`, `strict: true` |
| Images | text first, then `inlineData` (base64); `mediaResolution` | `image_url` data URL with `detail` |
| Notes | `thought` parts are dropped; `thinkingConfig.thinkingLevel` for vision; `thoughtsTokenCount` counts as output usage | `store: false`; temperature omitted for fixed-temperature families (gpt-5, gpt-6, o-series) |

Both adapters use the platform `fetch`, with no SDK dependency. Neither is the selected provider: the model id is always configured explicitly, and the choice is made by the bake-off in [`provider-evaluation.md`](provider-evaluation.md).

## Configuration

Configuration is read and validated at startup by `internal/config/ai.go` (`lookly serve` and `lookly worker` refuse to start on any refusal). The variables are listed in `.env.example`.

| Variable | Rule |
|---|---|
| `AI_LLM_PROVIDER` | `mock`, `gemini` or `openai` (`gemini` refused on a deployed server). Development defaults to `mock`. Production must set it, unless both the stylist and the outfit routes are configured with their own `AI_STYLIST_PROVIDER` + `AI_STYLIST_MODEL` and `AI_OUTFIT_PROVIDER` + `AI_OUTFIT_MODEL` pairs. A set value is always validated. |
| `AI_LLM_MODEL` | Required for `gemini` and `openai` |
| `GEMINI_API_KEY` / `OPENAI_API_KEY` | Required for the selected provider |
| `AI_LLM_TIMEOUT_MS` | 1000–55000 ms, default 25000. The outfit explanation uses 15000. |
| `AI_LLM_PRICE_INPUT_USD_PER_MTOK`, `AI_LLM_PRICE_OUTPUT_USD_PER_MTOK` | Optional; set both or neither. Enables `costUsd` in telemetry. |
| `AI_VISION_PROVIDER` | `mock`, `gemini` or `openai` (`gemini` refused on a deployed server). Development defaults to `mock`. Production must set it. |
| `AI_VISION_MODEL` | Required for `gemini` and `openai` (the key is the same `GEMINI_API_KEY` / `OPENAI_API_KEY`) |
| `AI_VISION_TIMEOUT_MS` | 1000–55000 ms, default 15000 (per provider call; since B12 the analysis runs in the worker, so no request waits for it) |
| `AI_VISION_MAX_SIDE` | 256–2048 px, default 1024 |
| `AI_VISION_RESOLUTION` | Gemini `mediaResolution`: `low`, `medium`, `high` (default), `ultra_high` |
| `AI_VISION_GEMINI_THINKING_LEVEL` | `none`, `minimal`, `low` (default), `medium`, `high`; `none` sends no thinking config |
| `AI_VISION_DETAIL` | OpenAI image `detail`: `low`, `high` (default), `auto` |
| `AI_VISION_PRICE_INPUT_USD_PER_MTOK`, `AI_VISION_PRICE_OUTPUT_USD_PER_MTOK` | Optional, as for the LLM |
| `AI_ALLOW_MOCK_IN_PRODUCTION` | `1` acknowledges mock AI (any role) on a deployed server (`LOOKLY_ENV` `production` or `staging`) |
| `AI_STYLIST_PROVIDER` + `AI_STYLIST_MODEL` | Optional route for stylist chat. Both or neither (a lone one refuses to start). Unset: `AI_LLM_*`. Uses `AI_LLM_TIMEOUT_MS`. |
| `AI_OUTFIT_PROVIDER` + `AI_OUTFIT_MODEL` | Optional route for the outfit explanation, same rules |
| `AI_APPROVED_PROVIDERS` | Optional comma-separated real providers allowed for any role, in every environment. Unset: `gemini, openai` in development and test, `openai` on a deployed server. Unknown or `mock` entries refuse to start, and so does `gemini` on a deployed server. |
| `AI_STYLIST_ENABLED`, `AI_VISION_ENABLED`, `AI_OUTFIT_AI_ENABLED` | PHASE 5.0 feature switches: `true`/`false`/`1`/`0`. Production default **off**, development/test on. Malformed → refuses to start. See [`rollout.md`](rollout.md). |
| `AI_ROLLOUT_PERCENT` | PHASE 5.0: 0–100, stable per-user bucket. Production default 0, development/test 100. |
| `AI_ROLLOUT_ALLOWLIST` | PHASE 5.0: comma-separated allowlist digests (`lookly ai-digest`), never raw ids; skips only the percentage |
| `LLM_PROVIDER` | Removed. Setting it fails at startup instead of being silently ignored. |

**Production fails closed.** For each role (stylist, outfit, vision) it refuses a missing provider, the mock, Gemini, or a real provider without its key or model, or not in `AI_APPROVED_PROVIDERS`. `AI_LLM_PROVIDER` is required unless both the stylist and the outfit routes are set; a set `AI_LLM_PROVIDER` is always validated. `AI_LLM_PRICE_*` prices a route only on the legacy provider and model; a route on another provider or model has no cost estimate (`costUsd` absent) rather than a wrong one. With real providers for both roles, a deployed server starts without any flag. `AI_ALLOW_MOCK_IN_PRODUCTION=1` is only for local Docker and the e2e suite, which run with the mock; a real deployment must not set it.

## Telemetry

Every AI call writes one structured `ai.call` log line. The level is `info` on success and `warn` on failure. The fields are:

`feature`, `provider`, `model`, `outcome` (`ok`, an error kind, or `error`), `latencyMs`, `attempts`, `retried`, `usageInput`, `usageOutput`, `usageTotal`, `costUsd`, and since monitoring schema 2: `success`, `errorCode`, `httpStatus`, `retry` (`none`, `succeeded` or `failed`), `environment`, `schemaVersion`.

The line never contains prompts, user messages, wardrobe data, images, provider responses, user or conversation ids, keys or tokens. Feature outcomes (`ai.request`), quota decisions (`ai.quota`), the dashboard and the alert rules are described in [`monitoring.md`](monitoring.md).

## Quota foundation

`apps/api/internal/quota` (`quota.go`, queries in `internal/store/queries/aiusage.sql`) and the `AiUsage` table (first made by the Prisma migration `20261007000000_ai_usage`, now part of `apps/api/migrations/00001_baseline.sql`) hold per-user, per-feature, per-day counters. The day is the calendar day in Uzbekistan (UTC+5) on the database clock. Refused answers give at most three units a day back, over all features (`docs/architecture/backend.md`, *Quotas*).

| Feature | Daily limit |
|---|---|
| `stylist_chat` | 10 |
| `clothing_analysis` | 30 |
| `color_analysis` | 10 |
| `outfit_explanation` | 10 |

The owner lowered the stylist, the garment analysis and the outfit choice for the free app on 2026-12-19 (from 50, 50 and 30).

- `Service.Charge` increments with a single `INSERT … ON CONFLICT … WHERE count < limit`, so concurrent requests cannot exceed the limit. `Refund` gives one call back to the day it was taken from, never below zero.
- The rows cascade with the account.
- `docs/database/rollback/down-ai-usage.sql` is a historical down-script for the removed Prisma migration; it does not apply to the Go migrations.
- **`clothing_analysis` is enforced since Phase 4.1** for real vision providers only (the mock never consumes quota): `POST /api/v1/wardrobe/items` answers 429 `AI_QUOTA_EXCEEDED` with `Retry-After` = seconds until the next Uzbekistan day. See [`vision-evaluation.md`](vision-evaluation.md) for when a call is charged or refunded. **`stylist_chat` is enforced since Phase 4.2** the same way (real providers only): `POST /api/v1/stylist/chat` answers 429 `AI_QUOTA_EXCEEDED`; see [`stylist-evaluation.md`](stylist-evaluation.md). `color_analysis` is deterministic and in-process (no provider call); the Next.js server did not count it (Phase 4.3), and the Go server counts each analysis against its limit of 10 a day (B6; 429 `AI_QUOTA_EXCEEDED` past it; [`color-profile.md`](color-profile.md)). **`outfit_explanation` is used since Phase 4.4** (real providers only), but it never answers 429: when the limit is reached the outfits are returned with the deterministic order and explanations and no choice is asked for (`pickId` null; B12-2). See [`outfit-engine.md`](outfit-engine.md).

## Behaviour kept from before Phase 4.0

- Phase 4.0 kept the stylist prompt and its soft fallback (HTTP 200 with a fixed apology, stored as `fallback: true`). **Phase 4.2 replaced both:** a versioned structured-output prompt, and failures that answer 503 `AI_UNAVAILABLE` and store nothing. See [`stylist-evaluation.md`](stylist-evaluation.md).
- Phase 4.0 kept the outfit explanation (top candidate only, `explanation: null` on failure). **Phase 4.4 replaced it:** the AI may only rerank the engine's candidates and explain the selected one through opaque references; every outfit always has an explanation (deterministic when the AI step is not used). See [`outfit-engine.md`](outfit-engine.md).
- Phase 4.3 replaced the colour analysis with `color-analysis-v2` (still deterministic and in-process; see [`color-profile.md`](color-profile.md)). With `AI_VISION_PROVIDER=mock`, clothing analysis is byte-for-byte the previous deterministic result and the item records `mock` as its analysis provider (until B12 the upload's answer also carried `detection.mock: true`; since B12 the analysis runs in the worker and the upload answers 202 without a detection, `docs/plan/B12.md`).
- The mock text says it is a demo ("Demo rejim: …").
- Phase 4.0 left the OpenAPI contract unchanged. Phase 4.1 changed it: `Detection.mock` is a boolean (false for a real provider) and `createWardrobeItem` can answer `NOT_A_GARMENT` 422, `AI_QUOTA_EXCEEDED` 429 and `AI_UNAVAILABLE` 503.

## Tests never call a real provider (Phase 4.5)

In Go, a test gives the AI settings itself and points the adapters at a scripted local server through `ai.Addresses` (for example `internal/httpapi/stylist_integration_test.go`, `internal/ai/client_test.go`); the suites still run with `env -u GEMINI_API_KEY -u OPENAI_API_KEY` (`CLAUDE.md`). The TypeScript suites did it this way, until B7.6:

`tests/setup.ts` (unit and regression, via `tests/ai-test-env.ts`) and `vitest.integration.config.ts` pin `AI_LLM_PROVIDER` and `AI_VISION_PROVIDER` to `mock` and remove `GEMINI_API_KEY`, `OPENAI_API_KEY` and the model variables, whatever the developer's shell holds. The unit/regression setup also wraps `fetch` so that requests to the provider hosts are refused, as a second line of defence. Before Phase 4.5 a shell with real provider variables made the test suites build real providers. Provider behaviour is tested with injected scripted providers and a scripted `fetch` (`tests/unit/ai/fake-fetch.ts`). `tests/unit/ai/test-isolation.test.ts` guards this.
