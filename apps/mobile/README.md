# ATLAS mobile (Flutter)

The native ATLAS app for Android and iOS: the primary product UI. The backend is `apps/web`, and the API contract is `docs/api/openapi.json`.

Architecture and decisions: [`docs/architecture/mobile-app.md`](../../docs/architecture/mobile-app.md).

## Requirements

- Flutter 3.47 (stable) and Dart 3.13
- Android: Android SDK 36, NDK 28.2 and JDK 17 or newer
- iOS: macOS with Xcode. iOS can't be built on Linux.

## Run

```bash
cd apps/mobile
flutter pub get
flutter run --dart-define-from-file=config/development.json
```

The backend must be running (see the root `README.md`). Configuration is described in `config/README.md`.

## API client

```bash
tool/openapi/generate_api.sh          # regenerate packages/atlas_api from docs/api/openapi.json (Docker)
tool/openapi/generate_api.sh --check  # fail if the committed client is out of date
```

## Checks

```bash
dart format --output=none --set-exit-if-changed lib test tool integration_test
flutter analyze
TZ=UTC flutter test   # the golden tests require UTC
flutter build apk --debug --dart-define-from-file=config/development.json
tool/check_release_signing_guard.sh   # after a build: release signing fails closed
```

CI runs the same steps (jobs `flutter-build` and `flutter-tests`, gathered by `mobile`, in `.github/workflows/ci.yml`) plus `tool/openapi/generate_api.sh --check`.

## Release

- Release builds need a staging or production config (never `development`) and `android/key.properties`; see `config/README.md`.
- Release readiness and the remaining gates: [`docs/release/mobile-release-readiness.md`](../../docs/release/mobile-release-readiness.md).
- Manual device checklist (Android and iOS): [`docs/release/mobile-device-test-plan.md`](../../docs/release/mobile-device-test-plan.md).

Session integration tests against a **local, disposable** backend (skipped otherwise; see the header of `test/integration/backend_session_test.dart`; they cover sessions, onboarding, the wardrobe, attribute corrections, interrupted-upload recovery, weather, outfits, the AI stylist, profile, colour profile and account deletion; run the backend with `WEATHER_PROVIDER=mock`):

```bash
ATLAS_IT_BASE_URL=http://127.0.0.1:3100 flutter test test/integration/
```

## Layout

| Path | Contents |
|---|---|
| `lib/app/` | App root, router (`go_router`), tab shell, Home; the only place features meet (Profile's numbers, `profile_stats.dart`) |
| `lib/core/design/` | Design tokens, typography, theme |
| `lib/core/widgets/` | Shared UI: buttons, cards, skeletons, empty, error and offline states |
| `lib/core/config/` | `AtlasEnvironmentConfig` (environment, URL, logging, timeouts, retry) |
| `lib/core/network/` | HTTP layer around the generated client: headers, Bearer, retry, errors, connectivity |
| `lib/core/session/` | Secure token storage, auth state, sign-in by a code, logout, refresh and recovery (client-recovery-vectors.json), the per-user local keys removed on account deletion |
| `lib/core/navigation/` | Route paths (`AtlasRoutes`); the router itself is in `lib/app/` |
| `lib/core/media/` | Image pipeline: preparation (JPEG, EXIF/GPS removal), probe, hashing, photo picking, thumbnails |
| `lib/core/profile/` | Profile data and choices, the birth date field and its rules, the one profile repository |
| `lib/core/catalog/` | Wardrobe and outfit labels, the occasion list |
| `lib/core/legal/` | Legal texts, the consent gate and checkbox |
| `lib/core/contact_code/` | The steps by a phone number or an e-mail address and a code, shared by sign-in and linking: the channels, the code flow, its two views, leaving when a channel is switched off |
| `lib/core/app_policy/`, `lib/core/support/` | Feature switches, maintenance and version policy; support contacts |
| `lib/core/analysis/`, `format/`, `text/`, `time/`, `links/`, `domain/` | Confidence bands, date and phone formats, Uzbek text normalisation, refresh throttle, link launching, list equality |
| `lib/features/auth/` | Splash, sign-in by a phone number or an e-mail address, the closed sign-in |
| `lib/features/onboarding/` | Onboarding gate, steps and the single profile save |
| `lib/features/wardrobe/` | Wardrobe list, item detail, add flow, idempotent upload, analysis review (confidence levels), attribute editor (PATCH), interrupted-upload recovery |
| `lib/core/weather/` | Location (one coarse read, rounded to ~1 km), manual city, current weather with an in-memory 30-minute cache |
| `lib/features/outfits/` | Outfit suggestions (backend-made), save/feedback, saved and recent lists, detail (rename, unsave, delete) |
| `lib/features/stylist/` | AI stylist: conversation list and chat (one POST per send, draft kept until confirmed, unknown-outcome handling) |
| `lib/features/profile/` | Profile (name, birth date, style/colour preferences), "Kirish usullari" (linking or changing the phone number and the e-mail address by a code), colour profile + consented selfie analysis (EXIF-free JPEG ≤ 1024 px, memory only), account deletion with local clean-up |
| `lib/app/home/` | Today: the weather card and the entry to outfit suggestions |
| `test/fixtures/images/` | Image fixtures for the preparation tests (see its README) |
| `packages/atlas_api/` | Generated API client. **Never edit**; regenerate with `tool/openapi/generate_api.sh` |
| `lib/core/logging/` | Redacting logger, silent in release builds |
| `lib/features/<feature>/` | One folder per product area (`data/`, `domain/`, `presentation/`); a feature never imports another feature or `lib/app/`, checked by `test/app/cross_feature_imports_test.dart` |
| `test/` | Unit and widget tests, mirroring `lib/` |

Material comes from the `material_ui` package. Import `package:material_ui/material_ui.dart`, never `package:flutter/material.dart`.
