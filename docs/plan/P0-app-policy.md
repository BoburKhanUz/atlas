# P0 — Mobile app version policy and maintenance mode (admin panel)

**Status:** written on 2026-12-06 from technical plan v3 and the owner's decisions of
the same day (listed under "Decisions"); the owner asked for it to be built the same
day ("Davom et p0 ni yop"). Started at `dfdb6a3`. The server and the admin panel are
built (P0.1–P0.4), and so is the app's part (P0.5); see "State". File and line
references below describe the code at `dfdb6a3`, when this was written; lines have
moved since, so look the named function or value up rather than the line.

## Problem

Once Lookly is in the stores, the owner needs to steer which app versions may still be
used, to tell users about a new version, and to pause the app for technical work —
without a developer. Today:

- The oldest version served is one server setting, `LOOKLY_MIN_APP_VERSION`, read once
  at start (`apps/api/internal/config/config.go:351`); changing it means editing
  `deploy/server.env` and restarting the server (`docs/deploy/staging.md:144`). It is
  one value for both platforms.
- The admin panel only shows that value (Tizim holati, `apps/api/internal/admin/status.go:183`).
- There is no "an update is available" hint (`docs/plan/M7.md`, Out of scope).
- There is no maintenance mode. `apps/api/internal/maintenance` is the hourly cleanup of
  old rows (`maintenance.go:1–6`), not a maintenance mode.
- The server cannot tell Android from iOS: the app sends `X-Atlas-Client: mobile`
  (`apps/mobile/lib/core/network/interceptors.dart:78`) and its version
  (`X-Lookly-App-Version`, `:81`), but no platform.

## What exists and is reused (not rewritten)

| Mechanism | Where |
|---|---|
| The gate's version step: only `X-Atlas-Client: mobile` requests with a well-formed `X-Lookly-App-Version` are checked; the build number is ignored; older → 426 `APP_UPDATE_REQUIRED` | `apps/api/internal/httpapi/gate.go:268`, `olderApp` `:408` |
| Routes exempt from the version step (`versionExempt`): health, refresh, logout, `app/version`, `app/landing`, `client-errors`, `openapi.json`, signed media, every admin route | `gate.go:142–222` |
| `GET /api/v1/app/version` → `{"minimumVersion": "x.y.z" \| null}`, never cached | `apps/api/internal/httpapi/server.go:140` |
| Version parsing and comparison (`x.y.z`, each part 0–9999; client build up to 9 digits; build ignored) | `apps/api/internal/appversion/appversion.go` |
| `AppSetting` key/value table | `apps/api/migrations/00002_app_setting.sql` |
| Store links `store.googlePlayUrl`, `store.appStoreUrl` with strict hosts (`play.google.com`, `apps.apple.com`, https only), edited in the "Landing sahifa" card (the store links) | `apps/api/internal/appsettings/appsettings.go:36–43`, `validStoreURL` `:155` |
| Settings save: Super Admin only (gate `superAdminSession` and the service's own check), serialized under a table lock, one `setting.changed` audit entry per changed key with old and new value, 60 changes per admin per hour | `apps/api/internal/admin/settings.go:21, 46–120`; `gate.go:209–211` |
| The app's update gate (start check, any 426 turns it on, offline never blocks) and the update screen, which wins over every other route and cannot be left | `apps/mobile/lib/features/update/app_update_gate.dart`, `apps/mobile/lib/app/router.dart:143` |
| Refresh answered with any 5xx keeps the session (treated as a network error) | `apps/mobile/lib/core/session/recovery.dart:96` |
| The generated Dart client ignores unknown response fields; an unknown error code becomes `unknown` | `apps/mobile/packages/atlas_api/lib/src/model/app_version_response.dart:75`; `apps/mobile/lib/core/network/api_error_code.dart:47` |
| `Retry-After` writer | `apps/api/internal/httpapi/httpapi.go:307` |

No app version is in a store yet (`docs/plan/M7.md`, Contract impact), so the contract
changes below affect no released app.

## Decisions (owner, 2026-12-06)

1. **One app version.** Flutter keeps one `version: x.y.z+build` in `pubspec.yaml`.
   There is no separate version numbering for Android and iOS.
2. **Per-platform policy.** The minimum version, the force-update switch and the release
   status are set separately for Android and iOS. Store links are per platform too, in
   the existing keys.
3. **Store links stay in the existing "Landing sahifa" card (the store links)**, which is edited there
   only. The new "Mobil ilova" card shows them read-only with a link to that card.
   *Since W3 (`W3.md`):* each store link is edited in its platform's card on the "Mobil
   ilova" tab; the keys, rules and the PUT (`/settings/stores`) are unchanged.
4. **Optional update:** after "Keyinroq", the hint for that version is not shown again
   for 3 days.
5. **Maintenance mode affects only `X-Atlas-Client: mobile` requests.** The website and
   other clients are never blocked by it.
6. **Signed media keeps working during maintenance.** The signed URL's signature, expiry
   and existing checks do not change.
7. **Storage:** every setting is an `AppSetting` key. No new table, no migration.
8. **Cache:** in-process, no Redis (one API instance today).
9. **`LOOKLY_MIN_APP_VERSION`** stays as the rule for mobile requests that name no
   platform; it is emptied once a Flutter build that sends the platform header is in
   production, and removed later.
10. **Flutter work** is done after the other session's mobile work ends, agreed
    separately.
11. **Production deploy** only with the owner's separate go-ahead (CLAUDE.md rule 8).

## Versions: build metadata and the released version

| Concept | Source | Used for |
|---|---|---|
| Build metadata (the installed app's version) | `apps/mobile/pubspec.yaml:4` and `apps/mobile/lib/core/config/build_info.dart` (`atlasAppVersion`, held equal by a test); sent as `X-Lookly-App-Version` | the server compares it with the minimum; the app compares it with the released version |
| Released version (`latestVersion`, `latestBuild`) | the admin panel (`AppSetting`), entered by hand; the server does not read the stores | the optional update hint |

- Comparison is by `x.y.z` only (`appversion.OlderThan`): `1.2.0+15` and `1.2.0+16` are
  the same version, so a rebuild with only a new build number does not trigger the hint.
- `latestBuild` is information only and is never used in a decision.
- The released version is common; the release status is per platform. The hint is
  offered only on a platform whose status is `released`.

## Update policy

### Platform detection

New request header `X-Lookly-Platform: android|ios` (case-insensitive), constant
`PlatformHeader` in `apps/api/internal/httpapi/request.go`.

| Request | Rule applied |
|---|---|
| Not mobile (`X-Atlas-Client` is not `mobile`, `ClientType`, `request.go:69`) | no version check and no maintenance (unchanged behaviour) |
| Mobile, platform `android` | the Android policy only |
| Mobile, platform `ios` | the iOS policy only |
| Mobile, header missing or any other value | `LOOKLY_MIN_APP_VERSION` only (today's behaviour); empty → no block. The Android and iOS policies never apply |

### Decision table (per platform; `cur` = app version, `min` = platform minimum, `latest` = released version)

| Condition | Result |
|---|---|
| `forceUpdate = true`, `min` set and `cur < min` | **426** `APP_UPDATE_REQUIRED` |
| `forceUpdate = false` | no block |
| `min` not set | no block |
| no block, status `released`, `latest` set and `cur < latest` | the app offers the optional update |
| stored policy invalid or unreadable | no block; shown in monitoring (see "Cache and monitoring") |

### Gate order

1. cross-site guard; 2. version step (426); 3. maintenance step (503); 4. authentication.
An old app gets 426 even during maintenance: updating is something the user can do.

## Maintenance mode

- **Scope:** requests with `X-Atlas-Client: mobile` on routes that are not exempt.
- **Active when** `enabled = true`, and `startsAt` is unset or past, and `endsAt` is unset
  or still ahead. `startsAt` and `endsAt` are optional; **without `endsAt` the mode does
  not end by itself** — it lasts until a Super Admin turns it off.
- **Exempt routes** (a new `maintenanceExempt` flag in the gate's route table):
  - every `/api/admin/v1/*` route;
  - `GET /api/health`;
  - `GET /api/v1/app/version`, `GET /api/v1/app/support`, `GET /api/v1/app/landing`,
    `GET /api/v1/openapi.json`;
  - `POST /api/v1/auth/refresh`, `POST /api/v1/auth/logout`, `POST /api/v1/client-errors`;
  - **signed media** (`mediaRoute`, `gate.go:165`). The app loads images through its
    shared Dio, which sends `X-Atlas-Client: mobile`
    (`apps/mobile/lib/core/widgets/signed_image.dart:60`), so the route must be exempt
    explicitly. The signed URL's signature, expiry and checks are unchanged; the route
    is already version-exempt because "the signed link is the credential".
- **Session:** refresh is exempt, and a 5xx on refresh keeps the session
  (`recovery.dart:96`), so maintenance never signs a user out.

### Response contract

```
HTTP 503
Retry-After: <seconds>
Content-Type: application/json

{"code": "MAINTENANCE", "error": "Ilovada texnik ishlar olib borilmoqda. Birozdan so‘ng qayta urinib ko‘ring.", "requestId": "…"}
```

- New error code `MAINTENANCE` (503) in `apps/api/internal/apierr/apierr.go` and in
  `ErrorResponse.code`; documented on every route the step checks, and on no exempt one.
- `Retry-After`: the seconds until `endsAt`, clamped to 60–3600; 300 without `endsAt`.
- The body is the existing `ErrorResponse` (its `additionalProperties: false` is kept).
- On `MAINTENANCE` the app reads the details from `GET /api/v1/app/version`
  (`maintenance` object) and the contacts from `GET /api/v1/app/support`, as it already
  re-reads the version after a 426 (`app_update_gate.dart:71–76`).

## API contract

### Endpoints

Four new write endpoints, all Super Admin only (`superAdminSession`, `versionExempt`,
`maintenanceExempt`):

| # | Endpoint | Saves |
|---|---|---|
| E1 | `PUT /api/admin/v1/settings/mobile-app` | `latestVersion`, `latestBuild`, `releaseNotes` |
| E2 | `PUT /api/admin/v1/settings/mobile-app/android` | Android `minimumVersion`, `forceUpdate`, `status` |
| E3 | `PUT /api/admin/v1/settings/mobile-app/ios` | iOS `minimumVersion`, `forceUpdate`, `status` |
| E4 | `PUT /api/admin/v1/settings/maintenance` | `enabled`, `message`, `startsAt`, `endsAt` |

Three existing endpoints change:

| # | Endpoint | Change |
|---|---|---|
| M1 | `GET /api/admin/v1/settings` (both roles) | adds `mobileApp`, `maintenance` and `effective` |
| M2 | `PUT /api/admin/v1/settings/stores` | adds rules V11 and V12 |
| M3 | `GET /api/v1/app/version` (public) | adds fields; `minimumVersion` kept |

E2 and E3 carry no store link: links are edited through M2 only (decision 3). Saving
one platform cannot touch the other platform's keys.

### `AppSetting` keys

| Key | Value |
|---|---|
| `app.latestVersion` | `x.y.z` |
| `app.latestBuild` | integer as text |
| `app.releaseNotes` | text |
| `app.android.minimumVersion`, `app.ios.minimumVersion` | `x.y.z` |
| `app.android.forceUpdate`, `app.ios.forceUpdate` | `true` / `false` |
| `app.android.status`, `app.ios.status` | `not_released` / `in_review` / `rolling_out` / `released` |
| `maintenance.enabled` | `true` / `false` |
| `maintenance.message` | text |
| `maintenance.startsAt`, `maintenance.endsAt` | RFC 3339 time (UTC) |
| `store.googlePlayUrl`, `store.appStoreUrl` | existing, unchanged keys |

An unset key means "not configured", which is the safe state. No seed values.

### M3 — `GET /api/v1/app/version`

Request headers: `X-Atlas-Client: mobile`, `X-Lookly-Platform: android`,
`X-Lookly-App-Version: 1.1.0+12`.

```json
{
  "minimumVersion": "1.0.0",
  "latestVersion": "1.2.0",
  "latestBuild": 15,
  "releaseNotes": "Yangi obraz tavsiyalari.",
  "storeUrl": "https://play.google.com/store/apps/details?id=uz.lookly.app",
  "maintenance": {"active": false, "message": null, "startsAt": null, "endsAt": null}
}
```

- Only `minimumVersion` is required (owner decision, 2026-12-06, after the mobile
  session found that required fields break a new app against a server without P0):
  a server without the policy answers `{"minimumVersion": ...}` alone, and the app
  reads a missing field as no released version, no store link from the server and no
  maintenance. This server always sends every field.
- `minimumVersion`: the minimum actually enforced for this request (the platform's when
  `forceUpdate = true`, otherwise null; for a request without a platform, the value of
  `LOOKLY_MIN_APP_VERSION`).
- `latestVersion`, `latestBuild`, `releaseNotes`: set only when this platform's status is
  `released`; otherwise null.
- `storeUrl`: this platform's link from the existing store keys; null when not set or
  the platform is unknown.
- `maintenance`: the current state; `startsAt` is shown while the mode is scheduled.

### M1 — `GET /api/admin/v1/settings` (added parts)

```json
"mobileApp": {
  "latestVersion": "1.2.0", "latestBuild": 15, "releaseNotes": "Yangi obraz tavsiyalari.",
  "android": {"minimumVersion": "1.0.0", "forceUpdate": true, "status": "released"},
  "ios": {"minimumVersion": null, "forceUpdate": false, "status": "in_review"},
  "legacyMinimumVersion": "0.1.0"
},
"maintenance": {"enabled": false, "message": null, "startsAt": null, "endsAt": null, "state": "off"},
"effective": {"policy": "ok", "since": "2026-12-06T09:00:00Z", "maintenanceActive": false}
```

- `legacyMinimumVersion`: `LOOKLY_MIN_APP_VERSION`, read-only.
- `maintenance.state`: `off` / `scheduled` / `active` / `ended`.
- `effective`: what the gate is using now (from the cache), as opposed to what is saved;
  `policy` is `ok`, `stale` (last good snapshot in use) or `unavailable` (no policy
  applied).
- The store links are the existing `stores` part of the same answer.

### E1–E4 examples

```json
PUT /api/admin/v1/settings/mobile-app
{"latestVersion": "1.2.0", "latestBuild": 15, "releaseNotes": "Yangi obraz tavsiyalari."}

PUT /api/admin/v1/settings/mobile-app/android
{"minimumVersion": "1.0.0", "forceUpdate": true, "status": "released"}

PUT /api/admin/v1/settings/maintenance
{"enabled": true, "message": "Texnik ishlar.", "startsAt": null, "endsAt": null}
```

Answers of E1–E4 and M2: `200` with the updated `AdminSettings`; `401` without an admin
session; `403` for an Admin (gate and service, `settings.go:47`); `400
VALIDATION_ERROR` with `details` naming the rule and the field; `429` past
`ChangesPerAdmin`.

## Validation

Checked on the server inside the save's transaction, under the existing table lock
(`LockAppSettingsForChange`), against the stored values; `SettingsService.save` gains a
cross-key step after reading them (today it checks each key alone, `settings.go:59–64`).
The panel shows the same rules before saving.

| # | Rule |
|---|---|
| V1 | Versions are `x.y.z`, each part 0–9999, no build (`appversion.ParseMinimum`) |
| V2 | `latestBuild` is an integer from 1 to 999 999 999 |
| V3 | `releaseNotes` is plain text, 1–500 characters |
| V4 | `status` is one of `not_released`, `in_review`, `rolling_out`, `released` |
| V5 | `forceUpdate = true` only when `minimumVersion` is set, the platform's store link is set (and is Lookly's own page, V12: the update screen sends users there), the platform's status is `released`, and `latestVersion` is set. A stored force update that does not hold refuses nobody and is named in `invalidKeys` |
| V6 | `minimumVersion ≤ latestVersion`; no minimum can be saved without `latestVersion` |
| V7 | `latestVersion` cannot be lowered below any platform's minimum |
| V8 | A platform with `forceUpdate = true` cannot leave status `released` |
| V9 | When maintenance is enabled, `message` is required, 1–300 characters, plain text |
| V10 | `startsAt` and `endsAt` are optional RFC 3339 times; when both are set, `startsAt < endsAt`; `endsAt` must be in the future |
| V11 (M2) | A platform's store link cannot be cleared while that platform has `forceUpdate = true` |
| V12 (M2) | A link that changes must be Lookly's own page: the Google Play link must carry `id=uz.lookly.app`; the App Store link's path must hold `/id<digits>`; on top of the existing host check |

V12 applies to a link that changes. A link stored before this rule that does not
meet it is not removed and does not block saving the other link: the panel marks it
"tekshiring". The maintenance rule V10-future is keyed by the end itself: saving an
ended maintenance again as stored is allowed, another past end is refused.

## Cache and monitoring

### Deployment facts

One `api` service without replicas (`docker-compose.yml:116`,
`deploy/compose.server.yml:26`); Caddy proxies to a single upstream (`deploy/Caddyfile:14`);
the `worker` serves no HTTP (`docker-compose.yml:131`); the plan has one server
(`docs/plan/README.md:14`). There is no Redis and no LISTEN/NOTIFY in the code.

### Strategy

- The gate reads the policy from an in-process snapshot with a 15-second lifetime;
  when it expires, one request refreshes it while the others keep using the current
  snapshot.
- After a Super Admin's save commits, the same process refreshes the snapshot at once.
- `startsAt` and `endsAt` are compared with the clock on every request, so scheduled
  starts and ends do not wait for the cache.
- `app/support` and `app/landing` keep reading the database on each request as today
  (`appsettings.go:264`); only the gate uses the snapshot.
- With several API instances later, a change reaches the others within 15 seconds;
  Postgres LISTEN/NOTIFY can be added if that is ever too slow. Not part of P0.

### Fail-open, made visible

| Situation | Policy applied | Shown as |
|---|---|---|
| A refresh cannot read the database | the last good snapshot | `stale` |
| The process starts and cannot read the database | no block, no maintenance | `unavailable` |
| A key is stored invalid | that key is ignored | the key named |

Shown in three places:

1. **Tizim holati**: a new "Ilova siyosati" card using the existing `AdminStatusState`:
   `ok` (the last read succeeded; a snapshot older than 15 s is read again on the
   next request, the status page's included), `down` ("Versiya siyosati va tanaffus
   sozlamasi o‘qilmadi — HH:MM dan beri oxirgi to‘g‘ri qiymat ishlatilmoqda" or "…hech
   qanday siyosat qo‘llanmayapti"), `slow` (an invalid key, named).
2. **Tizim sozlamalari**: an "Amalda" line on the "Mobil ilova" and "Texnik tanaffus"
   cards from `effective`, so a saved "on" that is not in force is never mistaken for an
   active mode.
3. **Server log**: one entry per change of state — `app policy unavailable` (error) and
   `app policy restored` (info) — never one per request.

When the database is fully down the panel itself cannot work (admin sessions live in
it); `GET /api/health` reports that (`apps/api/internal/health/health.go`). External
alerting (SMS, e-mail) does not exist and is not part of P0.

## Admin panel UI

*Since W3 (`W3.md`) the page has four tabs and one save bar: the "Umumiy versiya" part is
the "Yangi versiya" card (no app name; the build number under "Qo‘shimcha"), each
platform's card holds its store link, the minimum version is shown while force update is
on (while it is off, a minimum still saved is said in one line), the confirmations of one save are shown together, and the maintenance times are typed
as kk.oo.yyyy ss:dd. What follows is the layout as P0 built it.*

The existing Tizim sozlamalari layout and card style (`apps/web/src/components/admin/settings-page.tsx`)
are kept; no menu item is added; the "Landing sahifa" card (the store links) is unchanged.

**"Mobil ilova" card**

1. A status line at the top: "Android: Chiqarilgan · 1.2.0", "iOS: Ko‘rib chiqilmoqda",
   "Amalda: siyosat ishlayapti".
2. **Umumiy versiya** (set apart by background): app name (Lookly, fixed), current
   version, build number with the note "Faqat ma’lumot uchun; yangilash qarorlarida
   ishlatilmaydi", release notes; its own Saqlash (E1).
3. **Android** and **iOS** (two columns on a wide screen, stacked on a phone): status
   (prominent), minimum version, "Majburiy yangilash" switch, the version offered on
   this platform ("—, holat chiqarilmagan" when not `released`), the store link
   read-only with "“Landing sahifa” kartasida tahrirlanadi"; each with its own Saqlash
   (E2, E3).

**"Texnik tanaffus" card**: enable switch, message, start and end times (optional,
shown in Tashkent time, sent as UTC), state badge (O‘chiq / Rejalashtirilgan / Faol /
Tugagan), the "Amalda" line, and the note "Faqat mobil ilovaga ta’sir qiladi; admin
panel va sayt ishlayveradi".

**Confirmation dialog** (the existing `dialog.tsx`) before: turning force update on;
raising the minimum while force update is on; enabling or scheduling maintenance. Plain
words, e.g. "1.0.0 dan eski Android ilovalar ishlamay qoladi. iOS’ga ta’sir qilmaydi."

**Admin role**: sees everything read-only, without save buttons.

**Tizim holati**: the Versiyalar card shows each platform's enforced minimum and its
source (panel or server setting); the new "Ilova siyosati" card.

## Flutter changes (later, agreed separately — decision 10)

- `X-Lookly-Platform` on every request and on error reports (`interceptors.dart`,
  `crash_reporter.dart`).
- `AppUpdateGate` reads `latestVersion`, `releaseNotes`, `storeUrl`; the forced update
  behaviour is unchanged.
- An optional update prompt (Yangilash / Keyinroq; "Keyinroq" hides it for that version
  for 3 days); it does not block and is not part of the router redirect.
- The store link from the server; the built-in Google Play link stays the fallback
  (`apps/mobile/lib/features/update/store_link.dart:10`).
- A maintenance gate and screen: message, expected end in Tashkent time, contacts from
  `app/support`, retry button and a check every 60 s; leaves when the mode ends.
  Priority: update screen > maintenance screen > everything else.
- `maintenance` in `api_error_code.dart`; the Dart client regenerated
  (`tool/openapi/generate_api.sh`).

## Files to change (at implementation)

- Contract: `docs/api/openapi.json`, then the generated Go server and Dart client.
- Go: `internal/appsettings/appsettings.go`, `internal/admin/settings.go`,
  `internal/admin/status.go`, `internal/httpapi/gate.go`, `request.go`, `server.go`,
  `server_admin_settings.go`, `admin_rules.go`, `internal/apierr/apierr.go`,
  `internal/app/app.go`, `internal/config/config.go`; one small new package for the
  policy snapshot.
- Web: `settings-page.tsx`, `status-page.tsx`, `src/lib/admin/types.ts`, `labels.ts`,
  `messages/uz.json`; `e2e/admin-settings.spec.ts`, `e2e/admin-status.spec.ts`.
- Docs: `docs/deploy/staging.md:144`, `docs/architecture/mobile-app.md:92`,
  `docs/release/mobile-device-test-plan.md` (A48), `GLOSSARY.md`, this file's State.

## Testing

**Gate (Go, the real handler and route table)**
- Android `force=on`, `cur < min` → 426; the same with `force=off` → 200.
- The Android policy does not affect iOS requests, and the reverse.
- `min` unset → 200; `cur = min` with another build number → 200.
- No or unknown platform: env empty → 200; env set → today's behaviour.
- A platform request is never checked against the env value.
- Web client → 200.

**Maintenance (Go)**
- Mobile, non-exempt route → 503 `MAINTENANCE` with `Retry-After` in range.
- Every exempt route, signed media included → 200; the signed media's signature and
  expiry checks still refuse a bad or expired link.
- Web (no mobile header) → 200 while maintenance is on.
- `startsAt` ahead → 200, then 503 once reached; `endsAt` past → 200; no `endsAt` → 503
  stays.
- An old app during maintenance → 426.

**Cache and monitoring (Go)**
- Refresh after the lifetime; immediate refresh after a save.
- Database error → last good snapshot, "Ilova siyosati" `down`.
- Start without the database → no block, `down`.
- An invalid stored key → ignored, `slow` with the key named.
- One log entry per change of state.
- Concurrent requests share one refresh (`go test -race`).

**Integration (PostgreSQL)**
- A refusal test for each of V1–V12, M2's new rules included.
- Super Admin 200, Admin 403, no session 401 on E1–E4 and M2.
- One audit entry per changed key with old and new value; none when nothing changed.
- E2 leaves the iOS keys untouched.

**Contract**
- The gate's table matches the contract; `MAINTENANCE` is documented on exactly the
  routes the maintenance step checks.

**Playwright**
- Super Admin saves: confirmation dialog, then the audit entry.
- Admin sees the cards read-only.
- The store link on the new card leads to the "Landing sahifa" card (the store links).
  *Since W3 (`W3.md`): each platform's card holds its store link; `admin-app-policy.spec.ts`
  and `admin-settings.spec.ts` test the tabs and the save bar.*
- The "Amalda" line and the maintenance state badge.
- Tizim holati shows the new card and the per-platform minimums.

**Flutter (later)**
- The platform header on requests and error reports.
- The optional prompt shown and not shown; "Keyinroq" for 3 days.
- Forced update unchanged.
- The maintenance screen on `MAINTENANCE`, with contacts; it closes when the mode ends.
- The session survives maintenance.

Not verifiable in a cloud session: a real phone and iOS (M6, device check A48).

## Implementation order

1. The owner approves this document.
2. A branch of its own for the admin work; the contract draft (`openapi.json`) reviewed
   with the owner.
3. **P0.1 (Go):** the keys and V1–V12, the policy snapshot, the per-platform version step
   in the gate, M3.
4. **P0.2 (Go):** maintenance mode, `MAINTENANCE`, the exempt routes.
5. **P0.3 (Go):** E1–E4, M1, M2, the Tizim holati parts.
6. **P0.4 (Web):** the two cards, the "Amalda" lines, the confirmation dialogs, Tizim
   holati, the Playwright specs.
7. Review (`lookly-code-review`), security gate (`lookly-security`), stage gate
   (`lookly-workflow`).
8. **P0.5 (Flutter):** after the other session's work, agreed separately.
9. **Production:** only with the owner's separate go-ahead; once a build that sends the
   platform header is in production, `LOOKLY_MIN_APP_VERSION` is emptied, and removed
   later.

Steps 3–6 do not need the Flutter work: the current build (`0.1.0+1`) sends no platform
header and keeps today's behaviour, ignores the new response fields, and treats an
unknown error code as `unknown`.

## Security and compatibility

- The version and platform headers are a courtesy, not a security control: any caller
  can claim any value (as in M7).
- Accidental blocking is prevented by: no block while `forceUpdate` is off; V5–V8 and
  V11; invalid stored values ignored; the last good snapshot on a database error; the
  confirmation dialogs; the "Amalda" line and the "Ilova siyosati" card.
- Self-lockout is prevented: every admin route, health, refresh and logout are exempt
  from maintenance.
- No secret is sent to the app: M3 carries only the fields listed above.
- Every change is audited through the existing `setting.changed` entries.

## Out of scope

- Separate version numbers for Android and iOS.
- Reading versions or release states from Google Play or the App Store automatically.
- Google Play's in-app update API.
- Maintenance for the website or other clients.
- Redis, or LISTEN/NOTIFY.
- External alerting (SMS, e-mail) for the policy state.
- Feature flags and remote configuration beyond the fields above.

## State

- **P0.1–P0.3 (Go):** `appsettings` (the keys, each value's rule, `PolicyFrom`, the
  rules between values `Violations`, `StoreLinkMatchesApp`), `apppolicy.Cache`, the
  gate's per-platform version step and maintenance step (`maintenanceExempt`),
  `MAINTENANCE` (503), `GET /api/v1/app/version` extended, E1–E4, M1, M2, the
  settings' cross-key check under the lock (`admin/settings_policy.go`), Tizim
  holati's "Ilova siyosati" and per-platform minimums. Tests: `mobileapp_test.go`,
  `apppolicy_test.go` (race), `httpapi/apppolicy_test.go` (the gate, the contract's
  503 documentation), `admin_app_policy_integration_test.go` (PostgreSQL: saves,
  rules, audit, roles, the gate following a save at once, maintenance end to end).
- **P0.4 (web):** `app-policy-cards.tsx` (Mobil ilova, Texnik tanaffus),
  `lib/admin/app-policy.ts` (confirmations, Tashkent-time boxes), Tizim holati's card;
  unit tests and `e2e/admin-app-policy.spec.ts`, `admin-status.spec.ts`,
  `admin-settings.spec.ts`.
- **Review (two fresh reviewers, standards and spec):** fixed: the cache's read is
  claimed under the same lock as the expiry check (no request waits behind a read in
  progress), a loader that panics is a failed read, a save's refresh is not cut short
  by its request; V10-future keyed by its value (an ended maintenance could be saved
  with another past end); V12 checked only for a link that changes; the build limit in
  one constant; tests for the status card's states and for signed images during
  maintenance (valid, bad and expired links). Left as they are, with the reason: the
  panel's offered-version rule mirrors the server's for display only (unit-tested);
  the panel shows the server's refusals rather than repeating V1, V5–V11 before
  saving.
- **P0.5 (Flutter):** built (owner's go-ahead, 2026-12-06). `X-Lookly-Platform` on every
  request and on error reports (`client_platform.dart`, `interceptors.dart`,
  `crash_reporter.dart`); `AppPolicyRepository` reads the whole version answer;
  `AppUpdateGate` reads `latestVersion`, `releaseNotes`, `storeUrl` (forced update
  unchanged); `storeLinkFor` takes the owner's link only on that platform's store host,
  else the built-in Google Play link; the optional update sheet (`OptionalUpdateOffer`,
  `OptionalUpdatePrompt`; "Keyinroq" 3 days per version in `atlas.update.later.v1`);
  `ApiErrorCode.maintenance`, `MaintenanceGate` (on at the first MAINTENANCE, from any
  request or from sign-in and registration) and `/maintenance` (message, end in Tashkent
  time, contacts, "Qayta tekshirish", a check every 60 s; the user's data is read again
  when it ends, but today's outfit and its candidates are kept: no new AI call); priority
  update > maintenance > the rest, and the optional sheet never covers either (closed by
  the router, it puts nothing off). Review notes left as they are: the onboarding check
  treats a MAINTENANCE answer like being offline (only that run, only for a user without
  the local marker); the update screen keeps the store link of the start check when the
  minimum is raised mid-run (the link is still checked); the 60 s check has no jitter (as
  specified); `maintenance.startsAt` is not read by the app (nothing shows it). Design notes:
  `docs/architecture/mobile-app.md`. The Dart client already matched the contract
  (`tool/openapi/generate_api.sh --check`). Not verified: a real phone, iOS, and the app
  against a server in maintenance (device checks A48–A50).
- **Production:** not deployed (decision 11).
