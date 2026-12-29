# Android release: the signed App Bundle

How Lookly's App Bundle (`.aab`) for Google Play is built, signed and checked. Nothing
here uploads anything: the owner uploads the finished file in the Play Console.

## The parts

| Part | What it does |
|---|---|
| `.github/workflows/release-android.yml` | By hand, from `main` only: checks that CI passed on the commit, builds the bundle with the owner's upload key, checks it, keeps it with the run for 14 days |
| `apps/mobile/tool/release/build_aab.sh` | Opens the key, refuses a missing or wrong one **before** building, builds, removes the key, runs the check |
| `apps/mobile/tool/release/verify_aab.py` | Reads the finished bundle: signature, id, version, SDK levels, permissions, 16 KB pages, the server's address, R8 |
| `apps/mobile/tool/release/ci_passed.sh` | Every CI job but the two iPhone ones is green on this commit of `main` |
| CI job `android-release` | Runs all of the above on every pull request that changes the app and on every push to `main` with a key made for that run and thrown away with it: one real signed release bundle, and wrong keys and wrong bundles refused. No secret is used, nothing is kept |

**There is no unsigned release bundle.** Without the complete signing key the build stops
before it starts, in the script and again in Gradle (`android/app/build.gradle.kts`,
"Release signing guard"). `-PallowDebugSigning=true` works for a test APK only, never for
a bundle.

## The signing key

Two keys are involved. The **upload key** is the owner's: it proves to Google that a bundle
comes from us. The **app signing key**, which phones check, is made and kept by Google (Play
App Signing). A lost or stolen upload key can therefore be replaced in the Play Console;
updates do not stop.

| Name | Kind | Value |
|---|---|---|
| `ANDROID_UPLOAD_KEYSTORE_BASE64` | secret | the keystore file in base64 |
| `ANDROID_UPLOAD_KEYSTORE_PASSWORD` | secret | its password (the key has the same one, as PKCS12 keystores do) |
| `ANDROID_UPLOAD_KEY_ALIAS` | variable | `upload` (as a secret GitHub would blot the word out of every log) |
| `ANDROID_UPLOAD_CERT_SHA256` | variable | the certificate's SHA-256 fingerprint; it is public, and the Play Console shows it under App signing |
| `ANDROID_PRODUCTION_DOMAIN` | variable | the production server's domain, without `https://`. Set once and not typed at each run: users' sign-in codes and data go to it. Never staging's (`docs/deploy/staging.md`) |

All five belong to the GitHub **environment** `android-release`, never to the repository's own
secrets: those can be read by a workflow on any branch.

How the key is kept safe during a run:

- the secrets reach only the two steps that need them, as environment variables, never as
  arguments; the scripts never print them;
- the keystore and `android/key.properties` are readable by the runner's user alone and are
  removed right after Gradle has signed, and also when the build fails; the runner itself is
  deleted after the run;
- the certificate must be the pinned one, RSA of 2048 bits or more, valid past 22 October
  2033 (Google Play's rules) and not Android's debug key;
- the release job restores no cache, so no earlier run can put a file into the store's app;
- **accepted risk:** the tools of the build run next to the key and could read it. Flutter, Gradle
  and bundletool are pinned by sha256 and Dart packages by `pubspec.lock`. Android libraries, Gradle
  plugins and the engine files Flutter downloads are pinned by version only. If one of them
  is ever found to be hostile, replace the upload key in the Play Console.

### Once, before the first release (the owner)

1. On the owner's own computer, in a folder outside the repository (which is public) and never
   in a chat, make the key and choose a strong password when asked:

   ```bash
   keytool -genkeypair -storetype PKCS12 -keystore lookly-upload.p12 -alias upload \
     -keyalg RSA -keysize 4096 -validity 10950 -dname "CN=Lookly"
   keytool -list -v -keystore lookly-upload.p12 -alias upload   # shows the SHA256 fingerprint
   base64 -w0 lookly-upload.p12 > lookly-upload.b64             # macOS: base64 -i lookly-upload.p12
   ```

2. Keep `lookly-upload.p12` and its password in a password manager, with a second copy
   somewhere else. Delete `lookly-upload.b64` after step 4.
3. GitHub > Settings > Environments > New environment `android-release`: Required reviewers =
   the owner; "Allow administrators to bypass" off; Deployment branches and tags = Selected,
   `main` only. **Before** the first run:
   a run of the workflow makes a missing environment with no protection.
4. In that environment add the two secrets and the three variables of the table above.
5. Play Console: create the app and accept Play App Signing (Google makes the app signing key).

GitHub shows a workflow's "Run workflow" button only when its file is on the repository's
**default branch**. On 2026-12-28 that is still `claude/kind-lovelace-jcagr9`, not `main`; the
owner changes it under Settings > General > Default branch before the first run.

## Making a release

1. Raise `version` in `apps/mobile/pubspec.yaml` and `lib/core/config/build_info.dart` (a test
   keeps them equal). Google Play never takes the same number after `+` twice.
2. Merge to `main`; wait for green CI.
3. Actions > **Release Android** > Run workflow, branch `main`. Before approving the run, check
   that its commit is the one meant: the approval is the last gate before the key is used.
4. The artifact `lookly-android-<commit>` holds `lookly-<version>.aab`, its `.sha256`, and R8's
   `mapping.txt`, which is needed to read this version's Java crash reports: keep both. The
   repository is public, so anyone signed in to GitHub can download the artifact while it is
   kept. It holds no secret.
5. The owner uploads the bundle to the **internal testing** track, then follows
   `.claude/skills/lookly-release/SKILL.md` (closed testing, staged rollout).

The bundle always talks to one production server (`ATLAS_ENV=production`, `https://<domain>`).
For tests against staging use the APK of the workflow "Staging APK" (`docs/deploy/staging.md`).

## Debug and release

| | Debug | Release |
|---|---|---|
| Id | `uz.lookly.app.debug` | `uz.lookly.app` |
| Name on the phone | Lookly (debug) | Lookly |
| Signed with | the machine's debug key | the upload key; a staging test APK with the debug key |
| Server | the developer's own (`config/development.json`), plain http to this machine only | https, a public host; anything else stops the app |
| R8, resource shrinking | off | on |

Both can be installed side by side. Google Play sells nothing to the debug id, so test purchases
need a build from the internal testing track. The staging APK keeps the store's id with another
signature: a phone holds one of the two, and changing between them means uninstalling first.

## Versions (checked 2026-12-28)

| What | Used | Newest stable | Decision |
|---|---|---|---|
| `targetSdk` | 36 | 36 is what Google Play requires since 2026-08-31 | meets the rule; check again at each release |
| `minSdk` | 24 (Android 7) | Flutter's minimum: 24 | kept |
| `compileSdk` | 37 | 37 | needed by `flutter_local_notifications` (ADR 0014) |
| Flutter | 3.47.6 | 3.50.4 | kept; an upgrade is its own change with every golden test and device check |
| Gradle | 9.3.1 | 9.9.4 | kept, now with its sha256; above Flutter's minimum |
| Android Gradle Plugin | 9.1.1 | 9.5.3 | kept; above Flutter's minimum, below which it warns (9.0.1) |
| Kotlin | 2.4.0 | 2.5.0 | kept; above Flutter's minimum (2.3.20) |
| NDK | 28.2.13676358 | Flutter's own choice | follows the pinned Flutter; makes 16 KB pages |
| `desugar_jdk_libs` | 2.1.4 | 2.1.5 | kept |
| ML Kit subject segmentation | 16.0.0-beta1 | 16.0.0-beta1 | Google has published no stable version |
| Dart packages | `pubspec.lock` | 47 have newer versions | kept |

Known vulnerabilities, asked of osv.dev on 2026-12-28:

- **In the app: none.** 88 Android libraries (the build's own list, `sdk-dependencies`) and 133
  Dart packages.
- **In the tools that build it: 24 of 534**, nearly all brought by the Android Gradle Plugin for
  parts we do not run (its test platform's netty and BouncyCastle). None ends up in the app.
  The one that could matter is Kotlin's (CVE-2026-53914, fixed in 2.4.20): code runs from a
  prepared build cache. The release job restores no cache. It goes with the next upgrade of
  Gradle, the Android Gradle Plugin and Kotlin, which should come before the public release.
