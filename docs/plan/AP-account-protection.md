# AP: protecting the ways to sign in

Written 2026-12-30, after the security review of AU (`AU-one-sign-in.md`) and TG
(`TG-telegram-bot.md`). An account is signed in to by a phone number, an e-mail address or a linked
Telegram account, and whoever changes those has the account. So a session that is only signed in no
longer changes them: it first proves one that is there. The owner is told of a change, and can sign
every other device out.

## Behaviour

### The proof

- **When it is needed.** Adding, replacing or unlinking a way to sign in, and changing the password
  (older apps), on an account that has a **confirmed** way: a number proven by SMS, an address
  confirmed by a code, or a linked Telegram account. An account with none is as before.
- **What is one**, for 10 minutes and for the one session family:
  - the sign-in that made the family, with an SMS code, an e-mailed code, or through Telegram; a
    registration that had to enter an e-mailed code counts too. A refresh does not renew it. A
    password is no proof;
  - a code sent now to a confirmed number or address of the account, entered in the session that
    asked for it. The user picks when there are both.
- **Where it is checked.** On the server, twice: before a code is sent, an attempt to link begins or
  a password is compared, so that nothing is spent; and in the transaction of the change, with the
  session's family and the account's row held. A change refused there does not use its code up.
- **The code.** One a family at a time, whichever way it went; 5 minutes by SMS, 10 by e-mail; five
  tries; once. It is bound to the family and to the number or address, and is over when the account
  no longer has that. SMS and mails, and wrong codes, count against the limits of the sign-in codes,
  together with them, the whole server's daily SMS ceiling (`LOOKLY_SMS_PER_DAY`) included: a proof
  is no other way to spend SMS.
- **The refusal** is `METHOD_PROOF_REQUIRED` (403). An older app shows its text: update the app, or
  write to support. It does not say to sign out: who cannot sign in again would lose the account.
- **Telegram is no code here.** The bot's codes belong to a sign-in or to a link; a third kind would
  need its own attempt, webhook step and texts. An account with only Telegram signs out and in again
  through Telegram, which is a proof; the app says so, while signing in through Telegram works for
  that client (the owner's switches, the iPhone's own among them, and a bot that works). Otherwise it
  names support instead. The same goes for an account whose confirmed
  channels are switched off.
- Linking a first way in proves nothing for the next one: the second needs the proof.

**A person who has lost every confirmed way to sign in can no longer change them alone, even while
still signed in on a phone. They need support.** That is the price of the rule: the server cannot
tell them from somebody who holds their phone.

### Signing out of the other devices

"Boshqa qurilmalardan chiqish" on "Kirish usullari", under the methods, after a confirmation. It ends
every session family of the account but the caller's, on phones and in browsers, and nothing else: the
ways to sign in, the password and the linked Telegram account stay. 10 times an hour per user. It
needs no proof, since it only takes access away. There is no list of devices.

### The notice

| What happened | By mail | In Telegram |
|---|---|---|
| the address was replaced | the **old** address, if it had been confirmed | the linked account (`email_changed`) |
| a first address was added | nobody: there is no other address | the linked account (`email_added`) |
| a first number was added, or the number was replaced; the mail also says when Telegram went with it | the confirmed address | the account that loses the link with it ("unlinked", as before) |
| Telegram was linked: in the profile, or at a sign-in to an account there was before | the confirmed address | the new one ("linked", as before) |
| Telegram was unlinked: in the profile, or by a new password | the confirmed address | the one unlinked, as before |

- The mail says what changed, the new number or address masked, and what to do if it was somebody
  else; in the account's language. The Telegram message names no address.
- The change keeps a row (`AccountMail`) and queues its job in its own transaction; the job
  (`account_mail`) sends it and removes the row. A mail server that does not answer delays the mail,
  never the change. The job carries the row's id, no address.
- Nothing is sent by SMS (cost), and no mail without a confirmed address or a mail server. An account that its owner takes over (`secureForOwner`,
  `secureByNumber`) is not told: whoever had it before is not its owner.
  Nor is a Telegram account that stays linked by the number told when an address nobody had confirmed is
  replaced: that is the new address's first confirmation, which asks for the consent step again, and
  the bot writes to nobody held there (`TG-telegram-bot.md`).

### The password reset

A reset by link or by code on an account whose address nobody had confirmed is that address's first
confirmation, as a sign-in with an e-mailed code is: the number and the Telegram account linked by
whoever registered it go, every session ends, and the consent step is asked for again
(`secureForOwner`). On a confirmed account a reset is as before. An account an admin blocked gets the
new password and keeps its number and its Telegram account, whatever the address: taken off it, they
could make a new one. The answer is the same, and the block is told at the sign-in.
What a reset would have taken off is not made up for when the block ends: the owner of an unblocked
account resets the password once more, or unlinks a Telegram account that is not theirs in the
profile. Support says so when it lifts a block.

## The API

| Operation | What |
|---|---|
| `POST /api/v1/profile/sign-out-others` | ends the other session families |
| `GET /api/v1/profile/method-proof` | whether a proof is needed now, and where a code can be sent |
| `POST /api/v1/profile/method-proof/code` | sends a code by `phone` or `email` |
| `POST /api/v1/profile/method-proof/verify` | proves with the code |

`METHOD_PROOF_REQUIRED` is new at `phone/code`, `phone/verify`, `email/code`, `email/verify`,
`password`, `DELETE telegram`, `telegram/link` and `telegram/link/verify`.

Migration 00031: `SessionFamily."provenAt"`, `MethodProof`, `AccountMail`, and the notice kinds
`email_added` and `email_changed`. Sessions made before it have proven nothing. An older server ignores all of it.

## The app

- "O‘zgartirish", "Ulash" and "Tasdiqlash" on "Kirish usullari", and linking and unlinking on the
  Telegram page, are sent as before. Refused with `METHOD_PROOF_REQUIRED`, at any step, the change
  waits and the page "Bu siz ekaningizni tasdiqlang" (`/profile/proof`) opens: the confirmed number
  and address, whole, each with the button that sends the code there (nothing is sent before one is
  pressed), then the code. After it the change goes on by itself. Left without a proof, the page of
  the change says why it did not happen. An older server never refuses, so it never opens.
- The page says what to do for somebody who has neither any more: sign out and in again through
  Telegram when one is linked, otherwise write to support, whose contacts are under it. The same with
  nowhere to send a code.
- "Boshqa qurilmalardan chiqish" is a card under the methods: what it is for, the button, and after
  it what happened or why not.

## Out of scope

- A list of devices, and signing one of them out.
- A code from the bot as a proof.
- Recovering an account that lost every confirmed way: support's work, by hand.
- Deleting the account: it changes no way to sign in, and is as before.
- A proof for anything else (the consents, Premium, the profile's data).

## Accepted

- A session that proved itself keeps that for its 10 minutes when another session changes a method in
  the meantime. Taking it away would take the other families' locks for every change; signing out of
  the other devices ends it at once.
- Whoever holds a session can sign the owner's other devices out. The owner signs in again with a
  code, and that person still cannot change how.

## Test seams

- The HTTP API on PostgreSQL (`internal/httpapi/account_protection_integration_test.go`): every changing
  request refused without a proof, with an old one and with another session's; each kind of sign-in;
  the codes, their limits and two at once; a proof that runs out between the code and the change;
  signing out of the others from a phone and a browser; every mail; both resets.
- The migration up and down while the server's transactions run (`migrations`), and the cleanup.
- The app's screens over the fake backend (`test/features/profile`), with their pictures.
