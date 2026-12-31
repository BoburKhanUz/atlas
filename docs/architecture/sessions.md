# Sessions

Server code (Go, `apps/api`): `internal/session` (`service.go` protocol,
`classify.go` pure decision table, `successor.go` successor encryption),
`internal/auth` (tokens and passwords), `internal/httpapi` (routes, cookies and the
gate), queries in `internal/store/queries/sessions.sql`; the cleanup is
`internal/maintenance`. Database: `SessionFamily`, `Session`, `SystemMarker`,
function `atlas_now()` (in `migrations/00001_baseline.sql`; first made by the Prisma
migration `20261006000300_session_families`).

The protocol was first built in the Next.js server (`apps/web/src/server/session/`,
removed in B7.6; git history at e57764f). Go ran the same protocol on the same tables
from stage B2, held to the TypeScript code by golden vectors recorded from it
(`docs/architecture/backend.md`, *Tokens, passwords and session encryption*), and has
been the only implementation since B7.6.

## Model

- **Session family** = one login on one device. `clientType` (`web` |
  `mobile`) and `absoluteExpiresAt = createdAt + 90 days` are fixed at login.
  Families migrated from Phase 2 get a bounded transition limit instead
  (`LEAST(C + 90 d, GREATEST(chain start + 90 d, C + 30 d))`, `C` =
  `legacyCutoverAt`; `docs/database/cutover.md`, *Legacy session lifetime*).
  `revokedAt` / `revokeReason` (`logout`, `reuse`, `expired`, `migrated`,
  `anomaly`, `password_reset`, `password_change`, `email_confirmed`, `phone_proven`, `signed_out_elsewhere`, `blocked`) end the whole family. A password
  reset (by link or by e-mailed code) revokes every live family of the account in the same
  transaction as the new password (`internal/accounts/reset.go`, `email.go`; families locked
  in id order by `session.LockUserFamilies`). A password change while signed in (B9,
  `docs/plan/B9-email.md`) does the same with the reason `password_change`, except for the
  caller's own family, which stays signed in. Each of the three also removes a Telegram account linked
  in the profile (TG3): a session that ends may have linked it. A reset of an account whose address
  nobody had confirmed is that address's first confirmation: it also removes the number and the linked
  Telegram account, as a sign-in with an e-mailed code does (`resetByMail`; the row is then held
  `FOR UPDATE`). "Sign out of the other devices" (AP,
  `accounts.SignOutOthers`) ends every family but the caller's (`signed_out_elsewhere`) and changes
  nothing else. The first
  confirmation of an address on an account whose address nobody had confirmed (AU,
  `docs/plan/AU-one-sign-in.md`) ends them with the reason `email_confirmed`: a sign-in with an
  e-mailed code ends all of them, before it makes its own; a confirmation in the profile
  ends all but the caller's own. The first SMS proof of an account's number, and a Telegram
  account linked in place of another (TG2, below), end them with the reason `phone_proven`. An admin's block (B8) does the same with the
  reason `blocked`, then locks the user row and sets the block mark
  (`internal/admin/user_actions.go`); a refresh that finds the mark revokes its
  family with that reason too, so a sign-in committed at the same moment as the
  block still ends at its next request.
- **Session** = one refresh token (stored as SHA-256 only). Every refresh
  rotates: the presented row gets `revokedAt = rotatedAt = t`,
  `replacedById = successor`, and `successorTokenEnc` (the successor token,
  AES-256-GCM with `SESSION_ENC_KEY`, bound to both row ids). A successor
  expires at `min(t + 30 days, family limit)`.
- **Access token**: HS256 JWT with `sid`, valid `min(15 min, family limit)`.
  The server checks the session on every request, so a revocation takes effect
  at once (a rotated session's token stays good until it expires). The Next.js
  API, until B7.6, did not: a revoked family kept API access there for at most
  15 minutes.

## Refresh protocol

One transaction per request (READ COMMITTED, primary database only):
`lock_timeout 5 s`, `statement_timeout 10 s`; `t := atlas_now()` (UTC, ms,
read before any lock wait); find the session by token hash; lock the family
`FOR UPDATE`, then the session (then its successor). Family first, always:
refreshes, replays and revocations of one family are serialised and cannot
deadlock each other.

**The user's row comes after the families.** A refresh creates a session row,
whose foreign key takes a share of the user's row while the refresh holds its
family. So a transaction that changes all of a user's sessions must take the
families (in id order) before it locks the user's row, or the two can
deadlock. The server does (password reset, password change and account deletion:
`session.LockUserFamilies`, then the row `FOR NO KEY UPDATE` or its
deletion). The Next.js password reset, until B7.6, locked the user's row first;
a deadlock there was detected by PostgreSQL and answered `SESSION_BUSY`.

**A password sign-in holds the user's row `FOR SHARE` while it makes its family.**
`session.Start` with `StartOptions.PasswordHash` (e-mail sign-in) reads the account's
hash `FOR SHARE` first and refuses if it is no longer the hash the sign-in verified
(`ErrPasswordChanged`, answered as a wrong password). It holds no family lock then (its
family does not exist yet), so it never waits on a family while holding the row: a
password change or reset, which holds the families and wants the row `FOR NO KEY UPDATE`,
either committed first (the sign-in sees the new hash) or waits for the new family and
revokes it. Registration does the same with the hash it has just stored, and a phone
sign-in with the number whose code it checked (`StartOptions.Phone`, `ErrPhoneChanged`,
answered as an expired code): an e-mail sign-in that takes the account back for the
address's owner (below) may have removed either in between. A phone sign-in whose number nobody
had proven (`"User"."phoneProven"` false: the Telegram bot made the account) first secures the
account, in the transaction that uses the code: after the code's row it takes the account's
families in id order, then its row `FOR UPDATE`, looks at the number again, ends every live
family (`phone_proven`), clears the password, the e-mail address, the Telegram link and the reset
and link codes, and starts the consent step over (`secureByNumber`). A number that moved
meanwhile rolls the try back, and it is run again, up to three times.

**The store reviewers' sign-in** (ADR 0028) does the same with the demo account's own hash:
`session.Start` holds the user's row `FOR SHARE`, then `session.StartIn` reads the row of
`DemoAccount` `FOR SHARE`, as it does for every session it makes: the order of the account's
deletion. Another
sign-in finds a demo account there and is refused; the reviewers' finds its row gone or its hash
changed and is refused as a wrong password. `lookly demo-seed`, which changes the password, takes
the families, then the user's row, then this one.

**A sign-in by e-mailed code is one transaction** (AU, `internal/accounts/emailsignin.go`):
the code's proof, the account and the family (`session.StartIn`). Its locks, in order:

1. the address's `sign_in` code row, `FOR UPDATE`. It belongs to no account, no other
   transaction takes it after a family or a user's row, and so it can come first;
2. for an account whose address is confirmed: its row `FOR SHARE`, as a password sign-in;
3. for one whose address was never confirmed: its families in id order, then its row
   `FOR UPDATE`, then its own rows (reset links and codes, phone and e-mail link codes).
   Then every live family is revoked (`email_confirmed`), the password and the number are
   cleared, the links and codes deleted, `emailVerifiedAt` set, the consent step started
   over, and the new family made.

One narrow deadlock is left in case 3. A family made between the family locks and the row's
lock (a password sign-in that was first) is revoked after the row is held, so its lock is
taken after the row; a refresh of that very family holds it and wants the row's key
(`FOR KEY SHARE`, for the new session). PostgreSQL detects it, one of the two is rolled back
and answered `SESSION_BUSY`; a sign-in rolled back has not used up its code or counted a try,
and trying again works.

The account is looked up without a lock, so it is checked again once its row is held: if it
went or has another address, the transaction is rolled back (the code's use with it) and run
again, up to three times, then `SESSION_BUSY`. The same happens when two sign-ups meet at
the unique address. A blocked account is found under the same lock: nothing of it is changed,
no family is made, and the code stays used up.

**A signed-in request that changes how the account is signed in holds its own session.**
The gate reads the session before it reads the request's body, so a client can keep a
request open and finish it after the session ended. Linking a number or an address, and
asking for a link code, therefore lock the family of the request's session first
(`session.HoldSession`) and answer 401 when it is revoked or gone; the password change locks
all the account's families and refuses the same way. So does the use of a link code for an
address, because the first confirmation of an account's address ends every other session
(`email_confirmed`), as the takeover above does.

**And it proves one of the present ways in** (AP, `docs/plan/AP-account-protection.md`). On an account
with a confirmed number, a confirmed address or a linked Telegram account, those changes need
`SessionFamily."provenAt"` within the last 10 minutes, or they are `METHOD_PROOF_REQUIRED`. The sign-in
sets it when it was by a code or through Telegram (`StartOptions.Proven`), and so does a code of the
family's own (`MethodProof`); a refresh does not touch it. It is read with the family and the user's row
held, before the change's own code is looked at. `MethodProof` is locked after the user's row, and one
family's proof is of no use to another. A change does not end the other families' proofs.

What an account is held to by its owner's word does the same (`session.Held`): the consent
step, giving and withdrawing a consent, and every change of the profile (the birth date is one).
Otherwise whoever had the account before its owner could finish a consent step held open since
before the takeover, with their own birth date. These now wait for a refresh of the same
session, and can answer `SESSION_BUSY`, which the app repeats by itself. The account deletion
locks all the families as before and then checks the caller's; an account that is already gone
stays `NOT_FOUND`, which the app reads as deleted.

Writes of content (wardrobe, outfits, the calendar, the stylist, purchase checks, the colour
profile, reports) do not ask again: they give no access to the account and decide nothing for
its owner, so a request already let in may add or change an item, and a lock on the session for
each of them would make uploads and AI calls wait for refreshes.

**A user's own rows come after the user's row.** An account deletion takes the
families, then the user's row, then (by the cascade) everything that belongs to
the account, the phone link code among them. Linking a phone number (B9,
`internal/accounts/phone.go`) therefore locks, after its session's family, the user's row
before the account's link code, never the other way round, and `FOR UPDATE` from the start: it changes
the number, a unique key, whose update takes `FOR UPDATE` anyway, and a weaker
lock strengthened at the update could deadlock with a transaction that holds a
row referring to the user (its foreign key's `FOR KEY SHARE`) and then locks the
user's row (the deletion's `DELETE` takes the same lock). Linking an e-mail address (AU)
does the same with the address and its link code. Linking and the sign-ins by code run as session-protocol transactions (lock and
statement timeouts; a lock timeout or a detected deadlock is `SESSION_BUSY`).

| Condition (under the family lock) | Result |
|---|---|
| token unknown | 401 `INVALID_TOKEN` |
| family revoked, or session revoked without a successor | 401 `SESSION_REVOKED` |
| family `clientType` ≠ request mode | 401 `CLIENT_MISMATCH` (nothing changes) |
| `t ≥ absoluteExpiresAt`, or a live session with `t ≥ expiresAt` | family revoked (`expired`), 401 `SESSION_EXPIRED` |
| session live | **rotate** → 200 |
| rotated by this protocol, `t − rotatedAt ≤ 60 000 ms` | **grace replay**: if the successor is still the live tail of the family and the stored ciphertext decrypts to a token with the successor's hash → 200 with the **same** successor refresh token and a new access token; otherwise 401 `SESSION_RACE` (no tokens, nothing revoked) |
| rotated, `t − rotatedAt > 60 000 ms` | family revoked (`reuse`), 401 `REFRESH_REUSED` |
| rotated before the cutover (`rotatedAtSource = 'legacy'`) | `t − legacyCutoverAt > 60 000 ms` → reuse; otherwise `SESSION_RACE`. Legacy `rotatedAt` values are never trusted |
| lock wait > 5 s, deadlock, pool exhausted | 503 `SESSION_BUSY`, `Retry-After: 1`, no side effects |

A family revocation (logout, reuse, expiry) also stamps `revokedAt` on every
live session of the family and clears stored ciphertexts in the same
transaction. Logout revokes the family of the presented refresh token (or of
the access token's `sid`, scoped to its user) and is idempotent.

## Client modes

`X-Atlas-Client: mobile` selects the response format; any other value (or
none) is web. It is not a security boundary: the family's stored
`clientType` decides, and a token used in the other mode gets
`CLIENT_MISMATCH`.

| Endpoint | Web | Mobile |
|---|---|---|
| `POST /api/v1/auth/register`, `/login`, `/phone/verify` (B9) and `/email/verify` (AU; these two: 201 for a new account, 200 otherwise) | `{ user }` + HttpOnly cookies `atlas_at` (Max-Age = access lifetime) and `atlas_rt` (Max-Age = refresh lifetime), `Path=/`, `SameSite=Lax` | body: `{ user, accessToken, accessTokenExpiresAt, refreshToken, refreshTokenExpiresAt, sessionExpiresAt }`, no cookies; optional `deviceName` (≤ 100 chars) in the request |
| `POST /api/v1/auth/refresh` | reads `atlas_rt`; 200 `{ user }` + cookies | body `{ refreshToken }`; 200 with the token body above |
| `POST /api/v1/auth/logout` | cookies and/or access `sid`; clears cookies | body `{ refreshToken }` and/or Bearer `sid` |
| other API routes | `atlas_at` cookie | `Authorization: Bearer <accessToken>` |

Errors use the shared contract `{ error, code, requestId }`. Retryable:
`SESSION_RACE` (401) and `SESSION_BUSY` (503 + `Retry-After`); web cookies are
left untouched. Terminal (`INVALID_TOKEN`, `SESSION_EXPIRED`,
`SESSION_REVOKED`, `REFRESH_REUSED`, `CLIENT_MISMATCH`): web cookies are
cleared; clients discard their tokens and show login. Clients never call
logout because a refresh failed. A blocked account (B8) is answered 403
`ACCOUNT_BLOCKED` at sign-in (after a right password, or after a right code at
`/auth/phone/verify`, B9, or `/auth/email/verify`, AU), at refresh and on every request that needs a session; blocking ended its sessions already. The mobile app
treats it like a terminal code with its own reason and shows the support contacts
(`docs/architecture/mobile-app.md`, "A blocked account").

## Client recovery

Machine-readable contract: `docs/api/client-recovery-vectors.json`. Mobile
implementation: `apps/mobile/lib/core/session/recovery.dart`, checked against every
vector by `apps/mobile/test/core/session/recovery_vectors_test.dart`; the server's side
of each vector by `TestTheServerGivesTheRefreshAnswersOfTheRecoveryVectors`
(`apps/api/internal/httpapi/auth_integration_test.go`). The website keeps no session
since B7.6 (ADR 0012); its implementation (`src/lib/session-recovery.ts`, the page-load
retry in `src/proxy.ts`) is in git history at e57764f, and the rules below that name
cookies or pages describe it.

- One recovery episode per tab after a 401; at most 3 refresh calls.
- `SESSION_RACE`: wait 300–800 ms and retry the request without refreshing;
  still 401 → one more refresh; a second race → login.
- `SESSION_BUSY`: wait `Retry-After` + jitter; after 3 → inline "server busy"
  message, session kept, 30 s cool-down without automatic refreshes.
- Network error / timeout (12 s per call): retry after 1 s, then 2 s, only within
  45 s of the first attempt; then "network error", cookies kept, 30 s cool-down.
- Terminal codes: `/login?next=…&expired=1`. The client never calls logout
  because a refresh failed.
- Page loads (the removed web pages' proxy, until B7.6): `SESSION_RACE`/`SESSION_BUSY`
  → one automatic retry of the same URL (5 s `atlas_retry` cookie), a second one →
  `/login?next=…` with the session cookies kept (the login page renewed them if still
  valid).

## Keys

`SESSION_ENC_KEY` (32 bytes, base64) is independent of `JWT_SECRET` and
`MEDIA_SIGNING_SECRET`; the server refuses to start otherwise. Rotation:
1. put the new key into `SESSION_ENC_DECRYPT_KEYS` on every instance;
2. make it `SESSION_ENC_KEY` and move the old key to `SESSION_ENC_DECRYPT_KEYS`;
3. after a few minutes (> 60 s), and once every admin has signed in (below), remove the old key.
Removing a key without staging only makes replays inside the 60 s window fail
closed (`SESSION_RACE`).

The same key also seals the admins' authenticator secrets (B8, `internal/admin`,
under a key derived from it with HKDF). A secret sealed under a decrypt-only key is
resealed under the active key at that admin's next sign-in; until every admin has
signed in once, keep the old key in `SESSION_ENC_DECRYPT_KEYS`. An admin whose secret
no key opens gets an internal error at the code step (fail closed, logged with the
way out) and is recovered with `lookly admin reset`, which asks for a new
authenticator.

It seals the Telegram bot's token and its webhook's secret too (ADR 0026); both are resealed
when the token is next used: before removing the old key, open Tizim sozlamalari → Telegram bot once. A token no
key opens is not lost work: "Tokenni almashtirish" with the bot's token connects it again.

It seals the SMS gateway's key as well (`docs/plan/SP-sms-panel.md`), resealed when it is next
read: before removing the old key, open Tizim sozlamalari → SMS xizmati once. If no key opens
it, no SMS is sent until "Kalitni almashtirish" with the gateway's key.

## Signing in through the Telegram bot

`internal/accounts/telegramsignin.go` (TG2, `docs/plan/TG-telegram-bot.md`) is one transaction too:
the proof, the account, the link and the family. Its locks, in order:

1. the attempt's row (`TelegramSignIn`), `FOR UPDATE`. It belongs to no account, and no other
   transaction takes it after a family or a user's row;
2. at the SMS proof, the account's families in id order: other sessions end when the number is
   proven for the first time (`secureByNumber`, as above) or when another Telegram account's
   link is replaced (`phone_proven`);
3. the account's row: `FOR SHARE` when the Telegram account is linked, as a password sign-in,
   which ends no session and holds no family lock; `FOR UPDATE` at the SMS proof, since the link
   and perhaps the e-mail address are changed under it;
4. the account's `TelegramAccount` row, and the new family.

The narrow deadlock of the e-mail sign-in's case 3 is here too, with the same answer. The account was looked up without a lock, so the
link, the number and the block are read again under the row's; when they changed, the
transaction is rolled back and run again, three times at most (`SESSION_BUSY` after that). Whoever
changes the number (`VerifyLink`, `secureForOwner`) holds the same row and removes the link there.
What an older server leaves behind is in the plan ("Rolling the server back").

Linking and unlinking in the profile (`telegramlink.go`, TG3) end no session: they lock the account's
row `FOR UPDATE`, then its attempt (`TelegramLink`), then `TelegramAccount`. The bot's webhook takes no
account's row; it touches the attempt first and `TelegramAccount` last, the same order.

## Operations

The Go worker (`lookly worker`) runs the cleanup hourly and once at every start
(`internal/maintenance`, `internal/jobs`): it clears ciphertexts older than 60 s,
deletes rotated sessions and whole families revoked or expired more than 30 days ago,
and expired password reset links. A deleted old token then reads as `INVALID_TOKEN`
instead of `REFRESH_REUSED`; see `docs/architecture/backend.md`. The TypeScript
`scripts/session-cleanup.ts` and its pre-cutover family check went with the Next.js
server in B7.6 (git history at e57764f).

## Tests

Go (`apps/api`):

- `internal/session/session_test.go` — the decision table and the successor
  encryption against the cases recorded from the TypeScript code (every boundary:
  60 000 / 60 001 ms, absolute limit, legacy rules).
- `internal/session/protocol_integration_test.go` — real PostgreSQL with a settable
  clock: rotation, grace, reuse, concurrent refreshes and lock contention (two pools),
  key rotation, legacy rows, revocation stamping, real-clock smoke.
- `internal/httpapi/auth_integration_test.go` — the routes, web and mobile modes,
  cookies, the gate, and the recovery vectors' server side.
- `internal/httpapi/email_takeover_integration_test.go` — the sign-in by e-mailed code:
  its lock order, its races, and the requests of whoever had an unconfirmed account before.
- `internal/httpapi/telegram_sign_in_integration_test.go` — the sign-in through the Telegram bot:
  its attacks by name, its races, its limits and the life of the link.
- `internal/maintenance/maintenance_integration_test.go` — the cleanup, including its
  races with a refresh and a revocation.

The TypeScript suites (`tests/unit/session-classify.test.ts`,
`tests/integration/session-*.itest.ts`, `legacy-transition.itest.ts`,
`phase2-rollback.itest.ts`) went with the Next.js server in B7.6 (git history at
e57764f).
