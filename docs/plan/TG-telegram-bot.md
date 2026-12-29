# TG: The Lookly Telegram bot — sign-in, notifications, managed from the admin panel

Status: **approved by the owner** (2026-12-29, "Reja maqul moslab chiq endi", then "bot
ochilgan tayyor" and "Kodini tayyor qil"). TG1 is built on the branch `claude/telegram-bot`
(started at `81346d0b`, ADR 0026); not merged, not deployed. TG2–TG4 are not started.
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
