# Lookly mobile: release readiness

Where the first release stands (owner decisions of 2026-11-29: Android first, free;
subscriptions in the first update; iOS later). Updated at M7 (2026-11-29) and in F1
(2026-12-11). Each item
is **done** (with the evidence and where it is checked), **open** (who does it), or
**later** (not part of the first, Android-only release). The checklist behind it is
`.claude/skills/lookly-release/SKILL.md`; nothing is marked done from memory.

## Summary

| Level | Status |
|---|---|
| Code | **Ready for a first Android build.** Every automated check passes locally and in CI (at F1.2: Flutter 2059 tests, the Go server with its database tests, the website and the browser suites). F1 audited security (`security-audit.md`) and performance (`docs/plan/F1.md`). The app shows "update the app" when the server stops serving its version (M7). |
| Server | **Staging runs** on the owner's VPS at `lookly.uz` since 2026-12-07 (D1, `docs/deploy/staging.md`), deployed from GitHub by the owner. Production is not set up. |
| Devices | **Earlier versions tried by the owner on two Android phones** (told on 2026-12-28; phones, versions and results are not written down). The release version is still to be checked. The owner's Uzbek checklist (`device-checklist-uz.md`, F1.3) is ready; results are recorded in `mobile-device-test-plan.md` as they come. |
| Store | **Not ready.** Needs the owner's Google Play account, the upload key, the listing and the data safety form. |

## Done (checked automatically)

| Item | Evidence |
|---|---|
| Configuration fails closed | A release build refuses `ATLAS_ENV=development`, plain `http` and local or private hosts; tests in `test/core/config/` |
| No cleartext in release | `android/app/src/main/res/xml/network_security_config.xml`; CI's repository hygiene step |
| Tokens only in Keystore-backed secure storage, never logged | `lib/core/session/token_store.dart` and its tests; logging is off in release builds |
| Release signing fails closed | `tool/check_release_signing_guard.sh` in CI |
| The signed App Bundle can be built and is checked | `docs/release/android-release.md`; CI's job `android-release` builds one with a throwaway key on every pull request that changes the app. Not yet run with the owner's key |
| R8 and resource shrinking on | `android/app/build.gradle.kts` (`isMinifyEnabled`, `isShrinkResources`) |
| SDK levels | `minSdk` 24, `targetSdk` 36 (what Google Play requires since 2026-08-31), `compileSdk` 37 (flutter_local_notifications, ADR 0014), written out in `build.gradle.kts` and checked in the finished bundle. Check Google Play's target level again at submission |
| Generated API client equals the contract | `tool/openapi/generate_api.sh --check` in CI |
| Account deletion in the app | Profile → delete account; widget and backend tests; public page `/delete-account` (W0) |
| Privacy policy and terms at a public address | `/privacy`, `/terms` on the website, linked in the app. The texts are drafts until legal review (below) |
| Crash reports | Dart errors and Android native crashes reach the server log and are kept without the stack for 90 days for the admin panel (`POST /api/v1/client-errors`, `docs/ai/monitoring.md`) |
| Old apps are sent to the store | The per-platform policy in the admin panel (`LOOKLY_MIN_APP_VERSION` for requests without a platform); the update screen with the owner's store link or the built-in Google Play link (M7, P0, `docs/plan/M7.md`, `docs/plan/P0-app-policy.md`); device check A48 |
| A new version is offered; the app can be paused | The optional update sheet ("Keyinroq": 3 days per version) and the maintenance screen (P0.5, `docs/plan/P0-app-policy.md`); device checks A49, A50 |
| A demo account for store reviewers (made, but **reviewers cannot sign in to it yet**: see the blocker below) | `lookly demo-seed` (B7.8); its user ID goes on the test accounts' list before a review (below). One made before A1 (ADR 0024) needs a birth date and both AI consents: run the seed again with `--apply --reset`; without `--reset` it adds nothing |
| App icon and splash | The Lookly mark (device check A47) |

## Open before the first Android release

| Item | Who | Notes |
|---|---|---|
| **Blocker: the reviewers' way in** | Owner decides, Claude builds | The app has no password sign-in (`docs/plan/AU-one-sign-in.md`), and the demo account has only an e-mail and a password: a reviewer cannot open it. Nothing is submitted to a store before it has a way in |
| **Server first, then the app** | Claude, at release, with the owner's go-ahead | The app with one sign-in needs the server part of AU (migrations 00026 and 00027). With an older server it offers no e-mail sign-in, and with SMS off nobody can sign in |
| **Mail or SMS must be on** | Owner | The app signs in only by a code: with mail and SMS both off it shows "Kirish hozircha yopiq" to everyone. Checked on the server before every rollout |
| Production server on a domain with HTTPS | Owner (go-ahead for production, rule 8), Claude's steps | Staging on `lookly.uz` is done (D1). The release workflow takes the domain from the environment `android-release` |
| Device test plan on two Android phones (API 29–33 and 34+) | Owner (`device-checklist-uz.md`), Claude for the items that need tools | Every item PASS, or FAIL with an accepted exception. Includes real AI (paid; the owner set a cap of $5 on 2026-12-19, set at the provider before the run) |
| Google Play developer account | Owner | One-time fee. In the company's name: an organisation account, not a personal one (owner decision 2026-12-19) |
| Upload key and Play App Signing | Owner, with Claude's steps | Steps: `android-release.md`, "Once, before the first release". The key stays outside the repository (the GitHub environment `android-release` and a password manager) |
| Version for the store | Claude, at release | `pubspec.yaml` `version` and `build_info.dart` together (a test keeps them equal); the server's release commit recorded |
| Release App Bundle on the internal testing track | The workflow "Release Android" builds, owner uploads | Internal → closed → production; staged rollout 1% → 5% → 20% → 100% |
| Data safety form | Owner, with Claude's draft | Account e-mail and name, style preferences, wardrobe photos (EXIF removed), approximate location (sent rounded, not stored), no selfie (the colour profile is switched off, `docs/plan/CP-color-profile.md`), chat messages, crash reports (kept 90 days on our server, no stack) |
| Store listing in Uzbek: text, screenshots, content rating | Owner, with Claude's draft | The rating questionnaire must agree with the age rule: 18 and older (owner decision 2026-12-28) |
| AI-generated content labelled in the app | Decide in M6 | The stylist and the outfit explanations come from AI; check what Google Play asks for at submission |
| Legal texts final | Owner: company name and a lawyer | The privacy policy and terms carry draft placeholders and still say 13 with a guardian's consent, while the server admits only adults and asks for two separate AI consents (`docs/plan/A1-adults-and-consents.md`); changing them bumps the legal version |
| Privacy policy matches M8 | Done 2026-12-08 | Version `2026-12-08.1-draft`, wording approved by the owner: the phone number, the SMS codes and the gateway, the birth date in the profile (`docs/plan/M8.md`). Still a draft for counsel, with the existing placeholders |
| Privacy policy matches B12 part 2 | Done 2026-12-13 | Version `2026-12-13.1-draft`, wording approved by the owner: the stylist's choice and explanation are kept for a day, then deleted (`docs/ai/privacy.md`, outfit generation records). Not a new use of data, so the minimum consent version stays |
| Backup retention period | Owner and counsel, before production | The periods are decided (D2: 7 daily, 4 weekly, 6 monthly, 30 days before a deployment or restore) and enforced by `deploy/backup/prune.sh` ([`backups.md`](../deploy/backups.md), "Retention"); the policy's "[zaxira nusxalar saqlanish muddati]" is still a placeholder. A backup holds a day's stylist choices, deleted accounts and everything else until it goes, up to about 6 months while backups run every night (prune counts only days, weeks and months that have a backup), so counsel writes these periods into the policy |
| support@lookly.uz exists | Owner | Named on the deletion page and in the store listing |
| Personal data hosting in Uzbekistan | Owner, legal review | `docs/deploy/staging.md`, "Before production" |
| Before the release: R1–R3 (owner decision 2026-12-19) | Claude builds, owner approves | Several photos from the gallery at once, sharing an outfit as a picture, phone sign-in first (`docs/plan/README.md`). Phone sign-in shows only once the owner turns SMS on: a real SMS key in the server settings, checked on staging |
| Security release gate | Claude, at release | Run for the whole system in F1.1 (`security-audit.md`; the owner's open decisions L1–L3 are listed there). Run again on the release commit: insecure defaults, dependency audit (govulncheck in CI), static analysis |

## Later (iOS, after the Android release)

- Build and sign on macOS CI; TestFlight on the owner's iPhone.
- Done 2026-12-08: iPhone only (`TARGETED_DEVICE_FAMILY = 1`, no iPad orientations) and the app's privacy manifest `ios/Runner/PrivacyInfo.xcprivacy` (no tracking; the data types listed there; no required-reason API in the app's own code), both checked by `test/app/ios_project_test.dart`. Xcode's privacy report on a Mac is still to run (device test I12).
- `ITSAppUsesNonExemptEncryption`. Done 2026-12-10 (F1): `NSAllowsLocalNetworking` removed from `Info.plist`, checked by `test/app/ios_project_test.dart`; the Keychain is emptied on the first run after an install (`lib/core/session/fresh_install.dart`; code and tests done, device test I09 still open). Every iPhone that already has the app installed has no install marker yet, so the first run of this version empties it once: TestFlight testers, the owner included, are signed out once and see the intro again, and a pending upload, the reminder setting and the weather city are lost. There are no App Store users yet.
- The reviewers' purchase (ADR 0023): Google and Apple review with test purchases against the production server, which takes them only from a test account. Before sending a build with Premium for review, the owner opens the admin panel's Obuna va to‘lovlar, adds the demo account's user ID (shown on its user card) to Sinov hisoblari, and turns payments on for the test accounts or for everyone; the review notes name that account. While the account is not listed, the review's purchase is refused and the review can fail.
- Premium's trial on the iPhone (owner to decide before the TestFlight review): the 7-day trial is the server's own (`POST /subscription/trial`), not an App Store introductory offer, so Apple's review may question it under guideline 3.1.1 (unlocking features in the app without in-app purchase). Options: keep it and explain it in the review notes, set up a free-trial introductory offer on the App Store products instead, or hide the server's trial on the iPhone (`docs/plan/B11.md`).
- `NSCameraUsageDescription` names only the wardrobe; the camera is also used for the colour-analysis selfie.
- The App Store link on the update screen (`lib/features/update/store_link.dart`) once the App Store record exists.
- App Privacy answers (the same data as Google Play's form, and the same types as `PrivacyInfo.xcprivacy`: name, e-mail, phone number, account id, photos, stylist messages and other profile data linked to the user; approximate location and crash data not linked; nothing for tracking).

## Known limitations of the first release

- No offline database: offline shows the last data loaded while the app runs.
- The stylist answers in one piece (no streaming): the message is stored at once and the app reads the answer when the server's worker has prepared it.
- Saved outfits and conversations are not paginated.
- No push notifications from the server and no analytics; the morning reminder is a
  notification the phone schedules itself (G3, ADR 0014).
- Profile body fields (sizes, fit) are not shown or edited.
- In profile editing, adding to a full list is ignored but still removes the value from the opposite list; the chips are disabled at the limit, so the UI prevents it.
