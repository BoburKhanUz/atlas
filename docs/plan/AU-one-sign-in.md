# AU: One sign-in for everybody — a phone number or an e-mail address, and a code

Status: **approved by the owner** (2026-12-29). The server part is built on the branch
`claude/one-sign-in` (started at `41ab5b46`); not merged, not deployed. The app's screens are
the next part, in the same stage.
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
wait for its owner. So when a right code signs in to an account whose address was never confirmed,
one transaction ends every session of the account, removes the password and the phone number,
deletes the reset links and codes and the unused link codes, marks the address confirmed, and only
then makes the new session. The rest of the account (name, wardrobe, consents) stays: it may be the
address owner's own, made before addresses were checked. Such an owner is signed out on their other
devices, and links their number again in the profile.

A blocked account is not changed by this: its owner is told it is blocked.

### Linking an address (signed in)

- **`POST /api/v1/profile/email/code`** `{email}` → as above. The account's own confirmed address
  is `VALIDATION_ERROR` on `email`; its own address while unconfirmed may be asked for, and the
  code confirms it.
- **`POST /api/v1/profile/email/verify`** `{email, code}` → 200 `{email}`. It links the address or
  replaces the one there, and marks it confirmed. Sessions, the number and the password stay, as
  when a number is linked. When an address is replaced, reset links and codes mailed to the earlier
  one stop working.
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
| Link, uz | Lookly: emailni bog‘lash kodi | Bu emailni Lookly hisobiga bog‘lash uchun kod: 012345 · Kod 10 daqiqa amal qiladi. Uni hech kimga bermang. Agar siz so‘ramagan bo‘lsangiz, bu xatni e’tiborsiz qoldiring: email bog‘lanmaydi. |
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
- By asking again and again they can hold the 60 seconds between codes, for at most 10 codes from
  one address.
- Whoever types five wrong codes ends a live code of somebody else; the owner asks for another.
  The wrong-code limit (30 an hour from one address) bounds it.
- SMS has the same shape, with 5 codes a day per number (`B9.md`): a stranger can use those up from
  one address. That limit also bounds the cost of messages and is not changed here.

### Accounts without a password

- Password sign-in answers as for a wrong password, after the same work.
- The password reset works and sets a password: the link and the code go to the account's own
  mailbox, and older apps have no other way in.
- The password change is refused (`VALIDATION_ERROR`, "Bu hisobda parol o‘rnatilmagan.").
- Deleting the account never asked for a password.
- The admin panel shows an account by its e-mail or number, and never says anything about passwords.

### Older apps

The password endpoints (`/auth/register`, `/auth/login`, the reset and the change) stay as they are.

## Database

Migration `00026_email_sign_in`: the e-mail codes get the purposes `sign_in` (one per address) and
`link` (one per account); a password needs an e-mail, but an e-mail no longer needs a password.
Rolling back deletes the sign-in and link codes, and is refused while an account with an e-mail and
no password exists.

## Out of scope

- Removing the password endpoints (when the older apps are gone).
- Recovering an account whose number or mailbox its owner lost, and telling the earlier mailbox
  that the address was replaced.
- Sign-in through Telegram (`TG-telegram-bot.md`, TG2).
- Unlinking a number or an address without replacing it.

## Checks

- Integration tests on PostgreSQL for each rule above, among them: the same answer for a known and
  an unknown address, the shared limits, two verifies at once, two sign-ups at once, a block during
  a verify, the takeover of an unconfirmed address with the other person's requests in flight, and
  migration 00026 up, down and refused.
- The code and the address are in no log and in no job's arguments.
- The reviews and the security gate of `lookly-workflow` before the merge.
