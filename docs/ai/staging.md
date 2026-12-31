# Staging environment contract and smoke test (PHASE 5.0)

Status: **foundation only.** The smoke test exists. It runs in mock mode inside the normal e2e suite and has been run locally against a production build through the staging config. **There is no staging environment yet** (STAGING INFRASTRUCTURE REQUIRED). No real provider has been called. This document lists the names and rules of the staging settings, never their values.

Related: [`rollout.md`](rollout.md), [`monitoring.md`](monitoring.md), [`provider-evaluation.md`](provider-evaluation.md), [`privacy.md`](privacy.md). Server setup: [`../deploy/staging.md`](../deploy/staging.md).

## Environment contract

Staging runs the Go server with `LOOKLY_ENV=staging` (`deploy/server.env`; `deploy/compose.sh` refuses any value but `staging` or `production`), and the server applies the production AI rules to staging in full (`internal/config/ai.go`): fail-closed, no implicit mock, and switches off unless set.

| Area | Variables | Staging rule |
|---|---|---|
| Provider | `AI_LLM_PROVIDER`, `AI_VISION_PROVIDER` | `mock` for a mock smoke (with `AI_ALLOW_MOCK_IN_PRODUCTION=1`), or `openai` for a real smoke (a deployed server, staging included, refuses `gemini`: owner decision 2026-11-27). The choice is per environment and made by a human; there is no automatic selection and no cross-provider fallback. |
| Model | `AI_LLM_MODEL`, `AI_VISION_MODEL` | Required for a real provider. There is no built-in default. The model is recorded with each smoke run. |
| Keys | `OPENAI_API_KEY` | Only in the deployment's secret store, staging-only, with a spending cap at the provider. Never in the repository, in CI or on the smoke runner. |
| Switches | `AI_STYLIST_ENABLED`, `AI_VISION_ENABLED`, `AI_OUTFIT_AI_ENABLED` | All `true` for the full smoke. Leaving one off makes its step answer through the non-AI path, and the smoke reports it. |
| Rollout | `AI_ROLLOUT_PERCENT` | `100` for a smoke with fresh users. With a lower value, the smoke must use an allowlisted account (below). |
| Allowlist | `AI_ROLLOUT_ALLOWLIST` | Digests only (`lookly ai-digest`), for example the dedicated smoke account. Never raw ids. |
| Quota | code constants in `apps/api/internal/quota/quota.go` (stylist 10, vision 30, colour 10, outfit AI 10 per user per day) | Unchanged. A full smoke charges at most 1 stylist turn, 3 garment analyses and 1 outfit explanation per run, so one account can run about 10 smokes per Tashkent day. |
| Monitoring destination | `LOOKLY_LOG_LEVEL` (default `info`), stdout JSON lines | The deployment's log collector keeps the `ai.*` lines. `lookly ai-monitor` reads the exported lines (docs/ai/monitoring.md). A metrics backend is still to be chosen ([`monitoring.md`](monitoring.md)). |
| Other | `DATABASE_URL`, `JWT_SECRET`, `MEDIA_SIGNING_SECRET`, `SESSION_ENC_KEY`, storage, `WEATHER_PROVIDER` | As for production, with staging-only secrets and a staging-only database. |

Data rules:
- Staging holds synthetic accounts and synthetic images only. No real user data and no real selfies.
- The smoke deletes a fresh account at the end.
- A dedicated account needs an adult's birth date, the current legal texts accepted and both AI consents (A1, ADR 0024); one made before A1 has none of the new ones. Sign in to it once in the app, pass the consent step and give both consents in Profile → "Roziliklar", and again after a new legal version. Without them the smoke stops at `CONSENT_REQUIRED` or `AI_CONSENT_REQUIRED`.
- With a dedicated account, the smoke deletes the items. The stylist conversation stays, because there is no conversation delete endpoint; it holds synthetic text only.

## Smoke test

- Files:
  - `apps/web/e2e/smoke/staging-smoke.spec.ts`;
  - `apps/web/e2e/smoke/smoke-mode.ts` (mode gate and log check; the log is read by the Go server's `lookly ai-monitor --json`, so the run needs `LOOKLY_BINARY`, a binary built from `apps/api`, when it is given a log);
  - `apps/web/playwright.staging.config.ts`.
- It runs at API level as one test with a step per area, signed in as the phone app is (`X-Atlas-Client: mobile`, bearer tokens).

| Step | Checks |
|---|---|
| health and config | `/api/health` returns `ok` and the database is `ok`; the OpenAPI document is served |
| auth | anonymous `401`; register (or log in to the dedicated account); `me` |
| wardrobe upload and vision | 3 synthetic garments (rendered by `synthetic-vision.ts`), each accepted (202) and analysed by the worker (B12); the smoke waits until each is an item. Mock: exact categories. Real: an upload the provider rejects (`rejected`, not a garment) is accepted and annotated. |
| colour profile | off: `GET /app/version` says `colorProfile: false`, and the analysis and the read answer `503 FEATURE_DISABLED` |
| stylist | accepted (`202`, the message `answering`) and answered by the worker (B12 part 2); the smoke waits until the message is `answered` and the answer is non-empty (`failed` fails the step). `503 AI_UNAVAILABLE` fails with the hint "feature off or user outside the rollout". |
| outfit generation and the stylist's choice | `200`; every outfit has an explanation and the answer has no `fallback` field (B12-2). Mock: `pickId` is null (the mock makes no choice). Real, with outfits: `pickId` is a string unless two of the user's choices are already waiting (the choice is prepared in the background and read with `GET /outfits/picks/{id}`; the smoke does not wait for it). |
| failure behaviour | empty message → `400 VALIDATION_ERROR`; a non-image → controlled 4xx. No public error contains a provider name, key, stack or database detail. |
| monitoring, quota and privacy | with `STAGING_SMOKE_LOG_FILE` (the server's and the worker's lines: the analysis and the stylist's answer are the worker's): `ai.request` events for all three features in the run window; providers match the mode; an AI provider's quota charged 0 for mock and > 0 for real, and the colour analysis counted 0 times (it is off); the user's email, password, ids, conversation and message ids and message text appear nowhere in the log. Without a log file, the step is skipped and annotated. |
| cleanup | deletes the fresh account, or the dedicated account's items |

### Mock vs real

| | Mock (default) | Real |
|---|---|---|
| Select | `STAGING_SMOKE_PROVIDER=mock` or unset | `STAGING_SMOKE_PROVIDER=real` **and** `STAGING_SMOKE_REAL_PROVIDER_OPT_IN=1` |
| CI | yes: the browser suite (`playwright.config.ts`, CI's e2e job) runs it against the Go server with mock providers | **never:** `smokeMode` refuses when `CI` is set, and no workflow references the staging config (asserted in `staging-smoke.test.ts`) |
| Cost | none | the target's provider budget; about 5 billable requests per run |
| Distinguished by | `ai.request` provider `mock`; no AI provider quota charged | real provider names; quota charged |

The runner never holds a provider key; it only talks to the target over HTTP. A run in one mode against a target in the other mode fails at the monitoring step (the providers on `ai.request`), and a mock run against a real target usually at the vision step's exact categories; without a log file the mode is not checked (B12: the upload's answer no longer says whether the mock analysed it). Verified on 2026-11-28 against a local Go server with mock providers, with its log: every step passed, the log step included.

### Running it

```bash
cd apps/web
# mock target
STAGING_BASE_URL=https://<staging host> bunx playwright test -c playwright.staging.config.ts
# with the target's exported log lines for the monitoring and privacy step
STAGING_BASE_URL=… STAGING_SMOKE_LOG_FILE=/path/outside/repo/staging.log LOOKLY_BINARY=<built lookly> \
  bunx playwright test -c playwright.staging.config.ts
# real provider (manual, never CI); a lower rollout needs the allowlisted smoke account
STAGING_BASE_URL=… STAGING_SMOKE_PROVIDER=real STAGING_SMOKE_REAL_PROVIDER_OPT_IN=1 \
  STAGING_SMOKE_EMAIL=… STAGING_SMOKE_PASSWORD=… bunx playwright test -c playwright.staging.config.ts
```

- The report goes to `playwright-report-staging/` (git-ignored).
- Traces and screenshots are off, so no response body is kept.
- Record the provider, model, rollout percentage and date with each real run.

## Demo account

For a demo on staging, `lookly demo-seed` creates one account with a prepared wardrobe from photos and a manifest, without any AI call: [`deploy/demo/README.md`](../../deploy/demo/README.md) (it runs in the API container, with the server's settings). `DEMO_EMAIL` and `DEMO_PASSWORD` (at least 16 characters) come from the environment and are never printed; the photos and the real manifest are git-ignored. Dry run first, then `--apply` (`--reset` replaces an earlier demo wardrobe).
