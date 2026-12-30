# Security audit of the whole system (F1.1)

The `lookly-security` checklists answered for the whole system at once, not per diff
(spec: `docs/plan/F1.md`, solution 1). Audited at `9c7e00c` on 2026-12-10 by four
read-only reviewers, one per group of sections, each finding checked again against the
code before it was acted on. Line numbers are those of that commit.

Answers: **yes** (enforced, with where and the test), **fixed in F1** (a "no" that F1
changed, with its regression test), or **owner** (a "no" or a trade-off the owner
decides; listed again at the end).

## Sessions and authentication

| Item | Answer | Enforced | Test |
|---|---|---|---|
| bcrypt cost ≥ 12, old hashes re-hashed, over 72 bytes refused when set, never at login | yes | `auth/password.go:15,57`; `accounts/accounts.go:190,317-334`; `accounts/reset.go:78` | `TestNewPasswords`, `TestPasswordsAtRegistrationAreAtMost72Bytes`, `TestOldHashesSignInAndAreReplaced` |
| Login and reset do not reveal whether an email exists | yes | same message and decoy hashes (`accounts.go:262-282`); reset does one look-up and queues one job either way (`reset.go:51-70`) | `TestRegisterSignsInAndAWrongPasswordDoesNot`, `TestAResetRequestAnswersTheSameForAnyAddress` |
| Rate limits per IP and per account, on failures, durable, cannot lock out others | owner (L1, L2) | PostgreSQL buckets keyed by HMAC (`ratelimit/ratelimit.go:113-137`); sign-in counts first and refunds on success (`accounts.go:253-293`) | `TestSignInAttemptsAreLimitedPerAccountOnFailuresOnly`, `ratelimit_integration_test.go` |
| Access tokens HS256 only, issuer and expiry checked, `none` refused, session row checked on every request | yes | `auth/tokens.go:216-239`; `httpapi/gate.go:554-576` (`SessionIsAlive`) | `TestVerifyMatchesTheTypeScriptVerifier`, `TestASessionThatEndedIsRefusedAtOnce` |
| Refresh rotation per `sessions.md`; reuse after the grace window revokes the family; recovery vectors pass | yes | `session/service.go:223-327`, `classify.go` | `TestBND02`…`TestBND08`, `TestAT01`…`TestAT07`, `TestTheServerGivesTheRefreshAnswersOfTheRecoveryVectors` |
| Reset tokens random, single-use, short-lived, hashed; using one revokes all sessions | yes | `resetmail.go:233-236` (32 random bytes, SHA-256 stored); `reset.go:110-123` (60 min) | `TestResettingThePassword`, `TestAResetLinkExpiresAfterAnHour` |
| Account deletion removes rows and files; old tokens stop working | yes | `accounts/delete.go:301-321` (cascades; purge job in the same transaction) | `TestDeletingTheAccount`, `TestEveryTableThatReferencesAUserIsDeletedWithIt` |
| Phone codes: guessing, limits, enumeration, storage | yes | 6 digits from `crypto/rand`, 5 tries per code, 5 min, at most 25 guesses per number per day; HMAC-SHA256 stored, constant-time compare (`accounts/phone.go`) | `TestWrongCodesAndTheFifthTry`, `TestParallelGuessesNeverGetMoreThanFiveTries`, `TestASignInCodeAnswersTheSameWithAndWithoutAnAccount` |

## Uploads and media

| Item | Answer | Enforced | Test |
|---|---|---|---|
| Body size limited while reading | yes | `http.MaxBytesReader` with the route's budget (`httpapi/httpapi.go:64-73,161`); file part capped at 8 MB (`server_upload.go:353`) | `TestBodyLimit`, `TestAnOversizedBodyClosesTheConnection` |
| Type from the bytes; only JPEG, PNG, WebP | yes | `imaging/sniff.go:18-34` | `TestInspectJudgesByTheHeader`, `TestUploadFileNamesAndDeclaredTypes` |
| Dimension and pixel limits before the full decode | yes | header limits 256–8000 px, 40 Mpx, 450 MB of memory (`inspect` in `imaging.go`, `memory.go`); header cross-checked against the pixels (`open` in `memory.go`); a master over 32 MB refused; three uploads at once hold a picture's results (`Keep`) | `TestAHugeClaimIsRefusedBeforeDecoding`, `TestAHeaderThatDisagreesWithThePixelsIsRefused`, `TestAPictureThatNeedsTooMuchMemoryIsRefused`, `TestPixelsLargerThanTheHeaderSaidAreRefused`, `TestAMasterThatGrowsPastItsCapIsRefused`, `TestPicturesInWorkShareTheMemory`, `TestAPicturesResultsHoldAPlaceUntilTheyAreStored` |
| Metadata removed, orientation applied first | yes | `open` in `memory.go`, `encodeMaster` in `imaging.go`; `vision.go` | `TestThePictureSentToAModelIsAnUprightJPEGWithoutMetadata`, `TestUploadKeepsTheMastersFormatAndTurnsThePictureUpright` |
| Per-user upload rate and storage cap | owner (L3) | 100 uploads a day, 1000 items, 2 uploads at once (`wardrobe/upload.go:132,281-302`, `server_upload.go:59-92`); no cap in bytes | `TestUploadDailyLimit`, `TestUploadIntoAFullWardrobe`, `TestUploadsOfAUserAtATimeAreBounded` |
| Storage keys made by the server; no path traversal | yes | `storage/store.go:43-60`; `ValidKey` on every Local and R2 operation | `TestKeysWeNeverGenerateAreRefused`, `TestDeleteOwnerDoesNotFollowLinks` |
| Signed URLs: HMAC, constant time, short expiry, 404, CSP and nosniff | yes | `media/media.go:37-63` (`hmac.Equal`); 1 h default; `server_media.go:32-53`. A storage failure answers 500 rather than 404: it reveals nothing about the key, and is logged | `TestMediaRefusesEveryOtherLinkWithNotFound`, `TestEveryAnswerCarriesTheSecurityHeaders` |
| Every read and write by id also names the user in SQL | fixed in F1 | the services already checked ownership first (a look-up by id and user before the query), so no request could reach another user's rows; six queries now also filter by user themselves: `UpdateWardrobeItem`, `DeleteWardrobeItem`, `WardrobeImagesOfItems`, `RecentMessages`, `MessagesOfConversation`, `SetMessageMetadata` | `store/ownership_integration_test.go` `TestQueriesByIdReachOnlyTheUsersOwnRows`, at query level because no request path can reach these queries with another user's id |

How much a stored picture can grow when it is written again was measured: a 6300×6300
JPEG of noise at the lowest qualities (1.8–2.6 MB sent) became 2.5–5.9 MB stored. A
separate cap per picture would not have changed what an account can store; L3 is the
real question.

## AI integration

| Item | Answer | Enforced | Test |
|---|---|---|---|
| User text and stored data reach the model only as data, never in the system prompt | yes | stylist: the rules are the first message, the context a second system message built only from catalog values, the user's text the last user turn as JSON (`stylist/context.go:465-467`); ranking `engine/ranking.go:119-176`; vision instruction is a constant | `TestWhatTheModelIsGivenIsData`, `TestTheRankingContextShowsOnlyCatalogValues` |
| The prompt says the context is data; the code does not rely on that alone | yes | `stylist/prompt.go:51,64`; the catalog filtering is the real control | `TestThePromptAndTheSchemaAreTheNextJSOnesByteForByte` |
| Strict schema; checked against the catalog and the user's own items; refused and refunded otherwise | yes | `stylist/answer.go:53-104`; references become ids only through the user's own rows (`chat.go:384-394`); `engine/ranking.go:248-283`; `vision/garment.go:300-341` | `TestSTY06AnUngroundedAnswerIsCorrectedOnce`, `TestOnlyAnOutfitOfTheUsersOwnAnswerIsSaved` |
| Output never triggers actions, URLs, SQL or file access | yes | the answer is stored as text and shown as plain text; a ranking answer is an index into the engine's candidates | by construction |
| No ids, emails or other users' data in the context; selfies not stored | yes | `context.go:335`; no user field in the OpenAI request (`ai/openai.go:64-73`, `store:false`); the colour service has no storage | `TestWhatTheModelIsGivenIsData`, `TestASelfieThatCannotBeAnalysedStoresNothing` |
| Prompts and outputs not logged; telemetry content-free | yes | `aicalls/aicalls.go`; `ai/monitoring.go:76`; `ai/http.go:53-65` | `TestTheMonitorWritesNothingItWasNotMadeFor`, `TestEveryCallWritesOneRecord` |
| Production refuses mock and unknown providers at startup | yes | `config/ai.go:188-446`; `deploy/compose.server.yml:37,45`; `ai/client.go:163,182` | `TestRefusals`, `TestStagingIsAsStrictAsProductionAboutAI` |
| Prompt-injection regression tests cover the stylist and outfit paths | fixed in F1 | the first stylist turn and the outfit path had tests; the continued conversation (history) had none | `stylist/untrusted_test.go` `TestEarlierUserTextNeverBecomesARuleOrAnAnswer` (checked to fail when `History` keeps the stored role and the filter in `isAdvice` lets a stored `system` turn through) |

Earlier user turns go to the model as plain user turns, not wrapped as JSON like the
current turn. Wrapping them would change what the model is sent, which is a prompt
change (rule 6); the test above proves they can never become rules or answers. This
is left as it is (owner decision A1).

## Quotas and abuse

| Item | Answer | Enforced | Test |
|---|---|---|---|
| Every AI feature charges before the provider call and refunds on error or invalid output | yes | vision `analyzer.go:196-234`; chat `chat.go:426-471`; ranking `outfits/ranking.go:122-134`; colour `color/service.go:117-135` | `TestAProviderThatFailsIsAnsweredAIUnavailableAndCostsNothing`, `TestARefundGivesTheChargeBackOnce…` |
| Per-user limits on expensive endpoints | yes | daily: chat 50, analysis 50, colour 10, ranking 30 (`quota/quota.go:26-31`); generation 20 a minute; uploads 100 a day | `TestSTY04TheDailyLimitHoldsUnderConcurrentTurns`, `TestAUserMayHaveOutfitsMadeOnlySoOften` |
| Idempotency keys scoped to user and route, and expiring | yes | unique on (user, route, key), 24 h (`idempotency/idempotency.go:38,86-125`) | `TestKeysBelongToAUserAndARoute`, `TestAKeyIsClaimedCompletedAndReplayed` |

## Web cookies and CSRF

| Item | Answer | Enforced | Test |
|---|---|---|---|
| HttpOnly, Secure in production, SameSite=Lax, Path=/ | yes | `httpapi/server.go:410-416`; `COOKIE_SECURE=0` refused when deployed; admin cookie Strict, `Path=/api/admin` | `TestCookiesAreSecureWhenConfigured`, `TestSessionSettings` |
| Origin checked on every write without `Authorization`, public writes included | yes | `gate.go:310`, `request.go:163-181` | `TestWritesFromAnotherSiteAreRefused`, `TestOddOriginsAreCrossOrigin` |
| HSTS, nosniff, Referrer-Policy, frame-ancestors none, CSP | yes | `deploy/caddy/Caddyfile:26`; `httpapi/httpapi.go:123-131`; `apps/web/src/proxy.ts:11-34` | `TestEveryAnswerCarriesTheSecurityHeaders`, `e2e/security-headers.spec.ts` |
| No CORS wildcard | yes | no `Access-Control-*` header anywhere in `apps/api`, `apps/web/src` or `deploy` | by search |

## Flutter storage and transport

| Item | Answer | Enforced | Test |
|---|---|---|---|
| Tokens only in secure storage; nothing sensitive in preferences, logs or crash reports | yes | `token_store.dart` (Keychain this-device-only, not synced); no shared_preferences; logs redacted and off in release; crash reports scrubbed | `token_store_test.dart`, `security_logging_test.dart`, `crash_reporter_test.dart` |
| iOS Keychain cleared on the first launch after an install | fixed in F1 | `core/session/fresh_install.dart`: on the iPhone the secure store is emptied on the first run after an install, before anything is read; a marker file in Application Support tells installs apart; a failed check makes the session report "storage unavailable", never the old session. If the marker cannot be written, the store is emptied again at the next start (logged as a warning): the user is signed out at each start rather than shown someone else's session | `fresh_install_test.dart` (9 tests). Not yet verified on an iPhone: device check I09 on a TestFlight build |
| Release builds HTTPS only | fixed in F1 | Android: cleartext only in the debug variant; Dart refuses http outside development. iOS: `NSAllowsLocalNetworking` removed from `Info.plist` (it served no purpose: iOS allows local addresses by default, and Dart's own sockets do not go through App Transport Security) | `ios_project_test.dart` (no ATS exception), `environment_config_test.dart` |
| Sign-out wipes tokens and cached user data | fixed in F1 | tokens wiped, reminders cancelled; the decoded picture cache is now also emptied. The per-user values in `LocalUserData` (onboarding done, a pending upload, the weather city, the reminder setting) are kept on sign-out: they are keyed by the user's id, so the next account never sees them, and wiping them would show onboarding again to the same person; they are deleted with the account. "Intro seen" (`atlas.intro.v1`) is per install, not per user, and holds nothing personal | `session_controller_test.dart`, `signed_out_cleanup_test.dart` (`lib/core/session/signed_out_cleanup.dart`) |

## Admin

| Item | Answer | Enforced | Test |
|---|---|---|---|
| Admin role checked on the server for every admin route | yes | route table `gate.go:240-274`, checked at `:341-363`; a route missing from the table fails closed | `admin_auth_integration_test.go:583`, `gate_test.go:17` |
| TOTP; short admin sessions | yes | ±1 step, constant time, no reuse (`totp.go:57-68`); secret AES-GCM; 5 min sign-in, 30 min idle, 12 h absolute | `admin_auth_integration_test.go` |
| Every admin action audited | yes | every write and opening a user card, in the same transaction | `admin_audit_integration_test.go:249` |
| Destructive actions confirmed and rate-limited | owner (A2) | user deletion needs the typed email and a fresh code, 30 an hour; disabling an admin, changing a role and resetting 2FA are limited to 60 an hour but need no fresh code | `admin_user_actions_integration_test.go` |

## Secrets and CI

| Item | Answer | Enforced | Test |
|---|---|---|---|
| No secret in the repository, logs or artifacts | yes | committed config is `development.json` (refused in release) and examples with empty secrets; the deploy key is never printed | gitleaks in CI (`ci.yml:217-231`) |
| Least-privilege permissions, pinned actions, no `pull_request_target` | yes | every workflow; actions pinned by SHA; `persist-credentials: false` | actionlint v1.7.7 and zizmor: 0 findings |
| Deploy environment protection | partly verified | manual start only, green CI on the exact commit (but for an iOS job GitHub had no Mac for: ADR 0022), host key pinned, forced command on the server; the GitHub environment's reviewers could not be read through the proxy | the owner checks the `server` environment in GitHub settings |

## Release gates

| Gate | Result |
|---|---|
| `insecure-defaults` | covered by the configuration items above: missing secrets, mock AI, `COOKIE_SECURE=0` and http all refused when deployed |
| Dependencies, web | `bun audit`: no vulnerabilities in 562 packages |
| Dependencies, Go | govulncheck in CI on `163cf5a`: "No vulnerabilities found" (vuln.go.dev is blocked in this session); `163cf5a`..`9c7e00c` changed no Go module file, and F1 adds no Go dependency; CI runs it again on the F1 commit |
| Dependencies, Flutter | no new package: `path_provider` was already in the lock file at the same version (through other plugins) and is now named directly, because the install marker lives in Application Support. No pub or OSV scan was run (osv.dev is not part of this session's tools) |
| Static analysis, Go | gosec v2.22.4: 57 issues, all false positives or bounded (message strings and SQL taken for credentials; `crypto/rand.Read`, which never fails; bounded integer conversions; operator-set paths; SHA-1 inside TOTP, which RFC 6238 requires; the pool size, bounded by `maxDBMaxConns`; directory mode 0755 for local storage) |
| Static analysis, semgrep | not run: its rule registry is unreachable from this session |

## For the owner

Owner decisions, 2026-12-10: L1, L3 and A2 accepted as recommended; A1 as described.
L2: the numbers stay; after F1, the admin panel shows how often each limit refused a
request, so that raising one is decided from real use (owner, "Ha").

- **L1 — sign-in lockout.** After 10 wrong passwords in 15 minutes an account is
  locked for the rest of the window, also for its owner with the right password. Someone
  who knows an email can keep it locked. Recommended: keep it; it stops password guessing,
  the lock lifts by itself within 15 minutes, and sign-in by phone code is not affected.
- **L2 — limits per address.** Many people in Uzbekistan reach the internet through one
  shared mobile-network address, and these limits count per address
  (`accounts/phone.go:48-50`, `accounts/accounts.go:32-34`):
  - SMS codes: 20 a day per address, 5 a day per number. The server sits behind Caddy,
    which tells it each client's address (`TRUSTED_PROXIES`); the shared limit of 200 a
    day for everybody applies only when no address is known, so not in the deployment.
    The whole server also sends at most `LOOKLY_SMS_PER_DAY` codes a day (1000 unless
    set; the panel's limit while the SMS gateway is connected there), which bounds the cost; once reached, SMS sign-in waits for everybody until
    Tashkent midnight.
  - Registration: 10 an hour per address, counting every attempt.
  - Password sign-in: 50 failed attempts in 15 minutes per address.
  A busy shared address could reach one of these, and then people behind it wait (until
  Tashkent midnight for SMS, an hour or 15 minutes for the others). Raising them costs
  SMS money or makes guessing easier if abused. Recommended: keep them until real use
  shows they are hit.
- **L3 — storage per account.** No limit in megabytes: 1000 items of up to about 8 MB
  each, at most 100 a day. The app itself sends small JPEGs. Recommended: keep it for
  now and watch the storage size on the server (the admin panel shows whether storage
  works, not how full it is).
- **A1 — earlier chat turns.** Stays as is (see AI integration).
- **A2 — admin account changes.** Disabling an admin, changing a role or resetting 2FA
  needs no fresh code. Recommended: accept for now; there are only a few admins and every
  action is audited.
