# PX: Payment keys in the admin panel, PayX, and code sign-in on /premium

Status: asked for by the owner on 2026-12-30 ("payx.uz ni ham qo'shish kk"; "PayX va oynani
qil"); built on `claude/payx` from `dba52901`; not in `main`, not deployed. **Payments stay
off**: real keys, a real payment and turning sales on are each the owner's own decision.
Builds on: `B11.md` and ADR 0018 (the website's checkout), ADR 0023 (the audience), ADR 0026
(a secret typed in the panel, sealed), `SP-sms-panel.md`, `AU-one-sign-in.md`.

## Problem

- The panel listed the payment ways as "Kalitlar yo‘q" with no place to enter a key: they were
  settings of the server's file, which the stack does not even pass to the containers.
- The owner wants PayX (payx.uz) besides Click and Payme.
- `/premium` signed in with a password only, and accounts made with a code have none, so their
  owners could not buy on the website.

## Solution

1. **"To‘lov usullari" on Obuna va to‘lovlar.** A Super Admin connects Click, Payme and PayX with
   the keys of their cabinets, replaces the keys and disconnects a way, each time with a new
   authenticator code. The window shows the addresses the cabinet asks for. An Admin sees the
   state. Google Play and the App Store stay the server's settings: only their state is shown.
2. **PayX** as a third way of the website: an invoice, its page, a signed webhook, and a check of
   the open invoices every minute.
3. **`/premium` signs in as the app does**: the number and an SMS code or the address and an
   e-mailed code, whichever the server has on, and still the password.

## Rules

**The keys**

- What is connected in the panel stands in front of the server's own settings, which come back
  when it is disconnected. Keys that cannot be opened, or that take payments this server does not,
  make the way unavailable: the server's own do not stand in for them.
- They are sealed (AES-256-GCM, a key of this use derived from the session encryption keys, bound
  to the way), sealed again at a rotation, and in no answer, log line, error or audit entry. A
  database CHECK refuses what is not sealed. They are read for every payment, so a change holds at
  once on every instance.
- Changes: a Super Admin, a fresh code used once, 30 an hour per admin, the audit entries
  `payments.way_connected` and `payments.way_disconnected`.
- Connecting a way never turns payments on. The payment pages' addresses, and PayX's API, cannot
  be set in the panel.

**Which money a server takes** (owner decision, 2026-12-25)

- Staging takes test payments only: Click cannot be connected there (it has none), Payme's buyers
  are sent to the test checkout, and PayX's key must be a sandbox one. Production takes real ones
  only. PayX says which its key is, on connecting and again with every invoice and payment; Payme's
  keys do not say, so the right one is the owner's care (`docs/deploy/production.md`).

**PayX**

- The authenticator's code is checked before PayX is called.
- Connecting makes one invoice of 10 000 so‘m that nobody pays ("Lookly: kalit tekshiruvi"): PayX
  has no other way to try a key.
- An order gives Premium only once PayX, asked by the server over its own connection, says the
  invoice is paid, with the order's own sum and reference and the kind of payment this server takes.
  The webhook only makes the server ask: a stolen webhook key alone gives nothing.
- An answer that does not say whether the payment is a test is taken for neither.
- PayX's invoices cannot be ended by us. One paid after its order ran out (24 hours), after payments
  were turned off or after the price rose still gives the Premium it was made for: the money was
  taken. Click and Payme ask first, and are refused.
- The webhook's signature (HMAC-SHA256 of the time and the body) is compared in constant time, and
  a call older or newer than 5 minutes is refused, before anything is read. The same payment counts once.
- The buyer's return page asks PayX too, at most every 10 seconds an order; the worker's
  `payx_check` asks about invoices up to three days old, the newest first and less often as they
  age; it has a queue of its own, so a slow PayX holds up no mail. PayX is told no
  address to send the buyer back to, so the browser's "back" from its page opens the order's state.
- An invoice nobody paid is deleted with its order after 30 days. Money for one the server does not
  have is written to the log with its number: PayX is not asked to call again.

**`/premium`**

- The code goes through the app's own endpoints with their limits. The answer does not say whether
  a number has an account. An account without a birth date or the consent (a new one, or one the
  server secured for its address's owner) is told to finish in the app and cannot pay; one of someone under 18 is told so. Every page that knows the
  buyer lets them sign out.

## Known limits

- **PayX announces no refund**, and has no call to make one: when it returns a buyer's money the
  Premium is ended by hand on the user's card ("Premiumni tugatish").
- PayX keeps 10 % of each payment, also of one it refunds, and says of itself that it is not a
  payment system. Whether Lookly may sell through it is a question for the lawyer.
- Payme's two keys look alike: with its TEST_KEY a production server gives Premium for test
  payments. The window warns; the server cannot tell.
- Replacing a way's keys with another project's, or disconnecting it, leaves payments in progress
  unconfirmed. The window says so.
- PayX keeps a lowest and highest payment for a project, which its description does not name. A plan
  priced outside it cannot be bought with PayX; the log says so, and connecting says when 10 000
  so‘m is outside it.
- PayX's real server has not been called: the tests use a stand-in made from its published
  description (payx.uz/docs, 1.2.0).

## Contract and data

`PUT /api/admin/v1/payments/keys/{click,payme,payx}`, `POST /api/admin/v1/payments/keys/disconnect`,
`POST /api/v1/payments/payx`, `payx` among the providers and sources, `keys` in `AdminPayments`
(`docs/api/openapi.json`). Migration 00033: the table `PaymentKeys`, a row a way; going back is
refused while an order of PayX exists. The app needs no change: it never sees website payments.

## Out of scope

Payments inside the app (the stores' own); renewing by itself; refunds from the panel.

## Trying it, in order, each step the owner's own

1. In PayX's cabinet make a project; its endpoint URL is `https://<domain>/api/v1/payments/payx`.
2. Obuna va to‘lovlar → To‘lov usullari → PayX → "Ulash", with the project's **test** key on a
   staging server.
3. Save the prices, list your own account under "Sinov hisoblari" and turn payments on for the test
   accounts only.
4. Open `/premium?signin`, sign in, choose PayX and pay in its test mode; Premium starts.
5. Turn payments off again. Real sales wait for `docs/deploy/production.md`, "Before sales open".
