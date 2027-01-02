# AI privacy review (Phase 4.5)

> **History.** This review was made of the Next.js server (commit `516d2d1` plus the Phase 4.5 fixes); the TypeScript files and tests it names were removed in B7.6 (git history at e57764f). The Go server builds what providers receive in `apps/api/internal/vision` (garment instruction version `v2`), `internal/stylist` (prompt `v2`) and `internal/engine/ranking.go` with `internal/outfits/pick.go` (the stylist's choice among the outfits, since B12 part 2), and prepares images in `internal/imaging` (`PrepareVision`). This review has not been repeated against the Go code.

Status: **engineering review, not a legal opinion.** The items marked **REQUIRES LEGAL REVIEW** need the data owner and counsel before real user data is sent to any provider. Reviewed against commit `516d2d1` plus the Phase 4.5 fixes listed at the end.

The user-facing privacy policy and terms (`apps/web/src/lib/legal/documents.ts`, shown at `/privacy`, `/terms` and in the mobile app) describe these data flows. A change to what a provider receives changes those texts too, with a new `LEGAL_VERSION`; such a change needs new consent, so the server's `legal.MinConsentVersion` is raised with it (`apps/api/internal/legal/legal.go`): every account then accepts the new texts before using the app again.

Outside AI: the SMTP provider (`MAIL_TRANSPORT=smtp`) receives the account e-mail address with a one-time code or reset link, or a mail about a changed sign-in method (the new number or address masked), nothing else. Telegram (its servers are abroad; only for a user who linked their Telegram account, and only while the owner's switch is on) receives the bot's notifications (and, when the link is removed, a last word that says so): their kind's fixed text with a time, Premium's end or a count of garments, and in the morning outfit, which the user switches on, the garments' names ("oq futbolka"), the chosen city and its weather. No photo, name, address, number, device or stylist's words (`apps/api/internal/notices/texts.go`); no AI takes part. Crash reports go only to our own server (`POST /api/v1/client-errors`, scrubbed, no user id): a log line, and a stored copy without the stack for the admin panel's error statistics, deleted after 90 days; a crash that ends the Android app is sent at the next start: a Java/Kotlin crash waits in the app's private storage (scrubbed, no backup), native crashes and ANRs come from the system's exit history ([`monitoring.md`](monitoring.md)).

## Before anything is sent

Since A1 (ADR 0024) nothing of a user's goes to a provider without two consents in force, each given and withdrawn on its own: `ai_processing` (the AI service processes it) and `cross_border` (it leaves Uzbekistan). The gate asks before the request's body is read, and the AI client asks again before every request to the provider, the automatic retry and the correction of an invalid answer included; it also refuses a blocked account and one that is not an adult's. The selfie analysis for the colour profile asks for no consent of its own yet: its new architecture is decided separately. The selfie itself goes to no provider.

## What each provider receives

Nothing below includes a database id, user id, email, name, conversation id, image URL, storage key, file name or API key of another service. The key of the selected provider is sent only as a header (`x-goog-api-key` or `Authorization`), never in a URL.

### Clothing vision (`AI_VISION_PROVIDER`)

| Sent | Not sent |
|---|---|
| One JPEG produced by `prepareVisionImage`. It is decoded, rotated upright, flattened onto white and re-encoded at quality 85, with the longest side ≤ `AI_VISION_MAX_SIDE` (default 1024) and **no metadata** (EXIF, GPS, XMP and ICC are dropped by re-encoding). | The original upload, its file name, storage URL or key, database id, user id, EXIF/GPS. |
| The fixed garment instruction and JSON schema (`garment-analysis.ts`, version `v1`). | Any user text. |
| Tuning: Gemini media resolution and thinking level, or OpenAI `detail`. | |

Tests: `tests/regression/wardrobe-vision.test.ts` checks that the request has no file name, is upright, is within the size limit, is a JPEG and carries no metadata (a photo with EXIF orientation and GPS is used as input).

### Stylist (`AI_LLM_PROVIDER`)

| Sent | Not sent |
|---|---|
| The fixed system prompt (`internal/stylist/prompt.go`, `v3`). | Database ids (items are `W1…Wn`), user id, conversation id. |
| Wardrobe: at most 40 items, **catalog ids only** (category, subcategory, colours, pattern, material, style, season, fit, gender, formality). A value outside the catalog becomes `null`. | Images, image URLs, storage keys. (Wardrobe items have no name, notes or brand columns; the only free text a row can hold is in the attribute columns, and those are filtered to catalog ids.) |
| Up to 3 engine outfit candidates (W references, score, contrast). | |
| Weather: temperature, feels-like, precipitation probability, wind, humidity and UV, rounded; the condition from a fixed list. | Coordinates or any location. |
| Occasion id (if it is a known one); preferences (catalog ids only). | The colour profile in any form, and whether there is one: skin tone, undertone, season, contrast, palettes. The selfie. |
| History: the last 12 answered messages of this conversation, ≤ 2000 characters each. | Other conversations, or other users' data. Answers made with a prompt before `v3`, and their questions: they may speak of the user's colouring. |
| **The user's own message (≤ 2000 characters) and typed occasion (≤ 60), as untrusted JSON.** | |

**REQUIRES LEGAL REVIEW:** users can type anything, including personal information about themselves or others, and that text goes to the provider unchanged. The app cannot filter it reliably; this includes what a user writes about their own skin, hair or eyes. The user-facing privacy notice must say that stylist messages are processed by a third-party AI provider.

### Outfit AI (`AI_LLM_PROVIDER`, `outfit_explanation`)

| Sent | Not sent |
|---|---|
| The fixed system prompt (`internal/engine/ranking.go`, `v3`). | Database ids (candidates are `O1…On`), user id. |
| Only the top-K engine candidates (≤ 5): score, reason codes, and per item: slot, category, subcategory, colours (≤ 5), pattern, material, style, formality, sleeves. **Catalog ids only** (Phase 4.5); anything else becomes `null` or is dropped. | Images, image URLs, fit/gender, other wardrobe items, anything outside the catalog. |
| Occasion id; weather derived values (band, rounded feels-like, rain, snow and wind categories). | Coordinates, the raw weather text. |
| | The colour profile in any form, and any score, order or reason made from it. |

### Colour profile

Neither the selfie nor anything derived from it is sent to an AI provider: the requests are byte for byte the same for a user with and without a profile (`TestTheModelIsAskedTheSameWithAndWithoutAColourProfile`). The whole feature is off unless the server allows it (see [`color-profile.md`](color-profile.md)); while off, no profile is made, read, shown or used, and a saved one can only be deleted.

### Weather (not an AI provider)

The weather service (Open-Meteo) receives coordinates **rounded to 2 decimals (≈ 1.1 km)**. This is a Phase 4.5 fix: the server used to forward the browser's coordinates at 4 decimals (≈ 11 m). The mobile app already rounds to 2 decimals before sending. The server never sends coordinates to an AI provider.

## Retention inside ATLAS

- **Telemetry** (`ai.call`, `ai.request`, `ai.quota`, `ai.*.failed`, `ai.outfit.fallback`) holds provider, model, feature, outcome or error code, HTTP status, latency, retries, quota actions, token counts and estimated cost. It never holds prompts, answers, wardrobe data, images, ids or keys. The `ai.call`, `ai.request` and `ai.quota` events also pass a field whitelist ([`monitoring.md`](monitoring.md)). Tests: `client-telemetry.test.ts`, `ai-prompt-injection.test.ts`, `outfit-generate.test.ts`, `wardrobe-vision.test.ts`.
- **AI call records** (`AiCall`, B8.4; `apps/api/internal/aicalls`) hold one row per call: time, part, provider, model, outcome, error code, time taken, tokens in and out, and cost. No user id, no prompt, no answer, no image. They feed the admin panel's AI centre and the monthly budget and are kept 13 months: the hourly cleanup deletes older ones (B8.7).
- **Admin audit log** (`AdminAuditLog`, B8; `apps/api/internal/admin`) holds every admin action: time, the admin's id and e-mail, the action, its target (type, id and a label), details and the admin's IP address; never a password, code, key, token or invite link. An entry about a user (card opened, blocked, unblocked, deleted) copies the user's id and e-mail as its target, so it still reads after the account is gone: these entries outlive the account. Kept 2 years (owner decision D4): the hourly cleanup deletes older entries (B8.7). The privacy policy says so, in its deletion paragraph (version `2026-12-05.3-draft`, owner approval of 2026-12-05).
- **Stylist conversations** are stored in `AiMessage` (user text, the resolved answer, and metadata without prompts). Deleting the account cascades.
- **Clothing analysis** stores the validated attributes and analysis metadata (provider, model, version, raw confidences). It never stores the provider payload.
- **Outfit AI** output is not stored, except the explanation when the user saves an outfit, and, for a day, the stylist's choice among a generation's outfits on its generation record (below).
- **AI content reports** (R4, `apps/api/internal/aireports`): when the user reports a stylist answer, the stylist's outfit choice, a saved outfit with the stylist's explanation or the colour profile result ("Shikoyat qilish"), the server copies the reported text (and, for an answer, the user's message it answered) or the colour result into the report, with the reason and the optional note. So a reported choice's explanation outlives its day, and a reported answer outlives its conversation. Reports are sent to no AI provider and no third party; administrators see one report's content only on its own page, and every opening is audited. They are deleted with the account, and a reviewed report a year after its review (hourly cleanup, `DeleteOldAiReports`). The privacy policy must name them before release (the legal change notes in `docs/plan/R4.md`; the lawyer's review).
- **Client error reports** (`ClientError`, P1.3; `apps/api/internal/clienterrors`) hold one row per report the apps send: time received, platform, kind, fatal, app and OS version, the scrubbed error type and message and the normalised route, and when it occurred. No user id, no session, no stack (the stack stays in the log line). The hourly cleanup deletes them after 90 days; the admin panel's Xatoliklar page counts them. The privacy policy names this from version `2026-12-06.1-draft`.
- **Phone numbers and SMS codes** (B9; `apps/api/internal/accounts/phone.go`, `internal/sms`): an account's number is stored as `+998XXXXXXXXX` and logged only masked (`+99890*****67`). A code is stored only as a keyed hash (HMAC-SHA256), lives 5 minutes and the hourly cleanup deletes its row a day after it expires; the code and the full number are never logged. The SMS gateway (`sms.onlinegroup.uz`) receives the number and the code text only; AI providers never receive the number. The privacy policy names this from version `2026-12-08.1-draft`.
- **Active days** (`UserActiveDay`, B8.5; written by `apps/api/internal/session` with each new session) hold one row per user and Tashkent day the user used the app: the user's id, the day and the day's first time. The admin dashboard counts active users from them and the Analitika page its active users and weekly retention cohorts (P1.1; the web/mobile split there reads `Session` and `SessionFamily.clientType` of the last 30 days), so they outlive the sessions (deleted 30 days after they are replaced): kept 62 days by the hourly cleanup, and deleted with the account. The privacy policy names them ("Faollik kunlari", version `2026-12-05.2-draft`, owner approval of 2026-12-05).
- **Outfit generation records** (`OutfitGeneration`, B8.5; `apps/api/internal/outfits`) hold one row per outfit generation that answered: time, the user's id, the occasion asked for (a catalog id or none) and how many candidates it answered with. No text and nothing of the candidates, except for the stylist's choice among them (B12 part 2, `apps/api/internal/outfits/pick.go`): while it is made (normally a minute or two; a choice whose job was lost is ended by the guard, every five minutes, once it is ten minutes old, so within about fifteen minutes; a job still queued behind others keeps it until the job runs) the record holds what the stylist is asked, the candidates' catalog attributes, the weather, the occasion and the colour profile, and removes it when the choice ends; an ended choice holds the chosen outfit's temporary id and the stylist's explanation, which the app may read for a day. The hourly cleanup clears the choice from records older than a day (`ClearOldOutfitPicks`; so within the hour after that day, later only if a run gives up on a busy table), which the privacy policy says from version `2026-12-13.1-draft` ("Stilist tanlovi va izohi bir kun saqlanadi, keyin o‘chiriladi", owner approval of 2026-12-13). The real worker's run of it is tested (`internal/app` `TestTheWorkerClearsAStylistChoiceOlderThanADay`). Where else the explanation could stay (checked 2026-12-19): never in a log line (pick.go logs reasons, ids and the provider, not the text; the test above checks the cleanup's log), nor in River's job rows (the `outfit_pick` job carries only the choice's id, and its errors are reason codes), nor in the AI call records (no text columns). It does stay in a database backup (`deploy/backup.sh`) taken during its day, for as long as that backup is kept: the backups have no retention period yet (the policy's "[zaxira nusxalar saqlanish muddati]" placeholder, an owner and counsel decision before production), and until it is set the policy's one day holds for the live database only. A cleared row's old version also stays in the database files until PostgreSQL's autovacuum reuses the space, which is not readable through the service. Unlike the AI call records they carry the user's id (the admin user card counts them per user), so they are deleted with the account and have no shorter time limit. The privacy policy names them ("Obraz so‘rovlari", version `2026-12-05.1-draft`, owner approval of 2026-12-05).
- **Evaluation artefacts** (`scripts/ai-eval`) contain synthetic data only and must be written outside the repository; the scripts refuse a path inside it.

## Provider data handling (official documentation, read 2026-10-06)

The summaries below come from the providers' own pages. They are not third-party summaries and they are not a legal interpretation.

### Gemini API (Google)

Source: [Gemini API Additional Terms](https://ai.google.dev/gemini-api/terms) (last updated 2026-04-28) and [usage policies / abuse monitoring](https://ai.google.dev/gemini-api/docs/usage-policies).

- **Unpaid (free tier):** content is used "to provide, improve, and develop Google products and services and machine learning technologies". Human reviewers may read it. The terms say: "Do not submit sensitive, confidential, or personal information to the Unpaid Services." The pricing page marks free-tier models "Used to improve our products: Yes".
- **Paid services:** prompts and responses are not used to improve products and are processed under the Data Processing Addendum.
- **Abuse monitoring:** prompts and outputs are retained for **55 days** for policy enforcement only. They are not used for training (except policy-enforcement models). Authorised Google staff may access them for review.
- **Regions:** when serving users in the EEA, the UK or Switzerland, only Paid Services may be used.

**Requirement:** ATLAS must use a **paid** Gemini API project (billing enabled) for any real user data; the free tier is unacceptable for this app. **REQUIRES LEGAL REVIEW:** applicability of the DPA, data location, and the 55-day retention for selfie-free garment photos and stylist text.

### OpenAI API

Source: [Your data](https://developers.openai.com/api/docs/guides/your-data).

- API data is **not used for training** unless the organisation opts in (the policy has applied since 2023-03-01).
- **Abuse-monitoring logs** are kept for up to **30 days**, unless the law requires longer.
- **Zero Data Retention / Modified Abuse Monitoring** require prior approval from OpenAI. With ZDR, `store` is always treated as false.
- **Images** are scanned for CSAM. A flagged image is retained for manual review even with ZDR.
- **Data residency** is available in several regions, with a price uplift for newer models.
- ATLAS sends `store: false` on every Chat Completions call (it opts out of stored completions). It does not change abuse-monitoring retention.

**REQUIRES LEGAL REVIEW:** whether ZDR/MAM or a data-residency region is required for the target market, and the DPA.

## Open items

| Item | Status |
|---|---|
| Use a paid Gemini tier (never the free tier) with real data | Configuration and process; **REQUIRES LEGAL REVIEW** |
| DPA with the selected provider; data location; retention (55 / 30 days) | **REQUIRES LEGAL REVIEW** |
| User-facing notice that photos and stylist messages are processed by a third-party AI provider | **REQUIRES LEGAL REVIEW** |
| Users can type personal data into the stylist | Inherent; covered by the notice; **REQUIRES LEGAL REVIEW** |
| Provider-side logs are outside ATLAS's control | Documented; covered by the provider choice and contract |

## Phase 4.5 fixes from this review

1. Tests can no longer reach a real provider because of the developer's shell: the mock is pinned, keys and models are removed, and a network guard refuses the provider hosts (`tests/ai-test-env.ts`, `tests/setup.ts`, integration config; `test-isolation.test.ts`).
2. Outfit-AI context values are catalog ids only. Free text from a legacy or tampered row is never forwarded (`ai-prompt-injection.test.ts`).
3. Weather coordinates are rounded to 2 decimals before the third-party call (`weather-privacy.test.ts`).

## On-device background removal (Android, iOS 17+)

Before upload, the app removes the background of a garment photo on the phone: on Android with ML Kit subject segmentation from Google Play services (`android/…/SubjectCutout.kt`), on iOS 17 and later with Apple's Vision framework (`ios/Runner/SubjectCutout.swift`). The app itself then adds the backdrop and the shadow (`lib/core/media/studio_cutout.dart`, ADR 0015).

- The photo is processed only on the device; no photo or result goes to Google, Apple or us before the user taps "Yuklash" (the buying check has no such step, see below). Our server then receives the version the user chose (the cut-out or the original), with no metadata, as before.
- Android: Play services downloads the segmentation model with the app (`com.google.mlkit.vision.DEPENDENCIES` = `subject_segment`). The library adds the `ACCESS_NETWORK_STATE` permission for that download.
- Android: ML Kit, like other Play services APIs, may send Google anonymous diagnostic and usage data about the API calls (no images); see Google's ML Kit terms. The privacy policy says so from version `2027-01-01.1` (section 5).
- On iOS, Vision is part of the operating system and runs on the phone; the app downloads nothing and sends nothing for it. Below iOS 17 the original photo is uploaded.
- **The buying check** ("Olishga arziydimi?", `docs/plan/BA2.md`) has no preview: the photo is sent as soon as the user has taken or picked it, once both AI consents are given. The background is removed by itself, without a switch; when no garment is found the original photo is sent, so a screenshot can carry a price, a seller's name or a face. A photo Android kept when it closed the app is sent only after a tap. When the user stops a sending before the photo is fully sent, the request is cut short and no check is made; after that, the check the server made is deleted (when the connection fails, the app sends the same photo once more under the same key to learn which check to delete). A check and its photo are deleted after 7 days, or by the user at any time.

