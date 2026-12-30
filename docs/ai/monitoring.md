# AI monitoring and alerts

Status: **implemented offline; no live provider data.** The events, the metrics and the alert rules exist and are tested with scripted providers and the mock.
- No Gemini or OpenAI call has produced a metric yet (LIVE / NOT TESTED).
- Production keeps real AI disabled and fails closed.
- Every threshold below is **INITIAL / TO BE CALIBRATED AFTER LIVE BAKE-OFF**.

| Label | Meaning |
|---|---|
| OFFLINE / MOCK | measured with the mock or scripted providers (tests, local) |
| LIVE / TESTED | measured with a real provider (none yet) |
| LIVE / NOT TESTED | needs live credentials (all provider metrics today) |
| PRODUCTION | real traffic (real AI not enabled) |

## Architecture

```
AI services ──► ai.Monitor ──► ai.SanitizeEvent (whitelist) ──► one JSON log line per event (slog, with "ts")
 (internal/ai client, vision, stylist,     (internal/ai/monitoring.go)
  outfits, quota, color)

log lines ──► lookly ai-monitor ──► internal/aimonitor (aggregate + alert rules) ──► dashboard (Markdown/JSON), exit 2 on alerts
```

- **No metrics backend, no new dependency.** The server already writes structured JSON logs (`log/slog`), so metrics are log-based. Any log collector can count and percentile these fields.
- **AI call records (B8.4).** Besides the `ai.call` line, every call is also kept as a row in `AiCall` (`apps/api/internal/aicalls`, wired with `ai.Recorders` in `internal/app/app.go`): the admin panel's AI centre and the monthly budget read them. Same least-data rule: no user, no text. A row that cannot be written is logged (`ai call record could not be written`) and the request goes on; the write waits at most 2 s.
- **`lookly ai-monitor`** (`apps/api/internal/app/monitor.go`, rules in `apps/api/internal/aimonitor`) produces the dashboard and alert evaluation from log files, for example from cron or after a bake-off. It is a port of the Next.js server's `scripts/ai-monitor.ts` and `src/lib/ai/monitoring-metrics.ts` (git history at e57764f) and prints the same numbers, order and Markdown (`apps/api/testdata/golden/ai-monitor.json`, recorded from that code).
- **No second logging system:** the existing `ai.call` line keeps its name and fields. Phase 4.x events (`ai.vision.result`, `ai.vision.invalid_output`, `ai.stylist.failed`, `ai.outfit.fallback`) stay as they were.

```bash
lookly ai-monitor --input=server.log [--input=…] [--from=2026-10-06T00:00:00Z] [--to=…] \
  [--baseline=last-week.log] [--baseline-from=…] [--baseline-to=…] [--json]
```

The server's lines from the deployment, without Compose's `api-1 |` prefix (a prefixed line is not JSON and is skipped):

```bash
deploy/compose.sh logs --no-log-prefix --since 24h api > api.log
lookly ai-monitor --input=api.log      # a lookly binary: cd apps/api && go build -tags nodynamic -o lookly ./cmd/lookly
```

- It reads only the files given: no network, no configuration, no database.
- `--input` and `--baseline` may be repeated; the files are read in order.
- `--from` / `--to` bound the window (ISO date-times, inclusive). A date alone is UTC; a date-time without an offset is local time (`TZ`). Lines whose `ts` cannot be read count only when neither bound is given.
- Output: Markdown, or with `--json` an object `{"dashboard": …, "alerts": […]}`.
- Exit code: `0` no alert, `2` at least one alert (for cron), `1` a file cannot be read (the message names it), `2` a usage error (with the usage line).
- Unlike the old script, it refuses what that script ignored: an unknown argument, a bound given twice, an empty or unreadable `--from`/`--to` (the script read those as an empty window), and `--baseline-from`/`--baseline-to` without `--baseline`.

## Events (schema version 2)

All events carry `environment` (`production`, `development`, `test` or `unknown`) and `schemaVersion` (2).

### `ai.call` — one per provider call through the AI client (`internal/ai/client.go`)

| Field | Type | Meaning |
|---|---|---|
| `feature` | code | `stylist_chat`, `clothing_analysis`, `outfit_explanation` (also `color_analysis` with provider `deterministic`: in-process, no AI provider) |
| `provider`, `model` | code / model id | who answered (`gemini`, `openai`, `mock`, `deterministic`) and the configured model |
| `outcome` | code | `ok`, an error kind, or `error` (a non-provider bug) |
| `success` | boolean | `outcome === 'ok'` |
| `errorCode` | code | failures only: `timeout`, `network`, `rate_limited`, `unavailable`, `auth`, `config`, `invalid_request`, `malformed_response`, `content_filtered`, `cancelled`, `provider_error`, `error` |
| `httpStatus` | number | failures only, when the provider answered with HTTP (no body, ever) |
| `latencyMs` | number | the whole provider operation from the application's view, including the retry wait (monotonic clock) |
| `attempts`, `retried` | number, boolean | 1 or 2 |
| `retry` | code | `none` (one attempt), `succeeded` (retried, then ok) or `failed` (retried, still failed) |
| `usageInput`, `usageOutput`, `usageTotal` | number | provider-reported token counts, **only when the response includes them**; never estimated |
| `costUsd` | number | only when `AI_*_PRICE_*_USD_PER_MTOK` is configured **and** both token counts exist |

### `ai.request` — one per feature request (what the user got)

| Field | Type | Meaning |
|---|---|---|
| `feature`, `provider`, `model` | code | as above (the model is the configured one) |
| `outcome` | code | `ok`, `fallback` (outfit: deterministic order), `ai_unavailable`, `quota_exceeded`, `not_a_garment`, `image_rejected`, `replay` (idempotent replay: no call, no charge), `disabled` (PHASE 5.0 rollout: switch off or user outside the rollout; reason `feature_disabled` (the server's switch), `admin_disabled` (the admin panel's switch, P1.4; clothing analysis and outfit explanations), `rollout_not_selected` or `consent_missing` (A1: a consent is not in force, or the account is blocked or not an adult's; when it ended between two requests of the work, the first one has its own `ai.call`); no charge; info level, not a failure), `internal_error` |
| `reason` | code | why: `provider_<errorCode>`, `malformed_output`, `ungrounded_after_correction`, `invalid_output`, `invalid_after_correction_<reason>`, `deadline`, `quota_exceeded`, `quota_error`, `consent_error` (the consents could not be read, so nothing was sent; a job tries again), `too_many_pending` (outfit: two of the user's choices already waiting; outcome `fallback`, the unit given back), `mock_provider`, `content_filtered`, `unprocessable_image`, a vision subject (`multiple_garments`, …), `internal_error` |
| `corrected` | boolean | the single correction ran (stylist: ungrounded references; outfit: any invalid answer) |
| `billable` | boolean | the request consumed **and kept** a quota unit for an answer the user got; a refused answer is `false`, also when its unit stays used (the day's three given back are spent) |
| `latencyMs` | number | total feature time (preparation, quota, provider, validation, correction) |

### `ai.quota` — one per quota decision (no user id)

| Field | Values |
|---|---|
| `action` | `charged`, `rejected` (limit reached), `refunded`, `store_error` (the quota store failed: `consume_failed` / `refund_failed`) |
| `reason` | for refunds: the failure reason (`provider_timeout`, `invalid_output`, `storage_failed`, `consent_missing`, `consent_error`, …) |

## Privacy guarantees

Every event passes `ai.SanitizeEvent` (`internal/ai/monitoring.go`), a whitelist per event:
- Unknown keys are dropped.
- Strings must be short lowercase codes (`^[a-z0-9][a-z0-9_.:-]{0,63}$`: no spaces, so no sentences, prompts, answers or URLs). Model ids must match the configuration's model-id rule.
- Numbers must be finite and ≥ 0, and booleans stay booleans.

Even if a caller passed content by mistake, it could not be emitted.

**Never in telemetry:**
- prompts and system prompts;
- provider responses, AI answers and explanations;
- user messages and conversation history;
- wardrobe attributes or free text;
- images, image URLs, bytes, EXIF/GPS and file names;
- selfies;
- database, user, conversation or item ids;
- API keys, Authorization headers, cookies and tokens;
- request or response bodies.

**Tests:**
- `apps/api/internal/ai/monitoring_test.go`: the whitelist (unknown keys, free text, ids and wrong types are dropped; an event that is not ours is not written) and the exact `ai.call` / `ai.request` / `ai.quota` lines.
- `apps/api/internal/aimonitor` and `apps/api/internal/app/monitor_test.go`: the aggregation, the alert rules and the command against the recorded TypeScript output, and the lines `ai.Monitor` writes read back by the monitor.
- The Next.js suites these were ported from (`tests/unit/ai/monitoring.test.ts`, `tests/regression/ai-monitoring.test.ts`, `client-telemetry.test.ts`, `ai-prompt-injection.test.ts`) are in git history at e57764f.

## What is measurable now

Per feature × provider × model:
- calls, successes and failures; success rate;
- failures by error code and by HTTP status;
- timeouts and timeout rate;
- retries (none, succeeded, failed);
- latency p50 / p95 / p99 / max;
- token totals and p50/p95 (when reported), and cost (when priced).

Per feature × provider:
- request outcomes and reasons;
- corrections;
- billable requests;
- request latency p50/p95/p99;
- quota charged, rejected, refunded and store errors, plus the rejection rate.

The events make the quota's decisions visible:

| Situation | Events |
|---|---|
| Real-provider success | `ai.quota charged` + `ai.request ok billable=true` |
| Provider/validation failure | `charged` → `refunded <reason>` + `ai.request … billable=false` |
| Validation failure past the day's three given back (`quota.RefusedRefunds`) | `charged` only (the unit stays used) + `ai.request … billable=false` |
| Limit reached | `ai.quota rejected` + `ai.request quota_exceeded` (outfit: `fallback quota_exceeded`); no `ai.call` |
| Invalid request (400) | no `ai.*` event at all (rejected before the AI service; never charged) |
| Idempotent replay | `ai.request replay billable=false`; no `ai.call`, no `ai.quota` |
| Mock | `provider=mock`, `billable=false`, no `ai.quota` |
| Vision `not_a_garment` / provider safety refusal | `billable=true` (the analysis ran; existing semantics) |
| Stylist answer generated but not stored | `ai.quota refunded storage_failed` |
| Colour analysis | no quota (deterministic, in-process; Phase 4.3) |

A refused answer counts towards the day's three whichever attempt of the job got it: the
attempt marks the message or the choice (`refusedAnswer`), and the end of the work reads
the mark, also when the last attempt got no answer or the work was abandoned. Two cases
stay outside the bound: a worker that stops between the refused answer and the mark, and a
good answer that could not be stored (the server's fault, not the answer's).

## Provider and model visibility

Every `ai.call` and `ai.request` names the provider and the model. That answers, per call:
- which provider and model handled it, and for which feature;
- whether it succeeded, how long it took, and whether it retried;
- which typed error it hit.

Selection stays environment-driven. There is **no automatic provider selection and no cross-provider fallback**.

## Tokens and cost

- **Tokens:** both adapters read the provider's usage block (Gemini `usageMetadata`, with thinking tokens counted as output; OpenAI `usage`). Only the numbers are recorded, and absent usage stays absent (tested).
- **Live availability: LIVE / NOT TESTED.** Token telemetry is unavailable until live provider validation.
- **Cost:** computed only from `AI_LLM_PRICE_*` / `AI_VISION_PRICE_*` when both are configured. No prices are hard-coded. **Pricing REQUIRES CURRENT PROVIDER PRICING CHECK** before it is configured.

## Alerts (all INITIAL / TO BE CALIBRATED AFTER LIVE BAKE-OFF)

Defined in `aimonitor.InitialThresholds` (`apps/api/internal/aimonitor/alerts.go`): still the INITIAL values the Next.js server had, none calibrated yet. Rate rules need at least 20 events in the window, and mock/deterministic providers are never alerted on their calls, failure streaks, outfit fallbacks or usage (the quota rejection rule, as before, does not look at the provider). The basis is the configured timeouts and common starting points, not live data.

| Alert | Fires when | Severity |
|---|---|---|
| `ai_error_rate` | failed `ai.call` share > 5 % (warning) / > 20 % (critical) per feature/provider/model | warning / critical |
| `ai_p95_latency` | p95 > 20 s stylist, > 12 s vision, > 12 s outfit (≈ 80 % of the 25 s / 15 s per-attempt timeouts) | warning |
| `ai_timeout_rate` | timeouts > 2 % of calls | warning |
| `ai_provider_availability` | ≥ 5 consecutive failed calls of one provider (any feature) | critical |
| `ai_provider_auth_or_config` | any `auth` or `config` error (wrong or missing key) | critical |
| `ai_quota_rejection_rate` | rejected / (charged + rejected) > 10 % per feature/provider | warning |
| `ai_outfit_fallback_rate` | outfit fallbacks (excluding quota fallbacks) > 10 %; `disabled` requests are not in the denominator (PHASE 5.0) | warning |
| `ai_usage_anomaly` | tokens (else calls) > 2× or < 0.5× a baseline window with ≥ 50 calls | warning |

Suggested windows: 15 minutes for error, timeout and availability; 1 hour for p95 latency; 1 day for quota and usage. Recalibrate every threshold from the live bake-off and the first production week.

## Client errors (crash monitoring)

Our own crash monitoring, no third party: the mobile app (`lib/core/logging/crash_reporter.dart`: Flutter framework errors and uncaught Dart errors; on Android also the crashes outside Dart, below) and the web pages (`src/lib/client-errors.ts`: uncaught errors, unhandled rejections, error boundaries) send reports to `POST /api/v1/client-errors`. The server writes one `client error` line (level `error`; the Go server writes `ERROR`) per report and stores each report without its stack in the `ClientError` table for the admin panel's **Xatoliklar** page (P1.3, `docs/plan/P1-admin-insights.md`); the hourly cleanup deletes stored reports after 90 days.

| Field | Content |
|---|---|
| `platform`, `appVersion`, `osVersion` | `android` / `ios` / `web`, the build (`0.1.0+1`; web: the package version), the device OS |
| `kind`, `fatal` | `flutter`, `dart`, `android_java`, `android_native`, `android_anr`, `web_error`, `web_rejection`, `react`; uncaught = fatal (every `android_*` report) |
| `errorType`, `message`, `stack` | scrubbed on the device and again on the server (`apps/api/internal/clienterrors`, a port of the web's rules in `apps/web/src/lib/error-scrub.ts`): no e-mail address, Bearer value, JWT, URL query or long opaque value; the server also removes Uzbek phone numbers, with or without +998 (a bare 9-digit number that begins like one is removed too) |
| `route`, `occurredAt` | the screen with ids replaced by `:id` (none for `android_*`); the device clock (for `android_*` the time of the crash) |

No user id or request id ties a report to an account. Limits: each distinct error once per app run or page load, at most 20 per run (10 per page) in batches of 10, and at a start up to 10 Android crashes of earlier runs; the server accepts 30 requests per IP and 300 in total per 10 minutes.

```bash
deploy/compose.sh logs --since 24h api | grep '"msg":"client error"'        # all reports of the last day
deploy/compose.sh logs --since 24h api | grep '"msg":"client error"' | grep -o '"errorType":"[^"]*"' | sort | uniq -c | sort -rn
deploy/compose.sh logs --since 24h api | grep '"msg":"client error"' | grep '"kind":"android_'   # crashes outside Dart
```

The admin panel's **Xatoliklar** page shows the same reports per period (today, 7 or 30 days): totals against the period before, per platform and app version, and the 20 most frequent groups (platform, kind, error type, message start). Watch for a new `errorType` after a release, or one `appVersion` producing most reports. INITIAL rule (to calibrate with real traffic): more than 20 reports of one `errorType` in an hour is worth a look the same day.

### Android crashes outside Dart

A crash in Java/Kotlin code (the Android embedding, a plugin), in native code (the Flutter engine, a plugin's library) or an ANR ends the app before Dart can report it. `android/app/src/main/kotlin/uz/lookly/app/CrashRecords.kt` keeps it, and `lib/core/logging/android_crashes.dart` sends it at the next start:

| `kind` | Kept by | Android | Report |
|---|---|---|---|
| `android_java` | the app's uncaught-exception handler: the scrubbed stack trace in the app's private storage (`files/crash_records`, no backup), written just before the app dies | all | `errorType` the exception class, `message`, `stack` (at most 12 frames per exception; the causes are kept) |
| `android_native` | the system's exit history (`ApplicationExitInfo`), with the tombstone on Android 12+ | 11+ | `errorType` the signal (`SIGSEGV`, `SIGABRT`…), `message` the signal line, the cause and the abort message, `stack` the crashing thread: `#00 pc <offset>  <library> (<function>+<offset>)` |
| `android_anr` | the exit history, with the ANR trace | 11+ | `errorType` `ANR`, `message` the system's reason, `stack` the app's main thread |

Nothing else of a tombstone or an ANR trace is read: no registers, memory, memory maps, open files or log lines, no other thread of a native crash and no other thread or process of an ANR trace. Library paths are cut to the file name (the install directory has random names). `appVersion` is the version that crashed: on Android 11+ the exit record keeps it, so a crash before an update keeps its version. A start sends at most 10 records, the oldest first. The phone deletes a record once the server took it, or refused it as invalid; after any other failed send (offline, a server error, rate limited) it tries again at the next start. Not captured: an ANR the user waited out, native crashes and ANRs before Android 11, a crash before the app's `Application` starts, and nothing of this kind on iOS yet.

Reading them: R8 renames Java/Kotlin classes of a release build, so keep `build/app/outputs/mapping/release/mapping.txt` of every release and decode a stack with `retrace mapping.txt stack.txt` (Android SDK command-line tools). A `libflutter.so` frame needs the symbols of the engine that built the release: `bin/internal/engine.version` of that Flutter SDK names it, the symbols are at `https://storage.googleapis.com/flutter_infra_release/flutter/<engine version>/android-arm64-release/symbols.zip`, then `llvm-addr2line -Cfe libflutter.so <pc>` (Android NDK).

## Future backend integration

Add a destination where `ai.Monitor` writes the log line (`internal/ai/monitoring.go`); the services do not change. A Prometheus/OpenTelemetry exporter maps:
- `ai.call` → a counter by feature/provider/model/outcome/retry, plus a latency histogram;
- `ai.request` → a counter by outcome/reason;
- `ai.quota` → a counter by action.

The alert rules above translate one-to-one into backend alert rules. Keep the whitelist sanitizer in front of every destination, and never add free-text labels: high cardinality and privacy both forbid it.
