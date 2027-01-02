# Google Play Data safety form: draft answers

> Draft by Claude for the owner; not legal advice; the owner submits.
> Written 2026-12-22 strictly from the repository. **egasi tekshirsin** marks a point the
> repository cannot settle. Google's help pages could not be opened from this session, so
> every statement about how Play defines a term is from memory and marked for checking.

Sources: `docs/release/mobile-release-readiness.md` (Data safety row), `docs/ai/privacy.md`,
`docs/ai/color-profile.md`, `docs/ai/monitoring.md`, the privacy policy
(`apps/api/internal/legal/documents.json`, version `2027-01-01.1`, served at
`https://lookly.uz/privacy` and `GET /api/v1/legal`), `apps/mobile/android/app/src/main/AndroidManifest.xml`,
`apps/mobile/pubspec.yaml`, `apps/mobile/lib/core/weather/data/location.dart`,
`apps/mobile/lib/core/logging/crash_reporter.dart`, `apps/api/internal/weather/service.go`.

## The decision the owner must make first: "shared" or "service provider"

Where data leaves our server:

| Recipient | What it gets | Contract today |
|---|---|---|
| OpenAI (paid API) | Garment photos (re-encoded, no EXIF/GPS, no file name); stylist messages; catalog attributes of clothes; style and colour preferences; rounded weather values; occasion | API terms; DPA **REQUIRES LEGAL REVIEW** (`docs/ai/privacy.md`) |
| Open-Meteo | Rounded coordinates of a ~1 km cell only (no user, no account) | Public weather API; no contract in the repository |
| sms.onlinegroup.uz | Phone number and the SMS code text | **egasi tekshirsin** (contract) |
| E-mail sending service (SMTP) | E-mail address and a one-time code (sign-in, linking the address, registration, password reset) or reset link; a mail about a changed sign-in method | Not named in the policy |
| Google (ML Kit, via Play services) | No photos; possibly anonymous diagnostics about the API calls (ML Kit terms) | Google's SDK terms |

As far as Claude remembers Google's definitions (not verified this session): a transfer to
a **service provider** that processes the data **on the developer's behalf and under its
instructions** is not "sharing"; nor is data the user chooses to send elsewhere (the OS
share sheet). On that reading:

- OpenAI, the SMS gateway and the mail service = service providers → **not shared**, but
  only if a contract (DPA) makes them process for us. Without one, answer **shared**.
- Open-Meteo gets only a rounded cell with no user; whether that is "sharing location"
  depends on Google's definition — the cautious answer is **shared (Approximate location,
  App functionality)**.
- Outfit pictures sent through the share sheet are the user's own action → not sharing.

**egasi tekshirsin**: read Google's "Data safety" help page (definitions of collection,
sharing and its exceptions) and decide with counsel. The table below gives both answers
where it matters.

## Data types

"Collected" = leaves the phone to our server. "Optional" = the user can use the app
without giving it. Encryption in transit applies to all rows (see the end).

| Play data type | Collected? | Shared? | Purpose (Play's list) | Optional? | Facts |
|---|---|---|---|---|---|
| **Location → Approximate location** | Yes | Open-Meteo gets the rounded cell: shared, or not, per the decision above | App functionality (weather) | Optional (permission, or the user picks a city) | `ACCESS_COARSE_LOCATION` only, read once per request, no background; rounded to 2 decimals (~1.1 km) on the phone; not stored against the account, with one exception: the city chosen for the morning outfit in Telegram is kept on the account while that message is on (`TelegramAccount."morningCity"`). A weather cache keeps the cell's weather for 30 minutes without a user id, so "processed ephemerally" is safer answered **No** — **egasi tekshirsin** |
| Location → Precise location | No | — | — | — | No `ACCESS_FINE_LOCATION` in the manifest |
| **Personal info → Name** | Yes | No | Account management, App functionality | Optional | Optional name in the profile; never sent to AI |
| **Personal info → Email address** | Yes | Mail service (codes and the reset link): service provider | Account management, Developer communications (code and reset e-mails only) | Required for an e-mail account; a phone-only account has none | **egasi tekshirsin** how Play wants "either e-mail or phone" marked (one of the two is required) |
| **Personal info → Phone number** | Yes, when SMS sign-in is on | SMS gateway: service provider | Account management, Fraud prevention/security (SMS code) | Optional (e-mail sign-in exists) | Stored as `+998…`, logged masked; never sent to AI. Phone sign-in shows only once the owner turns SMS on (R3) |
| **Personal info → User IDs** | Yes | No | Account management | Required | Our account id; never sent to AI providers. **egasi tekshirsin** whether Play counts a server-made account id here (Claude's reading: yes) |
| **Personal info → Other info** | Yes | Style/colour preferences go to OpenAI: per the decision above | App functionality, Personalization | Optional | Birth date (required; never sent to AI, used for the 18+ check); clothing direction (gender) and fit; liked/disliked styles and colours. The colour profile is switched off, and is never sent to AI. **egasi tekshirsin** whether the birth date belongs here |
| Personal info → Address, race/ethnicity, political/religious beliefs, sexual orientation | No | — | — | — | Not asked |
| Financial info | No | — | — | — | No purchases at launch |
| Health and fitness | No | — | — | — | The colour profile is styling, not health (terms) |
| **Messages → Other in-app messages** | Yes | OpenAI: per the decision above | App functionality | Optional (the stylist is one feature) | Stylist conversations stored until the account is deleted; the text goes to the AI unchanged. Not user-to-user |
| Messages → Emails, SMS/MMS | No | — | — | — | The app does not read the user's e-mail or SMS |
| **Photos and videos → Photos** | Yes | Garment photos go to OpenAI: per the decision above | App functionality | Optional (needed only to add clothes) | Garment photos stored with resized copies, EXIF/GPS removed before analysis. No **selfie** is taken: the colour profile is switched off (`docs/plan/CP-color-profile.md`); fill this form in again before it is switched on. Background removal runs on the phone |
| Photos and videos → Videos | No | — | — | — | |
| Audio, Files and docs, Contacts | No | — | — | — | No such permissions or features |
| Calendar → Calendar events | No | — | — | — | The outfit calendar is the app's own data, not the phone's calendar. **egasi tekshirsin** |
| **App activity → App interactions** | Yes | No | Analytics | Required | Active days (one row per day used, kept 62 days); outfit requests (time, occasion, number of variants) |
| **App activity → Other user-generated content** | Yes | Catalog attributes of clothes go to OpenAI: per the decision above | App functionality | Optional | Wardrobe attributes (AI-found and corrected), saved outfits and their names, calendar plans and "Kiydim" marks; AI content reports ("Shikoyat qilish", R4): the reason, the optional note and a copy of the reported AI text or colour result, sent to no AI provider or third party, deleted with the account or a year after review |
| App activity → In-app search history, Installed apps, Other actions | No | — | — | — | |
| Web browsing | No | — | — | — | |
| **App info and performance → Crash logs** | Yes | No | Analytics (app stability) | Required (no switch in the app) | Dart errors and Android crashes/ANRs to our server only (`POST /api/v1/client-errors`); scrubbed (e-mails, tokens, URL queries removed), no user id; stored without the stack for 90 days |
| **App info and performance → Diagnostics** | Yes | No | Analytics | Required | App and OS version, platform, the open screen's route, in the same reports. AI call records hold no user data |
| Device or other IDs | No | — | — | — | The app reads no Android ID or advertising ID; the session's device name is just "Android". **egasi tekshirsin** the release bundle's merged manifest has no `AD_ID` permission, and answer "No" to the advertising-ID question |

Not a Play data type but worth knowing: the IP address is used briefly, as a keyed hash, for
rate limiting; the address a code was asked from is kept until a day after the code expires,
and a technical log entry about a request that failed may hold it (policy, section 2).

**SDK data — egasi tekshirsin:** ML Kit subject segmentation (Google Play services) may
send Google anonymous diagnostic and usage data about its API calls, no images
(`docs/ai/privacy.md`). Google publishes what each SDK collects for the Data safety form;
check ML Kit's page and add what it says (likely App info and performance). The privacy
policy says so (section 5).

## Security practices section

| Question | Answer | Evidence |
|---|---|---|
| Is all user data encrypted in transit? | **Yes** | HTTPS only; cleartext refused in release (`network_security_config.xml`, CI check); policy "Xavfsizlik". The SMS gateway and mail service legs are outside the app — **egasi tekshirsin** they use TLS |
| Do you provide a way for users to request that their data is deleted? | **Yes** | In the app: Profil → Hisobni o‘chirish (type "O‘CHIRISH"); deletes the account and all data at once. Without the app: `https://lookly.uz/delete-account`, request by e-mail to `support@lookly.uz`, done within 7 days |
| Account deletion URL | `https://lookly.uz/delete-account` | `apps/web/src/app/(legal)/delete-account/page.tsx` |
| Committed to Play Families policy | No | The app is for adults (18 and older) |
| Independent security review | No | F1's audit is internal (`security-audit.md`) |

Points about deletion — **egasi tekshirsin**:

- Backups keep deleted data until the backup is removed; up to 6 months, as the policy
  says (section 7).
- Admin audit entries about an account (its e-mail or phone) stay 2 years after deletion
  (policy). Play may ask whether some data is kept after deletion: answer that this log
  is kept for security.
- The web deletion page asks for an e-mail from the account's address; a **phone-only
  account has no e-mail**, so it has no way to prove the account is theirs without the
  app. Decide how such a request is handled (page text and support process).
- `support@lookly.uz` must exist before the form is submitted.

## Data the form should not claim

- No data is sold; nothing is used for advertising (policy).
- No tracking, no analytics SDK, no ads SDK (`pubspec.yaml`).
- No background location; no exact alarms; the morning reminder is a local notification
  scheduled by the phone, no server push.
