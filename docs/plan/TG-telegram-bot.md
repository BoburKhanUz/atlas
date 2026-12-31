# TG: The Lookly Telegram bot — sign-in, notifications, managed from the admin panel

Status: **approved by the owner** (2026-12-29, "Reja maqul moslab chiq endi", then "bot
ochilgan tayyor" and "Kodini tayyor qil"). TG1 (ADR 0026) is in `main` since 2026-12-29 (pull
request 14), TG2 (migration 00028, "TG2 design" below) too (pull request 17); the owner
approved its eight screens from pictures (2026-12-29, "Ha, oynalar ma'qul, davom et", then
"Oynalar ma'qul"). TG3 ("TG3 design" below, migration 00029) is in `main` too (pull request
20): the server, the panel's switches and the app's part, whose eight screens the owner
approved from pictures (2026-12-29, "Telegram oynalari ma'qul"). All three are deployed since
2026-12-30. TG4 is not started.
Builds on: `B9.md` (codes, phone accounts), `M8.md` and `R3.md` (the app's sign-in screens),
`B8.md` and `W3.md` (admin settings), `A1-adults-and-consents.md` (18+, consent records; must
be merged first), ADR 0014 (the morning reminder), ADR 0021 (the owner's monitoring alerts).

## What the owner asked for (2026-12-29)

- Sign-in through a Telegram bot, in keeping with the app.
- The same bot also sends notifications and the like.
- The owner enters the bot's username and token in the settings; once it is connected, the
  bot is managed from there.

## Solution

One bot per environment. It proves a phone number for free where an SMS costs money, and it
gives Lookly the push channel it does not have (ADR 0014).

### 1. The admin panel: Tizim sozlamalari → "Telegram bot"

1. A Super Admin types the username and the token and confirms with the authenticator code.
2. The server asks Telegram who the token belongs to (`getMe`). A wrong token, or a token of
   another bot than the username, is refused and nothing is saved.
3. It then sets the webhook, the command menu and the description, and shows "Ulangan".
4. The page shows: the bot, connected or not, the last update received, the last error, how
   many users linked it, how many blocked it. The token is never shown again, only replaced.
5. Switches, all off at first: "Telegram orqali kirish", "Bildirishnomalar", and one for
   each kind of notification. Each switch, and the numbers of users who linked or blocked
   the bot, come with the slice that gives them something to switch or count (TG2, TG3).
6. "Sinov xabari", "Tokenni almashtirish", "Uzish" (removes the token, and the webhook unless it leads to another server; links
   are kept, so the same bot can come back). Each action is in the audit log, without the token.

### 2. Sign-in

The phone screen gets a second button, "Telegram orqali kirish", under "Kod olish". It shows
only while the switch is on and the bot is connected (`features.telegramSignIn` in the
version check).

The app's gate for the first sign-in screen (`SignInEntryGate`, `lib/app/sign_in_entry_gate.dart`)
knows two ways in, the number and the e-mail, and says the sign-in is closed when both are off.
TG2 adds Telegram to it, not only the button: with SMS and mail off and Telegram on, the user must
reach the screen that offers it. The rule that asks again for a way that is off
(`FeatureSwitches.recheck`) needs it too.

1. The app asks the server for a sign-in attempt and opens `https://t.me/<bot>?start=<id>`.
2. The first time, the bot asks for the number with Telegram's own "Raqamni ulashish" button.
   Only the sender's own contact counts (`contact.user_id` equals `from.id`; missing or
   different is refused), and only a +998 number, as with SMS.
3. The bot sends a six-digit code and a button back to the app.
4. The user types the code on the existing code screen, or the button fills it in.
5. The rules after it are B9's: a new number makes an account, which then passes "Yana bir
   qadam" (18+ and the texts); a known one signs in; a blocked one is told so.

Why a code and not one tap on "Start": with one tap, an attacker could send a victim their own
sign-in link, and the victim's tap would sign the attacker in. The code reaches only the
Telegram chat and counts only together with the attempt kept by the app that began it.

**A number that already has an account, from a Telegram account Lookly has not seen:** one
more proof is asked for, once: an SMS code, or linking from the profile while signed in. A
Telegram account can keep a number its owner has lost, and the number may since belong to
someone else. After that the Telegram account is linked and no SMS is needed.

### 3. The profile: "Telegram"

Link, see the linked account, unlink, and choose what to receive. Unlinking or blocking the
bot stops the messages; deleting the account deletes the link. An account whose only way in
is Telegram has its phone number, so SMS sign-in stays open to it while SMS is on.

### 4. Notifications

| Kind | Default | Notes |
|---|---|---|
| Sign-in from a new device | on once linked | security |
| Premium ends soon, payment received | on once linked | service |
| Morning outfit with today's weather | off | the user picks the time; works even if the app was not opened for 14 days, which the phone's own reminder cannot |
| A garment's analysis finished or failed | off | the app already shows it |
| Lookly news and offers | off | its own recorded consent; sent by the owner (part 5) |

A message carries as little as possible: no photo of the user, no e-mail, no full number, no
stylist conversation. The texts exist in Uzbek, English and Russian and follow the account's
language.

### 5. Messages from the owner

From the admin panel: text in three languages, a preview, a test to the owner first, the
number of recipients, a confirmation, then sending in the background at a pace under Telegram's
limit, with "to‘xtatish". Only users who consented to news receive it, and every message
has a way to stop them.

## Not in this plan

- The stylist inside the bot, adding clothes through the bot: these are AI functions, with
  the consent, the quota and the photo rules to settle first.
- Answering users' questions through the bot. `support.telegram` keeps working as it is.
- The owner's server alerts (ADR 0021). They keep their own bot: an alert must arrive when
  Lookly's server is down.

## Design

- **Package `internal/telegram`**: the Bot API client, the webhook, the texts. Plain HTTPS, no
  new dependency. `accounts` gains the Telegram proof beside the SMS code; `River` jobs send.
- **The token is stored in the database, sealed** with AES-256-GCM under a key derived from the
  server's session key, as the admins' authenticator secrets are (`internal/sealing`),
  with its own derivation label. A database backup alone does not give it. This is an
  exception to "secrets live only in the server's environment", made because the owner is to
  manage the bot without touching the server: ADR 0026.
- **The Bot API puts the token in the URL.** Go's HTTP errors print the URL, so the client
  removes it from every error and log line; a test proves it.
- **Webhook** `POST /api/v1/telegram/webhook`, checked with a random secret in Telegram's
  header (constant time), limited in size, each update handled once (its id is stored), and
  answered at once; slow work goes to a job. Unknown updates are ignored.
- **Tables** (one migration, the next free number): `TelegramAccount` (user, Telegram id, chat
  id, linked, blocked), `TelegramSignIn` (attempt, keyed hash of the code, tries, expiry),
  `TelegramNotification` settings, `TelegramBroadcast` and its deliveries.
- **Limits**: a code lives 5 minutes, five tries, once; attempts per address and codes per
  Telegram account are limited like SMS codes.
- **Sending**: at most about 25 messages a second; on 429 wait as long as Telegram says; a user
  who blocked the bot is marked and not tried again.
- **Two environments, two bots**: a bot has one webhook, so staging and production each need
  their own.

## TG2 design (server; written 2026-12-29)

This section is exact and wins over the outline above where they differ. Differences: no
button back to the app; the code is derived, so not even its hash is stored; no chat id is
stored (in a private chat it equals the Telegram id); "blocked the bot" is recorded in TG3,
which is the first slice to send anything unasked.

### The app's requests

All four are public `POST`s with the auth routes' ordinary refusals (400, 403, 413, 426, 429,
500, 503). Each answers `FEATURE_DISABLED` while `features.telegramSignIn` is false for the
request's platform.

| Route | Body | Answer |
|---|---|---|
| `/api/v1/auth/telegram/start` | `language` (optional) | 200 `attemptId`, `secret`, `url`, `expiresInSeconds` |
| `/api/v1/auth/telegram/verify` | `attemptId`, `secret`, `code`, `deviceName` (optional) | 200 signed in, 201 new account (both `AuthResponse`), or a code below |
| `/api/v1/auth/telegram/sms-code` | `attemptId`, `secret` | 200 `PhoneCodeResponse`: an SMS went to the shared number |
| `/api/v1/auth/telegram/sms-verify` | as `verify`; `code` is the one from the SMS | 200 / 201 `AuthResponse`; the Telegram account is now linked |

| Code | Status | When | What the app does |
|---|---|---|---|
| `PHONE_CODE_INVALID` | 400 | a wrong code; the message counts the tries left | stay on the code screen |
| `PHONE_CODE_EXPIRED` | 400 | `sms-verify` only: the SMS code expired, had five wrong tries, or was not asked for | offer a new SMS; the attempt still stands |
| `TELEGRAM_SIGN_IN_EXPIRED` (new) | 400 | the attempt is over: expired, used, five wrong tries, unknown, or the secret is not its own (never told apart) | drop the attempt, back to the sign-in window |
| `TELEGRAM_PROOF_REQUIRED` (new) | 409 | `verify`: the code was right, the number has an account, and this Telegram account is not linked to it; from then on, whatever the code | ask for the SMS proof: `sms-code`, then `sms-verify` |
| `TELEGRAM_NOT_LINKED` (new) | 409 | the same, while SMS is off | say so; offer the other ways to sign in |
| `ACCOUNT_BLOCKED` | 403 | after the last proof only | as at every sign-in |
| `SMS_UNAVAILABLE` | 503 | `sms-code`: the provider refused | try again |
| `FEATURE_DISABLED` | 503 | any route: the sign-in was switched off; `sms-code` and `sms-verify`: SMS sign-in was, or Telegram's | on the SMS routes, read the version check again: with `telegramSignIn` false leave the attempt, otherwise say that SMS does not work now and offer the other ways |
| `SESSION_BUSY` | 503 | `verify`, `sms-code`, `sms-verify`: another request held the attempt or the account too long; nothing was counted or sent | try again |

**What the app stores**, in the secure storage, because the phone may end the app while Telegram
or the SMS is in front:

- `attemptId` and `secret`;
- the step: the bot's code, or the SMS proof (from `TELEGRAM_PROOF_REQUIRED` on);
- the step's deadline: `expiresInSeconds` counted from the answer of `start`; after
  `TELEGRAM_PROOF_REQUIRED` a new one, 10 minutes counted from that 409;
- once `sms-code` answered: the number it sent to, and when a code can be asked for again
  (`resendAfterSeconds`).

All of it is deleted when the attempt ends, however it ends. The secret goes into no link, log or error report.
**What the app shows:** the code field at once (nothing to poll), "Telegramni ochish" again
with the same `url`, and the SMS step after `TELEGRAM_PROOF_REQUIRED`. The number appears
first in the answer of `sms-code`.

### An attempt

1. **Started.** `attemptId` (`in_` and 43 random characters, 46 in all) goes into the link;
   `secret` (43 random characters) only to the app. The database holds the SHA-256 of each.
   The person has 10 minutes, counted from the answer of `start`, to share the number (a
   linked account: to open the link). After that the attempt is over.
2. **Opened.** The first Telegram account that opens the link in a private chat has the
   attempt; to any other the link is no longer valid. A newer attempt opened by the same
   account ends its earlier ones, so a shared contact belongs to one attempt.
   A linked account goes straight to step 4.
3. **Asked for the number**, by a job, with the button "Raqamni ulashish".
4. **Code sent**, by a job: 5 minutes, five tries, once. Under the message is the button
   "Kodni nusxalash" (owner, 2026-12-31), which copies the code on the person's own device.
   A message has one set of buttons, so "Raqamni ulashish" is not removed here: it folds
   itself up when used, and a later press gets an answer that removes it ("the code was sent",
   or "this link is no longer valid" once the attempt is over). One case stays open: a person
   who left the question unanswered and then links from the profile still sees that button for
   the old attempt; pressing it sends its code, with its warning, to that person only.
5. **Proven.** The right code either signs in and ends the attempt, or, for a known number,
   gives 10 minutes for the SMS proof. The code is over then: with the attempt's id and secret
   `verify` gives the same 409 whatever is typed, makes no session and counts no try, also when
   the number's account has gone. So an app that lost the answer, or was ended at the SMS step
   and opened again at the code step, finds its way back.
6. **Over.** The row, with the number, the Telegram id and the SMS code's hash, is deleted at
   once when the attempt is used or its tries run out; one left to expire goes at the next
   hourly cleanup.

The code is `HMAC-SHA256(server key, purpose, attempt's row id)` cut to six digits. A job
that is tried again therefore sends the same code, and neither the database nor a job's
arguments (the row's id only) hold the code or a hash of it. The key is derived from the
session key with its own label, as the SMS codes' key is.

The bot's texts and a new account's language are the `language` of `start`; a refusal
that belongs to no attempt follows Telegram's `language_code`. The code's message says to
type it only in Lookly, and that nobody from Lookly asks for it.

A refusal (not the sender's own contact, forwarded, not +998, an ended link, too many codes) is
the webhook's own answer, as in TG1. In a group the bot says nothing. While an attempt waits for
the number, any other message is answered with "press the button"; a contact shared again after
that is told that the code was sent, as is the link pressed again. The warning is the first line
of the code's message, "if you did not ask for this, ignore it" the last. What moves an attempt forward is a job
queued in the transaction that records the update, so it is neither lost nor doubled. When
Telegram answers 429, the job waits as long as it asks (`retry_after`), and gives up when the
attempt would be over by then.

**No button back to the app.** The app has no link of its own today (no custom scheme, no
verified App Link or Universal Link). A custom scheme can be claimed by another app, and
a link with the code in it would pass through Telegram, the browser and the server's logs. The
user switches back and types the code; the code is written so that a tap copies it.

### Whose account

Looked up after the right code, in this order:

1. The Telegram account is linked: its account signs in. No number was asked for.
2. The number has no account: one is made as SMS sign-in makes it (language, no password,
   then the consent step with the birth date, where under 18 is refused), and linked.
3. The number has an account: the SMS proof, then sign-in and the link. It replaces the
   account's earlier Telegram account: one account has one Telegram account and the reverse.
   The account's other sessions end when a link is replaced, also when the number was proven
   long ago: they may be of whoever has the earlier Telegram account.

It is looked up again at the SMS proof, and once more when the account's row is held: a number
that went to another account signs in to that one, a number nobody has makes a new account, and
a Telegram account that was linked to another user meanwhile ends the attempt
(`TELEGRAM_SIGN_IN_EXPIRED`); its link is never taken away. Until the right code, neither the bot's
words nor an answer to the app differ between a known number and a new one.

**Whose the number is.** An account made in step 2 has a number nobody proved by SMS: only a
Telegram account keeps it, and a Telegram account outlives the number it was made with. So
whoever had the number before could make the account first, and the person who has it now would
sign in to it by SMS, with the stranger's Telegram and session still working. The account
therefore remembers it (`"User"."phoneProven"`, false after step 2; the accounts made before
TG2 got their numbers by SMS and count as proven):

- An SMS sign-in, the SMS proof of an attempt and a number linked in the profile make it proven.
- The **first** SMS proof secures the account for whoever proves it, as the first e-mail
  confirmation does for an address (AU): every other session ends (`phone_proven`), the linked
  Telegram account goes (at the SMS proof of an attempt the prover's own takes its place), the
  password and the e-mail address, confirmed or not, are removed with the reset and link codes,
  and the consent step with the birth date is asked again. The wardrobe stays: nearly always
  both are the same person, who only passes the consent step again and links the e-mail again.
- A blocked account is told so, and nothing of it changes.
- Linking a number in the profile (`VerifyLink`) keeps answering `PHONE_IN_USE` for a number
  another account has, proven or not. Whoever holds the number signs in to that account by SMS,
  which makes it theirs, and can then delete it or give it another number.

A link stands on the account's number, so it goes when the number goes or changes:

| Event | The link |
|---|---|
| the number is changed (`VerifyLink`) | removed; the same number confirmed again keeps it |
| the first e-mail confirmation secures the account (`secureForOwner`) | removed with the number, kept when the number is kept |
| the first SMS proof secures the account (`secureByNumber`) | removed; through the bot, the prover's takes its place |
| another Telegram account proves the number by SMS | replaced, and the account's other sessions end |
| the account is deleted | removed (cascade); an attempt under way finds no link, and is over or makes a new account |
| a demo account (RV) | none: it cannot be linked |
| blocked by an admin | kept; every sign-in answers `ACCOUNT_BLOCKED` |
| the bot is disconnected or replaced | kept: a Telegram id is the same for every bot |
| a backup is restored | as at the time of the backup; it holds Telegram ids, and the numbers of attempts under way |

### Limits

| What | Limit |
|---|---|
| `start` | 30 an hour per client address (300 together without a trusted address) |
| wrong bot codes (`verify`) | 30 an hour per client address (300 together), in a bucket of their own (`telegram-verify`) |
| attempts that are unknown or have another secret (all three routes) | 30 an hour per client address (300 together), in a bucket of their own (`telegram-unknown`) |
| wrong SMS codes (`sms-verify`) | shared with SMS sign-in and linking (`phone-verify`): 30 an hour per address (300) |
| codes per Telegram account; codes per number | 10 per Tashkent day each |
| SMS proofs | the SMS limits, shared with sign-in and linking |
| messages answered per chat | TG1's 20 per 10 minutes |

Limits that apply together are taken together or not at all, and what did not count is given
back. A wrong secret counts for the address and never for the attempt, so a stolen link
cannot use up the owner's tries. Anybody can make up attempts and wrong bot codes, so they
never count against a right SMS code, and made-up attempts never against a right bot code: an
unknown attempt is counted after it was looked for, and a known one is not refused for it.
Every try holds its place in the limit until it is judged, so a flood of simultaneous requests
from one address can still refuse its neighbours while it lasts, as on `/auth/phone/verify`.

### The switch and "working"

- Two settings, both off at first: `features.telegramSignIn` and
  `features.telegramSignInIos`. iPhones need both; theirs alone has no effect. Turning the first
  on therefore does not turn iPhones on by surprise (rule 4.8).
- `PUT /api/admin/v1/telegram/sign-in` (`enabled`, `ios`), a Super Admin's, audited as a
  setting. Turning on without a connected bot is 409; turning off always works. Replacing
  or disconnecting the bot leaves the settings; without a bot they have no effect.
  `GET /api/admin/v1/telegram` shows them in `signIn`, with `working` and `linkedAccounts`.
  While SMS sign-in does not work (its switch off, or no provider), the card says who can still
  come in: new people and those whose Telegram is linked; somebody whose number has an account
  and whose Telegram is not linked needs an e-mail address. The question asked before the SMS
  switch is turned off says the same of linked accounts. The panel is in Uzbek only.
- Turned off while an attempt runs: every route answers `FEATURE_DISABLED` and the bot says that
  the sign-in does not work now, within the 15 seconds the policy is read in. Nobody is signed in,
  and no try is counted.
- "The webhook works" is TG1's check: the token is valid and the webhook is ours. The version
  check must not ask Telegram, so the last answer is stored with the bot: written on
  connecting, by the panel's check, and by a job every five minutes. A refused token turns it
  off at once. When Telegram cannot be reached the last answer stands. Until the first
  answer the feature is off.
- `features.telegramSignIn` is true when the switches for the platform are on, a bot is
  connected and the last answer says it works.

### Rolling the server back

A server older than TG2 knows neither the links nor `phoneProven`: it changes a number, removes
one, or signs in the number's holder by SMS, and leaves the Telegram link as it was. A link made
before could then open an account that is somebody else's by now. The Deploy workflow does not
get there: it refuses to go back to a release older than the database's migration 00028, and a
restored backup from before it holds no links (`docs/deploy/staging.md`, "Going back to an
earlier version"). If an older server was nevertheless started by hand on a database with 00028,
clear the links **before** the newer server starts again (the owner's go-ahead first):

```sql
BEGIN;
DELETE FROM "TelegramSignIn";
DELETE FROM "TelegramAccount";
-- The sessions of the accounts whose number nobody has proven: they go with the family.
DELETE FROM "SessionFamily" WHERE "userId" IN (SELECT "id" FROM "User" WHERE NOT "phoneProven");
COMMIT;
```

Nobody loses an account: each person links their Telegram again with one SMS code. While SMS
sign-in is off they cannot, and those without an e-mail address stay out until it is on. This is
a step and not a trigger in the database: a trigger could remove the link when the number
changes, but not see that somebody proved the number by SMS on a server that does not record it.
`phoneProven` itself stays: an account the older server did not secure is secured at its next SMS
sign-in on the newer one, at worst once without need. Its sessions end here because until then
somebody who had it before the number's holder would stay signed in. An e-mail address or a
password they had added opens the account until that SMS sign-in.

### The app (built 2026-12-29 on `claude/telegram-sign-in-app`)

- **Approved by the owner** (2026-12-29), from pictures of four
  screens: the number screen with the button, the e-mail screen with it (SMS off), the bot's
  code step, and the explanation of the one SMS. Their look and wording stay as pictured. Not
  shown to the owner: Telegram as the only way in, a wrong code, the SMS code step, and a number
  with an account while SMS is off.
- **The button** "Telegram orqali kirish" stands on the first sign-in screen, whichever that is:
  under "yoki" on the number, or on the address while SMS is off. While Telegram is the only way
  in, a screen of its own (`/telegram`) offers only it; the closed screen is for no way at all.
- **The steps** are one page, `/telegram/code`: the bot's code with three short steps and
  "Telegramni ochish"; why one SMS is needed; the SMS code in the SMS sign-in's look; "SMS hozir
  ishlamayapti" with the way to the e-mail (`TELEGRAM_NOT_LINKED`); and "Qaytadan boshlang".
- **Back** leaves the attempt and deletes it, except from the SMS code: there it goes to the
  explanation, and no second SMS is asked for while the first still counts down.
- **Opened links.** Only an `https://t.me/` link is ever opened. The phone's own opener is asked
  directly and says when it could not, so neither Android's package queries nor iOS's list of
  schemes is needed, and no new package.
- **After the app was ended**, the step is shown again but Telegram is not opened by itself.
- **When the secure storage does not work** the sign-in goes on; it is only not restored.
- **Which switch was off:** on `FEATURE_DISABLED` from the SMS routes the version check is read
  again: Telegram off, the attempt is left; otherwise, also when that check gives no answer, SMS
  is said not to work.
- **Tests against the real server:** `apps/mobile/test/integration/backend_telegram_sign_in_test.dart`
  with the stand-in for Telegram (`apps/web/e2e/telegram-fake.mjs`, `telegram-connect.mjs`); like
  the other tests there they are run by hand, not in CI. A real bot and a phone: the device test
  plan's A57 to A59.

### Safer defaults chosen here (the owner can change them)

1. iPhones have their own switch, off at first.
2. A changed number drops the Telegram link.
3. While SMS is off, a known number cannot be linked through the bot at all.
4. A linked Telegram account signs in to its account even if its own Telegram number is now
   another one. Unlinking by hand comes with the profile page (TG3).

## TG3 design (server; written 2026-12-29)

This section is exact and wins over the outline above where they differ. Differences: the kinds of
notification are four, the rows of the table in part 4 ("Premium ends soon" and "payment
received" are one switch); the settings are columns of the link, not a table of their own; the
user's city, which only the phone knew, is now sent to the server for the morning outfit.

### The app's requests

All need a signed-in session, with the profile routes' ordinary refusals.

| Route | Body | Answer |
|---|---|---|
| `GET /api/v1/profile/telegram` | — | `ProfileTelegram`: linked or not, since when, whether the bot is blocked, the bot's address, whether it can be unlinked now, the kinds the owner offers, the settings |
| `POST /api/v1/profile/telegram/link` | — | 200 `url`, `expiresInSeconds` |
| `POST /api/v1/profile/telegram/link/verify` | `code` | 200 `ProfileTelegram`, linked |
| `DELETE /api/v1/profile/telegram` | — | 200 `ProfileTelegram`, not linked (also when it was not) |
| `PUT /api/v1/profile/telegram/notifications` | all the settings | 200 `ProfileTelegram`; `CONFLICT` when nothing is linked |

| New code | Status | When |
|---|---|---|
| `TELEGRAM_LINK_EXPIRED` | 400 | there is no attempt to link that can go on: expired, used, five wrong tries, begun in another session, or no code sent yet and a wrong one typed five times |
| `TELEGRAM_ALREADY_LINKED` | 409 | this account has a Telegram account already, said when linking begins: unlink it first |
| `TELEGRAM_IN_USE` | 409 | after the right code only: this Telegram account belongs to another Lookly account; which one is never said |
| `TELEGRAM_LAST_SIGN_IN` | 409 | unlinking would leave no way in |

A wrong code is `PHONE_CODE_INVALID` with the tries left, as at the sign-in.

**What is shown of the linked account:** that there is one, and since when. The database keeps
only its Telegram id; a name or username would be more personal data for a line on a page.

### Linking

1. `link` makes the account's one attempt (a new one replaces it), bound to the caller's session,
   and gives `https://t.me/<bot>?start=ln_<43 random characters>`. Ten minutes to open it.
2. The first Telegram account that opens the link in a private chat has the attempt; to any other
   it is no longer valid. The bot sends six digits (derived, stored nowhere, as TG2's) that work five
   minutes, five tries, once. The message says that the code ties this Telegram to a Lookly account
   and lets it sign in, and to give it to nobody.
3. `link/verify` takes the code from the **same signed-in session** that began it.

**Why a stolen or forwarded link ties nobody.** The link says nothing about whose it is and signs
nobody in. A victim who opens an attacker's link gets a code; the attacker, whose session waits, does
not. An attacker who opens a victim's link gets a code; only the victim's session takes it. What
remains is a victim who hands their code to the attacker; the message warns before the code, and
the bot then says "linked", with what to do. Such a victim who signs in through Telegram lands in the
attacker's account and can unlink there.

**One to one.** A Telegram account signs in one Lookly account and the reverse. One that has another
Lookly account is refused (`TELEGRAM_IN_USE`) and never taken away: it is unlinked over there, or that
account is deleted. An account that has a Telegram account unlinks it first.

**What it gives.** The link is TG2's (`TelegramAccount`), so it also signs in while that switch is on:
the plan names "linking from the profile while signed in" as the one more proof. Since AP
(`AP-account-protection.md`) linking and unlinking on an account with a confirmed way in need a proof of
one first, and the account's confirmed address gets a mail about either. It proves nothing
about a number: `phoneProven` stays as it was.

**When it goes.** As in TG2's table. One row more: a link made in the profile does not stand on the
number's proof (`"byNumber"` false), so the first e-mail confirmation of an account removes it
always, also when the number is kept: somebody else's session may have made it. So does a new
password, by a reset or a change, for the same reason: it ends the other sessions, and an intruder's own
Telegram must not sign them in again. The link in progress goes too. An admin's block does not remove
the link: the account is closed while it lasts, and support resets the password if it was stolen. An account without
a number that gets one loses its link too, as at every change of the number.

**The sign-in switched off.** Linking works: it is for the notifications, which have a switch of
their own, and signs nobody in until the owner turns the sign-in on. It is offered while
`features.telegramNotifications` is true.

### Unlinking

A way in is, now or when its switch is on again: a **proven** number while the server can send SMS and
the owner's switch is on, or a **confirmed** e-mail address while the server sends mail. With neither,
`TELEGRAM_LAST_SIGN_IN`: add an e-mail address or prove the number first. An unproven number does not
count: the bot took it from a Telegram account, which can outlive the number. An old password does not
either: the app has no screen for it. The refusal holds while Telegram sign-in is off as well, or the
account could be lost the day it is turned on again. Unlinking removes the settings, the attempt
under way and the messages not sent, but the two below. Sessions stay. It works whatever the switches say.

**The Telegram that loses the link is told**, by whatever removes it: here, a new password, another
number, another Telegram account after an SMS proof. One last message says that it is no longer linked
and what to do if that was not its owner. The sign-ins it was not told of yet go to it too, and also
when only `newSignIn` is switched off: whoever got in could else silence the warning by unlinking. For
that, and only until the message is over (an hour at most), the notice keeps the Telegram id. Not told:
a Telegram that blocked the bot or is linked again by then, a deleted account (nothing is left of it), a
blocked one, and one held at the consent step. So the first proof of a number or an address, which asks
for the consent and the birth date again, tells nothing: the hold comes first.

**Blocking the bot** marks the link (`"blockedAt"`): by Telegram's news of it, or by the 403 of a
message. Nothing more is sent. Unblocking, `/start` or any message to the bot clears the mark; what came
up meanwhile is sent only if it is still within its time.

**Another bot connected** has none of the users who started the one before, and Telegram lets it write to
nobody who did not start it. The marks are cleared then, for nobody blocked the new one, and a message
refused because the bot was never started marks the link as such (`"notStarted"`). The panel's "blocked
the bot" does not count those. The app gets one answer for both, `blocked: true`, since the way out is
the same: open the bot and press Start. So its words must not say that the user blocked it, only that
the bot cannot write to them; telling the two apart, or counting them in the panel, would need another
field in the contract.

### Notifications

| Kind | Default | When | Dropped after |
|---|---|---|---|
| `newSignIn` | on | a session began in the account after the link was made, wherever; also a phone used before: nothing a client says of itself proves it is the same one | 1 hour |
| `premium` | on | a payment that **arrived**: a subscription event marked `paid`, of a real purchase that is not refunded (see "A payment" below) | 6 hours |
| | | Premium ends within three days and does not renew itself (trial included), said between 09:00 and 21:00 | 1 day, or its end |
| `morningOutfit` | off | the chosen time, 05:00 to 12:00 in half hours, 08:00 at first, Asia/Tashkent | 90 minutes |
| `garmentAnalysis` | off | the photos sent are all analysed: one message for all of them, with how many became garments and how many did not | 1 hour |
| unlinked | always | the Telegram account lost the link (see "Unlinking") | 1 hour |
| linked | always | the link was made in the profile (whatever the kinds' switches say): a word to the Telegram account itself | 1 hour |

**How.** One job, `telegram_notices`, every minute, on a queue of its own with one worker:

1. **Collects** what is due from the rows that already exist (session families, subscription events,
   grants, garments) into `TelegramNotice`. The payment, session and wardrobe code is not touched.
   Each notice has a key (`sign-in:<family>`, `payment:<event>`, `premium-end:<time>`,
   `morning:<date>`) unique for its user, so collecting twice, by two workers too, makes one.
2. **Sends** them, at most 25 a second. Before each, everything is asked again: the link stands and
   is as old as the notice (or it is one of the last messages of "Unlinking"), the bot is not blocked, the owner's switch and the user's are on, the
   account is not blocked and not held at the consent step (which holds everyone without an adult's
   birth date, so the age pause too). Otherwise it is dropped.

**A payment.** `renewed` alone does not say that money came: Apple and Google also move the end of
the period while the charge **fails** (the grace period), or as a gift. So the event itself says it
(`"SubscriptionEvent".paid`), written where the store's word is read: a website order that was paid, a
first purchase not in its grace period, and a renewal for which the store names another successful
charge than before (Apple's transaction id, Google's `latestSuccessfulOrderId`, kept as `charge`). When
that is not known, nothing is sent: so the first renewal after this update of a purchase made before it
is silent. The renewal after a grace period is told once. "Premium ends soon" is not said in Google's
grace period either, when Google is still charging. The history, Premium itself and the revenue do not
change.

**Once.** A notice is marked `sending`, and that is committed, before Telegram is asked. A refusal
that says the message was not taken (429, a connection never made) puts it back until it is dropped.
When the answer is lost nobody knows, and it is **not** sent again: a message lost now and then is
better than one that comes twice. So is one whose worker died in between.

A run that ends finishes what it has claimed; a message that Telegram did not take, but that the
database could not put back, is tried again three times before it is given up.

**Pace.** One run at a time in the whole system (an advisory lock), 25 a second for 45 seconds of each
minute: about 1,100 messages a minute, so about 100,000 in the 90 minutes a morning outfit is good for.
With more users than that at one half hour the last ones get none; the log then says how many came
too late (WARN, `dropped`), and the pace or the hours have to be spread. The log also says, once a run and
not for each message, why messages did not go or why the run stopped. The panel calls the job down
after five minutes without a good run, not after one that failed; the codes of the
sign-in are apart and leave room under Telegram's 30. On 429 the run stops and no other starts before
`"sendAfter"`, kept with the bot.

**The morning outfit** is one of the engine's best outfits from the user's garments, another day another
one, with the weather of their city. Switched on after the chosen time but less than 90 minutes later,
today's comes at once. No AI is asked, nothing is saved, no generation is counted or recorded, and the colour profile
is not used. A day that has a planned outfit in the calendar gets that one. The message names the
garments as the app does ("oq futbolka"), the city and the weather; no photo. Without weather it goes
without it. When no outfit can be made (no top with bottom, or no dress, or no shoes) **nothing is
sent** that day; the page in the app should say what is needed.

**The city.** The app kept it only on the phone. For this the server stores the id of one of the
app's 13 cities, never a position, and only while the morning outfit was chosen. All who chose a
city share its cached weather, and none of a user's own limits is used: each city has its own 30 questions
an hour. After a failure it is not asked for five minutes, so an outage neither uses them up nor
those of the app's users; the outfits go without weather meanwhile.

**The texts** are in the account's language and end with where to switch them off. None has a name, an
address, a number, a photo, a device's name (whoever signs in writes it) or a word from the stylist.

### Tables (migration 00029)

- `TelegramAccount`: `"blockedAt"`, `"notStarted"`, `"byNumber"`, `"newSignIn"`, `premium`, `"garmentAnalysis"`,
  `"morningOutfit"`, `"morningMinute"`, `"morningCity"`.
- `TelegramLink`: the attempts to link, one per user; gone when over, or by the hourly cleanup.
- `TelegramNotice`: user, kind, key, small facts (dates and counts), state, deadlines. No text. The
  Telegram id only of one that lost its link, until the message is over. Deleted a week after that.
- `TelegramBot."sendAfter"`.
- `SubscriptionEvent`: `paid` and `charge`; an index on `at`, one on `SessionFamily."createdAt"`, and one on
  `WardrobeUpload."updatedAt"` of the analyses that ended.

### Limits

| What | Limit |
|---|---|
| `link` | 10 an hour per user |
| wrong codes | 30 an hour per user, five per attempt |
| codes per Telegram account | TG2's 10 per Tashkent day, together with the sign-in's |
| changes of the settings, unlinking | 60 an hour per user |

### The switches

`features.telegramNotifications` and one per kind, `telegram.notify.newSignIn`, `.premium`,
`.morningOutfit`, `.garmentAnalysis`: all off at first, in the panel's card "Bildirishnomalar"
(`PUT /api/admin/v1/telegram/notifications`, a Super Admin's, audited; 409 without a bot). The card also
counts the accounts linked and those that blocked the bot. The version check gives the app
`features.telegramNotifications`: the main switch is on and the bot works. Turned off, linking and
messages stop within 15 seconds; seeing the state, changing the settings and unlinking go on. What
came up while a switch was off is sent only if it is still within its time.

### Privacy

New to Telegram (abroad): the texts above, so when somebody signed in, until when Premium is paid, and,
for those who asked for the morning outfit, the names of the garments and the city. `docs/ai/privacy.md`
lists it. The lawyer's text must too, before the switch is turned on: that is the owner's step.

### Rolling the server back

A TG2 server ignores the new columns and tables and sends nothing. Links made in the profile stay and
sign in as TG2's do. But it does not know `"byNumber"`: at an account's first e-mail confirmation it
keeps a profile's link when it keeps the number. That narrow case is accepted, since the Deploy workflow
does not go back past a migration. Migrating down removes the settings, the blocks and the notices;
the links stay. A code to link that waits on the queue `telegram_link`, which a TG2 worker does not
work, is not sent (the monitor then reports a job that waits; delete it); its attempt has expired when a TG3 worker finds it. That queue is also why no code is
lost while TG3 goes out and the old worker still runs: the new one sends it.

**While the server runs.** The migration, up and down, takes the tables it changes all at once or none,
and tries for half a minute; so it cannot deadlock with a sign-in. When it gives up ("the tables are in
use"), nothing has changed and it is run again.

### Safer defaults chosen here (the owner can change them)

1. Every sign-in is told, also from a phone used before.
2. A message whose answer was lost is not repeated.
3. Nobody can unlink their last way in, also while Telegram sign-in is off.
4. Linking a second Telegram account needs the first to be unlinked.
5. The city is stored on the server for those who ask for the morning outfit.
6. No message about a garment before all photos sent are done, and one for all.

### The app (built 2026-12-29 on `claude/telegram-notifications-app`)

- **Approved by the owner** (2026-12-29, "Telegram oynalari ma'qul"), from pictures of the
  profile's row, the page while nothing is linked, the code step, the linked account with its
  switches, the morning outfit on, the bot blocked, the only way in, and the question before
  unlinking. Their look and wording stay as pictured. Not shown to the owner: "Qaytadan
  boshlang", "Bu Telegram band", the page while the switch is off, and the notices on the number
  and e-mail steps.
- **One page**, Profile → "Telegram" (`/profile/telegram`), shows how the account stands, and
  while one is being linked, the step it is at. Nothing names the Telegram account, as the server
  keeps only its id: the page says since when it is linked.
- **While the notifications are switched off**, by the owner or because the bot is disconnected or
  its webhook down, nothing can be linked and the profile has no row, except for who has an account
  linked already (also one linked at the sign-in): they still see it, are told that the bot sends
  nothing now (over their switches, while kinds are still offered), and can unlink it. A linking
  under way ends.
- **Linking:** the link is stored before Telegram opens, per user, and removed however the linking
  ends. If the phone ended the app meanwhile, the code step opens again over the tabs; Telegram is
  not opened by itself. Back from a step ends the linking. A lost answer and
  an expired linking are settled by reading the account: linked is success. "Already linked" as
  the answer to a code means another Telegram account than the code's: that one is shown, with
  "unlink it first" and no success. `TELEGRAM_IN_USE` says that the Telegram account is another
  Lookly account's, never whose.
- **The switches** show the user's choice at once and send one request at a time, the last choice
  winning; a refusal puts them back with a message.
- **The morning outfit** starts with the city of the app's weather, or asks for one; changing it
  later does not change the app's weather. What the wardrobe needs, and that the city is stored on
  the server, stand under the switch also before it is on.
- **The bot cannot write** (`blocked`: the user blocked it, or never started a bot connected since):
  the notice says that no messages come, with "Botni ochish". Its wording was changed after the
  owner saw the picture, which said that the user had blocked the bot.
- **The only way in:** in place of "Uzish" the page says why, with the way to "Kirish usullari".
- **The question before unlinking** also says that the bot sends one last message, that it is
  unlinked. Its wording was changed after the owner saw the picture, which said that the bot would
  write no more.
- **The number and e-mail steps** say beforehand that a new number, or the account's own address
  confirmed for the first time, unlinks Telegram. Another address in place of one never confirmed
  unlinks it unless it was linked through the number, which the app is not told: the step says that
  Telegram may be unlinked. It says so too while the app does not know whether one is linked; the
  link is read again when the step opens, and anew after the change.

## Risks to settle

1. **Law.** Telegram's servers are abroad. What is sent there (the number, the message texts)
   and news by Telegram need the lawyer's view and a line in the privacy policy. This plan
   claims no compliance.
2. **App Store rule 4.8.** An app that signs users in through a third party's login must also
   offer one that protects privacy (such as Sign in with Apple). Lookly keeps its own accounts
   and uses Telegram only to deliver a code, but Apple may see it differently. The switch can
   stay off on iOS alone until the review is passed.
3. **Telegram may be unavailable.** SMS and e-mail stay; Telegram is never the only way.
4. **Telegram's documents** cannot be opened from the working session (network rules); the
   webhook's header, the contact rules and the limits were read in the source code Telegram
   publishes for its Bot API server. A real bot has not been called: that is the owner's
   live check.

## Alternatives considered

- **Telegram's official "Log In With Telegram"** (OpenID Connect, iOS and Android libraries, a
  verified number with consent). Less code of our own for the proof, but it needs a client id
  and secret besides the token, has no official Flutter package, and is squarely a third-party
  login for rule 4.8.
- **Telegram Gateway** (codes sent by Telegram itself, $0.01 each delivered). The smallest
  change: one more sender beside SMS. But it is paid per code and gives no notifications and
  no bot. It can be added later behind the same code screen.

## Slices, each its own pull request

| Slice | What | Proof |
|---|---|---|
| TG1 | ADR, the sealed token, the admin tab, connect, test message, disconnect, webhook, and a bot that answers `/start` and `/help` | integration tests with a fake Telegram, browser tests, "the token is in no log" |
| TG2 | Sign-in: server and app (the button, and Telegram as a way in `SignInEntryGate`), off until switched on | code rules, foreign contact, stolen link, known number, blocked, under 18; screens approved by the owner from pictures |
| TG3 | The profile page, linking, service notifications, the morning outfit | job tests, unlink, block, account deletion, three languages |
| TG4 | News from the admin panel with its own consent | only consenting users, pace, stop, audit |

Each slice passes the security gate (`lookly-security`). A live check with the staging bot
needs the owner: they create it in BotFather and enter the token in the panel themselves,
never in the chat.

## Decisions of the owner (2026-12-29)

1. Sign-in through the bot with a code, as described here (the plan approved as written).
2. An SMS proof once when a known number arrives from a new Telegram account.
3. The order TG1 → TG2 → TG3 → TG4.
4. After this plan the owner also decided on **one sign-in window**: the number or the e-mail
   is typed, a code comes, a known one signs in and a new one is asked only what is needed;
   no passwords; the settings get "Kirish usullari", where each way in is linked. It is built
   between TG1 and TG2, and TG2's Telegram button belongs to that window.

## Connecting the bot (the owner, once per server, after TG1 is deployed there)

1. In Telegram's BotFather: `/newbot` if the bot does not exist yet; copy the token.
2. In the panel: Tizim sozlamalari → Telegram bot → "Botni ulash". Type the bot's name, paste
   the token, type the authenticator's code. "Ulangan" and "Ishlayapti" should appear.
3. "Sinov chatini ulash" → "Botni ochish" → "Boshlash" in Telegram, then "Sinov xabari
   yuborish". The message should arrive in Telegram.
4. The token is given to nobody else and never typed into a chat. If it was seen by someone:
   BotFather → `/revoke`, then "Tokenni almashtirish" with the new one. After a break-in on
   the server: `/revoke`, then "Uzish" and "Botni ulash", which also makes a new secret for
   the webhook.
5. Once, by the engineer, on a server whose entrance is older than TG1 (staging): put the
   block between the braces at the top of `deploy/edge/Caddyfile` into `/opt/edge/Caddyfile`,
   then `sudo /opt/edge/reload.sh`. Without it, a request of Telegram's that the entrance
   cannot pass on is logged with the webhook's secret. No deployment changes that file.

Staging and production need two different bots.
