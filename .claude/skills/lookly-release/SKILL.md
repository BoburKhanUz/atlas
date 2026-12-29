---
name: lookly-release
description: Release checklist for Lookly — server (staging then production) and mobile (Google Play internal testing, TestFlight, store submission, staged rollout, rollback). Use when preparing any production deploy, a TestFlight or Play build, a store submission, or when the owner asks whether the app is ready to publish. Do NOT use for ordinary feature work.
---

# Lookly release

A release is a promise to real users. Nothing in this checklist is marked done without
evidence from this release; items that need the owner (accounts, signing keys, store
consoles) are listed for them in Uzbek, with exact steps.

Deploying to production, running migrations there, moving or restoring backups and
changing storage each need the owner's go-ahead for that release (CLAUDE.md rule 8).

When the owner asks whether the app is ready to publish, the `ext-production-readiness`
audit (report-only) runs first; then this checklist.

## Before any release

- [ ] CI green on the exact commit being released. For the app both iOS jobs must have run
      and passed; the Deploy workflow lets the server go without them when GitHub had no Mac.
- [ ] `lookly-security` release gate done: `insecure-defaults`, dependency audit,
      static analysis; open findings fixed or accepted by the owner in writing.
- [ ] Version bumped (`pubspec.yaml` `version: x.y.z+build`); the server release commit recorded in the release notes.
- [ ] `docs/release/mobile-device-test-plan.md` items run on real devices and recorded.
- [ ] Release notes in Uzbek: what changed for users.

## Server (VPS)

1. Deploy the commit to **staging**: GitHub > Actions > Deploy, action `deploy`, target
   `staging`. It takes the images CI built and tested on that commit (nothing is built on a
   server), makes a pre-deploy backup, migrates, switches and waits for health (ADR 0022).
2. Run `deploy/check-stack.py --remote` against staging (one paid analysis when its AI is
   on: owner approval) and the AI smoke (`docs/ai/staging.md`; a dedicated smoke account needs a
   birth date and both AI consents, ADR 0024); open the app on a phone against staging.
3. Before the first production deployment: GitHub's `production` environment exists and is
   protected, and the backup bucket has its lock rule (`docs/deploy/production.md`,
   `docs/deploy/backups.md`).
4. With the owner's go-ahead: the same Deploy with target `production`, of the commit staging
   ran. It makes and checks its own backup (the database and local uploads; R2 objects need
   their own copy), stores it encrypted in the off-site bucket and stops before the
   migrations when that fails. Backups contain personal photos and password hashes: never
   to a chat or a public bucket.
5. Run the smoke checks; watch errors and latency for 30 minutes.
6. Rollback plan, written before deploying:
   - Does the release add a migration (`apps/api/migrations`)? **No:** the way back is
     Deploy with action `rollback` and the full id of the release that runs now (the last
     deployment's log lists the possible ones, up to 5). It runs no migration and leaves
     the database alone.
   - **Yes:** the server refuses that rollback, because the database is newer than the
     older release. The way back is a tested forward fix; or, only with the owner's
     approval and the loss of everything since the backup, the restore of the pre-deploy
     backup and then the rollback (`docs/deploy/backups.md`, "Going back to an older release
     together with the database"). Tell the owner this before the go-ahead.
   - There is no automatic rollback and no down migration in production.
   - The first Deploy to a server set up before ADR 0022 has no release to go back to.
7. A release that fixes a security hole: once it has proved healthy, the same day, root
   retires every kept release that has the hole (`sudo lookly-deploy retire <commit>...`,
   `docs/deploy/staging.md`, "After a security fix"). Until then a rollback brings it back.

## Android (Google Play)

Build, key and checks: `docs/release/android-release.md`.

- [ ] `minSdk`, `targetSdk` (at least the current Google Play requirement — check it at release time), `compileSdk` pinned.
- [ ] Built by the workflow "Release Android" from `main`, signed with the upload key of the
      environment `android-release`; its check (`verify_aab.py`) passed; `mapping.txt` kept.
- [ ] R8 on; platform channel classes kept; the release build tested on a device.
- [ ] Data safety form matches what the binary and SDKs collect (photos, account, crash data).
- [ ] Internal testing track first, then closed testing, then production.
- [ ] Staged rollout 1% → 5% → 20% → 100%, advancing only while the crash-free rate and
      ANR rate stay healthy.

## iOS (App Store)

- [ ] Built and signed on macOS CI; never claimed from a Linux session.
- [ ] iPhone only; deployment target set; `PrivacyInfo.xcprivacy` present and accurate;
      `ITSAppUsesNonExemptEncryption` declared; no local-networking exception in release.
- [ ] Usage strings state the real purpose (camera and photos for the wardrobe and the
      selfie colour profile, location for local weather).
- [ ] TestFlight build installed and checked by the owner on their iPhone.
- [ ] Phased release on.

## Store review requirements (both stores)

- [ ] Account deletion available inside the app and working (tested with real keyboard input).
- [ ] Privacy policy and terms published at a live URL and linked in the app and listing.
- [ ] AI-generated content labelled in the app.
- [ ] Reviewer notes and a demo account with a filled wardrobe (`lookly demo-seed`, docs/plan/B7.md, B7.8).
      A demo account made before the 18+ release has no birth date and no AI consents: every
      screen stops at the consent step. Run the seed again with `--apply --reset` (without
      `--reset` it changes nothing), and sign in once: Home opens without the consent step.
- [ ] If the build sells Premium: the reviewers' account is on the admin panel's list of
      test accounts and payments are on at least for the listed ones; checked again before
      each review, or their test purchase gives nothing (ADR 0023).
- [ ] Screenshots and descriptions in Uzbek match the current app.
- [ ] Age rating questionnaire and target audience consistent with the legal texts: Lookly is for 18 and older (owner decision 2026-12-28, ADR 0024), so Google Play's target age group is 18 and over only. The server already holds everyone to it; the legal texts still say 13 with a guardian's consent until the lawyer's approved text is in (`docs/release/legal-update.md`), and nothing is submitted before they agree.

## Turning payments on (B11)

- [ ] The release that carries the paywall is out in both stores, and the minimum app
      version (admin panel, Tizim sozlamalari) is raised to it first: an app without the
      paywall shows only a plain "not allowed" message for a locked feature
      (`docs/plan/B11.md`).
- [ ] Both prices saved; the payment ways' keys set on the server; the Apple root file
      with `LOOKLY_APPLE_ROOT_CA_SHA256` taken from apple.com; the owner's go-ahead.
- [ ] Production has Payme's **live** key only, and the small real payment and its refund
      passed ("Before sales open", `docs/deploy/production.md`), each with the owner's
      approval; opening sales is a separate one.

## Turning payments off (B11)

- [ ] Take the Google Play base plans and the App Store products off sale first. The
      app shows no paywall while the switch is off, but a store can still sell, and a
      store purchase whose notification names a user still grants Premium, because the
      store has taken the money (`docs/plan/B11.md`, decision 8).
- [ ] Then switch payments off: paid Premium and running trials last to their end,
      nobody else is Premium, and nothing new is sold on the website.

## After release

- Watch crash reports, server errors, AI cost and quota events daily for the first week.
- A regression that affects users gets a rollback first, a fix second (never to a release
  with a known security hole).
