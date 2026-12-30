# B9 (e-mail part) and M8 (its screens): e-mail code at registration, password change, reset by code

The rest of B9 (sign-in by phone) is in `B9.md`; the phone screens are in `M8.md`. This file covers
the three B9 parts still open in `README.md`:

1. the e-mail code at registration;
2. changing the password while signed in (the present password asked);
3. the password reset by an e-mail code inside the app.

Started at `d669569` on 2026-12-22. The owner asked for it ("Hozir tuzatadiganlaringni tuzat
parallel agentlar bilan"). The scope is the owner's B9 decision of 2026-11-25, brought forward on
2026-12-03 ("Ha, hammasini hozir qil"). The mockups are `apps/mobile/design/m8-email-code.jpg`,
`m8-password-change.jpg` and `m8-password-reset-code.jpg`.

## Behaviour

### E-mail code at registration

- **New owner switch** in the admin panel's Funksiyalar: **"Emailni kod bilan tasdiqlash"**
  (`emailVerification`).
  - It is off by default, like `smsSignIn`.
  - It takes effect only while the server can send mail (`MAIL_TRANSPORT` is not `disabled`).
  - The admin page shows this as `serverMail` (read only). The effective value reaches apps as
    `GET /api/v1/app/version` `features.emailVerification`.
- **While it is on:**
  1. The app sends the registration form's address to `POST /api/v1/auth/register/code`.
     - An address that already has an account is `CONFLICT`, as registration itself answers.
     - Otherwise a background job makes a six-digit code and mails it.
  2. The app shows the code screen (`m8-email-code.jpg`). It has a resend timer and
     "Emailni o‘zgartirish", which goes back to the form with everything kept.
  3. "Tasdiqlash" sends the form again to `POST /api/v1/auth/register`, now with `emailCode`.
     - The account is created only with the right code.
     - A taken address is `CONFLICT` here too, checked before the code, so it never spends a try.
     - The account records the address as confirmed (`emailVerifiedAt`).
- **While it is off:** registration works exactly as today and `emailCode` is ignored. Older apps
  keep working. Before switching it on, the owner raises the minimum app version, because an older
  app sends no code and gets `VALIDATION_ERROR` on `emailCode`. The admin page says so next to the
  switch.

### Password change while signed in

- `POST /api/v1/profile/password` takes `{currentPassword, newPassword}`.
- The new-password rule applies: 8 or more characters, a letter and a digit, at most 72 bytes.
- **Wrong present password:** `VALIDATION_ERROR` on `currentPassword`, "Hozirgi parol noto‘g‘ri.".
  It counts against the account's sign-in failure limit (10 in 15 minutes, then `RATE_LIMITED`).
- **Limit on changes:** every attempt that reaches the password check counts, right or wrong:
  10 an hour per account, then `RATE_LIMITED` with `Retry-After`.
- **Account without a password** (made by phone sign-in): `VALIDATION_ERROR` on `currentPassword`,
  "Bu hisobda parol o‘rnatilmagan.". The app does not offer the change to these accounts: it shows
  the row only when the account has an e-mail, because every account with an e-mail had a password
  then. Since AU (`AU-one-sign-in.md`) an account can have an e-mail and no password.
- **On success:**
  - the hash is set;
  - the account's reset links and reset codes are deleted;
  - every session family **except the caller's** is revoked (session-protocol lock order);
  - the caller stays signed in, and other devices sign in again.
- Since AP (`AP-account-protection.md`) an account with a confirmed way to sign in needs a proof of one
  first (`METHOD_PROOF_REQUIRED`).
- **Screen** (`m8-password-change.jpg`):
  - fields: present, new and repeat;
  - the two rule checks under the new password;
  - "Parolni unutdingizmi?" opens the reset by code with the account's address filled in;
  - "Saqlash" saves, then a notice "Parol o‘zgartirildi" and back to the profile.
  - It is opened from a "Parolni o‘zgartirish" row in the profile.

### Password reset by an e-mail code

- **Request:** `POST /api/v1/auth/password/code` with `{email}`.
  - The answer to this request is the same whether or not the address has an account: one look-up and one queued
    job either way. Only an account's address gets a mail.
  - `PASSWORD_RESET_UNAVAILABLE` while the server cannot send mail.
- **Reset:** `POST /api/v1/auth/password/reset-code` with `{email, code, password}`.
  - It runs one session-protocol transaction: set the hash, delete the reset codes and links,
    revoke every family.
  - Every attempt counts against the reset link's limit too (20 an hour per client address,
    300 shared).
  - A wrong code is `EMAIL_CODE_INVALID` with the tries left.
  - An expired, used or ended code, none, or an address without an account is `EMAIL_CODE_EXPIRED`.
- **In the app (until AU, 2026-12-29, removed the app's password screens; `AU-one-sign-in.md`):**
  "Parolni unutdingizmi?" uses the code instead of the link.
  - **Step 1:** the existing screen with the e-mail field.
  - **Step 2:** the code screen (`m8-password-reset-code.jpg`): six boxes, the resend timer, the new
    password and its repeat, and "Parolni saqlash".
  - **Then:** back to the e-mail sign-in with the notice "Parol yangilandi. Yangi parol bilan
    kiring.".
- **Kept as is:** the e-mailed link (`requestPasswordReset`, `resetPassword`, the website's reset
  page) still works for older apps and the web.

### Codes (both purposes)

- **Code:** six digits from `crypto/rand`.
  - The plain code is never stored anywhere: not in the table, not in River job arguments, not in
    logs. Only its HMAC-SHA256 under the server's code key (the phone codes' key) is kept.
  - The job that mails the code makes it and stores its hash.
- **Life and tries:**
  - A code works for 10 minutes and for 5 tries; the fifth wrong try ends it.
  - A new code for the same address and purpose replaces the earlier one.
- **Limits per address:** one code per 60 seconds and 5 per Tashkent day, for each purpose.
- **Limits per client address:**
  - register code: 20 an hour;
  - reset code: 10 an hour;
  - wrong codes: 30 an hour across registration, the reset by code and, since AU, the sign-in
    and link codes (`AU-one-sign-in.md`);
  - without a trusted proxy, 200 shared an hour for each.
- **Mail text** (Uzbek). The plain text below, with an HTML alternative of the same paragraphs
  (the mail package always sends both). The address is never put in a log.
  - Register:
    - subject "Lookly: tasdiqlash kodi";
    - body "Salom!\n\nLookly’da ro‘yxatdan o‘tish uchun kodingiz: 123456\n\nKod 10 daqiqa amal
      qiladi. Agar siz ro‘yxatdan o‘tmagan bo‘lsangiz, bu xatni e’tiborsiz qoldiring."
  - Reset:
    - subject "Lookly: parolni tiklash kodi";
    - body "Salom!\n\nParolingizni tiklash uchun kod: 123456\n\nKod 10 daqiqa amal qiladi. Agar siz
      so‘ramagan bo‘lsangiz, bu xatni e’tiborsiz qoldiring: parolingiz o‘zgarmaydi."
- **Cleanup:** the scheduled maintenance deletes codes a day after they expire. Deleting an account
  deletes its reset codes.

## Decisions made while building

Accepted by the coordinator on 2026-12-22.

- **Reset by code shares the reset link's limit** (20 an hour per client address, 300 shared;
  every attempt counts). The new password is hashed before the code is checked, and a try on a
  missing code is given back from the wrong-code limit, so this limit is what bounds the hashing.
- **A registration with a wrong code still counts against the registration limit** (10 an hour
  per client address, 100 shared), as every registration attempt always has: it costs a password
  hash. From one client address the registration and reset limits are reached before the
  30-an-hour wrong-code limit, which still applies and matters mostly through the shared bucket.
- **The code mails have an HTML alternative** with the same paragraphs as the plain text, because
  the mail package always writes both parts. The plain text is exactly the text above.
- **A missing or non-string `email`** in a code request gets the validator's own message, as
  `/auth/password/forgot` does; a malformed address gets "Email noto‘g‘ri".
- **Password changes are limited per account:** 10 an hour, counting every attempt that reaches
  the password check, right or wrong, never given back (`password-change:account`). It bounds the
  bcrypt work of a signed-in client. A wrong present password also counts against the sign-in
  failure limit, as before; a right one is given back there. A change whose own session family
  ended between the gate and the change (a logout, a reuse, a block) is refused with 401 and
  changes nothing.
- **The admin page locks turning the switch on while the server has no mail**; it can still be
  turned off. The API itself stores either value; without mail the switch does nothing
  (`features.emailVerification` stays false for apps).
- **A code job that waited more than 10 minutes is dropped** (the code would expire before it
  arrived).
- **A failed send ends the code it made, and the job is retried** (4 attempts), each retry making
  a new code. A permanent refusal of the recipient (an SMTP 5xx reply to RCPT) cancels the job
  instead. A mail server's refusal keeps only its reply code in errors and logs, never its text,
  which can quote the address; this applies to every mail the server sends.
- **The registration code row keeps the client address** it was asked from (for abuse
  investigation); reset code rows have none, because the reset job carries only the account's id.
- **"Same answer" holds for the reset code request only.** At the reset step, `EMAIL_CODE_INVALID`
  (a code exists) versus `EMAIL_CODE_EXPIRED` (none) tells whether the address has an account.
  Accepted: registration already tells it with `CONFLICT`.
- **Anyone can spend an address's 5 reset codes for the day.** The e-mailed reset link still works
  then. Accepted.
- **A request whose queue or database fails after its limits were taken is counted nowhere**
  (the hits are given back), as the SMS code requests do.
- **A sign-in that checked the old password does not survive a password change or reset.** An
  e-mail sign-in makes its session only while the hash it verified is still the account's (read
  `FOR SHARE` in the session's transaction). A change, a reset by code or a reset by link that
  committed while the password was being compared makes the sign-in fail as a wrong password,
  counted as one, with no session made; one that commits later revokes the new session.
- **A reset by link also deletes the account's pending reset codes**, as the reset by code and the
  password change delete the reset links: a code asked for earlier cannot set the password again.

## Not in this stage

- Confirming the address of an existing account later, or changing the e-mail of an account.
- Signing in automatically after a reset.
- The dark theme and the 2.0 text scale (M4, a stage of its own).

## Test seams

- **Go:**
  - handlers over `httptest` with the real router and contract validation;
  - the service against a real PostgreSQL 16 (`-tags integration`);
  - mail through the outbox sender;
  - the code made in the job: tests read it from the outbox mail, never from storage;
  - the clock injected.
- **Flutter:** notifiers and screens with `SessionHarness` / fake backend, at 320×568 and the
  current 1.6 text cap.
- **Web:** the admin Funksiyalar page's switch, with its tests.

## Store listing drafts

These are alongside this stage, not part of B9. Under `docs/release/`:

- the Uzbek Play store listing text;
- the screenshot list;
- the data safety answers;
- the content rating answers.

They are drafts for the owner, from the facts in the repository.
