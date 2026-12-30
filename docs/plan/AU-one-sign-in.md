# AU: One sign-in for everybody — a phone number or an e-mail address, and a code

Status: **approved by the owner** (2026-12-29). The server part is built on the branch
`claude/one-sign-in` (started at `41ab5b46`); not merged, not deployed. The app's part
("App" below) is built on `claude/one-sign-in-app`, from it; not merged, not seen by the owner,
not run on a device.
Builds on: `B9.md` (codes, phone accounts), `B9-email.md` (the e-mail codes, whose request,
job and limits are reused), `B10.md` (languages), `A1-adults-and-consents.md` (18+ and the
consent step). `TG-telegram-bot.md`'s TG2 adds Telegram to the same screen later.

## What the owner decided (2026-12-29)

- One sign-in for everybody. There is no password in the app and no separate registration page.
- The user types a phone number or an e-mail address and gets a code. An existing account is
  signed in. For a new number or address only what is needed is asked (the birth date for 18+,
  and the consents), and the account is made.
- In the profile, "Kirish usullari" links or replaces the phone number and the e-mail address.

Signing in with a phone number exists (`B9.md`). This stage builds its e-mail twin.

## Behaviour

### Signing in with an address

- **`POST /api/v1/auth/email/code`** `{email}` → 200 `{email, expiresInSeconds, resendAfterSeconds}`.
  The server looks no account up: the answer, the work and the mail are the same whether the
  address has one or not. The mail is in the request's language.
- **`POST /api/v1/auth/email/verify`** `{email, code, deviceName?, language?}` → 200 for an
  existing account, 201 for a new one; the body is sign-in's (web: cookies; mobile: tokens).
- **A new account** has the address, confirmed (`emailVerifiedAt`), no password and no number, as
  one made by an SMS code has only its number. The birth date (18 or older), the texts and the AI
  consents are then asked by the consent step every new phone account passes: until
  `POST /api/v1/legal/consent` everything else answers `CONSENT_REQUIRED`, and someone under 18 is
  refused there (`A1-adults-and-consents.md`). `language` is the new account's; an existing one
  keeps its own.
- **A wrong code** is `EMAIL_CODE_INVALID` and says how many tries are left. An expired, used or
  ended code (the fifth wrong try), or none, is `EMAIL_CODE_EXPIRED`.
- **A blocked account** is told so (`ACCOUNT_BLOCKED`) only after the right code.

### An address nobody had confirmed

Anybody can register somebody else's address with a password while the address is not checked, and
wait for its owner. So the first confirmation of an account's address, wherever it happens,
secures the account for whoever confirms it, in one transaction:

- every other session of the account ends (a sign-in then makes its own; a confirmation in the
  profile keeps the session that made it);
- the password and the phone number are removed, and the reset links and codes and the unused link
  codes are deleted. Without this a number that somebody else linked would open the account for
  good. Since AP (`AP-account-protection.md`) a password reset by mail is such a first confirmation too. The number stays when the address confirmed is not
  the one the account was registered with: a code sent to another mailbox proves nothing about the
  registered one, and whoever knows the password could otherwise lock the owner out of a number
  they had proven by SMS;
- the consent step starts over, because the person who accepted the texts, gave the AI consents
  and typed the birth date may not be the owner: the acceptance ends, the AI consents are
  withdrawn, and the birth date is cleared. The records of what was accepted and given stay
  (`A1-adults-and-consents.md`, ADR 0024). Until the step is passed again, everything else answers
  `CONSENT_REQUIRED`;
- the address is marked confirmed.

A birth date of someone under 18 (an account of before A1) is not cleared: it holds the account,
and clearing it would let the same person type another. If the date was somebody else's, support
has to help.

The rest of the account (name, wardrobe) stays: it may be the address owner's own, made before
addresses were checked. Such an owner is signed out on their other devices, passes the consent
step again and, where the number was removed, links it again in the profile.

Requests that were let in before and finish after are refused: the gate reads the session before
the request's body, so linking a number or an address, asking for a link code, the consent step,
giving or withdrawing a consent, changing the profile and deleting the account check under the
session's lock that it has not ended (401). Content writes do not (`docs/architecture/sessions.md`).

A blocked account is not changed by this: its owner is told it is blocked.

What remains, and is accepted, when an address other than the registered one is confirmed:

- **An account without a number.** Whoever knows the password of an account whose address was never
  confirmed can confirm an address of their own. The account is then theirs: the owner has neither
  the password nor the address, and only support can help. The password already gave them
  everything in it; an owner who has signed in with a code once is not exposed to this.
- **A number somebody else linked.** If the owner, instead of the registered address, confirms
  another one, a number that a stranger had linked stays and still signs in. It is shown under
  "Kirish usullari", and linking a number of their own replaces it.

### Linking an address (signed in)

- **`POST /api/v1/profile/email/code`** `{email}` → as above. The account's own confirmed address
  is `VALIDATION_ERROR` on `email`; its own address while unconfirmed may be asked for, and the
  code confirms it and secures the account (above).
- **`POST /api/v1/profile/email/verify`** `{email, code}` → 200 `{email}`. It links the address or
  replaces the one there, and marks it confirmed. Sessions, the number and the password stay, as
  when a number is linked. The exception is an account whose address was never confirmed: this is
  its first confirmation, of the same address or of another, and secures it (above; with another
  address the number stays). An account that had no address (made by an SMS code) keeps
  everything. When an address is replaced, reset links and codes mailed to the earlier one stop
  working.
- **An address of another account** is `CONFLICT`, told only after the right code. Its owner can
  still sign in to that account with a code sent to the same address.
- **`GET /api/v1/profile`** says whether the address is confirmed: `user.emailVerified` is true
  once `emailVerifiedAt` is set, false for an address never confirmed and for an account without
  one; the answer to `PATCH /api/v1/profile` carries it too. The app offers "Tasdiqlash" for an
  address that is not. The contract keeps it optional: an older server does not send it, and its
  absence means unknown. `GET /api/v1/auth/me` does not carry it.

### The mails

The code stands where 012345 is. Uzbek, English, Russian; the sender, the "Salom!" line and the
HTML part are those of the other code mails (`B9-email.md`).

| | Subject | Text |
|---|---|---|
| Sign-in, uz | Lookly: kirish kodi | Lookly’ga kirish uchun kodingiz: 012345 · Kod 10 daqiqa amal qiladi. Uni hech kimga bermang. Agar siz so‘ramagan bo‘lsangiz, bu xatni e’tiborsiz qoldiring. |
| Sign-in, en | Lookly: your sign-in code | Your code to sign in to Lookly: 012345 · The code is valid for 10 minutes. Do not share it with anyone. If you did not ask for it, please ignore this email. |
| Sign-in, ru | Lookly: код для входа | Ваш код для входа в Lookly: 012345 · Код действует 10 минут. Никому его не сообщайте. Если вы его не запрашивали, просто проигнорируйте это письмо. |
| Link, uz | Lookly: emailni ulash kodi | Bu emailni Lookly hisobiga ulash uchun kod: 012345 · Kod 10 daqiqa amal qiladi. Uni hech kimga bermang. Agar siz so‘ramagan bo‘lsangiz, bu xatni e’tiborsiz qoldiring: email ulanmaydi. |
| Link, en | Lookly: code to link your email | Your code to link this email to a Lookly account: 012345 · The code is valid for 10 minutes. Do not share it with anyone. If you did not ask for it, please ignore this email: your address will not be linked. |
| Link, ru | Lookly: код для привязки email | Код для привязки этого email к аккаунту Lookly: 012345 · Код действует 10 минут. Никому его не сообщайте. Если вы его не запрашивали, проигнорируйте это письмо: ваш email не будет привязан. |

### Availability

All four need only that the server can send mail (`FEATURE_DISABLED` otherwise): there is no owner
switch. `GET /api/v1/app/version` says so in `features.emailSignIn`; an app that finds it missing
(an older server) or false does not offer the address.

### Limits (sign-in and link codes together)

| What | Limit |
|---|---|
| A new code for one mailbox | 60 seconds after the last |
| Codes to one mailbox, asked for from one network address | 10 a day (Tashkent) |
| Codes to one mailbox in all | 30 a day (Tashkent) |
| Requests from one network address | 20 an hour (200 an hour for all without a trusted proxy) |
| Wrong codes from one network address | 30 an hour, with the registration and reset codes (`EmailVerifyPerAddress`) |
| A code | 10 minutes, 5 wrong tries, works once |

Without a trusted proxy every client looks alike, so only the 30 a day apply to a mailbox.

What a stranger can still do, and why it is accepted:

- With several network addresses they can use up a mailbox's 30 codes, and its owner cannot sign
  in by e-mail until midnight. A session that is open is not touched, and a linked number still
  signs in. No limit at all would let anybody flood the mailbox.
- Each code they are sent holds the 60 seconds between codes for the owner too: at most 10 times a
  day from one network address, 30 in all. A request that is refused holds nothing: all limits
  are taken together or not at all.
- Whoever types five wrong codes ends a live code of somebody else; the owner asks for another.
  The wrong-code limit (30 an hour from one address) bounds it.
- SMS has the same shape, with 5 codes a day per number (`B9.md`): a stranger can use those up from
  one address. That limit also bounds the cost of messages and is not changed here.

### Accounts without a password

- Password sign-in answers as for a wrong password, after the same work.
- The password reset works and sets a password: the link and the code go to the account's own
  mailbox, and older apps have no other way in. For an address nobody had confirmed it is the first
  confirmation (AP).
- The password change is refused (`VALIDATION_ERROR`, "Bu hisobda parol o‘rnatilmagan.").
- Deleting the account never asked for a password.
- The admin panel shows an account by its e-mail or number, and never says anything about passwords.

### Older apps

The password endpoints (`/auth/register`, `/auth/login`, the reset and the change) stay as they are.

## App

Built on the branch `claude/one-sign-in-app`. The approved picture is the owner's of 2026-12-29
(number, address, code, "Yana bir qadam"); its Telegram button came later, with TG2
(`TG-telegram-bot.md`).

### Signing in

- **The first screen** is the number (`/phone`) while SMS codes are on, else the address (`/email`)
  while the server mails codes. Each offers the other under "yoki" only while the other is on. The
  two are twins: one screen, one code step and one flow for both (`lib/core/contact_code/`).
- **Neither is on, or the server has not said:** `/sign-in/closed` says "Kirish hozircha yopiq",
  "Ulanib bo‘lmadi" or "Ulanmoqda…", with "Qayta urinish" and the support contacts. It asks again
  when the app comes back to the front, and is left by itself once a way in is known. A server from
  before AU with SMS off therefore cannot be signed in to with this app: **the server part is
  deployed first.**
- **A way switched off while its screens are open:** a snackbar says so and the other way's screen
  opens, or the closed one.
- **An answer that never came** (the request may have gone out: the connection broke after it was
  open, no answer in time, or a gateway's 502 or 504): the code step opens and says the code may
  still arrive; another can be asked for after 60 seconds. When the connection never opened, the
  first step says so and stays.
- **While a code is asked for,** the links to the texts do nothing: the answer opens the code step
  and would close the text under the reader.
- **A new account** goes to the consent step ("Yana bir qadam": the birth date and one box), then
  onboarding, as a phone account always did.
- **Removed:** the password sign-in, registration, the forgotten-password and reset-code screens and
  the profile's password change, with their routes, strings, pictures and tests. Their old addresses
  (`/login`, `/register`, `/forgot-password`) open the sign-in. The server's endpoints and the
  website's reset page stay for older apps.

### Kirish usullari

- Profile → "Kirish usullari": a card for the number and one for the address, each with its value or
  "Ulanmagan". Its actions, "Ulash" or "O‘zgartirish", show only while the server can send that
  code. Both lead to the same two steps as the sign-in and back to the page.
- An address never confirmed (`emailVerified` false) says "Tasdiqlanmagan" and adds "Tasdiqlash",
  with the address filled in. A server that sends e-mail codes but no `emailVerified` does not say:
  only "O‘zgartirish" shows. A server from before AU sends no `emailSignIn`: the address has no
  action at all.
- Until the server has said which codes it can send, the page shows loading, or why it could not
  ask with "Qayta urinish", instead of cards without actions. While a way is off, this page and the
  first sign-in steps ask again when they open and when the app comes back to the front, at most
  every 30 seconds and with no timer.
- **An answer to the code check that never came:** the profile is read again. If it has the number
  or the confirmed address, it is linked; otherwise the code step says the check failed.
- **The first confirmation secures the account** (above). When the account has a number, the screen
  says before the code is asked for that the number will be taken off and can be linked again, while
  the address typed is the account's own; another address in its place leaves the number, so the
  notice goes. After either, the next request answers `CONSENT_REQUIRED`: the app shows "Yana bir
  qadam", keeps the session, opens Home after it and reads the user's data again.
- A number or an address of another account is refused on the code step, which says so, with
  the way back to change it. Nothing can be unlinked.

## Database

Migration `00026_email_sign_in`: the e-mail codes get the purposes `sign_in` (one per address) and
`link` (one per account); a password needs an e-mail, but an e-mail no longer needs a password.
Rolling back deletes the sign-in and link codes, and is refused while an account with an e-mail and
no password exists.

Migration `00027_ended_acceptances`: an acceptance of the texts can end (`LegalConsent."endedAt"`).
Rolling back keeps the rows, and an ended one counts again: the older schema cannot say otherwise.

## Release

The deployment migrates while the old release still serves (ADR 0022). Migration 00026 replaces
the unique index that the old release's upserts of registration codes and reset codes name, so from
the migration until the switch to the new release those two requests fail (500): asking for a
registration code and the mail of a reset code. Signing in, sessions and everything else go on.
If the deployment stops between the two, they go on failing until the new release is started or
the migration is rolled back. So: deploy at a quiet hour, and after a stopped deployment go
forward at once. A rollback to a release older than 00026 is refused, as for any migration.
Migration 00027 adds a column the old release does not read.

## Open, before release

- **The website's `/premium` signs in only with a password** (`premium-page.tsx`, ADR 0018), so an
  account without one cannot buy there. The page needs the code sign-in before payments open.
- **The store reviewers' demo account signs in with a password** (`play-store-listing-uz.md`,
  `deploy/demo/README.md`), which the new app does not offer. It needs a way in before the first
  store submission; how is the owner's decision (`mobile-release-readiness.md`).
- **The legal texts** still describe passwords and what the mail service gets as before:
  `docs/release/legal-update.md` lists what the lawyer has to update.
- **Mail or SMS must be on** where the new app is used: with both off nobody can sign in.

## Out of scope

- Removing the password endpoints (when the older apps are gone).
- Recovering an account whose number or mailbox its owner lost. (Telling the earlier mailbox that the
  address was replaced came with AP, `AP-account-protection.md`, as did the proof that a change of a
  confirmed method needs.)
- Sign-in through Telegram (`TG-telegram-bot.md`, TG2).
- Unlinking a number or an address without replacing it.

## Accepted

- **The phone ends the app on the code step** (it was in the background and memory ran out): the
  app opens on the first step again, the number or address is typed again, and a new code can be
  asked for once 60 seconds have passed since the last. The step, the contact and the countdown
  are kept in memory only, so no number or address is written to the phone for it.

## Checks

- Integration tests on PostgreSQL for each rule above, among them: the same answer for a known and
  an unknown address, the shared limits, two verifies at once, two sign-ups at once, a block during
  a verify, the takeover of an unconfirmed address with the other person's requests in flight, the
  first confirmation in the profile, link requests held open during a takeover, and migrations
  00026 and 00027 up and down.
- The code and the address are in no log and in no job's arguments.
- The app: every state and refusal of both channels with one set of tests, the redirect table, the
  confirmation that leads through the consent step, the screens' pictures in both looks at text 1.0
  and 2.0; `test/integration` and the device journeys sign in by a mailed code (`M6.md`).
- The reviews and the security gate of `lookly-workflow` before the merge.
