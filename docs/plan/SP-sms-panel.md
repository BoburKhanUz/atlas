# SP: The SMS service, connected and switched in the admin panel

Status: asked for by the owner on 2026-12-30 ("Admin panelda sozlanadigan qil yoqish
ochirishni"); built from `6cd6ec4c`; in `main` since 2026-12-30
(pull request 24), deployed the same day, the test SMS and a phone sign-in confirmed by the owner.
Builds on: `B9.md` (codes by SMS, the onlinegroup gateway), `TG-telegram-bot.md` and ADR 0026
(a service connected in the panel, its secret sealed), `W3.md` (Tizim sozlamalari).

## Problem

Signing in by SMS needed a provider and its key in the server's settings file and a restart;
only the switch was in the admin panel. The owner manages Lookly from the panel.

## Solution

Tizim sozlamalari has a tab "SMS xizmati":

1. **Connect.** A Super Admin enters the key of the gateway's cabinet (sms.onlinegroup.uz,
   scope `sms:send`) and the most SMS a day (50 is offered), and confirms with the
   authenticator's code. The key is stored sealed and never shown again, only replaced.
2. **Test SMS.** One real message with a fixed text to a number the admin types. The gateway
   documents no way to check a key without sending, so connecting does not check it: the test
   does, and a refused key is said as such.
3. **Daily limit**, changed without entering the key again.
4. **On and off**: the "SMS orqali kirish" switch, the same one as on Tezkor boshqaruv, with the
   same questions before it is turned. Connecting never turns it on.
5. **Disconnect** removes the key.

An Admin sees the state and changes nothing.

## Rules

- **Which one sends.** The gateway of the panel, if one is connected; else the provider of the
  server's settings (`LOOKLY_SMS_PROVIDER`), as before; else nothing, and the phone routes answer
  `FEATURE_DISABLED`. The panel's daily limit replaces `LOOKLY_SMS_PER_DAY` while it is in use;
  the day's count is one for both, so changing the source does not start a new day.
- **Fail closed.** A stored key that cannot be opened (the session keys were changed without
  keeping the old one) sends nothing, and the panel asks for the key again; the server's setting
  does not stand in for it. While the database cannot be read, what was read last stays in force.
- **The key** is sealed with AES-256-GCM under a key derived from the session encryption keys for
  this use only, bound to its place, and sealed again when those are rotated. It is in no answer,
  log line or audit entry. A database CHECK refuses a key that is not sealed.
- **Changes** need a Super Admin's session and a fresh authenticator code (used once), and are
  limited to 30 an hour per admin; each is in the audit log (`sms.connected`,
  `sms.limit_changed`, `sms.disconnected`).
- **Test messages** have a fixed text: 5 an hour and 10 a day per admin, within the 30 above, and
  each counts against the number's limits and the whole server's day as a code does. One that was
  certainly not sent is given back. The others are in the audit log with the number masked
  (`sms.test_message_sent`), also when the gateway left the outcome open.
- A change is used at once by the instance that made it, by others within 15 seconds. The log's
  warnings about the day's limit (`sms.day_ceiling`) are said again for a limit that was raised.
- The gateway's address stays a server setting (`LOOKLY_SMS_ONLINEGROUP_BASE_URL`, https only):
  a panel that could change it could send the key and the codes anywhere.

## Contract and data

`GET` and `PUT /api/admin/v1/sms`, `POST /api/admin/v1/sms/disconnect`,
`POST /api/admin/v1/sms/test-message` (`docs/api/openapi.json`). Migration 00032: the table
`SmsGateway`, at most one row. The app needs no change: it already follows `features.smsSignIn`.

## Out of scope

Eskiz in the panel (it stays a server setting); delivery reports; the gateway's balance; more than
one gateway.

## Turning it on

1. In the gateway's cabinet make a **new** key with the scope `sms:send`.
2. Tizim sozlamalari → SMS xizmati → "Kalitni ulash".
3. Send a test SMS to your own number and see that it arrives.
4. Turn "SMS orqali kirish" on, and sign in with a phone.

Every SMS is paid: steps 3 and 4 are the owner's own.
