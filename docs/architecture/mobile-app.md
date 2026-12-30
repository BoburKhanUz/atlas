# Lookly mobile app (Flutter): architecture

The native app in `apps/mobile` is the primary Lookly product UI for Android and iOS. The Go service (`apps/api`) is the only API; the Next.js app (`apps/web`) is the website and the admin panel.

The app consumes the backend only through the published contract:
- `docs/api/openapi.json`: OpenAPI 3.1 for the 82 operations (the user API and the admin API), request and response schemas, and error codes per status (`x-error-codes`).
- `docs/architecture/sessions.md`: the session model, mobile mode and error codes.
- `docs/api/client-recovery-vectors.json`: session recovery rules (vectors V01–V09, each with its `mobile` instruction).
- `docs/architecture/media.md`: upload rules, variants and signed URLs.

The app never invents an endpoint, field or session rule. A contract gap is reported and fixed in the backend first.

Toolchain: Flutter 3.47 (stable), Dart 3.13. Material comes from the standalone `material_ui` package, which is the package `go_router` 18 builds its pages with. The app never imports `package:flutter/material.dart`; mixing the two would create two separate `Theme` types.

## Folder structure

Code is organised by feature. What two features need lives in `core`; features meet only in `app`. There are no use-case classes, repository interfaces that have only one implementation, or dependency-injection containers. Riverpod providers do the wiring.

```
apps/mobile/
  lib/
    main.dart                  entry: validate AtlasEnvironmentConfig, start ProviderScope
    app/                       app root, router, tab shell, Home (composition of the features)
    core/
      config/                  AtlasEnvironmentConfig (environment, URL, logging, timeouts, retry)
      design/                  tokens (colours, spacing, radii, motion), typography, ThemeData
      widgets/                 shared UI: buttons, cards, skeletons, empty, error and offline states
      logging/                 redacting logger (silent in release), crash reports to our server
                               (Android: also crashes outside Dart, kept by android/…/CrashRecords.kt)
      network/                 Dio + interceptors, ApiFailure + error mapper, retry, connectivity
      weather/                 location permission, current weather, weather card (Home, outfits, stylist)
      profile/                 profile data, onboarding choices, the one profile repository
      catalog/                 outfit and wardrobe labels, the occasion list
      media/                   image pipeline, photo picking, item thumbnails
      legal/                   legal texts, consent gate and checkbox, the two AI consents
      navigation/              route paths (AtlasRoutes); the router is in app
      app_policy/              feature switches, maintenance, minimum version
      support/                 support contacts and links
      analysis/ format/ text/  confidence bands; date and phone formats; Uzbek text normalisation
      time/ links/ domain/     refresh throttle; link launching; list equality
      ai_report/     (R4)      "Shikoyat qilish": the report of an AI text, its sheet, button and mark
      subscription/  (B11)     the user's Premium (GET /subscription), the paywall offer button
      session/       (3.3)     token store (secure storage), refresh coordinator (recovery vectors),
                               the per-user local keys removed on account deletion
    features/
      auth/          (3.3)     sign-in by a code to a phone number or an e-mail address
      onboarding/    (3.4)     gate (who sees it), steps, one PATCH /profile on Finish
      wardrobe/      (3.5–3.6) list, add (camera/gallery/upload), item detail and edit
      outfits/       (3.7)     generate, list, detail, save, feedback (implemented)
      stylist/       (3.8)     conversations and chat (implemented)
      profile/       (3.9)     profile, preferences, colour profile, account deletion (implemented)
      legal/                   consent step, "Roziliklar" and legal document screens
      intro/ update/           first-launch slides; the update screen and prompt
      maintenance/ about/      the maintenance screen; the about page
      premium/       (B11)     the paywall, store purchases (ADR 0019), restore, the trial, the
                               profile's Premium entry
      <feature>/data           API calls; maps the generated models to the feature's domain models
      <feature>/domain         plain Dart models and pure rules of the feature
      <feature>/presentation   screens, widgets, controllers (Riverpod Notifiers); never atlas_api
                               (a feature never imports another feature or app: shared code is
                               in core, composition in app; test/app/cross_feature_imports_test.dart)
  packages/atlas_api/          client generated from docs/api/openapi.json (never edited by hand)
  tool/openapi/                generation pipeline (prepare spec → openapi-generator → build_runner)
  config/                      --dart-define files per environment (no secrets)
  test/                        unit and widget tests, mirroring lib/
  integration_test/  (3.10)    on-device tests against a real backend
```

The folders marked with a phase are created in that phase, not as empty placeholders.

## State management: Riverpod 3 (`flutter_riverpod`)

- **Why Riverpod:**
  - Compile-safe dependency wiring (the API client, token store and config are providers), with test overrides through `ProviderScope(overrides: …)`.
  - Async state (`AsyncValue`) maps directly onto loading, data and error UI.
  - No `BuildContext` is needed in non-UI code such as the refresh coordinator.
  - It is widely used and maintained.
- **Rules:**
  - Plain providers and `Notifier`/`AsyncNotifier` classes; no code generation.
  - Screen state lives in the feature. App-wide state (config, session, connectivity, weather, the consent gate, the profile) lives in `core`.

## Routing: `go_router` 18

- **Tab shell:** `StatefulShellRoute.indexedStack` with five branches: Home, Wardrobe, Outfits, Stylist, Profile. Since M5 the bar is `LooklyTabBar` (`lib/core/widgets`): a capsule of translucent white floating above the bottom edge (`Scaffold.extendBody`), the current tab a lavender pill with its icon and label in violet, the others grey-violet (`AtlasColors.tabInactive`); the icons are Lucide's house, shirt, layers, sparkles and user-round at 24 pt (owner, 2026-12-02; Lucide has no hanger), drawn from the official SVG path data by `LucideIcon` (`lib/core/widgets/lucide_icon.dart`, ISC licence in `assets/licenses/lucide.txt`, listed on the licences page) — no icon package or font. Since M5.20 every line icon in the app is Lucide's (a chosen state uses a filled variant: the like and dislike thumbs, the saved bookmark), and `test/core/design/icons_rule_test.dart` fails on any Material or Cupertino icon or framework widget that draws one; Home's sparkles are the mockup's solid stars (`SparkleCluster`); each tab as wide as its label needs, so no label shrinks at the normal text size; the bar and the offline banner stand on the page background from a short fade above them to the bottom edge, so no page content shows beside or under them (UI/UX phase 1); pages leave that much room at their bottom; `AtlasPage` lifts its floating button above the bar and, where the page asks for it (`fabBackground`: Wardrobe only), puts the page background behind the button, faded in from above it, so the clothes pass under the background rather than under the button and taps on it reach nothing hidden; with high contrast the capsule is opaque white. Each tab keeps its own navigation stack and scroll position, and re-tapping the active tab returns to its root.
- **Guard (3.3/3.4, M7, P0.5, implemented):** pure functions in `lib/app/router.dart`, with the router listening to `SessionController`, `ConsentGate`, `OnboardingGate`, `AppUpdateGate`, `MaintenanceGate`, `IntroGate` and `SignInEntryGate`.
  - `appRedirect` first: an app the server no longer serves (`AppUpdateGate`) → `/update`, from everywhere and for good; then, while the owner's maintenance mode is on (`MaintenanceGate`), `/maintenance`, signed in or not; then, for a signed-out user on an install that has not shown them (`IntroGate`), the intro slides `/intro` (the splash while the marker is read); otherwise `authRedirect(AuthState, ConsentStatus, OnboardingStatus, location)` decides (and `/update`, `/maintenance` and `/intro`, when not due, are left as the splash is).
  - `AuthRestoring` → `/splash`.
  - `Unauthenticated`, `SessionExpired` and `Authenticating` → the first sign-in screen (or one of the other sign-in pages: the two steps by phone, `/phone` and `/phone/code`, by e-mail, `/email` and `/email/code`, and through Telegram, `/telegram` and `/telegram/code`). The first screen is the number `/phone` while the owner's switch "SMS orqali kirish" is on, otherwise the address `/email` while the server can mail codes, otherwise `/telegram` while only the bot signs in (TG2), otherwise the closed sign-in `/sign-in/closed` (R3, AU). `SignInEntryGate` (`lib/app/sign_in_entry_gate.dart`) waits once per start: the splash waits for the first version answer (`AppUpdateGate.firstCheck`) at most 3 s; with no answer no way in is known yet and the closed screen says so and asks again. The same wait covers looking for a sign-in through Telegram that an earlier run left (below): while it goes on, signed out opens on `/telegram/code`. Afterwards the signed-out home follows the switches, but a switch turned on later moves nobody who is already on a sign-in page; one turned off takes the user off that channel's screens (M8). `/phone` is a root route, so back on it leaves the app; system back on `/email` returns to `/phone` while SMS is on. The addresses of the removed password screens (`/login`, `/register`, `/forgot-password`) lead here like any unknown one.
  - `Authenticated`, `Refreshing` and `LoggingOut` → first the consent decision:
    - consent `none`/`checking` → splash;
    - consent `required` (the legal texts changed, or the account has no birth date or one under 18) → `/consent`; only the legal documents and `/profile/delete` stay open from there;
    - consent `notRequired` → the onboarding decision: `checking` → splash; `required` → `/onboarding`; `notRequired` → the shell, kept away from splash, auth screens, onboarding and `/consent`.
  - A refresh never navigates. Only a session that ended leads to sign-in, so there is no Login → refresh → Login loop. Tests check that every redirect target is stable.
- **Tab shell behaviour (3.4):**
  - Re-tapping the active tab returns it to its root, and its `AtlasPage` scrolls to the top (`TabReselect`; it jumps when reduced motion is on).
  - Android back pops inside a tab first. On another tab's root it goes to Home; on Home the app exits.
- **Full-screen routes (from 3.5):** `atlasFullScreenRoute(path:, builder:)` defines a top-level route.
  - It lives on the root navigator and covers the bottom bar.
  - It is opened with `context.push(path)`; back returns to the tab exactly as it was.
  - The auth redirect applies to it like any other route.

## Adults only, and the two AI consents (A1)

Rules: `docs/plan/A1-adults-and-consents.md`, ADR 0024. The server decides; the app explains.

- **Age:** the consent step needs a birth date (`lib/core/profile/birth_date_field.dart`, `birth_date_rules.dart`: 18 today in Tashkent). The field is neutral: it asks for the date without saying which dates pass, and the wheels' starting place is not an answer ("Tayyor" waits until one is turned). A date under 18 is asked about once (`confirmBirthDate`); confirmed, nothing is sent and the phone takes no other date for 24 hours (`AgePause`, `lib/core/profile/age_pause.dart`: only the time of the refusal is kept, in secure storage; the consent step looks again when it opens and when the app comes back to the front). Signing in stays open for existing accounts; a new account meets the same pause on the consent step. Clearing the app's data ends the pause: it stops a quick second try, not someone determined.
- **AI consents:** `aiConsentsProvider` (`lib/core/legal/ai_consents_controller.dart`) holds the server's answer to `GET /api/v1/consents`: AI processing and sending abroad, each given and withdrawn on its own. They are asked for before the first AI function, not on the consent step (owner decision, 2026-12-29: it keeps one box), and changed on Profile → "Roziliklar" (`/profile/consents`); withdrawing asks first. They are read again when that page opens and after changed texts are accepted.
- **Before the AI functions** (taking or sending a garment's photo, a chat message, their retries) `ensureAiConsents` asks for what is known to be missing in a sheet; a first read still running is waited for, at most 3 s. Not known (offline) is not "missing": the request goes out. `403 AI_CONSENT_REQUIRED` keeps what the user made, says where the consents are, and has them read again (`aiConsentRefusalsProvider`), so the next try asks.

## Changed legal texts (re-consent)

- **Who sees it (`ConsentGate`, `lib/core/legal/consent_gate.dart`):** asked once per signed-in user with `GET /api/v1/auth/me` (`consentRequired`, `ageStatus`). After an explicit sign-in the splash waits for the answer (at most 6 s); a session restored on a cold start goes straight in and the check runs in the background (and any `CONSENT_REQUIRED` refusal turns the gate on), so opening the app never waits on the network.
  - A failed check or a 6 s timeout lets the user in: the server refuses every other request with `CONSENT_REQUIRED` until the texts are accepted, and `AtlasApiClient` reports any such answer (`RefusalSignal`, `consentRefusalsProvider`), which turns the gate on wherever the user is.
- **The screen (`/consent`):** the documents, the birth date when the account has none, the required box (the texts and being 18 or older), "Qabul qilaman" (`POST /api/v1/legal/consent` with the version the links showed), "Chiqish", and "Rozi emasman — hisobni o‘chirish" (account deletion, which the server allows without the consent). An account whose date is under 18 (`ageStatus` `under_age`) is only offered signing out and deletion.
- **When:** the backend raises `legal.MinConsentVersion` (`apps/api/internal/legal/legal.go`) for a change that needs new consent.

## An app older than the server serves (M7, implemented)

- **The version:** every request carries `X-Lookly-App-Version` (`atlasAppVersion` in `lib/core/config/build_info.dart`, kept equal to `pubspec.yaml` by a test) and `X-Lookly-Platform` (`android` or `ios`, `lib/core/config/client_platform.dart`; also on error reports; a caller cannot replace either). The server has a per-platform policy the owner sets in the admin panel (docs/plan/P0-app-policy.md), and `LOOKLY_MIN_APP_VERSION` for requests that name no platform; a mobile request from an older app is answered `426 APP_UPDATE_REQUIRED`, except the session's refresh and sign-out (so the user stays signed in through the update), health, the contract, signed images, error reports and the version endpoint itself (docs/plan/M7.md, M5.1).
- **Who sees it (`AppUpdateGate`, `lib/features/update/app_update_gate.dart`):** at start it asks `GET /api/v1/app/version` (which answers every app) and compares the minimum with this app's version by the server's rule (`lib/core/config/app_version.dart`); any `APP_UPDATE_REQUIRED` answer of any request (`RefusalSignal`, `updateRefusalsProvider`) turns it on too, and it asks again for the version to show. On, it stays on. A failed check never blocks.
- **The screen (`/update`, M5 to the owner's mockup):** the illustration, "Yangi versiya chiqdi", "Yangilash" (opens the store with `url_launcher`; a launch that fails names the store) and "Versiya <this> → <needed>". Full-screen pages built around an illustration share `IllustratedPage` (`lib/core/widgets`); on a small phone with large text the page scrolls and its edges fade (`FadedEdges`), so the button below the fold is seen to be there. The store link is the one the owner set for this platform (`storeUrl` of `GET /api/v1/app/version`), used only when it is an https link on that platform's store host (`play.google.com`, `apps.apple.com`) with no port or user, printable and at most 2048 characters (`storeLinkFor`, `lib/features/update/store_link.dart`); otherwise Android falls back to the built-in Google Play link, and iOS, with no link, names the App Store without a button (an iOS release gate).
- **An update that is offered, not required (P0.5, `OptionalUpdateOffer`, `lib/features/update/optional_update_offer.dart`):** the same answer names the released version (`latestVersion`) and its notes. When it is newer than this app and the app is still served, a sheet once the main tabs are up (`OptionalUpdatePrompt` around the shell's body, so never over sign-in, onboarding or the update screen) shows "Yangi versiya tayyor", "Versiya <this> → <released>", the notes (or a short default) and "Yangilash" / "Keyinroq". It is shown only while the tabs are the current page, so never over the update or maintenance screen; when the router leaves the tabs for one of them, the sheet goes with them and nothing is put off (it is offered again on the way back). "Yangilash" opens the store (the same link rule) and hides the offer until the app restarts; "Keyinroq", or the user closing the sheet any other way (a tap outside it, a swipe down), hides that version for 3 days (`atlas.update.later.v1` in the secure key-value store: the version and the time; a newer version is offered at once). No store link → no offer. It is not part of the router and never blocks.

## The maintenance mode (P0.5, implemented)

- **Who sees it (`MaintenanceGate`, `lib/features/maintenance/maintenance_gate.dart`):** off until a request is answered `503 MAINTENANCE` (`maintenanceRefusalsProvider`, reported by `AtlasApiClient` and by the session's sign-in). Then the gate reads the mode's message and expected end from `GET /api/v1/app/version` (`maintenance`), which maintenance never refuses. MAINTENANCE is not retried automatically. The session is never touched: refresh is exempt on the server, and a 5xx at refresh keeps the session.
- **The screen (`/maintenance`):** a wrench on a soft circle, "Texnik tanaffus", the owner's message (or the standard text), "Taxminiy tugash vaqti: <day>, <hh:mm> (Toshkent vaqti)" when an end is set (`tashkentDayTime`, UTC+5 whatever the phone's zone), "Qayta tekshirish" (says whether the mode still lasts or the check failed) and, when the owner set any, the contacts of `GET /api/v1/app/support` (exempt too). While it shows it checks every 60 s. When the server says the mode is over the gate turns off, the router leaves the screen as it leaves the splash, and `userDataReloadsProvider` is bumped: the controllers that hold the user's data (wardrobe list, weather, profile, colour profile) start over, as at a new start, so nothing that failed during the mode stays on screen (one that nothing shows is read again when its screen opens). Generation does not start over: today's outfit, the candidates and their marks are kept (a user's request may have cost an AI choice); only an automatic request for today's outfit that met the mode is made once more.
- **Priority:** update screen > maintenance screen > everything else (`appRedirect`); the optional update sheet never covers either.

## Sections the owner switches off (P1.4, implemented)

- **What can be switched off:** the stylist (new messages) and the colour profile, in the admin panel, for both platforms at once. The server then refuses `POST /api/v1/stylist/chat`, and every colour-profile request but DELETE, with `503 FEATURE_DISABLED` ("Bu bo‘lim vaqtincha ishlamayapti.", never retried); past conversations stay readable. The colour profile ships off and needs the server's own flag too (`docs/ai/color-profile.md`). The panel's switches for the AI in the garment analysis and in outfit generation change nothing in the app: the server falls back to its non-AI analysis and engine.
- **What the app knows (`FeatureSwitches`, `lib/core/app_policy/feature_switches.dart`):** the stylist on, the colour profile and both ways to sign in off, until the server says otherwise. Every answer of `GET /api/v1/app/version` updates it (`features`; a field absent from an older server keeps that default), whoever asked (the start check, the maintenance checks), so it costs no request of its own. A `FEATURE_DISABLED` refusal switches that section off at once (`ChatController.send`, `ColorProfileController`'s read, `SelfieAnalysisController.analyse`, even when the screen was closed meanwhile); an "on" answer that arrives within 30 s of that refusal is not believed (it may have been read before the switch); the section waits for the next check. While a section is off and one of its screens is showing (`FeatureRecheck`, `lib/core/app_policy/feature_recheck.dart`, wraps the stylist list, the chat, the colour profile and the selfie page in the router), it is asked about at once and then every 30 s, so the section comes back without the user doing anything; a tab in the background or a screen under another page (ticker mode off) asks nothing until it is in front again, and neither does any screen while the app itself is not in front. The stylist list's load and pull-to-refresh and the colour profile's pull-to-refresh ask too. All asks share one throttle: the next is due 30 s after the last one went out (or the last answer from another check arrived), never two at once; a device clock set back does not make it wait. A screen whose own section is on asks nothing, whatever the others are. The two ways to sign in are asked about by their own screens (`SignInWaysRecheck`, below).
- **What the user sees:** the section stays in place. The amber notice "Bu bo‘lim vaqtincha ishlamayapti." and its action disabled: "Yangi suhbat" / "Suhbat boshlash", the chat's input, occasion pills, suggestions and send; the selfie page's two pills, "Qayta urinish" and "Qayta tahlil qilish". Conversations stay readable with their history. The colour profile is not: while it is off the app reads nothing of it (`ColorProfileController`), the profile's card says so, its page shows the notice and the trash that deletes an earlier one, the completion card counts four steps instead of five, and onboarding promises no selfie. Home's stylist card still opens a new chat, which shows the notice. The chat's draft stays readable and can be copied (the input is read-only, not disabled). A refused message keeps its draft and shows no error besides the notice; a refused confirmed re-send of a message whose outcome was unknown stays unknown, and once the stylist is back the next confirmed re-send repeats it with the same Idempotency-Key. A refused selfie, or one whose photo was still being prepared when the section went off, is dropped unsent and the page is back at its start, under the notice; a failed or unknown analysis shown while the section goes off shows the notice above its disabled button.

## Signing in by a code, and the sign-in methods (M8, AU, implemented)

Spec: `docs/plan/AU-one-sign-in.md` (its "App" section) and `docs/plan/M8.md`; the server side also in `docs/plan/B9.md`. There is no password and no registration page in the app: a number or an address gets a code, and a new one passes the consent step.

- **The switches:** `features.smsSignIn`, `features.emailSignIn` and `features.telegramSignIn` of the version check (`AppFeature`), all off until the server says otherwise (an older server does not name the later ones). What is off is not offered: no button to it on the sign-in, no action for it in the profile. So that one failed check or one refusal does not hide a way until a restart, the first sign-in steps and "Kirish usullari" (wrapped in `SignInWaysRecheck`, `lib/core/app_policy/sign_in_ways_recheck.dart`) ask again while a way they offer is off (Telegram only on the sign-in), when they come to the front and when the app does: under the sections' throttle (30 s, never two at once; the first ask is not held back while the server has never answered), with no timer. `featureCheckProvider` says whether the server has ever answered and why the last recheck failed. A `FEATURE_DISABLED` answer to a code request switches that channel off at once; when it goes off, from that answer or from any later version check, the screen on top leaves (`leaveWhenSwitchedOff`), with a snackbar saying so: sign-in to the first step of a way that is on, or to the closed screen when none is; linking to "Kirish usullari".
- **The closed sign-in (`/sign-in/closed`, `SignInClosedScreen`):** no way is on, or the server has not said. It says which ("Kirish hozircha yopiq", "Ulanib bo‘lmadi" or "Ulanmoqda…"), offers "Qayta urinish" and the support contacts, asks the version check when it opens, on the button and when the app comes back to the front, and is left by itself as soon as a way in is known.
- **Shared parts (`lib/core/contact_code/`):** `ContactChannel` (phone, e-mail) names what differs: the switch, the refusals, the form a contact is sent and shown in. `ContactCodeFlow` is one autoDispose notifier per use and channel, shared by its two pages (the first step stays under the code step). It holds the number or address, the countdown to the next code (the server's `resendAfterSeconds`; after `SMS_UNAVAILABLE` or an answer that never came 60 s), and what to show. The same contact asked again during the countdown reopens the code step without a new code, keeping its note; another starts afresh, and an ended code is not reopened. A `RATE_LIMITED` answer to a send sets the countdown; one to a check (too many wrong codes from this address) only says how long to wait. Errors: `PHONE_CODE_INVALID`/`EMAIL_CODE_INVALID` mark the boxes red with the server's text (it counts the tries left), typing clears the mark; `PHONE_CODE_EXPIRED`/`EMAIL_CODE_EXPIRED` empty the boxes; `ACCOUNT_BLOCKED` shows the support contacts and stays while typing; `RATE_LIMITED` says how long to wait (rounded up: soniya, daqiqa, soat); `SMS_UNAVAILABLE`, or a request whose answer was lost after it may have gone out (`ApiFailure.mayHaveArrived`: no answer in time, a connection that broke after it was open, a gateway's 502 or 504, a success nobody can read; not a connection that never opened, nor a token refresh that failed first), still opens the code step, says a code may arrive late, and says "kod so‘raldi" rather than "kod yubordik"; a field error on `phone` or `email` (or else the first field error) is shown in the notice above the field. `MAINTENANCE` opens the maintenance screen as for any request. The two views (`ContactEntryView`, `CodeEntryView`) block back while a request runs: each request ends within the network timeouts. Numbers: `uz_phone.dart` (`lib/core/format/`) takes the nine digits after a fixed `+998` in any usual grouping, a pasted `+998…` or `998…` included; anything longer or another country is refused, never cut.
- **Sign-in (`lib/features/auth/`):** `SignInScreen` and `SignInCodeScreen`, one pair for both channels. The first step follows the owner's mockup `design/m8-phone-sign-in.jpg`: the Lookly logo, a picture (`PhoneSignInArt` for the number, the envelope for the address, both decorative), the title, the field (`PhoneNumberField` or `EmailAddressField`; no visible label, read as "Telefon raqami" or "Email"), and the mockup's block buttons (`LooklyBlockButton`: violet "Kod olish", and under "yoki" the outlined way to the other channel while it is on) on an even lilac-white ground (`AtlasColors.signInGround`), with near-black text and a neutral grey (`AtlasColors.signInQuiet`) for the subtitle and the legal line. In front of the number are "+998", a small arrow and a full-height divider (the arrow opens the "Davlat kodi" sheet: Uzbekistan only, `showCountryCodes`). The typed number and "+998" shrink (their font size, not the text scale, so an error under the field keeps the phone's size) to stay whole on a narrow phone at large text. The right code signs in through `SessionController.signInWithPhone` or `signInWithEmail` (`POST /api/v1/auth/phone/verify`, `/auth/email/verify`, unsigned): an existing account goes home, a new one (201) through the consent screen like any account without consent. A sign-in already running wins: the code is not sent. While a code is being asked for the links of the legal line do nothing, as the answer opens the code step and would close the document.
- **Sign-in through Telegram (TG2, `lib/features/auth/`; spec "TG2 design" in `docs/plan/TG-telegram-bot.md`):** `TelegramStart` is the button "Telegram orqali kirish" on the first sign-in screen; `TelegramSignInScreen` is that button alone, while it is the only way. `TelegramStepsScreen` shows the step of `TelegramSignIn`, the one notifier that holds the attempt: the bot's code, the explanation of the one SMS, its code, not linked, over. The SMS code is `TelegramProofFlow`, a `ContactCodeFlow` for a number only the server knows (`requestShared`), which deals with some refusals itself (`takes`). Both code steps are drawn by the shared `CodeStepView`. Codes are checked by `SessionController.signInWithTelegram` and `signInWithTelegramSms`, on the same path as the other sign-ins, so the consent step follows as there. The attempt is kept by `TelegramAttemptStore` (below) and deleted when the user signs in by any way, it expires or is used up, is started again or left, the account is blocked, or Telegram sign-in goes off (one left by an earlier run waits for the first answer about the switches). Its deadline is `expiresInSeconds` from the answer of `start`, and ten new minutes from `TELEGRAM_PROOF_REQUIRED`. Its passing is looked at only while no request about the attempt runs. A step that replaces another on that page is announced to a screen reader. Only `https://t.me/<bot>?start=<attempt id>` is opened.
- **The sign-in methods (`lib/features/profile/`):** Profile → "Kirish usullari" (`/profile/sign-in`, `SignInMethodsScreen`): a card each for the number and the address, with its value or "Ulanmagan" and, while the server can send that channel's codes, "Ulash" or "O‘zgartirish" (`/profile/phone`, `/profile/email` and their `/code`). While the server has never said what it can send, the page shows loading, or the failure with a retry (not held back), in place of the cards; when a later ask fails, the cards stay under a banner with a retry. The right code links or replaces it (`POST /api/v1/profile/phone/verify`, `/profile/email/verify`), the profile is read again and the user is back on "Kirish usullari" with "Telefon raqami ulandi." or "Email tasdiqlandi."; a failed re-read does not undo that, the profile loads again. When the answer to the check is lost, the profile is read too: showing the number or the confirmed address, it is linked; otherwise the failure is told on the code step. A contact of another account (`PHONE_IN_USE`, `CONFLICT`) is told on the code step, where it can be changed. Nothing can be unlinked. An address the server calls unconfirmed (`emailVerified` false) says "Tasdiqlanmagan" and adds "Tasdiqlash" (`/profile/email?confirm=true`, the address filled in). The account's first confirmed address asks for the consent step again (AU); its own, unlike another in its place, also takes the number off, so with a number the first step says so before a code is asked for while its own address is typed (`ContactEntryView.noticeWhen`). The re-read profile is then refused with `CONSENT_REQUIRED`, the gate opens "Yana bir qadam", and passing it opens Home and reads the user's data again (`userDataReloadsProvider`).
- **The proof before a method changes (AP, `lib/features/profile/`; spec `docs/plan/AP-account-protection.md`):** the flows that link, replace or unlink run each such request through `MethodProofGate.proven`. On `METHOD_PROOF_REQUIRED` the gate holds the request; the page of the change that is on top (`openMethodProof`) opens `MethodProofScreen` (`/profile/proof`), which reads `GET /api/v1/profile/method-proof`, lets the user pick the number or the address and checks the code (`MethodProofFlow`, a `ContactCodeFlow` whose contact only the server knows). Proven, the page closes and the request is sent again, once; left, or with no page of the change on screen, the refusal is shown as any other. A check whose answer was lost asks the server whether a proof is still needed. "Boshqa qurilmalardan chiqish" is `SignOutOthersCard` on "Kirish usullari" (`POST /api/v1/profile/sign-out-others`).
- **The profile's Telegram (TG3, `lib/features/profile/`; spec "TG3 design" in `docs/plan/TG-telegram-bot.md`):** `TelegramScreen` (`/profile/telegram`) shows the account of `TelegramLinkController` (`GET /api/v1/profile/telegram`, read per user, again when the page opens, when the app comes back to it and on the profile's pull-to-refresh) and, while one is being linked, the step of `TelegramLinkFlow`. The controller saves the settings one request at a time (a choice made meanwhile is sent after it, the last one alone) and reads the account again when an answer was lost, on `CONFLICT` (nothing is linked) and on `TELEGRAM_LAST_SIGN_IN`. The flow keeps its attempt in `TelegramLinkAttemptStore` (below), watches its time as the sign-in does, and opens only `https://t.me/…?start=ln_…`. `TelegramLinkResumer` (`lib/app/`, around the tabs) opens the page again when an earlier run of the app left an attempt. `AppFeature.telegramNotifications` hides linking and the profile's row, but not an account that is linked. The two Telegram flows share `AttemptStore` (`lib/core/session/`), `telegramUrl` (`lib/core/links/`), `NumberedSteps` and `CodeStepView`.
- **Birth date in the profile (M8.4):** the profile editor's "Tug‘ilgan sana" card uses the consent step's field (`lib/core/profile/birth_date_field.dart`, `titled`); the date goes in the editor's one PATCH only when its day changed; it can be changed, not cleared (A1). Under 18 today in Tashkent is refused before sending. The birth date is the fifth step of the profile's progress.

## Premium (B11, implemented; real store purchases not yet tried)

Spec: `docs/plan/B11.md`; the store plugin: ADR 0019.

- **What the app knows (`SubscriptionController`, `lib/core/subscription/`):** `GET /api/v1/subscription` once a user is in (the tab shell keeps it, `PremiumKeeper` in `lib/app`); again when the paywall opens (nothing can be bought or started until that answer is in), on the profile's pull to refresh, after a purchase, trial or restore refusal that says it changed, after any server-side failure of a restore (what the server applied before it stopped stays), and, unless it was read in the last 30 seconds, when the app comes back to the screen and when any request is refused `PREMIUM_REQUIRED` or `WARDROBE_LIMIT_REACHED` (the API client reports those, `premiumRefusalsProvider`): a trial may have ended, payments may have been switched on, Premium may have been bought on the website. Every purchase, trial and restore answers the entitlement, which replaces it. Not read while signed out; an answer started for an earlier user, before the maintenance mode ended, or before a purchase, trial or restore answered, is dropped (and does not count as a fresh read); what was known is kept while it is read again, so nothing of Premium flickers. Unknown, or `paymentsEnabled` false, counts as payments off: nothing is offered or sold and the store is untouched, as before B11; only a Premium that still runs shows (the profile card and the paywall, with its end date).
- **The offer (`PremiumOfferButton`):** "Premium’ni ko‘rish" opens `/premium` (a modal page) where a Premium-only refusal used to be a dead end: `PremiumStateView` (colour profile, calendar), the wardrobe balance's lock, a full free wardrobe (one upload, a batch), the selfie's refusal and "Bugun kiydim" (its snackbar). Only while payments are on and the user is free; never a website link or price (store rules).
- **The paywall (`lib/features/premium/presentation/paywall_screen.dart`):** the violet card with the user's Premium and its end date while it runs, what Premium gives (the server's `premiumFeatures`, then each AI limit Premium raises, against the user's free limit), the monthly and yearly plans with the store's own prices for the server's product ids (`StoreOffersController`), "Obuna bo‘lish", the trial ("7 kun bepul sinab ko‘ring", the days from the server's `trialDays`) while `trialAvailable` (`POST /subscription/trial`), "Xaridlarni tiklash", the store's subscription terms and the legal documents. The result of each step is announced (a live region): green for Premium gained, the amber notice for anything else.
- **Buying (`PremiumPurchaseController`):** the store's sheet with the user's `storeAccountToken`; each purchase the store reports (now, a pending one that completed, one left unfinished) goes to the server (`POST /subscription/google` or `/apple`); a StoreKit transaction is finished only once the server recorded it or refused it for good (`PURCHASE_INVALID`, `PURCHASE_IN_USE`); Android acknowledges nothing. A purchase the server did not get (no network, `PAYMENT_UNAVAILABLE`) is kept, and "Qayta yuborish" stays on the paywall until it is sent again. `FEATURE_DISABLED` after the store charged (payments turned off for the account meanwhile) says that the store's notification will apply it, leaves the transaction with the store and reads the entitlement again now and two minutes later; the paywall keeps that message (not "Premium hozir sotilmaydi") and turns it into Premium on once a read shows Premium. Payments switched off while the store's sheet is open: the store's answer is still awaited, and the store is let go when the flow ends. Pending, cancelled, failed, already owned (restored instead) and no answer within 5 minutes each end with their message; a purchase the store completes later replaces that message with Premium on; nothing waits without end. The flow follows whether payments are on for the user without starting over; another user (or none) starts it over, and a purchase of the last user's is not sent again from the app (StoreKit sends an unfinished transaction again at the next start).
- **Restore:** the store's purchases on this phone (at most ten) to `POST /subscription/restore`; none in the store is said without asking the server; a Google Play purchase still waiting for its payment is not sent (the user is told it waits); on the iPhone, purchases StoreKit sent count even when it reports unverified ones as an error, whichever arrives first. Only while payments are on (the server takes no purchase otherwise). From the paywall and from the profile's Premium card (a snackbar).
- **Gained Premium:** the colour profile, the calendar, the wardrobe statistics and "Bugun kiydim" read again when the tier turns to Premium (`refreshWhenPremiumGained`).

## Intro slides (M5, implemented)

- **Who sees them (`IntroGate`, `lib/features/intro/intro_gate.dart`):** a signed-out user on an install whose marker (`atlas.intro.v1` in the secure key-value store, not backed up) is not `seen`. Finishing or skipping writes it; so does any signed-in session (an installed app updated to this version is not new). A reinstall shows them again.
- **The screen (`/intro`, to the owner's mockups `m5-intro-*`):** three slides (photo, daily outfit, stylist), "O‘tkazib yuborish" on the first two, dots, "Keyingisi" / "Boshlash". The pictures run the full width; "+18°" and the question in the chat bubble are drawn by the app over the pictures (`IllustrationLabel`), so they can follow the language later. The labels belong to the picture (`Illustration.labelsOf`), so every screen that shows it (the onboarding welcome, Outfits' "Hali obraz yo‘q") shows them too. With large text a slide's words can run past its area: it scrolls, and its edges fade (`FadedEdges`, over empty room when everything fits).

## Onboarding (3.4, implemented)

- **Who sees it (`OnboardingGate`):** decided once per signed-in user.
  - A local `completed`/`skipped` marker for this user means no.
  - Otherwise, `GET /api/v1/profile` with no style or colour preferences means yes. It is asked only once `ConsentGate` lets the user in: until changed legal texts are accepted the server refuses it, and that refusal must not read as "no onboarding". A restored session is let in before the consent check answers, so a `CONSENT_REQUIRED` answer here leaves the decision open and it is asked again after acceptance.
  - Any failure or a 6 s timeout means no, so the user is never blocked.
  - A token refresh never re-decides; only a different user or the end of the session does.
- **Steps:** welcome → style (liked/disliked) → profile (`gender`, `preferredFit`) → colours (favourite/disliked) → finish.
  - Every step after the welcome has "Skip step", which drops that step's answers, and "Skip all", which leaves without sending anything.
  - System back goes to the previous step.
- **Answers:** in memory only (an auto-disposed Riverpod Notifier). They are never stored, never logged, and gone after Finish.
- **Finish:** sends one `PATCH /api/v1/profile` with exactly the chosen fields, in contract wire values.
  - Empty lists and unset fields are omitted, and nothing is sent when nothing was chosen.
  - On failure the answers are kept and the button becomes "Retry". `SESSION_BUSY` alone is repeated by the transport retry policy, since it has no side effects.
  - A session that ends during the save goes to sign-in through the auth state.
- **Marker:** `atlas.onboarding.v1.<userId>` in secure storage holds `completed` or `skipped`.
  - It is a client-side UX marker, not the server's onboarding state, and holds no answers.
  - It survives logout, so it is per user and per device.
- **Deferred:** selfie colour analysis (3.9), location permission (3.7, when weather is first used), first wardrobe item (3.5, offered as a link on the finish step), language (Uzbek only for now).
- **Contract follow-up before 3.9:** `ProfileRow` is documented as `{id, userId}` only, so the generated client cannot read back `gender` or `preferredFit`.
- **Full-screen flows** above the shell: add item, item detail, outfit detail, chat thread.
- **Deep links:** none in v1. Paths are stable, so they can be added later.

## API client integration (3.2, implemented)

### Generated client

- **Package:** `packages/atlas_api` is generated from `docs/api/openapi.json` by `tool/openapi/generate_api.sh`, with the generator CI already uses: openapi-generator **v7.10.0**, `dart-dio`, `built_value`.
- **Config:** `tool/openapi/generator-config.yaml`. `enumUnknownDefaultCase: true` means a new backend enum value (for example a new error code) decodes as `unknown_default_open_api` instead of failing the whole response.
- **Committed and checked:** generated code, including the built_value `.g.dart` files, is committed so builds need neither Docker nor build_runner. `generate_api.sh --check` regenerates into a temporary directory and fails if the committed copy differs. Generation is deterministic: two independent runs produce an identical tree.
- **Never edited by hand.** The app analyzes it separately: 0 errors, plus generator warnings about unused imports.
- **Spec preparation** (`tool/openapi/prepare_spec.dart`, generation only). The contract file itself is never changed. It works around two limitations of the pinned generator with OpenAPI 3.1:
  1. **Binary content.** The contract marks binary payloads OpenAPI 3.1 style (`type: string, contentMediaType: …`), which the generator types as `String`. The step adds the equivalent 3.0 spelling, `format: binary`, to the 5 binary schemas: the multipart `file` of `POST /wardrobe/items` and `POST /color-profile/analyze`, and the three image responses of `GET /media/{key}`. The upload therefore takes a real `MultipartFile`.
  2. **Non-string `const`** (`Detection.mock`, `OkResponse.ok`, both `const: true`). The generator turns these into a *string* enum, so the real JSON `true` decoded as "unknown". The step relaxes them to `{type: boolean}` for generation only; the server still enforces the value. String `const`s are kept.

  Both are covered by `test/tool/prepare_spec_test.dart`: exact pointers, nothing else changed, idempotent.

### HTTP layer (`lib/core/network/`)

- **One shared `Dio`** (`buildAtlasDio`), built from `AtlasEnvironmentConfig`:
  - base URL and timeouts: connect 10 s, receive 20 s, send 60 s, plus 12 s per refresh call in 3.3
  - `followRedirects: false`, so an `Authorization` header is never forwarded to another host
  - no cookie jar
- **Interceptors, in order:**
  1. `AtlasClientHeadersInterceptor`:
     - `X-Atlas-Client: mobile` on every request; callers cannot override it.
     - `Accept: application/json`.
     - Strips any `Cookie` header.
     - Rejects credential-like query parameters as a programming error.
  2. `AtlasBearerInterceptor`:
     - Adds `Authorization: Bearer <access>` only to operations whose contract `security` includes `bearerAuth`.
     - Removes `Authorization` everywhere else: sign-in, refresh, health and signed media.
     - Reads the token per request from `AccessTokenSource` (Phase 3.3 provides it).
     - There is no cookie fallback. The generated client's own auth interceptors are never installed (`AtlasApi(interceptors: [])`); its `ApiKeyAuthInterceptor` would send the token as an `atlas_at` cookie.
  3. `AtlasLoggingInterceptor`: logs method, path (never the query, which can hold a media signature), status, duration and error code. Never headers or bodies.
  4. `AtlasReachabilityInterceptor`: any HTTP response means the API is reachable; a connection error or timeout means it is not.
  5. `AtlasRetryInterceptor` (see *Retry*).
- **`AtlasApiClient.call(...)`** wraps every generated operation. It returns the data or throws exactly one `ApiFailure`. Phase 3.3 adds the 401 recovery coordinator in front of it.

### Errors (`ApiFailure`, `ApiErrorMapper`)

**Failure types:**

| Failure | Meaning |
|---|---|
| `NoNetworkFailure` | The device has no network |
| `ApiUnreachableFailure` | The device is online but the API can't be reached |
| `TimeoutFailure` | A request timed out |
| `InsecureConnectionFailure` | TLS failed; never retried or bypassed |
| `CancelledFailure` | The request was cancelled |
| `UnexpectedResponseFailure` | Non-contract response: HTML from a proxy, or a body that fails the schema |
| `ApiHttpFailure` | A documented error response (details below) |
| `UnexpectedErrorFailure` | Anything else a request or state update threw (a bug, not an API answer); retryable |

**Controllers catch everything** through `failureOf(error, stack)`: an `ApiFailure` passes through; anything else is logged by type (never its message), reported to the crash reporter (`UnexpectedErrors.report`, wired in `main.dart`) and becomes `UnexpectedErrorFailure`. No screen is left on "loading" by an error nobody expected. Device steps (camera, gallery, image preparation) use `logDeviceFailure`: a `PlatformException` is expected and only logged with its code; anything else is reported the same way.

**`ApiHttpFailure` fields:**
- `statusCode`
- `code`: the `ApiErrorCode` enum of all 22 contract codes, plus `unknown`, which keeps `rawCode`
- `serverMessage` and `requestId`
- `retryAfter`, parsed from `Retry-After` as delta-seconds or an HTTP date
- `fieldErrors`, from `VALIDATION_ERROR` `details`

**Kinds and retryability:**
- **Terminal session codes** (not retryable): `INVALID_TOKEN`, `SESSION_EXPIRED`, `SESSION_REVOKED`, `REFRESH_REUSED`, `CLIENT_MISMATCH`.
- **Retryable:** `SESSION_RACE`, `SESSION_BUSY`, `IDEMPOTENCY_IN_PROGRESS`, `RATE_LIMITED`, `INTERNAL`.
- **Not retryable:** image errors, `IDEMPOTENCY_KEY_MISMATCH`, validation, conflict, forbidden and not found.

**User messages:** every failure has an Uzbek `userMessage`. The backend message is shown only for validation and conflict errors, and only when it doesn't look technical. Raw exceptions are never shown.

**Programming errors** (an `Error` such as a rejected query parameter) are rethrown as themselves, never disguised as network failures.

### Retry

| Situation | Automatic retry |
|---|---|
| Timeout or connection error on GET/HEAD/OPTIONS (or a JSON request explicitly marked idempotent) | After 1 s, then 2 s, only within 45 s of the first attempt |
| `503 SESSION_BUSY` | After `Retry-After` plus up to 250 ms jitter, at most 2 retries. The contract guarantees no side effects, so this applies to any method whose body can be replayed. A `Retry-After` over 30 s is not waited for |
| Any other HTTP error, certificate errors | Never |
| POST/PATCH/DELETE, account changes | Never automatically |
| Multipart uploads | Never automatically. The caller retries with the **same** `Idempotency-Key` (3.5) |

### Connectivity

Three distinct situations:
1. **No device network:** detected by `connectivity_plus` through `PlatformDeviceNetwork`.
2. **Network up but API unreachable:** learned from failing requests. "Wi-Fi connected" is never taken as proof the API is reachable.
3. **API answered with an HTTP error.**

`networkStatusProvider` combines them, and the shell shows a floating amber pill above the tab bar, on the bar's background, for 1 and 2 (`NetworkBanner`, `lib/core/widgets`).

### Signed media URLs

`SignedMediaUrl.isUsable(urlExpiresAt)` treats a URL as expired 60 s early. Signed URLs are never persisted or logged; reload the item to get a fresh one.

## Secure token storage (3.3)

- **Storage:** `flutter_secure_storage`. On Android, values are encrypted with keys held in the Android Keystore; on iOS they go to the Keychain with `first_unlock_this_device`, not synced to iCloud. The exact plugin options are fixed and verified in 3.3.
- **Stored:** `atlas.telegram.signin.v1` while a sign-in through Telegram goes on (its id, secret, link, step and deadline, and the SMS proof's number and resend time; never a code), `atlas.telegram.link.v1.<user id>` while a Telegram account is being linked in the profile (its link and deadline), and `atlas.session.v1`, holding JSON with:
  - the access token, refresh token, their expiry times and `sessionExpiresAt`;
  - the `SessionUser` (id, email, name) for offline start;
  - the server clock offset, measured from the response `Date` header so expiry checks survive a wrong device clock.
  The pair is written as one value and read back before it counts, so a crash can never leave mismatched halves.
- **Options (verified by tests):** Android uses namespace `atlas_session`, with AES-GCM data encryption under an RSA-OAEP key held in the Keystore. iOS uses `first_unlock_this_device` with `synchronizable: false`.
- **Failure handling:**
  - A storage failure during sign-in means the user is not authenticated, and the new server session is logged out.
  - During refresh, the old pair stays active (no mixed pair). The request fails with `SecureStorageFailure`, and the next refresh within 60 s gets the same new pair again as a grace replay.
  - An unreadable store at startup is not deleted.
- **Never stored or logged:** tokens in SharedPreferences, files, SQLite, Hive, logs, analytics or crash reports. Signed media URLs are never persisted; they expire (`urlExpiresAt`) and are refetched.
- **Android backup:**
  - `allowBackup="false"`, plus `dataExtractionRules` that exclude everything from cloud backup and device transfer. A restored Keystore-encrypted value would be unreadable anyway.
  - Tokens are bound to the device and client type: a mobile family rejects web use with `CLIENT_MISMATCH`.

## Refresh and recovery (3.3), exactly as `client-recovery-vectors.json`

- **Episode start:** a request returning 401 starts a recovery episode. There is one episode per app process at a time, and concurrent 401s wait on the same episode (single-flight).
- **Limits:** at most 3 refresh calls per episode, each with a 12 s timeout.
- **Recovery rules:**

| Refresh response | What the app does |
|---|---|
| 200 (V01) | Save the new pair to secure storage **first**, then replace the in-memory pair; retry the original request once |
| `SESSION_RACE` (V02/V03) | Re-read secure storage. If it holds a newer pair (another writer saved it), use it: re-send the original request once, without a refresh (V02). Only if that still gets 401, refresh once with the newest token (V03). If storage holds the same token, wait 1 s and refresh once more with it, since a grace replay may succeed. A second race (V04) deletes the local tokens without any server call and shows login; that token is never presented again |
| `SESSION_BUSY` 503 (V06/V07) | Wait `Retry-After` plus jitter and retry. After 3 attempts, show a "server busy" banner, keep the tokens and allow no automatic refresh for 30 s |
| Network error or timeout (V08/V09) | Retry after 1 s, then 2 s, but only within 45 s of the first attempt (monotonic clock). Then show offline mode, keep the tokens and allow a 30 s cool-down |
| Terminal codes `INVALID_TOKEN`, `SESSION_EXPIRED`, `SESSION_REVOKED`, `REFRESH_REUSED`, `CLIENT_MISMATCH` (V05) | Delete the local tokens and go to sign-in with an explanation. No retries, and **never** call logout because a refresh failed |

- **A blocked account (B8, D5):** `403 ACCOUNT_BLOCKED` at refresh, or on any request of the session, ends the session the same way as a terminal code (local tokens deleted, no retry, no logout call) with the sign-out reason `blocked`; the request fails with `SessionEndedFailure(blocked)`. On a request (`session_interceptor.dart`) only the session the request was sent in is ended: an answer to a request of an earlier session leaves a later sign-in alone. It is not one of the vectors' `terminalCodes` (those are the refresh's 401 answers). At sign-in it is the refusal itself. Either way the sign-in screen shows "Hisobingiz bloklangan. Savollar bo‘lsa, qo‘llab-quvvatlash xizmatiga yozing." with the support contacts the server serves (`GET /api/v1/app/support`, read only then) as links under it; a failed read offers a retry, none set shows the text alone. Deleting the account while it is blocked is a refusal, not an unknown outcome: the account exists, so the sign-in screen never says it may have been deleted (`blocked_account_test.dart`, `session_controller_test.dart`, `profile_controllers_test.dart`).
- **Proactive refresh:** when `accessTokenExpiresAt` is under 30 s away (judged on the server clock offset), the app refreshes before sending the request. It follows the same single-flight rules: 5 concurrent requests cause one refresh.
- **Stale 401:** each request remembers the token generation it was sent with. A 401 for an older pair than the active one is re-sent without another refresh.
- **Re-sent requests:** a request re-sent after recovery that still gets 401 is returned as is, with no loop and no logout.
- **Implementation:**
  - `lib/core/session/recovery.dart` holds the pure episode logic and the rules.
  - `session_controller.dart` holds the coordinator, storage and state.
  - `session_interceptor.dart` holds the Dio interceptor.
  - Sign-in, refresh and logout use a separate Dio with no Bearer, no automatic retries and no session interceptor.
- **Logout:**
  - `POST /auth/logout` with `{ refreshToken }` (no Bearer needed; the token identifies the family).
  - The in-memory pair is dropped first, and authenticated requests still running are cancelled with `SessionEndedFailure`.
  - The server call is skipped when the device is offline. It is bounded by 12 s, with one `SESSION_BUSY` retry after `Retry-After` ≤ 2 s.
  - Secure storage is cleared whatever the response (logout is idempotent server-side).
- **Startup:**
  - No stored pair → sign-in.
  - Locally past `sessionExpiresAt` → cleared.
  - Valid access token → shell, with no network call.
  - Expired access token while offline → shell with the session kept.
  - Expired access token while online → one controlled refresh. The splash waits at most 8 s; a later result still applies.

## Wardrobe and upload (3.5, implemented)

- **List (`WardrobeListController`):**
  - Cursor pages of 30 from `GET /api/v1/wardrobe/items`; the next page loads near the end of the grid.
  - The category filter is the contract enum, where `all` sends no parameter. There is no search, because the contract has none.
  - Pull-to-refresh.
  - Loading, empty, error and offline states. A failed refresh or next page keeps the items on screen.
  - A late answer for an old category is ignored.
  - The list is rebuilt for each signed-in user.
- **Detail:** read-only (photo, attributes, correction history), plus delete with confirmation. A 404 on delete counts as already deleted.
- **Add (`AddItemController`):** choose → preparing → preview → uploading (byte progress) → analysing (all bytes sent, waiting for the response that carries the detected item) → success, failed (Retry) or rejected (choose another photo).
- **Image preparation (`ImagePreparer`):**
  - flutter_image_compress re-encodes to JPEG:
    - EXIF rotation baked into the pixels (`autoCorrectionAngle`);
    - `keepExif: false`;
    - downscaled so the longest side is at most 4096 px;
    - quality 90 → 85 → 80 → 75 until the file is ≤ 8 MB.
  - Every encoder output is then re-checked in pure Dart, failing closed:
    - it must parse as a complete JPEG;
    - `JpegSanitizer` drops APP1 (EXIF/GPS, XMP), APP2 (ICC, MPF gain maps), APP3–13, APP15, COM and anything after EOI, losslessly, and verifies none is left;
    - sizes 256 ≤ shortest side and longest side ≤ 4096, and ≤ 8 MB;
    - for a JPEG source with EXIF orientation 5–8 (90° rotations), the output's axes must be swapped, or the photo is rejected.
  - HEIC/HEIF/AVIF are decoded by the platform (Android ImageDecoder/BitmapFactory, iOS ImageIO) and must come out as JPEG.
  - The bytes stay in memory; the picker's temporary copy is deleted.
- **Idempotency:**
  - One `Idempotency-Key` (128 random bits, base64url) per photo. Every Retry sends the same key, the same bytes and the same file name, which matters because the backend's request hash includes the multipart file name.
  - Network failures are never retried automatically.
  - `IDEMPOTENCY_IN_PROGRESS` waits `Retry-After` (at most 30 s) up to 3 times.
  - `IDEMPOTENCY_KEY_MISMATCH`, 413, 415 and 422 discard the job, and a new photo is needed.
  - A replay (`Idempotent-Replayed`) never duplicates the item in the list.
  - A 401 during upload refreshes the session and re-sends the multipart request (`FormData.clone`).
- **Signed images (`SignedImage`):**
  - Fetched with the shared Dio. The media operation has no security requirement, so no Bearer and no cookie are sent; relative URLs resolve against the API origin.
  - Cached in memory only, under `imageId + variant`, never the URL or signature.
  - An expired URL (60 s margin, judged on the server's clock: `serverClockOffset` from the `Date` header at sign-in and refresh) is not fetched. It, or a 400/403/404 answer, asks the owner to reload the item or list for fresh URLs, once per URL.
  - A new URL gets a new `Image` (keyed by the URL's hash): the provider compares by image id, so the same `Image` would neither fetch a fresh URL after a rejection nor drop the old URL's error.
  - Owners reload through `RefreshThrottle` (`core/time`): at most once per 30 s on a monotonic clock; a report inside the interval is done when it is over, never dropped (a tile reports a URL only once). The wardrobe reloads the loaded range (every loaded page), re-applies uploads and deletions made meanwhile, and shows a failed reload as a refresh failure with a retry.
  - Errors never carry the URL, and logs show the path only.
- **Permissions:**
  - Android: none added. image_picker's camera intent and picker need no `CAMERA` or storage permission; this is checked in the merged release manifest.
  - iOS: `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription` in Uzbek. `requestFullMetadata: false`. `NSPhotoLibraryAddUsageDescription` (R2): asked only when the user picks "save image" in the share sheet of an outfit's picture.
  - Sharing an outfit's picture (R2, `share_plus`) adds no Android permission: the plugin's file provider is not exported and grants the receiving app read access to that one file only.
  - Permission is asked only when the user taps Camera or Gallery.
- **Sharing an outfit (R2, `docs/plan/R2.md`):** the outfit page's round "Ulashish" button beside the save pill. `OutfitShareController` draws one 1080×1350 PNG on the phone (`outfit_share_picture.dart`: the title, the items on the studio backdrop, the Lookly mark and lookly.uz; redrawn, so no photo metadata leaves the phone) and hands it with a caption naming the items to the phone's share sheet (`core/share/share_sheet.dart`, `share_plus`). The page locks its other actions while the picture is made. The file is written to the temporary folder's `lookly-share` and deleted as soon as the share sheet closes (or fails); sign-out also deletes that folder and share_plus's own copy (`share_plus` in the cache folder), so no outfit picture outlives the session. A failure shows a message and is logged without the picture or the caption.
- **Phase 3.6 (implemented, see below):** analysis-state UX beyond the upload response, low-confidence/needs-correction UX, attribute editing (`PATCH`), and resuming a pending upload after an app restart.

## Analysis lifecycle and corrections (3.6, implemented)

- **State machine (`AddItemController`, `AddPhase`; B12, `docs/plan/B12.md`):**
  - choose → preparing → preview → uploading → saving → sent | failed | rejected.
  - The server accepts the photo with `202` and an upload (`analysing`); the analysis runs in the worker. On `sent` the screen goes back to the wardrobe at once. The refusals made before anything is stored (413, 415, 422 with `IMAGE_DIMENSIONS`, `INVALID_IMAGE` or a too-blurred `NOT_A_GARMENT`, 429 `AI_QUOTA_EXCEEDED`, 503 `AI_UNAVAILABLE`) still end the flow in `rejected` or `failed` on this screen.
  - A request timeout ends in `failed` with Retry (the same key, so a photo the server already has is replayed, not stored twice), the end of the session resets the flow, a restart goes to the recovery below.
- **Several photos from the gallery (`BatchAddController`, `batchAddProvider`; R1, `docs/plan/R1.md`):**
  - "Galereyadan tanlash" lets the user choose up to ten (`PhotoPicker.pickGallery`). One photo takes the single flow above; two or more go to the batch and the add flow goes back to choosing.
  - Photos are read, prepared (the cut-out when the phone makes one, no preview) and sent one at a time, each as the ordinary upload with its own Idempotency-Key and the single flow's recovery record (written before the send, cleared on the 202 or a refusal). A photo is read only when its turn comes; the screen shows it small while it is sent. Photos beyond ten are dropped (their temporary copies deleted) and counted in the summary. Shared steps: `UploadSteps`.
  - A recovery record from an upload the app could not finish (`PendingUpload`) is read once when the batch starts. Whichever photo in the choice has the same hash and file name is sent under its key, and the record is written back unchanged (the server keeps a key for 24 h). The other photos get new keys. A batch that ends before that photo's turn (the day's limit, a cancel, a refusal) puts the record back when no photo sent since needs the slot; a photo that failed or was cancelled after its request went out keeps its own record, since the server may have it. A cancel before a retried or recovered photo's request goes out still counts it as possibly stored.
  - A photo refused before or by the server (too small, no garment, …) is named in the summary and the next one is sent. `AI_QUOTA_EXCEEDED` stops the batch: the rest are not sent ("bugungi limit tugadi"). `RATE_LIMITED` (photos still analysing) waits the Retry-After, at most 30 s and 30 s when it is missing, and sends the same photo again, at most ten times; the screen says it is waiting. `IDEMPOTENCY_IN_PROGRESS` waits the same way at most three times, without the waiting notice. Anything else (network, 5xx, the waits used up) stops the batch with that photo failed; "Qayta urinish" sends it under the same key, then the rest.
  - "Bekor qilish" or back stops the batch ("To‘xtatilmoqda…" until it has). A photo whose request had started is "cancelled": it may still reach the server, its recovery record stays, and the wardrobe is read again when the screen closes. A photo refused before the cancel (during a wait) and the rest are "not sent". The end of the session drops the batch.
  - Every photo accepted and none dropped: straight back to the wardrobe. Otherwise a summary ("7 tadan 5 tasi qo‘shildi") lists each photo not added and why, with "Qayta urinish" when it applies and "Garderobga qaytish".
  - A choice lost to process death (`retrieveLostData`) brings back only its first photo, into the single flow; the other temporary copies are deleted.
- **Uploads in the wardrobe (`UploadsController`, `uploadsProvider`, one per signed-in user):**
  - Reads `GET /wardrobe/uploads` when the user signs in and after the 202; while one upload is `analysing` it reads again after 2, 4, 8, 16 and then every 30 s, while the app is in front (any tab: Home's counts follow too). While the app is not in front (hidden, paused) nothing is read; back in front it reads at once and the waits start again from 2 s (`ForegroundPoll`, `core/network`, shared with the stylist's reads). Nothing analysing, no reads.
  - An upload that leaves the list, or comes back `done`, is read as its item (`GET /wardrobe/items/{id}`, the same id) and put first in the wardrobe list; a 404 means it was deleted meanwhile; any other failure reloads the list.
  - `rejected` (no single garment, owner decision 2): the upload is deleted on the server and the wardrobe says once why, with "Qaytadan suratga olish" and "Yopish".
  - `failed` (the analysis gave up, owner decision 3): a tile with the server's text and "Qayta urinish" (`POST /wardrobe/uploads/{id}/retry`, takes the day's unit again; `CONFLICT` means an earlier retry already started it, so the list is read again).
  - Tiles come first in the grid, newest first; each can be deleted (`DELETE /wardrobe/items/{id}`, confirmed first). A read that started before a newer change (an accepted upload, a retry, a delete) is not applied.
  - The analysis review (confidence, "Tekshiring") is on the item's page only; the add flow no longer shows a result.
- **Confidence (`ConfidenceRules`, `analysis_review.dart`) — the only place the thresholds live:**
  - ≥ 0.70 is High, ≥ 0.40 is Medium, < 0.40 is Low. These are the same values as the web client.
  - Keys map to attributes; the backend's `color` key maps to `colors`. Unknown keys are ignored.
  - An attribute needs review when it is Low, not in `correctionLog`, and not acknowledged in this session.
  - The item's page shows the review when something needs it, and nothing otherwise.
  - Display: only what asks for attention is tagged. Medium and Low show their tag, High shows none, a corrected attribute shows "Siz tuzatgansiz". In the wardrobe grid an item that needs review carries a "Tekshiring" badge on its photo.
- **Background removal (on the phone; Android, iOS 17+; ADR 0015):** after the photo is prepared, `BackgroundRemover` asks the native side for the garment on a transparent background (`uz.lookly.app/subject_cutout`, method `foreground`, a PNG of at most 2048 px; Android: ML Kit subject segmentation, `SubjectCutout.kt`; iOS: Vision, `SubjectCutout.swift`; a 20 s limit on Android, 25 s here for both). `StudioCutout` gives it the studio look: the cut-out colour, a soft shadow following the outline (3 % below, blur 2 % of the longer side), cropped with an 8 % margin plus the shadow's offset below; a narrow garment gets more backdrop up to 256 px; under 2 % of the photo, or a crop whose longer side is under 256 px, is no cut-out. The result goes through `ImagePreparer` again (same limits, no metadata). The preview offers "Fonni olib tashlash" (on when a cut-out exists); each version is its own upload with its own Idempotency-Key. No model yet, no garment found, a timeout or any error keeps the original photo without a switch. iOS below 17 and other platforms upload the original.
- **Item names:** the grid and the detail screen name an item by its main colour and type ("Oq futbolka", "To‘q ko‘k shim"; `WardrobeLabels.itemName`), with colour swatches; the type alone when the colour is unknown.
- **"This is correct":** client-session only, kept in screen or controller state. It sends no request, makes no `correctionLog` entry and leaves `wasCorrected` unchanged; the item asks again on the next visit.
- **Editor (`EditItemController`, `ItemDraft`):**
  - Only contract values can be chosen. Subcategories are grouped by category exactly as the backend's `SUBCATEGORIES` (`apps/web/src/lib/ai/catalog.ts`), which a test parses and compares.
  - There is no "clear" option (explicit null is out of scope).
  - Limits: 1–5 colours and 1–4 seasons; a category change drops a subcategory that doesn't belong to it.
  - Save sends exactly one PATCH with only the genuinely changed fields. Lists compare order-insensitively (same elements, same length), so reordering is no change. When nothing changed, no request is sent.
  - The body is validated through the generated `WardrobeItemPatchRequest` (deserialise and re-serialise must round-trip); a value outside the contract is never sent.
  - There is no automatic retry. A network or 5xx failure keeps the edits and offers Retry, which sends the same body.
  - A double tap sends one request. 400 field errors are shown on the attribute.
  - 401 goes through the session layer (refresh, re-send). A terminal session error discards the edits.
  - 404 closes the editor, removes the item and refreshes the list.
  - On success, the list and the detail are updated from the server's answer.
- **Interrupted-upload recovery (`PendingUploadStore`):** duplicate-safe, *not* a background resume.
  - Before the first send, a per-user record goes to secure storage under `atlas.upload.pending.v1.<userId>`. It holds `userId`, the `Idempotency-Key`, the SHA-256 of the prepared bytes, the file name and the creation time. It never holds image bytes.
  - The record is deleted when the server accepts the photo (the 202), on rejection and after 24 h. A failure keeps it.
  - After a restart (a record older than this process), the wardrobe shows a notice. If the user prepares the same photo again (same hash **and** file name), the stored key is reused and the server replays, so there is no duplicate item. Anything else gets a new key; a different payload is never sent with an existing key.
  - `retrieveLostData()` (Android) restores a camera photo lost to process death. A selfie never comes back here: it is marked (`SelfieMarker`, an empty file) before the camera or gallery opens, and a lost photo found with the mark is deleted unread: at the start of the app, before the next photo and when the add screen opens. A mark that cannot be read counts as set.
  - SHA-256 is pure Dart (`sha256.dart`), with no new dependency.
- **Logging:** confidence values, attribute values, the key, the hash, signed URLs and image bytes are never logged (tested).

## Weather and outfits (3.7, implemented)

- **Location (`weather/data`):**
  - `geolocator` is the only location dependency. The app asks for "while in use" only, at coarse ("low") accuracy, with one position read bounded by 10 s. There is no position stream and no background location.
  - Android declares only `ACCESS_COARSE_LOCATION`; the plugin's foreground location service is removed in the manifest (`tools:node="remove"`). iOS declares only `NSLocationWhenInUseUsageDescription`.
  - The system prompt appears only from a user action (the weather card, or generating outfits), and automatic paths show it at most once per app session. Home opening or app resume never prompts: they use a stored city, or the device only when permission was already granted.
  - States: granted, denied, permanently denied (offers settings), service disabled (offers location settings), timeout and unavailable. Manual city is always offered.
- **The weather card (M5.21.1):** one widget (`WeatherCard`, in a frosted card on Home and Outfits while the weather is unknown, unframed in the sheet the tile and strip open, `showWeatherSheet`). Its actions follow the state above, as full-width pills: the first violet, the rest white; when the message asks for a city (location denied or unavailable) the city comes first. The city list (`showCityPicker`) and the weather sheet open on the root navigator, above the shell's floating tab bar. The temperature is shown signed (`signedTemperature`, "+8°") and read to screen readers as "8 daraja" / "minus 4 daraja" (`spokenTemperature`) everywhere it appears.
- **The amber notice (M5.21):** one widget (`LooklyNotice`, `lib/core/widgets`) for everything to know or to check that is not an error: an outcome not known (delete account, a saved outfit, a chat message, the selfie analysis), the draft legal text, a low-confidence result (colour profile, the item page), an interrupted upload. The soft amber card, the screen's icon, amber text, and its actions as full-width white pills; `compact` inside a card or a strip; `liveRegion` when it is the result of something the user did. A test allows the amber wash only there and in the kept parts (the network pill, the offline icon, the "Past ishonch" tag, the confidence dot, the sign-in info line), each counted (`test/core/widgets/notice_rule_test.dart`).
- **Privacy:**
  - The platform adapter rounds the raw position to 2 decimals (about 1 km, the server's cache cell) and validates the **rounded** values before anything else sees them. `RoundedLocation.toString()` prints no coordinates.
  - Coordinates and `Position` objects are never logged, persisted or put into errors. Platform errors are logged by type only.
  - Manual city: 13 regional centres of Uzbekistan with public coordinates (no geocoding service). Only the city id is stored, per user, in secure storage under `atlas.weather.city.<userId>`. Coordinates, weather and location history are never stored.
- **Weather cache:**
  - In memory per rounded cell. Weather is fresh for 30 minutes from the server's `fetchedAt`, matching the server cache.
  - Refreshed when Home opens or the app resumes and the data is stale, plus pull-to-refresh. No polling.
  - A failed refresh keeps the last weather visible, marked stale. Stale weather is never sent to outfit generation.
- **Generate (`GenerateController`):**
  - Sends the occasion (contract enum), a new seed per tap ("Boshqa variant") and `topN: 3`.
  - Weather: the fresh weather object when known, else the rounded location (the server looks the weather up), else none.
  - The backend does all recommending; nothing is scored in Flutter.
  - No automatic retry; a double tap sends one request. A failure keeps the occasion; 401 goes through session recovery.
  - Today's outfit (M5, `requestTodaysOutfit`): when Home knows the wardrobe has clothes it asks once per app run, with no occasion, after Home's own weather refresh (never a location prompt). It is asked again only when no outfit could be made and the wardrobe has grown since (such an answer costs no AI call). It is sent as `automatic: true` (owner decision 2026-12-19): the server answers with the engine's outfits, asks the stylist for no choice (`pickId` null) and takes nothing of the user's daily 10 `outfit_explanation` units, which stay for the user's own requests (`docs/ai/outfit-engine.md`). The card shows the stylist's choice when a result has one (`GeneratedOutfits.featured`: a user's request without an occasion also becomes today's), else the first outfit. The user's own request (an occasion, "Boshqa variant") replaces an automatic one still running, whose late answer is dropped. Home shows the latest result made without an occasion (`GenerateState.today`), not outfits the user asked for an occasion.
- **D1 — temporary contract/generator workaround:**
  - `OutfitGenerateResponse.weatherUsed` is `anyOf: [inline object, null]`. The pinned generator wraps it in a non-nullable `AnyOf`, so a legitimate `null` fails to deserialize.
  - The generated `generateOutfits` operation is still called (same path, Bearer and session recovery). Only when its deserializer rejects a 2xx body whose `weatherUsed` is exactly `null` is the body re-validated by the **generated** serializer with a placeholder, and returned with `weatherUsed: null`.
  - Any other mismatch still fails as a contract error. This is the only contract-side client workaround; remove it once the contract or generator is fixed.
- **Save and feedback:**
  - Generated candidates are not stored. "Saqlash" sends one `POST /outfits` (`isSaved: true`).
  - Like/dislike on an unstored candidate first sends `POST /outfits` (`isSaved: false`), then `POST /outfits/{id}/feedback`. Later feedback reuses that id, and a later Save is `PATCH isSaved: true`, not a second POST.
- **D4 — unknown save outcome:**
  - `POST /outfits` has no Idempotency-Key, so the client cannot make it exactly-once.
  - A 4xx means nothing was stored. A lost answer (timeout, connection, 5xx) leads to **one** read of `GET /outfits?saved=true`, or the unfiltered list for a feedback save.
  - The save counts as confirmed only when **exactly one** outfit matches every saved field exactly (items with roles, occasion, rounded score, reasons, explanation, saved flag), was created inside the attempt's window by the **server's** `Date`, and is not already known.
  - Anything else shows "save status unknown". Save and feedback are then blocked, nothing is re-sent, and the user can check again, open Saved, or explicitly "Yana saqlash" (a new action that may create a duplicate, with a warning).
- **Lists and detail:**
  - Saved and recent lists (the last 50; the contract has no pagination).
  - Detail: rename (1–80 characters, trimmed; an empty name cannot be sent because null fields are omitted), save/unsave (`PATCH isSaved`, not `rejected` feedback) and delete with confirmation.
  - One request per action. 404 means the outfit is gone. Lists refresh after every change.
- **Images (D5):**
  - Generated items only carry a bare signed `imageUrl` (no image id, no expiry). It is cached in memory under `item:<wardrobe item id>` plus the thumbnail variant (`SignedImageRef.expiresAt` may be null), never under the URL.
  - On 400/403/404 the wardrobe item is reloaded (through `RefreshThrottle`) for a fresh signed URL. Expiry is never parsed from the URL.
  - Stored outfits use their `ImageObject`s, and a rejected image reloads the list or detail.
- **Contract follow-ups (backend, not done here):**
  - Name the `weatherUsed` schema, or otherwise make it generator-safe, so D1 can be removed.
  - Add an `Idempotency-Key` to `POST /api/v1/outfits` (D4).
  - Give generated items an `ImageObject` (id and expiry) instead of a bare `imageUrl`.
  - `GET /api/v1/weather/current` answers 500 when the provider fails instead of degrading.
  - `GET /api/v1/outfits` has no pagination.

## AI stylist (3.8, implemented)

- **Screens:**
  - The Stylist tab lists the 50 most recent conversations (title, last message, relative time) and has "Yangi suhbat" (new chat). It has loading, empty, error and offline states.
  - The chat (`/stylist/chat/:id`, `/stylist/new`) shows:
    - the history from the server;
    - plain, selectable text, and a typing indicator while an answer is prepared;
    - "Javob olinmadi" under a message whose answer failed, with "Qayta urinish" on the conversation's last message (B12-2);
    - a reversed list, so new messages come into view on their own;
    - a keyboard-safe composer with a 1–2000 character limit (trimmed, counted like the server; the counter shows from 1800);
    - optional occasion chips, sent as `event`;
    - a one-line notice that the stylist may remember preferences mentioned in the chat (the backend extracts "memories").
  - Home has a "Stilistdan so‘rang" card. A new chat offers four starter questions; a tap only fills the composer, nothing is sent until Send. The character counter appears only near the 2000 limit.
- **Context:** weather is attached only when the 3.7 weather is **fresh**; stale weather is never sent. Wardrobe and profile context are added by the server.
- **Sending (`ChatController`):**
  - One `POST /stylist/chat` per explicit send, never retried automatically. Each send carries an Idempotency-Key; a confirmed re-send of a message whose outcome was unknown repeats it with the same key. A double tap sends one request.
  - The server stores the message and answers `202` at once (B12-2, `docs/plan/B12-2.md`); its worker prepares the answer. The message shows at once with its state `answering`, and the draft clears.
  - While a message waits for its answer, the open conversation is read again after 1 s, then waits doubling up to 5 s, until the answer (or "Javob olinmadi") is there; nothing more is sent meanwhile (the server allows one answer at a time in a conversation). Closing the chat stops the reads; reopening it resumes them. While the app is not in front (hidden, paused or detached) no read is made; back in front, one is made at once and the waits start again from 1 s. A 404 on such a read shows the conversation as gone. Sign-out, a refusal that is not retried (403 and the like) or a fault of the app stops the reads with the notice "Javob holatini bilib bo‘lmadi. Suhbatni yangilang." and "Suhbatni yangilash"; a refresh, a new message or a retry resumes them. Another failure (no connection, 5xx) is read again after the next wait. "Javob olinmadi" (for the last message only) and a refused retry's reason are announced to screen readers. The reads also stay off when the wait begins while the app is already not in front.
  - "Qayta urinish" (`POST /stylist/messages/{id}/retry`) is offered only on the conversation's last message when its answer failed, one at a time; its refusal is shown above the composer. A refusal with `CONFLICT`, or a lost answer, reads the conversation at once.
  - The draft stays in the composer until the server confirms. 401 uses the session layer.
  - A 4xx means nothing was stored: the draft stays and sending again is safe. `CONFLICT` (an answer is being prepared, e.g. from another device) reads the conversation at once; `RATE_LIMITED` means three answers are already being prepared.
  - **Lost answer** (timeout, connection, 5xx): the outcome is *unknown*.
    - Nothing is re-sent and nothing is matched.
    - "Suhbatni yangilash" (refresh) replaces the local transcript with the server's, exactly. A new chat with no id yet offers the conversation list instead.
    - Sending again needs explicit confirmation, and the dialog warns it may duplicate.
  - The server answers 404 for an unknown or foreign conversation id. As a safeguard, if it ever answered with a different conversation id, the app would switch to that id and say so.
- **Upload receive timeout:** the upload `POST /wardrobe/items` waits up to 70 s (`NetworkTimeouts.upload`); the server allows an upload 90 s (`UploadTimeout`), so on a very slow upload the app stops waiting first, and Retry gets the stored item back with the same key. The stylist chat and `POST /outfits/generate` keep the normal 20 s: the server answers both at once and prepares the stylist's answer and choice in the background (B12-2). `AtlasUploadTimeoutInterceptor` matches method and exact path; every other request keeps 20 s, and retry rules are unchanged (the upload is not retried automatically).
- **The stylist's choice among the outfits:** after a generation whose answer has a `pickId`, `GenerateController` reads `GET /outfits/picks/{id}` a second after the answer, each wait twice the last up to 8 s, for at most a minute of real time from the answer, slow reads included (reads at 1, 3, 7, 15, 23, 31, 39, 47 and 55 s when each answers at once; the time is read from `outfitPickClockProvider`). It stops on `done` (the chosen outfit gets the "Stilist tanlovi" label and, when the stylist wrote one, its explanation; the order never changes; Home's card switches to it; a screen reader hears "Stilist N-variantni tanladi" once, from the visible Outfits tab), on `none`, on sign-out, on a failure that is not retried (404, 403 and the like), when those outfits are no longer shown (the Outfits screen's and Home's are followed), and when the app leaves the foreground (hidden, paused or detached; a choice that arrives after the user left is not shown, B12-2 user story 6). Switching tabs does not stop it: the tabs stay alive. A choice that ended is never read again, even after a new generation. Another failure (no connection, 5xx) is read again while time is left. A save keeps the text shown at that moment, and the card keeps it too: when the choice lands on an outfit already stored (saved or liked), being stored, or whose save's outcome is unknown, it gets the label but not the stylist's text. The generation itself keeps the normal 20 s receive timeout, shorter than the server's 30 s for that route (`RequestTimeout`): the engine answers in well under a second, so a 20 s wait means a lost connection, shown as such.
- **Privacy:**
  - Message text, answers, weather values and tokens are never logged.
  - Conversation ids are redacted in logged paths (`/stylist/conversations/[id]`).
  - Messages live in memory only, per screen, never on the device. There is no analytics.
- **Contract follow-ups (backend, not done here):**
  - A flag on the stored AI fallback answer.
  - Delete/rename and pagination for conversations.
  - Streaming.

## Reporting AI content: "Shikoyat qilish" (R4, implemented)

The user can report a text the AI wrote (`docs/plan/R4.md`; the owner's decisions: four reasons and a note, the text stays with a mark, on every AI surface).

- **Where (`lib/core/ai_report/`, shared by three features):** a small "Shikoyat qilish" text button with the Lucide `flag-triangle-right` glyph (Lucide's `flag` needs path commands the icon parser refuses), at least 48 dp, read as "Bu javob haqida shikoyat qilish" (`AiReportAction`, `AiReportButton`). It shows only under text the AI wrote:
  - every stylist answer the server stored (`ChatMessage.reportable`: an `assistant` message with an id), never the user's messages, the typing bubble or a failed message;
  - the generated outfit card whose text is the stylist's choice (`GeneratedOutfits.showsChoiceText`): not the engine's texts, not a chosen card that kept the engine's text because it was already saved (`keepText`), and not Home, which shows no text;
  - a saved outfit's "Nega mos?", only when the server marked the explanation as the stylist's (`explanationByStylist`);
  - the colour profile result, under the note (`ColorProfileView.footer` with `ColorProfileReport`): on the colour profile page and on the selfie analysis's result (the result just analysed, or the server's result after a lost answer). Both read the one colour profile state, so a mark set on one shows on the other; a result that is no longer the current one (analysed again elsewhere) offers no button.
- **The sheet (`AiReportSheet`):** "Shikoyat qilish", the four reasons in the owner's order as a one-choice group ("Haqoratli yoki noo‘rin", "Xavfli maslahat", "Noto‘g‘ri yoki ma’nosiz", "Boshqa"; none picked at first), an optional note with its counter that stops at 500 counted as the server counts (the trimmed text's UTF-16 code units: an emoji counts two, so 250 emoji fill it; a paste that would pass the limit keeps as much of the pasted text as fits, never half of an emoji, and the rest of the note, the cursor and the composing range stay where they were). The field has no `maxLength`, because Flutter's counts what people see as characters; a screen reader hears the limit, "Ko‘pi bilan 500 ta belgi", "Yuborish" (on once a reason is picked; a spinner while sending, the reasons, the note and "Bekor qilish" locked) and "Bekor qilish" (nothing sent). It opens over the whole app on the root navigator, the tab bar included. While a report is sent it cannot be closed: `PopScope` holds the scrim and the back button, and the sheet is never dragged closed (a drag pops the route without asking `PopScope`), so "Bekor qilish" is the visible way out. An error appears at the top of the sheet and is scrolled into view, also when the keyboard is up.
- **Sending (`AiReportController`, one autoDispose notifier per reported object):** `POST /api/v1/ai-reports` with the kind, the id (the message, the choice's `pickId`, the outfit, or the colour profile with the `analyzedAt` the user saw), the reason and the trimmed note (none when empty). It names the object, never its text. A second press while sending sends nothing; every failure is caught (not only `ApiFailure`), and the state is checked as still alive after the await. 201 and 200 (the report the server already had) both end in "Shikoyatingiz yuborildi. Rahmat!", with a light haptic. Errors keep the sheet, the reason and the note: no network and the other failures say the app's usual words; `RATE_LIMITED` says how long to wait from `Retry-After` (`waitText`); a `VALIDATION_ERROR` on `note` shows under the field until it is edited; `NOT_FOUND` (the text is gone, a day-old choice, or a result analysed again) closes the sheet, says "Bu natija endi mavjud emas yoki yangilangan." and the surface reads its content again (a generated card only drops its button). The log line holds the kind and the failure, never the note.
- **The mark:** after a report the button gives way to "Shikoyat yuborildi" (a check, not a button). It survives reloads through the server's `reported` (on stylist messages, saved outfits and the colour profile); a read that the server answered before the report was stored keeps the mark too (each controller remembers what was reported from it). A generated choice is not read again once done, so its mark lives in `GenerateState.reportedChoices`.
- **Saving a generated outfit** sends the generation's `pickId` with every save, and with every feedback that stores the outfit (`NewOutfit.pickId`); the server alone decides whether to mark the explanation as the stylist's.

## Profile, colour profile, settings (3.9, implemented)

- **Profile:**
  - Shows name and email (read-only; a long name shrinks rather than breaking a word, `FittedTitle`), liked and disliked styles and colours, the colour-profile card, log out and delete account.
  - Editing covers the name (1–60 characters, trimmed; it can't be cleared once set) and the four preference lists (at most 20 each; an item can't be both liked and disliked; an emptied list is sent as `[]`).
  - Save sends **one** PATCH with only the changed fields (nothing changed → no request), then GETs the profile again, so the screen shows the server's truth.
  - A failed save keeps the edits for an explicit Retry. Nothing is retried automatically; 401 uses session recovery.
- **Body fields — BACKEND CHANGE REQUIRED (`ProfileRow`):**
  - The server stores and returns gender, preferredFit, height, weight, ageRange, bodyShape, clothingSize, skin/hair/eye fields and typicalBudget. The OpenAPI `ProfileRow` is only `{id, userId}`, so the generated client drops them.
  - The app neither reads them (no raw JSON, no undocumented fields) nor writes them blind. A real-backend test documents the gap.
  - Follow-up: expand `ProfileRow`, then regenerate the client.
- **Colour profile:**
  - `GET /color-profile` has two states (`oneOf`): not analysed (with message), or analysed (season, undertone, contrast, recommended/neutral/caution colours, skin/hair/eye colour, date, disclaimer). Both decode with the generated client.
- **Selfie analysis:**
  - A consent screen comes **before** any camera or photo permission prompt. It says the image is processed once and not stored by the server, nor sent to an external AI service; only derived colours are kept; they can be deleted on the colour-profile screen (Phase 4.3) or with the account; and the result is a styling estimate.
  - Camera (front preferred) or gallery.
  - The 3.5 `ImagePreparer` with `maxSide: 1024` produces JPEG with EXIF/GPS stripped (fail-closed), within the existing size limits. The wardrobe keeps its default of 4096.
  - Bytes stay in memory only (the picker's temporary copy is deleted); there are no selfie URLs.
  - One multipart POST per action, never retried automatically (no Idempotency-Key exists).
  - Outcomes: 422 → rejected (choose another photo; Phase 4.3 shows advice per `PHOTO_QUALITY_TOO_LOW` reason and for `SKIN_NOT_VISIBLE`); 4xx and 503 `ANALYSIS_UNAVAILABLE` → failed (explicit retry); timeout, network or other 5xx → **unknown**, then one `GET /color-profile` shows the server's current result **as such** (with its date, never claimed as this attempt). Analysing again is explicit. A confidence below 0.4 shows a warning.
- **Account deletion:**
  - Typed confirmation (`O‘CHIRISH`) and an explanation that deletion is immediate, irreversible and ends every session. One `DELETE /account`, never retried automatically.
  - The red pill is pinned under the page; above text 1.3 it is part of the page, right after the field that enables it, so a disabled button is never in view while the field is not.
  - 200 or 404 means deleted. 404 is authoritative: the user row is gone, while the access token is a stateless JWT.
  - Timeout, network or 5xx → unknown. "Tekshirish" sends DELETE again explicitly, and 404 confirms.
  - After confirmation, the app removes this user's per-user keys (onboarding marker, pending upload record, weather city, reminder setting — `LocalUserData`), never another user's. It then calls `SessionController.endAfterAccountDeletion()`: tokens are cleared **without** `/auth/logout` (the server already deleted every session), and the sign-out reason `accountDeleted` makes the sign-in screen say "Hisobingiz o‘chirildi.". The in-memory picture cache is emptied by `signedOutCleanupProvider` (`lib/core/session/signed_out_cleanup.dart`) on that sign-out, as on every other.
  - If the session can't be renewed during an unconfirmed deletion, nothing is claimed or cleared and the sign-in screen says the account *may* have been deleted.
- **Contract follow-ups (backend, not done here):**
  - Expand `ProfileRow` and regenerate the client.
  - A colour-profile delete endpoint.
  - An Idempotency-Key on `POST /color-profile/analyze`.
  - Correct the analyse contract (the backend also accepts HEIC; a wrong type or a file over 8 MB returns 422 `INVALID_IMAGE`, while the contract lists 415/413).
  - Analysis history if needed.
- **Mobile follow-up (3.4):** onboarding let the user pick more than 20 favourite or disliked colours (there are 23 options), while the contract allows 20. Fixed in 3.10.

## Release readiness hardening (3.10, implemented)

- **Release configuration fails closed:** a release build refuses `ATLAS_ENV=development` and any local or private host (loopback, RFC 1918, CGNAT, link-local, unspecified, IPv6 ULA/link-local/site-local, IPv4-mapped forms, non-canonical IPv4 literals such as `127.1`, trailing-dot names, `localhost`/`*.local`/single-label names) in every environment; production refuses them in debug builds too. Public hosts are not over-blocked. Development debug builds keep local http. Rules: `lib/core/config/host_policy.dart`; details in `apps/mobile/config/README.md`.
- **Android release signing fails closed:** no `android/key.properties` → release builds fail. The only exception is an explicit command-line `-PallowDebugSigning=true` (not readable from `gradle.properties` or environment variables) for local, non-distributable builds. `tool/check_release_signing_guard.sh` verifies it in CI.
- **Onboarding list limit:** each onboarding list holds at most `ProfileLimits.listMax` (20), the same limit as Profile editing. Unselected colour chips are disabled at the limit (selected ones stay removable); adding to a full list changes nothing, including the opposite list; the PATCH body never carries more than 20 values per list.
- **Accessibility:** a `SignedImage` without a `semanticLabel` is decorative and excluded from semantics with its placeholders (wardrobe grid, outfit lists, outfit detail, candidate cards — each is next to its own text). Chat bubbles are one semantics node of at least 48 px. Widget tests check the Android/iOS tap-target, labelled-tap-target and (on text screens) text-contrast guidelines on the main screens.
- **Weather lifecycle:** Home refreshes stale weather on app resume through the real `AppLifecycleListener`; fresh weather is not refetched; a failed refresh keeps the stale weather visible and marked. Covered by widget tests.
- **CI:** the `flutter-tests` job runs the tests in four parallel parts (`tool/test_part.sh`); `flutter-build` runs format, analyze, a repository hygiene check, a debug APK build, the signing-guard check and the OpenAPI client drift check, with pinned Flutter 3.47.6 and JDK 17; `mobile`, the required check, is green only when both are.
- **Release documents:** `docs/release/mobile-release-readiness.md` (status and gates) and `docs/release/mobile-device-test-plan.md` (manual Android and iOS checklist).

## Offline behaviour

- **Connectivity:** detected with `connectivity_plus` together with request failures; a request failure is authoritative. A banner shows offline state and tabs keep showing the last loaded data in memory.
- **Retries:** safe requests (GET) retry automatically with backoff after reconnecting. Non-idempotent requests are **never** retried automatically; the only exception is uploads with their `Idempotency-Key`.
- **Preserved input:** typed chat messages, the add-item draft and pending uploads.
- **No offline database:** the product does not need one in v1.

## Error handling

There is one error type, `AppFailure`, created from:
- the backend `ErrorResponse` (`code`, `error`, `requestId`)
- Dio/network errors, timeouts and unexpected responses

Every backend code from `ErrorResponse.code` maps to a typed kind and an Uzbek user message, for example `UNSUPPORTED_IMAGE_FORMAT` → "Bu rasm formati qo'llab-quvvatlanmaydi — JPEG, PNG yoki WebP tanlang".
- **Session codes** go to the recovery coordinator, not to screens.
- **Validation errors** (`details[].path`) map onto form fields.
- **Raw exception text is never shown.** `requestId` is shown in the error details for support.

## Environment configuration (3.2, implemented)

`AtlasEnvironmentConfig`, in `lib/core/config/environment_config.dart`, is validated at startup and fails fast. Values come from `--dart-define-from-file=config/<env>.json` or from `--dart-define`.

| | development | staging | production |
|---|---|---|---|
| `ATLAS_API_BASE_URL` | http or https (local backend allowed) | **https required**; local/private hosts rejected in release builds | **https required**; local/private hosts rejected |
| release build | **refused** (fails at startup) | allowed | allowed |
| debug features | yes (debug builds only) | no | no |
| log policy | verbose (`off` in release builds) | warnings | **off** |
| timeouts and retry policy | defaults (see *Retry*) | same | same |

- **Base URL:** must be an origin only, with no path, query, fragment or credentials.
- **Committed configs:** only `config/development.json` and placeholder `*.example.json` files. Real `staging.json` and `production.json` are git-ignored and created by the release pipeline.
- **No secrets:** none are in the app or the config files.

**Commands:**
```bash
flutter run --dart-define-from-file=config/development.json
flutter run --dart-define-from-file=config/staging.json            # created by the pipeline
flutter build apk --release --dart-define-from-file=config/production.json
# or explicitly:
flutter build apk --release --dart-define=ATLAS_ENV=production --dart-define=ATLAS_API_BASE_URL=https://api.example.com
```

## Android and iOS configuration

- **IDs:** application ID and bundle identifier `uz.lookly.app`; display name "Lookly". The ID is permanent once the app is published to a store.
- **Android:**
  - minSdk 24, target SDK 36, compile SDK 37, written out in `android/app/build.gradle.kts`. `INTERNET` permission in the main manifest.
  - Network security: release builds forbid cleartext. The debug variant allows cleartext only to `10.0.2.2`, `localhost` and `127.0.0.1` for the local backend.
  - `allowBackup="false"` and backup exclusion rules.
  - Debug builds are an app of their own, `uz.lookly.app.debug`, "Lookly (debug)", next to the store's.
  - Release signing comes from `android/key.properties`, which is not committed; without it release builds fail (3.10; local opt-in `-PallowDebugSigning=true` for a test APK only). Google Play's App Bundle is built, signed and checked as [`docs/release/android-release.md`](../release/android-release.md) says. R8 shrinking is enabled for release: keep each release's `mapping.txt` to read its Java crash reports.
  - `AtlasApplication` installs the crash records first (`CrashRecords.kt`): uncaught Java/Kotlin exceptions, and on Android 11+ native crashes and ANRs from the exit history, sent at the next start ([`docs/ai/monitoring.md`](../ai/monitoring.md)).
- **iOS:**
  - The App Transport Security default applies with no exception (`test/app/ios_project_test.dart`). Local development needs none: iOS allows local addresses by default, and Dart's own sockets do not go through App Transport Security.
  - Usage descriptions for camera, photo library and location are added in the phases that use them.
  - Keychain accessibility: `first_unlock_this_device`. The Keychain outlives the app, so the secure store is emptied on the first run after an install, before anything is read from it (`lib/core/session/fresh_install.dart`).
  - Building needs macOS and Xcode. In environments without them, iOS is verified statically (project and plist validity, `flutter analyze`).
- **Logging:** the redacting logger is disabled in release (`kReleaseMode`); `debugPrint` is never used for API data.

## Design system

The product's name is **Lookly** (the repository, packages and internal identifiers keep the earlier working name, `atlas`). The brand specification (November 2026) fixes the palette, the mark and the typeface.

- **Tokens** (`core/design/tokens.dart`):

| Token | Value |
|---|---|
| background | `#FAF9FF` |
| surface | `#FFFFFF` |
| text primary | `#17112B` |
| text secondary | `#5D586B` |
| accent | `#5B21B6` |
| accent strong / bright (app icon gradient) | `#4C1D95` / `#7C3AED` |
| accent soft | `#EEE7FF` |
| ink (hero surfaces) | `#1F1147` |
| sand (behind clothing photos) | `#F3EBDD` |
| success | `#166534` |

  Plus hairline, skeleton, warning and error tones; `onInkMuted` for secondary text on ink; the lavender icon-tile gradient; a soft card shadow; a 4-pt spacing scale; restrained radii (8/12/16/24, cards 20); and motion durations (150/250/400 ms).
- **One source for brand colours:** `tokens.dart`. `bun run brand:write` (`apps/web/scripts/brand.ts`) carries them to the web palette's base variables (`globals.css`; the other variables follow with `var()`), `src/lib/brand-colors.ts`, and Android's `values/colors.xml` (launcher and launch screen). To change a colour: edit `tokens.dart`, run it, commit the result. A web test (`brand-assets.test.ts`) and a mobile test fail when a generated text file is out of date.
- **Contrast is tested in code:**

| Combination | Contrast | Rule |
|---|---|---|
| primary text on background | ≥ 7:1 | |
| secondary text on surface and background | ≥ 4.5:1 | |
| white on accent | ≥ 4.5:1 | |
| white on ink | ≥ 7:1 | |
| `onInkMuted` on ink | ≥ 4.5:1 | |
| primary text on sand | ≥ 7:1 | |
| white on success | ≥ 4.5:1 | |

- **Typography:** Manrope, bundled in `assets/fonts` (SIL Open Font License, registered with the licence page at start-up). Every style names the family, so the app looks the same on every phone. Scale: display 30/800, headline 24/800, title 18/700, body 16/500, caption 12/600; `labelSmall` is a readable small style, and the spaced uppercase overline (`AtlasType.overline`) is used only for short section labels.
- **Brand mark:** one image, `apps/web/brand/lookly-mark.webp` (the mark on white). `bun run brand:write` cuts it out and writes the Android icons (legacy, adaptive and themed), the Android launch mark, the iOS icons, the web icon (`public/logo.png`) and the two marks the app shows (`assets/brand/mark.png`, `mark_light.png` for dark grounds). To change the mark: replace the image and run it. `AtlasLogo` shows the mark with the "Lookly" wordmark (Manrope 800, −0.04em). The native launch screen and the Flutter splash share the same light ground and mark. The consent step, the code steps of the sign-in and of linking, and linking's first step share one layout (`AuthFormScaffold`): the approved screens' violet backdrop, a back chevron and the Lookly logo on one row (`AuthLogoHeader`; the logo alone on the consent step, which has nothing to go back to), a picture on a lavender circle cut from the owner's mockups (`AuthIllustration`, `tool/design/circle_illustration.py`: the SMS bubble, the e-mail's envelope, or a Lucide glyph on the bare circle for the consent step), a centred 40 pt title with a darker line under it, a 14 pt gutter, and the large pill as the main action (`LooklyPillButton.large`: 56 pt, a vertical violet gradient `violetPill`, a violet glow `pillGlow`, a 19 pt label; the owner's wish of 2026-12-21, one look on every such screen). On a short screen or at large text (`AuthFormScaffold.compact`) the title is 32 pt and the room around it stays tight, so the form still starts within the first screen. The first sign-in screens, by phone and by e-mail, follow the approved mockup `design/m8-phone-sign-in.jpg` and keep its own layout and buttons (the owner chose this on 2026-12-21). There is no password and no registration page since AU: a new account passes the consent step, which takes the required birth date on Uzbek day/month/year wheels (never after today; stored by the server, sent to no AI; under 18: "Adults only" above) and has one required consent box (the two documents as inline links and being 18 or older, `ageConfirmed`). The six boxes (`core/widgets/code_boxes.dart`, typed boxes lavender) and the resend link (`core/widgets/resend_code_link.dart`, "Kodni qayta yuborish 0:45" with the time in bold) are shared by the SMS and the e-mail code steps.
- **Home** (M5, the owner's mockup `apps/mobile/design/m5-home.png`): the date and greeting from the phone's local time (`homeClockProvider`), read again at every full hour and when the app returns from the background, so an app left open past midnight shows the new day; a violet haze behind frosted white tiles (`AtlasColors.homeBackdrop`, also under the status bar); one card system (`AtlasCards`: radius 24, padding 16, gap 12, inner corners 16); a card with the date, a time-of-day greeting with the first name and the user's initial; the violet "Bugungi obraz" card showing the first suggestion's clothes large, standing on an oval podium (the stage is as tall as the card's width allows, 150–210) (empty wardrobe: "Kiyim qo‘shish"). The stage has the colour background removal puts the garment on (`AtlasColors.cutout`, the colour `StudioCutout` places it on), so cut-out photos show without a box; they are not transparent, so they cannot float over the violet as in the mockup. While it loads the card shows a skeleton with a screen-reader label; a failed automatic request is told on the card only, never as an error on the Outfits screen; the weather tile (the owner's 3D icon, the temperature with a plus above zero as in the mockup, place and condition, one clothing tip; a tap opens the full weather card in a sheet) beside the wardrobe tile (the large count and the newest three thumbnails side by side, none covering another, of the whole wardrobe, `WardrobeListState.overview`, kept while the Wardrobe tab filters one category; a failed load says so with "Qayta urinish") — one under the other on narrow phones or with large text, and the full weather card while the weather is unknown; "Qayerga borasiz?" with the owner's 3D occasion icons (sized by visual weight) in a grid of equal chips, as many to a row as fit (3 × 2 on a 390 pt iPhone, 2 per row with large text), never scrolled sideways or cut; the last chosen marked (each opens suggestions for that occasion and asks once); and "Stilistdan so‘rang" with the approved 3D sparkle avatar (`StylistAvatar`, in a white ring on light cards). On an iPhone 390×844 with its safe areas and on a 320×568 phone, at text 1.0 and 1.6, the floating tab bar sits above the home indicator, 20 pt from each side, the date starts below the status bar, and at the end of the page the last card ends at least 12 pt above the bar (`home_layout_test.dart`). Tests keep every word in the tiles whole at 390, 360 and 320 px and the 1.6 text cap, measured with the real font (`test/app/home/home_layout_test.dart`).
- **Wardrobe** (M5, the owner's mockups `apps/mobile/design/m5-wardrobe.png` and `m5-wardrobe-empty.png`): the same haze and card system as Home (`LooklyCard` in `lib/core/widgets`); a header card "Garderobim" with the whole wardrobe's count (`WardrobeListState.overview`); the category filter as pills sized to their labels in a row that scrolls sideways and fades out at its end (labels never cut); the clothes two to a row (three on a tablet), each on a cut-out tile showing the whole garment, its whole name (as many lines as large text needs) and its colour dots, an amber "Tekshiring" badge when the analysis needs a look; a violet "Qo‘shish" pill above the tab bar (the camera icon alone on a phone narrower than 360 pt or above 1.3 text, still read as "Kiyim qo‘shish"); empty, the approved photo illustration with "Garderob bo‘sh" and a full-width "Kiyim qo‘shish" (and no floating "Qo‘shish"). At 390×844 (iPhone safe areas) and 320×568, text 1.0 and 1.6, the title and the pill labels are whole, no word of a name is broken, and the last row scrolls clear of the add button and the tab bar (`wardrobe_layout_test.dart`).
- **Outfits** (M5, the owner's mockups `apps/mobile/design/m5-outfits.png`, `m5-outfits-saved.png` and `m5-outfits-saved-empty.png`): the same haze and card system; a header card "Obrazlar"; the three tabs (Tavsiya, Saqlangan, So‘nggi) as three equal segments on a frosted pill, the current one violet, each at least 48 pt and read as a selected or unselected button. Tavsiya: the weather in one compact card (`WeatherStrip`: the 3D icon, "+8°", place and condition; a chevron and a tap open the full weather card in a sheet as tall as its content, shared with Home's weather tile (`showWeatherSheet`); the full card itself while the weather is unknown); "Qayerga?" with the occasion pills (`LooklyPillRow`, as in Wardrobe); a full-width violet "Obraz tanlash" / "Boshqa variant"; each suggestion a card with the score as a violet badge ("86% mos", read as "1-variant, moslik 86 foiz"), the clothes on cut-out tiles, four across (more scroll sideways; each read as "name, role"), the reasons as soft violet pills with an icon by reason code (a snowflake for the weather below 12°), the explanation in grey, "Nega aynan shu? ›" (48 pt) opening all of it, and Yoqdi / Yoqmadi / Saqlash pills in one row when their labels fit (a 390 pt phone at normal text), otherwise saving on its own row, and each pill on its own row when even two do not fit; a refused save shows why and "Qayta saqlash"; once saved, "Ochish" (read as "Saqlangan obrazni ochish"). Saqlangan and So‘nggi: each outfit a card with its clothes as a 2×2 collage on cut-out tiles, a hairline, the title ("Ish uchun obraz", "Kundalik obraz"), the day ("2-dekabr") and the weather it was made for as a tag ("+12° · Ochiq"); in So‘nggi a bookmark on the saved ones; when the tag or the title's longest word would not fit beside the collage (a narrow phone or large text, measured with the real font) the four tiles go in a row above the words. Empty: the owner's bookmark-and-rack illustration with "Saqlangan obrazlar yo‘q" (So‘nggi: the outfit illustration with "Hali obraz yo‘q") and the hint. At 390×844 and 320×568, text 1.0 and 1.6, the tabs share one label size and they and the pills are at least 48 pt, no label is cut and no word is broken, even "Momaqaldiroq" at 360–412 pt and text 1.3–1.6 (`outfits_layout_test.dart`).
- **Item detail** (M5, the owner's mockup `apps/mobile/design/m5-item-detail.png`): a full-screen page over the tab bar, as the other detail pages (the mockup shows the bar; the pages above the shell stay as they are); no title bar: round frosted buttons with Lucide icons (`RoundIconButton`: back; edit and a red delete once the item is loaded), each 48 pt and read by name; the whole garment on the cut-out colour in a wide card; the name in large bold type with the colour, formality and season pills; the amber notice "AI N ta xususiyatda ishonchsiz…" with an info icon (`ReviewBanner`); "Xususiyatlar" in one white card (`AttributeReviewList`, also on the add screen): the name on the left in grey, the value in bold on the right half, an amber dot on an attribute to check (read as its confidence) with "To‘g‘ri" / "Tuzatish" under its name (each a 48 pt target), "Siz tuzatgansiz" after a corrected value; "Siz tuzatgan maydonlar" as "Naqsh: Yo‘l-yo‘l → **Bir rangli**"; the delete question as a white rounded card with "Bekor qilish" as a white pill and "O‘chirish" in soft red (one under the other when they do not fit side by side; `LooklyConfirmDialog`, also the stylist's "Yana yuborasizmi?"). At 390×844 and 320×568, text 1.0 and 1.6, the buttons are 48 pt, no word is broken and the last line scrolls above the bottom edge (`item_detail_layout_test.dart`).
- **Stylist** (M5, the owner's mockup `apps/mobile/design/m5-stylist.png`): the list has the header card "Stilist", the violet card "Shaxsiy stilistingiz" with the sparkle avatar (the avatar above the words when "stilistingiz" would not fit beside it; above text 1.3 the card is compact: a 48 pt avatar instead of 72 and only the description's first sentence, read whole by screen readers, so the first conversation is in view even at 320×568), the conversations as frosted cards (a Lucide speech bubble on a lavender tile, the title, the last message, the time: "14:20" today, "Kecha", else "28-noyabr") and the violet "Yangi suhbat" pill (the plus alone on a narrow phone or with large text). A conversation has no title bar: a frosted header card with back, the title and refresh; empty, the large sparkle, "Nima haqida gaplashamiz?" (`FittedTitle`: the type shrinks rather than breaking a word) and four suggestions with Lucide icons and a chevron; messages as the user's violet bubbles on the right and the stylist's white ones beside the sparkle, each with its time on the phone's clock; "Stilist yozmoqda…" as three dots under the sparkle; the composer with the occasion pills (`LooklyPillRow`), a frosted input with a pencil, a round violet send button (52 pt, an arrow) and the disclosure with an info icon; the placeholder shrinks rather than ending in "…"; above text 1.3 the composer is compact: no pencil, and the disclosure on one line that a tap shows whole (a 48 pt toggle; screen readers read it whole). At 390×844 and 320×568, text 1.0 and 1.6, no word is broken, the targets are at least 48 pt and the composer stays above the bottom edge (`stylist_layout_test.dart`).
- **Profile** (M5, the owner's mockup `apps/mobile/design/m5-profile.png`): the header card "Profil"; the violet card with the initial on a white circle, the name, the email (it wraps after "@" and each ".", never shrunk or cut) and "Lookly bilan 2026-yil noyabridan beri" (the account's `createdAt`), opening the editor; the numbers card — clothes (`WardrobeListState.overview`, "+" when more pages exist), saved outfits and conversations (the server lists at most 50 of each, so a full list reads "50+"), each read as one phrase; how complete the profile is (a violet bar on lavender; gone once complete); the colour profile with a Lucide palette tile, season and undertone and, once analysed, the first five suiting colours as dots (read as "Sizga mos ranglar: …"); "Uslub" and "Ranglar" with "Yoqadi" lavender pills and "Yoqmaydi" (a "no" sign) outlined ones, the caption beside the pills and above them when narrow; "Afzalliklarni tahrirlash" as the violet pill; the documents (terms, then privacy, as on About) and "Chiqish" as rows with Lucide icons on lavender tiles; "Hisobni o‘chirish" quieter, in red. At 390×844 and 320×568, text 1.0 and 1.6, no word is broken, rows are at least 48 pt and the last row ends above the tab bar (`profile_layout_test.dart`).
- **About and help** (M5, the owner's mockup `apps/mobile/design/m5-about.jpg`): a full-screen page from Profile's first settings row; the pushed pages' header (`LooklyTopBar`: the round back button, "Ilova haqida" centred; a long title keeps 8 pt clear of the buttons and shrinks rather than touching them); the Lookly mark and "Shaxsiy AI stilist · Versiya 0.1.0" (the app's own version); "Yordam" lists only the contacts the server serves (`GET /api/v1/app/support`, set by the owner in the admin panel: Telegram opens `https://t.me/<username>`, email a `mailto:` link, the FAQ its https page, through `linkLauncherProvider` (the app's one link opener, also used by the update screen); each value checked again by the app before it opens it, so only an https page, a plain address or a Telegram name is ever opened; none set → no card; while loading a card-shaped placeholder; a failed load → a retry row that shows its progress; a link nothing opens → a message); "Huquqiy" opens the two documents in the app; "© <year> Lookly" (`about_screen_test.dart`).
- **The other M5 screens** (each described with its approval and tests in `docs/plan/M5.md`, M5.10–M5.19): the consent step, the code steps and the profile's linking on `AuthFormScaffold` (an even violet ground, the chevron-and-logo row, a circle picture, the 40 pt title and the large violet pill, `test/support/auth_look.dart`), the first sign-in screens in the phone mockup's own look (`sign_in_layout_test.dart`); adding an item (camera or gallery cards, the analysis, `AttributeReviewList`; `add_item_layout_test.dart`) and correcting its attributes (choice pills per attribute; `edit_item_layout_test.dart`); the style questions after sign-up (`onboarding_layout_test.dart`); the outfit page (the clothes on the stage, the explanation, like, dislike and save; `outfit_detail_screen_test.dart`); the colour profile and the selfie analysis (`color_profile_screen_test.dart`); the profile editor (`profile_edit_screen_test.dart`); deleting the account (`delete_account_screen_test.dart`); the legal document page (`legal_document_screen_test.dart`); the shared loading, empty, error and "page not found" states (`state_views_test.dart`, `tab_states_layout_test.dart`). The layout tests run at 390×844 and 320×568 with text 1.0 and 1.6 (the shared states: 390×844 at 1.0 and 320×568 at 1.6). The consent screen (`/consent`) uses the sign-in frame (`consent_test.dart`).
- **Shared widgets** (`lib/core/widgets`): the violet and white pill buttons with a loading state read as "bajarilmoqda" (`LooklyPillButton`, also the main button of the intro and update screens); frosted cards and the header card (`LooklyCard`, `LooklyHeaderCard`); settings rows, choice pills and cards, the confirm dialog, round icon buttons; the pushed pages' header (`LooklyTopBar`: a long title keeps 8 pt clear of the buttons and shrinks rather than touching them); skeleton loaders that respect reduced motion; the empty, error and offline states (`state_views.dart`, `NetworkBanner`); `AtlasPage`, the frame of a tab's first page.
- **Navigation:** `LooklyTabBar`, the floating glass capsule (see "Tab shell" above), sized for one-handed use.
