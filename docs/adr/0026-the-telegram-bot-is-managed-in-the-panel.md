# 0026. The Telegram bot is managed in the admin panel, its token sealed in the database

- Status: accepted
- Date: 2026-12-29; extended to the SMS gateway's key on 2026-12-30 (below)
- Decided by: the owner (the bot, and that it is connected and managed from the settings:
  "sozlamalardan bot usernamesi hamda token kiritaman ulansan boshqarib bolsin"; the plan
  approved with "Reja maqul"); the engineer (the rest)

## Context

Lookly gets a Telegram bot for sign-in codes and notifications
(`docs/plan/TG-telegram-bot.md`). The owner is not a programmer and is to connect the bot,
replace its token and disconnect it without touching the server. Every other secret of
Lookly lives only in the server's environment (`deploy/server.env`), where the panel cannot
write. A bot's token is worth protecting: whoever has it reads what users send the bot and
writes to them in Lookly's name.

Telegram's Bot API puts the token in the address of every request, and Go's HTTP errors
print the address.

(Number 0025 is kept for the colour profile, `CP-color-profile.md`.)

## Decision

- **The token is typed in the panel and stored in the database, sealed** with AES-256-GCM
  under a key derived from `SESSION_ENC_KEY` with a label of its own (`internal/sealing`,
  the code that already seals the administrators' authenticator secrets). A copy of the
  database alone does not give it. This is the one exception to "secrets live only in the
  server's environment".
- **No answer, log line, error or audit entry holds the token.** The type `telegram.Token`
  prints as a mask, the client takes the address out of every error, and tests search the
  answers, the log and the database for it.
- **Only a Super Admin connects, replaces and disconnects**, each time with a new code of
  the authenticator. An Admin sees the state.
- **One bot per server**: the table takes one row. The token must belong to the username
  typed, as Telegram's `getMe` tells.
- **Updates come by webhook**, to `POST /api/v1/telegram/webhook`. A random secret
  comes back in Telegram's header; its SHA-256 is compared in constant time, and the secret
  itself is stored sealed, like the token. A new token of the same bot keeps the secret:
  when Telegram's answer to `setWebhook` is lost, nobody knows whether it was done, and
  either way the bot goes on working. Disconnecting and connecting again makes a new one.
  Caddy's error log leaves the header out (`deploy/caddy`, `deploy/edge`; an entrance that
  was there before needs it put in by hand, see the plan's "Connecting the bot"). Without the right secret the update is refused before it
  is read further. Each update is handled once: its number is kept for two days (Telegram
  repeats an update for up to 24 hours).
- **Plain HTTPS from `internal/telegram`**, no new dependency. `LOOKLY_TELEGRAM_API_URL`
  points it at a stand-in and is refused outside development and tests.

## Consequences

- The owner manages the bot alone; connecting it needs no deployment.
- Losing `SESSION_ENC_KEY`, or replacing it without the staged rotation, makes the stored
  token unreadable: the bot is then connected again with its token. In a staged rotation
  the token is sealed again when it is next used.
- A bot has one webhook, so staging and production each need a bot of their own. The panel
  says when the bot's updates go elsewhere.
- Someone with the database and the server's environment has the token, as with every other
  secret. The remedy is BotFather's `/revoke` and a new token in the panel.
- The server's alerts keep their own bot, set in the environment (ADR 0021): an alert must
  arrive when the server or its database is down.
- Telegram's servers are abroad: what is sent there needs the lawyer's view before the
  sign-in or notifications are switched on. This record claims no compliance.

## Extended to the SMS gateway (2026-12-30)

The owner asked for the SMS service to be set and switched in the panel too
("Admin panelda sozlanadigan qil yoqish ochirishni"; `docs/plan/SP-sms-panel.md`). Its key
follows this record: typed by a Super Admin with a new code, sealed under a label of its own in
the one row of `SmsGateway`, and in no answer, log line or audit entry. It is the second and
last exception to "secrets live only in the server's environment"; another needs a decision of
its own (the payment ways have one: ADR 0027). The gateway's address is not settable in the panel, so a stolen session cannot have
the key or the codes sent elsewhere. A setting of the server's environment still works while no
gateway is connected.

## Alternatives considered

- **The token in `deploy/server.env`**: as the other secrets, but the owner could not change
  it from the panel, which was the request.
- **Asking Telegram for updates (long polling)**: no public address needed, but it needs a
  process that never stops and only one of them, and adds delay to a sign-in.
- **A bot library for Go**: the bot uses seven simple calls, and a library would put the
  token in errors and logs in ways we do not control.
