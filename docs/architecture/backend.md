# Go backend (`apps/api`)

The Go service replaced the Next.js API with the same contract (`docs/api/openapi.json`)
on the same PostgreSQL database (ADR 0001, ADR 0002). Since the cutover (B7.6) it is the
only backend: Caddy sends `/api` and `/api/*` to it (`deploy/caddy/Caddyfile`); the Next.js
API is in git history at e57764f. Comparisons with "the Next.js API" below describe the
behaviour Go was held to while both existed. Rules for working in it:
`.claude/skills/lookly-go-backend/SKILL.md`. Stage plan: `docs/plan/README.md`.

## Request path

```
client ─► Wrap (middleware) ─► routed (404 for unknown routes) ─► gate (per route, in this order)
          request id           route pattern for the log and       1. cross-site request guard → 403
          30 s time limit      the gate                            2. access token + live session → 401
          access log                                               3. consent to the legal texts → 403
          panic → 500                                              4. request body rule → 400
          64 KB body limit                                                  │
                                                                            ▼
                                                     generated router: header, path and query
                                                     parameters, strict handler (decodes)
                                                     (or the media route, served by hand)
                                                                            │
                                                                            ▼
                                         httpapi.Server method ─► domain service ─► store
                                                    │
                     apierr.Error / any error ◄─────┘
                                │
                                ▼
                  WriteError: the contract's error envelope
```

- **Generated code** (`internal/httpapi/contract`): the server interface and types come
  from the contract with oapi-codegen (ADR 0008). Only implemented operations are
  generated; `TestEveryContractOperationIsGeneratedOrListedAsNotYetImplemented` lists
  the rest. `scripts/generate.sh --check` fails CI when the generated file is stale.
- **Handlers** (`internal/httpapi/server.go`, `server_account.go`): one method per
  operation. Each calls one service method and encodes the answer. No SQL and no
  business rules.
- **Errors** (`internal/apierr`): the 31 contract codes with their status and Uzbek
  message in one table. Services return `*apierr.Error`; anything else becomes 500
  `INTERNAL`, logged with its cause and the request id, and never sent to the client.
  The generator's own decode errors match the Next.js API, which parsed then validated
  with zod:
  - a parameter or header of the wrong form, or a JSON value of the wrong type, is
    `VALIDATION_ERROR` naming the field;
  - an empty body is `VALIDATION_ERROR` (Node read it as `{}`);
  - malformed JSON is `BAD_REQUEST`, and a body over the limit is `PAYLOAD_TOO_LARGE`.

  From B2 on, request bodies are judged by the gate's body rules before the generated
  decoder reads them (see *The gate*), with the Next.js validator's own messages; the
  mapping above remains for parameters and for operations without a body rule.
- If writing a response fails after it started (the client left), nothing is added to
  it; this is logged as a warning, not as an internal error.
- **Caching headers**: only health and answers with tokens in the body (mobile mode)
  say `Cache-Control: no-store`. Nothing else sets a caching header, as the Next.js API
  set none. The reason is a browser behaviour the e2e suite found in Go mode: Chromium
  keeps a `no-store` answer pending for as long as the page has not read its body, and
  the web client does not read every body (a successful refresh, a sign-out).
- Not everything reaches the router: net/http answers some malformed requests itself
  (a bad `Content-Length`: plain 400; headers over 16 KB: 431), and ServeMux redirects
  unclean paths (`//api/health`: 307). The Next.js server had similar edges.
- **Time limit**: every request's context ends after 30 s (`RequestTimeout`), which
  cancels its database calls and its wait for a pooled connection, so a stalled database
  cannot hold requests until their clients give up. The session transaction and the
  rate limiter have their own, shorter lock and statement timeouts inside it. The
  upload has 90 s and a 10 MB body (the gate's `timeout` and `bodyLimit`); the
  server's own read and write deadlines move with it.
- **Security headers**: every answer carries `X-Content-Type-Options: nosniff`,
  `X-Frame-Options: DENY`, `Referrer-Policy: strict-origin-when-cross-origin` and
  `Content-Security-Policy: frame-ancestors 'none'`, as the Next.js server sent them
  (and the website still does, `apps/web/next.config.ts`); `deploy/check-stack.py`
  checks them through Caddy. A media path gets no policy from the middleware: an
  image sets `default-src 'none'`. `Strict-Transport-Security` is the reverse proxy's.
- **Request id**: a single client `X-Request-Id` matching `[A-Za-z0-9-]{8,64}` is kept,
  otherwise (missing, malformed or sent more than once, as the Next.js API) a random UUID
  is used. It is in the response header, the envelope and every request's log lines.
- **Logs**: JSON on stdout (`log/slog`). There is one `request` line per request with the
  method, the route pattern (not the path, which can hold media keys), status, bytes and
  duration, and the caller's user id once the gate knows it (never the email). Query
  strings, headers and bodies are never logged. A panic is logged with
  its type and stack, not its value.

## Configuration

`internal/config` reads the environment once at startup and fails closed: every invalid
or missing value is reported, naming the variable, and the process exits with code 2
before listening. Values that hold credentials are never printed.

| Variable | Default | Rule |
|---|---|---|
| `LOOKLY_ENV` | none (required) | `production`, `staging`, `development` or `test` |
| `DATABASE_URL` | none (required) | `postgres://` or `postgresql://` URL with host and database; in production `sslmode` must be set to `disable`, `require`, `verify-ca` or `verify-full` (the driver's default, `prefer`, falls back to plain text silently) |
| `LOOKLY_HTTP_ADDR` | `:8080` | `host:port` or `:port` |
| `LOOKLY_DB_MAX_CONNS` | `10` | 1–100 |
| `LOOKLY_LOG_LEVEL` | `info` | `debug`, `info`, `warn`, `error`; `debug` is refused in production |
| `LOOKLY_SHUTDOWN_GRACE` | `20s` | 1 s – 2 min |
| `JWT_SECRET` | none (required) | at least 32 characters; not one of the known shipped defaults; no white space at its ends (it is used exactly as given, as the Next.js server used it) |
| `MEDIA_SIGNING_SECRET` | none (required) | signs the image links; the rules of `JWT_SECRET`, and not equal to it |
| `MEDIA_URL_TTL_SECONDS` | `3600` | lifetime of an image link: whole number, 60 – 86 400 |
| `SESSION_ENC_KEY` | none (required) | standard base64 of exactly 32 bytes (`openssl rand -base64 32`); neither the text nor the bytes of `JWT_SECRET` or `MEDIA_SIGNING_SECRET`; also seals the admins' authenticator secrets (rotation: `sessions.md`, "Keys") |
| `SESSION_ENC_DECRYPT_KEYS` | none | up to 2 older keys, comma-separated, same rules; they decrypt only (staged key rotation) |
| `ACCESS_TOKEN_TTL_SECONDS` | `900` | whole number, 10 – 86 400 |
| `REFRESH_TOKEN_TTL_DAYS` | `30` | whole number, 1 – 365 |
| `COOKIE_SECURE` | on in production and staging, off in development and test | `0` or `1`; `0` is refused in production |
| `TRUST_PROXY` | `0` | `0` or `1`; `1` only behind the reverse proxy that sets the forwarding headers |
| `PUBLIC_BASE_URL` | none | the site's public origin (scheme and host, no path, no default port); `https` in production and staging; required there when mail is sent (the links in e-mails); image links are absolute with it, relative without |
| `MAIL_TRANSPORT` | `disabled` in production and staging, `outbox` in development and test | `smtp`, `outbox` or `disabled`; `outbox` is refused in production and staging |
| `MAIL_FROM` | none (required for `smtp`); `Lookly <no-reply@localhost>` for `outbox` | an address or `Name <address>`, one line, at most 200 characters |
| `SMTP_HOST` | none (required for `smtp`) | host name without white space |
| `SMTP_PORT` | `587` | 1–65535 |
| `SMTP_SECURE` | on for port 465, off otherwise | `1`/`true` (TLS from the first byte) or `0`/`false` (STARTTLS, required unless the host is `localhost`, `127.0.0.1` or `::1`) |
| `SMTP_USER`, `SMTP_PASSWORD` | none | both or neither; the password is used as given and never printed |
| `MAIL_OUTBOX_DIR` | `./storage/mail-outbox` | for `outbox`: where messages are written as files |
| `LOOKLY_SMS_PROVIDER` | none | who sends the SMS sign-in codes (B9, `docs/plan/B9.md`) while no gateway is connected in the admin panel (`docs/plan/SP-sms-panel.md`): `fake` (each code is a JSON file in `LOOKLY_SMS_OUTBOX_DIR`, nothing is sent; refused in production), `eskiz` (Eskiz.uz) or `onlinegroup` (the owner's gateway, sms.onlinegroup.uz); unset, there is no provider and sign-in by phone answers `FEATURE_DISABLED` whatever the admin switch says. Any other value stops the server |
| `LOOKLY_SMS_OUTBOX_DIR` | `./storage/sms-outbox` | for `fake`: where the codes are written (made absolute at start; the directory is created `0700`, each file `0600`) |
| `LOOKLY_SMS_ESKIZ_EMAIL`, `LOOKLY_SMS_ESKIZ_PASSWORD` | none (required for `eskiz`) | the Eskiz cabinet's login; the password is used as given and never printed or logged |
| `LOOKLY_SMS_ESKIZ_FROM` | none (required for `eskiz`) | the sender name approved in the Eskiz cabinet: a letter or digit, then up to 10 letters, digits, spaces, `.`, `_` or `-` |
| `LOOKLY_SMS_ONLINEGROUP_API_KEY` | none (required for `onlinegroup`) | the secret key (`sk_...`, scope `sms:send`) of the app made in the gateway's cabinet, sent as `X-API-Key`; used as given, visible ASCII only (no white space), never printed or logged |
| `LOOKLY_SMS_PER_DAY` | `1000` | the most codes the whole server sends by SMS in a Tashkent day (1 to 1000000) unless a gateway connected in the admin panel sets its own limit, over every number, address and purpose; past it codes by SMS answer `RATE_LIMITED` for everybody until midnight (e-mail and Telegram go on), and the log says `sms.day_ceiling` once at 80 percent and once when it is reached (`docs/deploy/staging.md`) |
| `LOOKLY_SMS_ONLINEGROUP_BASE_URL` | `https://sms.onlinegroup.uz` | for `onlinegroup` and the gateway connected in the admin panel: the gateway's origin; https only (plain http only for a test server on this machine, never in production or staging) |
| `LOOKLY_CLICK_SERVICE_ID`, `LOOKLY_CLICK_MERCHANT_ID`, `LOOKLY_CLICK_SECRET_KEY` | none | Click, the website's payment way (B11, `docs/plan/B11.md`): the service id and merchant id (digits) and the secret key of the Click cabinet, all three or none (a part stops the server). The key signs and checks `sign_string`; used as given, never printed or logged. Unset, and not connected in the admin panel (PX), Click is not offered and its callbacks are refused. Staging refuses all of them: Click has no test checkout, and staging takes no real money (owner decision, 2026-12-25) |
| `LOOKLY_CLICK_CHECKOUT_URL` | `https://my.click.uz/services/pay` | Click's payment page the buyer is sent to: an origin (the path `/services/pay` is added); https only (plain http only for a test server on this machine). Production refuses any other value than `https://my.click.uz/services/pay` (P0-E, `docs/deploy/production.md`) |
| `LOOKLY_PAYME_MERCHANT_ID`, `LOOKLY_PAYME_KEY` | none | Payme (B11): the merchant id (24 hexadecimal characters) and the cabinet's key, both or none. The key checks the Merchant API's Basic authorization; never printed or logged. Unset, and not connected in the admin panel (PX), Payme is not offered and its calls are refused |
| `LOOKLY_PAYME_CHECKOUT_URL` | `https://checkout.paycom.uz` | Payme's checkout origin; https only. Staging needs Payme's test checkout (`https://checkout.test.paycom.uz` or `https://test.paycom.uz`) and refuses any other, and Payme keys without one (owner decision, 2026-12-25: staging takes no real money); unset there, keys connected in the admin panel use `https://checkout.test.paycom.uz`. Production refuses any other origin than `https://checkout.paycom.uz` (a test checkout takes no real money; P0-E, `docs/deploy/production.md`) |
| `LOOKLY_PAYX_API_URL` | `https://backend.payx.uz` | PayX's API (PX), whose keys come only from the admin panel; a stand-in for development and tests, refused in staging and production |
| `LOOKLY_GOOGLE_PLAY_PACKAGE` | `uz.lookly.app` | the app's id on Google Play, which purchases must name |
| `LOOKLY_GOOGLE_PLAY_SERVICE_ACCOUNT_FILE`, `LOOKLY_GOOGLE_RTDN_AUDIENCE`, `LOOKLY_GOOGLE_RTDN_SERVICE_ACCOUNT` | none | Google Play (B11), all three or none: the path of the service account's JSON key file that may call the Play Developer API (read at start; its contents never printed), the audience the Pub/Sub push subscription puts in its OIDC token (the push address), and the e-mail of the service account the push signs as. Unset, Google Play purchases answer `PAYMENT_UNAVAILABLE` and the notifications are refused. What Google says of the purchase decides, never the app: a licence tester's test purchase is taken only from a test account (ADR 0023), on every server; a real purchase is refused on staging |
| `LOOKLY_APPLE_BUNDLE_ID` | `uz.lookly.app` | the app's bundle id, which signed transactions must name |
| `LOOKLY_APPLE_ROOT_CA_SHA256` | none | the SHA-256 fingerprint of the Apple root file as Apple publishes it (64 hexadecimal digits, colons and spaces allowed). Required in production when the App Store is configured; whenever set, a file with another fingerprint stops the server at start |
| `LOOKLY_APPLE_ROOT_CA_FILE`, `LOOKLY_APPLE_ENVIRONMENT`, `LOOKLY_APPLE_APP_ID` | none | the App Store (B11): the path of Apple Root CA - G3 (DER or PEM, downloaded from apple.com/certificateauthority; the server logs its SHA-256 to compare with Apple's), `Production` (refused on staging; it also takes a Sandbox transaction, from a test account alone: ADR 0023) or `Sandbox` (refused in production), and the app's Apple id (digits; required for `Production`). Unset, App Store purchases answer `PAYMENT_UNAVAILABLE` and the notifications are refused |
| `AI_*`, `GEMINI_API_KEY`, `OPENAI_API_KEY` | as the Next.js server had them | the AI providers, models, timeouts, prices, the rollout switches, percentage and allowlist: the variables the Next.js server read, by its rules (`internal/config/ai.go`; the variables are listed in `docs/ai/provider-architecture.md` and `docs/ai/rollout.md`; golden vectors `testdata/golden/ai-config.json`). Where the Next.js server checked `NODE_ENV=production`, Go checks `LOOKLY_ENV` `production` or `staging`: no provider may be left unset, a mock needs `AI_ALLOW_MOCK_IN_PRODUCTION=1`, and (an owner decision of 2026-11-27, past the Next.js rules; the vectors it changes are restated in `internal/config/ai_owner_test.go`) Gemini is refused in every role and in `AI_APPROVED_PROVIDERS`, whose default there is `openai`. Keys are never printed or logged. Every role is served by the provider it names (the garment analysis since B6.4, the outfit ranking since B6.5, the stylist since B6.6) |
| `LOOKLY_COLOR_PROFILE_ENABLED` | `0` | `1` lets the admin switch the colour profile on (`docs/ai/color-profile.md`). Any other value than `0` or `1`, and `1` in `production` or `staging`, stops the server |
| `LOOKLY_GEOIP_DB` | none | absolute path of a GeoIP country (or city) database in MaxMind's MMDB format, read by `GET /api/v1/app/language` (B10, ADR 0017). Unset: the endpoint answers `null` for both values. Set but not readable, or a database of another type: `lookly serve` does not start |
| `WEATHER_PROVIDER` | `open-meteo` | who is asked for the weather: `open-meteo` (the Open-Meteo forecast service) or `mock` (the same demo weather everywhere, labelled as such). `mock` is refused in production and staging; any other value stops the server |
| `STORAGE_DRIVER` | `local` | `local` or `r2`; never guessed: an `R2_*` setting without it stops the server |
| `STORAGE_LOCAL_DIR` | none (required for `local`) | absolute path of the directory the images are in; `lookly serve` and `lookly worker` also require that it exists |
| `R2_ENDPOINT` | none (required for `r2`) | the account's S3 endpoint, an origin: `https://<account id>.r2.cloudflarestorage.com`; plain http only for a test server on the same machine, never in production or staging |
| `R2_BUCKET` | none (required for `r2`) | 3–63 lower-case letters, digits and hyphens |
| `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` | none (required for `r2`) | an R2 API token's S3 credentials; the secret is used as given (no white space around it) and never printed |
| `R2_REGION` | `auto` | the region requests are signed for |
| `STORAGE_SWEEP_MAX_REMOVALS` | none | how many orphaned image files one storage sweep removes at most: whole number, 1 – 1 000 000. Unset, a run removes at most as many orphans as it found old files with an image row, never more than 1000, and always up to 50. A sweep that finds more removes nothing and fails; set it for a run only after checking that the worker's database is the right one |

The session variables are the ones the Next.js server read (until B7.6) and follow
its rules, with two differences: Go refuses a value out of range or malformed, where the
Next.js server silently used the default or the nearest limit; and Go refuses `COOKIE_SECURE=0` in
production. `serve` and `worker` validate the whole configuration (`migrate` and
`migrate river` only the database's settings), so
both need the secrets, `STORAGE_LOCAL_DIR` and valid mail settings; `health` reads only
`LOOKLY_HTTP_ADDR`. In production
without `TRUST_PROXY=1` the server logs a warning at start: client addresses are then
unknown, so sign-in is limited per account only and registration shares one limit.

The mail variables are the ones the Next.js server read (`apps/web/src/server/mail-config.ts`,
removed in B7.6; git history at e57764f), with these differences: the outbox is refused in production and staging without exception
(`MAIL_ALLOW_OUTBOX_IN_PRODUCTION` is not read), `MAIL_FROM` must also parse as an RFC
5322 address, `PUBLIC_BASE_URL` must be `https` in production and staging and is
required for SMTP in staging too, and `STORAGE_LOCAL_DIR` has no default (a wrong guess
would purge nothing without anyone noticing).

The media variables are the ones the Next.js server read (`apps/web/src/lib/config.ts`,
removed in B7.6; git history at e57764f), with these differences: Go refuses a lifetime
out of range or malformed (Next.js used the default for a malformed one and had no limits), a secret with white space at its ends, and the
same secret for `JWT_SECRET` and `MEDIA_SIGNING_SECRET` (whoever learns one would hold
both).

The AI settings (above) are part of the same check.

The PostgreSQL driver (pgx) also reads `PG*` variables (`PGPASSWORD`, `PGSSLMODE`, …),
`~/.pgpass` and the service file for anything the URL leaves out. The URL is required to
name the host and database, and in production `sslmode`. The container sets no `PG*`
variables; keep it that way.

## The gate

Every route passes `httpapi.Gate` before its handler (`internal/httpapi/gate.go`). Its
table names the routes that are public, the one where a session is optional (sign-out)
and the ones served although the user's consent is out of date. **A route that is not in
the table is closed**: it needs a session and a current consent. A test compares the
table with the contract's `security` fields for every route served.

1. **Cross-site request guard.** A state-changing request without an `Authorization`
   header whose `Origin` names another host is refused with `FORBIDDEN`, before anything
   else happens. Browsers send `Origin` on every cross-site write, form posts included,
   and another site's page cannot add an `Authorization` header. The guard does not look
   at the cookies: they are `SameSite=Lax`, so a browser never sends them on a cross-site
   write, and what such a write could still do is set them (a posted sign-in form that
   leaves the browser signed in to the attacker's account) or clear them. The Next.js API
   guarded only requests that carried a cookie, so it did not stop that; Go does.
   `Origin: null` is another host; no `Origin` passes (the mobile app sends none). Where
   cookies are Secure, an `Origin` that is not https is another site too. Behind
   the trusted proxy (`TRUST_PROXY=1`) the first `X-Forwarded-Host` is the host.
2. **Who is calling.** An `Authorization` header, when present, is the only credential
   considered, even when it is empty or invalid: there is no fallback to the cookie.
   Otherwise the `atlas_at` cookie. The token must be ours, unexpired, and name a session
   that **still stands**, looked up on every request: its family is not revoked, and the
   session is live or was only rotated. So a sign-out, a detected reuse, a password
   reset or an account deletion takes effect at once (the Next.js API kept accepting the
   token until it expired, up to 15 minutes). A rotated session's token stays good until
   it expires, so requests in flight during a refresh are not refused.
3. **Consent and age** (ADR 0024). Unless the route is exempt, an account none of whose
   acceptances is at least the minimum version, or that has no birth date or one of
   someone under 18, answers `CONSENT_REQUIRED` (`legal.Service.Standing`; the versions
   and their ordering equal the TypeScript ones, by test). A route that sends something
   to the AI service (`routeRule.ai`: an item, its retry, a purchase check, its retry,
   a stylist message, its retry) then needs both AI consents in force, else
   `AI_CONSENT_REQUIRED`, before the body is read. Both answers come from one read. The
   AI client asks again before every request (Consents for each purpose, below).
4. **Request body.** For routes with a body rule (`internal/httpapi/bodies.go`) the raw
   body is judged as the Next.js API's schema judged it, and the generated decoder then
   reads its canonical form: only the known members, normalised. The same members are
   reported, in the same order, with the same Uzbek messages; 271 recorded answers of
   the Next.js validator pin this. Refresh and sign-out read a body in mobile mode only;
   in web mode the cookies carry everything and a body is not read at all.

**The admin API (B8).** The routes under `/api/admin/v1` carry their own rules in the
same table: the sign-in's first step and the invite are public, the code step needs a
sign-in still waiting for its code (`adminSignIn`), every other route an admin session
(`adminSession`) or a Super Admin's (`superAdminSession`, else 403 `FORBIDDEN`). The
credential is only the `lookly_admin` cookie (HttpOnly, `Path=/api/admin`,
SameSite=Strict, Secure where cookies are): an opaque token whose SHA-256 names an
`AdminSession`, looked up with its admin on every request (5 minutes for the code,
30 minutes without activity, 12 hours at most); a user's bearer token or cookies never
count. The role is read there too, so a demotion counts from the next request; the changes
to admins and a user's deletion also check the acting admin's locked row again in
their own transaction (a settings save trusts the role the gate read). Every answer under `/api/admin/` is `Cache-Control: no-store`, and no
admin route is refused to an old app version. A test holds the table to the
contract's `x-admin-role` on every admin operation. A user's valid token whose session
the block ended answers `ACCOUNT_BLOCKED`, not `UNAUTHORIZED`.

The handler then finds the caller (`identityFrom`) and the request (`requestFrom`) in
its context. Cookies are parsed as Next parses them (of several with one name the last
counts, quotes are kept, values are percent-decoded), not as `net/http` does.

## Accounts

`internal/accounts` is registration, sign-in and "who am I", on the session protocol
and the rate limiter.

- **Registration** checks the limit, then creates the user, the profile, the preferences
  and the consent record in one transaction, then starts a session. The request carries
  the consent box `ageConfirmed: true` (the terms, the privacy policy and being 18 or
  older) or, from the apps released between 2026-12-03 and 2026-12-28,
  `guardianConsent: true`; the consent row records each as sent
  (`guardianConsent` column, migration 00003). `birthDate` is required (YYYY-MM-DD, a
  real date from 1900-01-01 to today in Tashkent, of someone at least 18 that day in
  Tashkent: `legal.OldEnough`, the age going up on the month and day of birth; owner
  decision 2026-12-28) and stored on the user's row; without one, or with a younger one,
  the registration is refused on `birthDate`. The optional `aiProcessingConsent` and
  `crossBorderConsent` are recorded in the same transaction when true. Two registrations of
  one email at once give one `201` and `CONFLICT` for the rest, never a partial account
  (tested with four at once). Ids and times are written by Go: ids in the shape of
  Prisma's cuid (`platform.NewID`), times from the database clock in UTC.
- **Sign-in** counts the attempt, looks the user up, and compares the password. Every
  failed attempt costs one comparison at the current cost and one at the cost of the old
  server's hashes: the account's own hash is one of the two and a decoy the other, and
  for an unknown email both are decoys. So the answer and the time it takes say neither
  whether the email is registered nor how old its hash is. A success gives the attempt back to the
  limiter and, if the stored hash is weaker than the current cost, replaces it (only if
  it is still the hash that was verified). A password over 72 bytes from the old server
  keeps signing in and keeps its hash. The session is made only while the verified hash
  is still the account's: `session.Start` reads it `FOR SHARE` before making the family,
  so a password change or reset that committed during the comparison makes this the old
  password (answered and counted as a wrong one, no family made), and one still to come
  waits for the family and then revokes it.
- **Limits**: sign-in 10 failures per account and 50 per address in 15 minutes;
  registration 10 attempts per address per hour, or one shared bucket of 100 per hour
  when the address is not known (no trusted proxy). An IPv6 address is counted by its
  /64 network. `RATE_LIMITED` carries `Retry-After`.
- **Answers** (`internal/httpapi/server.go`): web mode sets the two HttpOnly cookies
  (`Path=/`, `SameSite=Lax`, `Secure` by configuration, `Max-Age` counted from the
  database time of issue and rounded up) and sends `{user}`; mobile mode sends the
  tokens and their expiries in the body and no cookies. Times are written as JavaScript
  writes them (milliseconds, `Z`). A web refresh that ends the session for good clears
  the cookies; `SESSION_RACE` and `SESSION_BUSY` (with `Retry-After: 1`) keep them.

## Account operations (B3)

Behaviour and decisions: `docs/plan/B3.md`. Request bodies are judged as the Next.js
schemas judged them (`testdata/golden/account-validation.json`), except where the owner
changed a rule since (the new-password rule, B9, brought forward on 2026-12-03; the
consent box and the birth date, A1); `internal/httpapi/bodies_owner_test.go` restates, by name, each
recorded answer those rules change, and adds vectors for the new rules.

- **Legal texts** (`GET /legal`, public): an embedded JSON copy of the texts the web app
  owns (`apps/web/src/lib/legal`; the copy is `internal/legal/documents.json`, written by
  `apps/web/scripts/legal-bundle.ts`). A test in each app fails when the copy is stale
  or is not the version consent is taken for. With `LOOKLY_ENV=production`, `lookly
  serve`, `lookly worker` and `lookly demo-seed` refuse to start while the texts are not
  final (`legal.Current().CheckFinal()`: a draft version or flag, a square bracket
  anywhere, another version, unreadable texts), and so does the website
  (`apps/web/src/instrumentation.ts`); steps in `docs/release/legal-update.md`.
- **Consent** (`POST /legal/consent`, served although the consent is out of date): one
  row per user and version; the user's row is locked while the check and the insert run.
  The same box as at registration, otherwise `VALIDATION_ERROR` on `ageConfirmed` (on
  `guardianConsent` when that one was sent and is not true). An account without a birth
  date (a phone sign-in, one made before A1) gives it here, an adult's, in the same
  transaction; another date than the stored one is refused, and an account whose stored
  date is a minor's stays held whatever is sent. The AI consents can come with it;
  each counts against the hourly limit on giving (below). Over it the whole request is
  refused with 429 and nothing is recorded, not even the acceptance: half a consent step
  would look finished. A request without the consents is never limited, so the texts can
  always be accepted.
  The consent check of the gate reads the 20 newest consents of a user.
  `GET /auth/me` says why an account is held in `ageStatus` (`ok`, `missing`,
  `under_age`), never the date.
- **Consents for each purpose** (`internal/legal/purposes.go`, ADR 0024): `ai_processing`
  and `cross_border`, each given and withdrawn on its own.
  - `UserConsent` holds one row per consent given: kind, version of the texts, when and
    through which channel (web, android, ios, mobile when the app names no platform,
    server for the demo account; the app's version when named) it was given and
    withdrawn. At most one row per user and kind is open (a partial unique index). One
    given to a newer version closes the old row with `replacedAt`, which is not a
    withdrawal. Rows go only with the account. The channel is what the request says of
    itself: evidence, never the ground of a decision.
  - `GET /consents` and `PUT /consents/{kind}` are served although the account is held
    at the consent step, so a withdrawal waits for nothing; giving there answers
    `CONSENT_REQUIRED`. One account gives at most 30 in an hour, here and at the consent
    step together; a withdrawal is never counted or refused. A change locks the user's
    row, and is dated when it is written, not when its transaction began, so a withdrawal
    that waited is never dated before the consent it ends.
  - `Standing.AIAllowed` is the one answer for the gate and the workers: both in force
    (given to texts that still count), the account there, not blocked and an adult's, read
    in one statement. The AI client asks it before **every request to the provider**, its
    own retry and the correction of an invalid answer included: each request carries an
    `ai.Permit` (`ai.Consented.Permit`), and one without a permit is not sent. No: nothing
    more is sent, the work ends at once and its unit goes back with the reason
    `consent_missing`, also when an earlier request of it was already answered. An error:
    nothing is sent and the job tries again (`consent_error`).
    `POST /outfits/generate` asks too, and answers with the engine's outfits alone.
  - Another kind: the constraint `UserConsent_kind_check` in a migration, `legal.Kinds`
    and the contract's `ConsentKind`; a test compares the three.
- **Profile** (`internal/profile`): the read returns the stored rows and the preferences
  with their lists as lists, and the user's `birthDate` (YYYY-MM-DD or `null`) beside
  `createdAt`; the change takes `birthDate` (a date by the registration's rule; it is
  changed, never cleared) and answers with it. The birth date is read by one query
  (`ProfileUserByID`) for the profile only: it is never logged and never given to an AI
  provider (the AI reads `UserProfile`, never the user's row); deleting the account
  deletes it with the row; the change applies name, profile fields and preferences in
  one transaction (`null` clears a field, an absent member keeps it; a section that is
  present moves its row's `updatedAt` and creates the row for an account that has none).
  Style and colour lists are stored as JSON text (as Prisma made the columns); stored text that is not a JSON list of
  strings is a 500 with the cause logged, never an empty list.
- **Password reset** (`internal/accounts/reset.go`, `resetmail.go`):
  - the request looks the address up and queues one job either way, carrying the user's
    id or nothing: the same answer after the same work, and no address in the queue.
    Limits: 3 per hour per mailbox, 10 per hour per client address (or one shared bucket
    of 200 when the address is unknown). Without a mail transport it answers 503
    `PASSWORD_RESET_UNAVAILABLE`;
  - the job stores the hash of a new 256-bit token (valid 60 minutes), sends the
    message, and then ends the user's earlier links. A message that does not leave
    leaves no new link; the job is tried 4 times, and a request older than 30 minutes is
    dropped;
  - the reset is one session-protocol transaction: the user's session families are
    locked first, then the user's row, then the token's; the new hash is set, the user's
    links and reset codes (B9) are deleted and every live family is revoked
    (`password_reset`). 20 per hour
    per client address (shared: 300). A password over 72 bytes is refused, and the new
    password follows the rule below.
- **E-mail codes and the password change** (B9, `docs/plan/B9-email.md`;
  `internal/accounts/email.go`, `codemail.go`):
  - a six-digit code, made by the job that mails it; only its keyed hash is stored (the
    SMS codes' key), never the code, in the table, the job's arguments or a log. It works
    10 minutes and 5 tries (the fifth wrong one ends it); a newer code for the same address
    and purpose replaces it. Limits: one a minute and 5 a Tashkent day per mailbox and
    purpose; 20 registration codes and 10 reset codes an hour per client address (200
    shared each); 30 wrong codes an hour per client address across both purposes (200
    shared), counted before the code is compared and given back unless it was wrong;
  - the registration code request (`POST /auth/register/code`, only while the owner's
    switch `emailVerification` is on and the server has mail) makes the address's code row
    (with the client address) and queues its job with the row's id in one transaction;
    registration then needs the code, answers `CONFLICT` for a taken address before judging
    it, checks it in the account's transaction and sets `emailVerifiedAt`. A request whose
    queue or database fails is counted nowhere;
  - the reset code request looks the address up and queues one job either way (a user id
    or nothing), like the link's, with the same answer either way (the reset step itself
    tells a wrong code from none, so it reveals whether the address has an account, as
    registration's `CONFLICT` does); the reset by code is the link reset's transaction with
    the code in place of the token, and shares its limit of 20 an hour per client address. Either
    reset is the first confirmation of an address nobody had confirmed (`resetByMail`, AP);
  - the password change (`POST /profile/password`) checks the present password against the
    account's sign-in limit (a wrong one stays counted) and counts every such check against
    the account's 10 changes an hour, then in one session-protocol
    transaction sets the hash, deletes the reset links and codes and revokes every family
    but the caller's (`password_change`); if the caller's own family ended meanwhile, it is
    401 and nothing changes.
- **E-mail sign-in and linking an address** (AU, `docs/plan/AU-one-sign-in.md`;
  `internal/accounts/emailsignin.go`): the twin of the phone sign-in, on whenever the server
  has mail (`features.emailSignIn`), with no owner switch:
  - `POST /auth/email/code` looks no account up: the answer, the job and the mail (in the
    request's language) are the same for a known, an unknown and a blocked address. The
    code's row and its job (`sign_in_code_mail`: the row's id and the language) are one
    transaction, as the registration code's;
  - `POST /auth/email/verify` proves the code, finds or makes the account and makes the
    session in one transaction (`docs/architecture/sessions.md` for its locks). A new
    account has the confirmed address, no password and no consent: the consent step takes
    the birth date and the consents, as after a phone sign-in;
  - an account whose address was never confirmed may have been registered by somebody else.
    The first confirmation, by a sign-in or in the profile, makes it the address owner's
    alone (`secureForOwner`): every session (but the one that confirms in the profile), the
    password, the number (it stays when another address than the registered one is
    confirmed) and every reset link and unused code go, and the consent step starts
    over (`legal.StartOver`: the acceptance gets `endedAt`, the AI consents are withdrawn as
    `server`, an adult's birth date is cleared; the records stay). The rest of
    the account stays. Requests of the other person that were let in before and finish
    after it are refused by the locks and by what `session.Start` checks again;
  - `POST /profile/email/code` and `/verify` link an address or replace it, or confirm the
    account's own. The request's session must still stand when they write
    (`session.HoldSession`). Another account's address is `CONFLICT`, only after the right code. The
    reset links and codes of a replaced address are deleted, and a reset link whose job runs
    later is stored only while the address it goes to is still the account's;
  - limits of the two kinds of code together: one a minute per mailbox; per Tashkent day 10
    per mailbox from one client address and 30 per mailbox in all (without a trusted proxy
    only the 30); 20 an hour per client address (200 shared); wrong codes share the 30 an hour of the
    registration and reset codes.
- **Sign-in through the Telegram bot** (TG2, "TG2 design" in `docs/plan/TG-telegram-bot.md`;
  `accounts/telegramsignin.go`, `telegram/signin.go`), offered while `features.telegramSignIn` is
  true for the platform: the owner's switch (iPhones have a second), a connected bot, and a webhook
  that worked when Telegram was last asked (`TelegramBot.webhookWorks`):
  - `POST /auth/telegram/start` gives the app a link for the bot and a secret of its own; the
    database holds the hash of each. The bot takes the sender's own +998 contact, in a private chat,
    and sends a six-digit code. A Telegram account already linked is asked for no number;
  - the code is not stored: it is derived from the attempt's row id with a key of the server's, so
    a job tried again sends the same one. `POST /auth/telegram/verify` takes it with the secret
    only; it signs in the linked account or makes one for a new number;
  - a number that has an account this Telegram account is not linked to needs one SMS code
    (`/sms-code`, `/sms-verify`, for that attempt only), and is then linked; in place of an earlier
    Telegram account it ends the account's other sessions. Until then `/verify` gives the same
    answer whatever the code. Without SMS it is refused (`TELEGRAM_NOT_LINKED`);
  - an account the bot made has a number nobody proved (`"User"."phoneProven"` false). The first
    SMS proof of it, by SMS sign-in or through the bot, secures the account for the prover
    (`accounts.secureByNumber`): sessions, Telegram link, password and e-mail go, the consent step
    starts over, the wardrobe stays;
  - limits: 30 starts an hour per client address (300 shared), 10 codes a Tashkent day per Telegram
    account and per number, 30 wrong bot codes and unknown attempts an hour per client address (300
    shared), apart from the wrong SMS codes; the SMS proof under the SMS limits;
  - the link (`TelegramAccount`) goes when the account's number goes or changes.
- **Protecting the ways to sign in** (AP, `docs/plan/AP-account-protection.md`;
  `accounts/methodproof.go`, `accounts/accountmail.go`):
  - a change of them, the password included, on an account that has a confirmed one is refused
    (`METHOD_PROOF_REQUIRED`) unless the session's family proved one in the last 10 minutes:
    `requireProof`, before anything is spent and again inside the change's transaction;
  - `GET /profile/method-proof` says whether one is needed and where a code can be sent;
    `/code` and `/verify` prove with a code, under the limits of the sign-in codes;
  - `POST /profile/sign-out-others` ends the other session families, 10 times an hour per user;
  - an added number, a replaced or unlinked way, and a linked Telegram account, is told by mail: the change writes
    the mail's row (`AccountMail`) and its job in its own transaction.
- **Telegram in the profile and the bot's notifications** (TG3, "TG3 design" in the same plan;
  `accounts/telegramlink.go`, `telegram/link.go`, `internal/notices`), offered while
  `features.telegramNotifications` is true (the owner's switch, a connected bot, a working webhook):
  - `POST /profile/telegram/link` gives a link for the bot; the bot sends a six-digit code to whoever
    opens it first, and `/link/verify` takes it only from the session that began. The link alone ties
    nobody. A Telegram account of another Lookly account is refused, said only after the right code;
  - `DELETE /profile/telegram` is refused (`TELEGRAM_LAST_SIGN_IN`) unless a proven number, while
    SMS works, or a confirmed e-mail address, while mail works, is left to sign in with;
  - `PUT /profile/telegram/notifications` keeps the user's choice; the city only while the morning
    outfit is on. The owner's switches, one per kind, are the panel's (`/telegram/notifications`);
  - the job `telegram_notices` finds what is due in the rows the rest of the server writes, keeps it
    once per user and key (`TelegramNotice`) and sends it, 25 a second. It marks a notice before
    asking Telegram; one whose answer was lost is never sent again. Before each one the link, the
    switches, the account's block and its consent step are asked again;
  - the morning outfit is the day's planned one, else the engine's (`outfits.Service.Morning`): no
    AI, nothing recorded, none of the user's limits. No outfit can be made: no message.
- **An account without a password** (made by a code): a password sign-in fails like a wrong
  password, after the same comparisons; the password change is refused on its field; the
  password reset works and sets one. A password needs an e-mail (`User_password_check`), an
  e-mail needs no password.
- **Account deletion** (`internal/accounts/delete.go`, served although the consent is out
  of date): one session-protocol transaction that locks the user's session families,
  queues the job that removes the images, and deletes the user's row; the schema's
  cascades remove everything the user owns (a test walks the foreign keys). Every token
  of the account stops working with the commit. The job exists if and only if the
  deletion commits. Asked again with a token of the deleted account (the app's check
  after a lost answer), the route answers 404 `NOT_FOUND`: the gate's `goneIsNotFound`
  rule, which looks the account up for a token of ours whose session is gone.
- **Locks**: what changes all of a user's sessions takes the families' locks before the
  user's row, as a refresh takes its family first (`docs/architecture/sessions.md`).
  What changes an account locks the user's row `FOR NO KEY UPDATE`: such changes go one
  at a time, and a session being created for the user is not held up.

## Mail

`internal/mail` sends one message to one recipient, as text and HTML
(multipart/alternative, quoted-printable, UTF-8 headers in RFC 2047 form). Standard
library only.

- **SMTP**: TLS from the first byte (`SMTP_SECURE`) or STARTTLS, which is required for
  every server that is not on this machine; TLS 1.2 or newer with the certificate
  verified. Sign-in by `PLAIN`, or `LOGIN` when the server offers only that; credentials
  go only over TLS or to this machine, and a server that offers no sign-in gets no
  message when credentials are configured. 10 s to connect, 30 s for the delivery.
- **Outbox** (development and tests): one JSON file per message, in the format the
  Next.js server wrote (`from`, `to`, `subject`, `text`, `html`, `createdAt`; file mode
  0600, directory 0700). The e2e specs read the links from there.
- The recipient must be one bare ASCII address and the subject one line. Errors never
  show the message: a server's refusal keeps only its reply code (`mail.Refusal`), never
  its text, which often quotes the address, and the recipient's address is replaced in any
  other error. Errors are logged and kept with the job.
- Not verified against a real provider: the tests use a fake SMTP server. The first real
  send is a staging step with the owner (provider account, SPF and DKIM for the sender's
  domain).

## Background jobs

`internal/jobs` (River, schema `river`). `lookly serve` only puts jobs into the queue
(`jobs.Queue`); `lookly worker` runs them.

| Job | Queued by | Does | Attempts |
|---|---|---|---|
| `maintenance_cleanup` | the worker, hourly and at start | removes expired rows (B1) | 3 |
| `password_reset_mail` | a reset request | makes a link and e-mails it; carries a user id or nothing | 4 |
| `register_code_mail` | a registration code request, in its transaction (B9) | makes the code, stores its hash in the request's row and e-mails it; carries the row's id only; nothing for an address registered since; a code not sent is ended, and a permanent refusal of the recipient (5xx to RCPT) cancels the job | 4 |
| `sign_in_code_mail` | a sign-in or link code request, in its transaction (AU) | makes the code, stores its hash in the request's row and e-mails it; carries the row's id and the request's language; nothing for a row that is gone or asks for another address by now; a code not sent is ended, and a permanent refusal of the recipient cancels the job | 4 |
| `proof_code_mail` | a proof's code request, in its transaction (AP) | as `sign_in_code_mail`, for the session family's row in `MethodProof` | 4 |
| `account_mail` | a changed way to sign in, in its transaction (AP) | mails the row's text to the address in it and removes the row; carries the row's id only; nothing when the account is gone; the cleanup removes a row a day old | 10 |
| `password_reset_code_mail` | a reset code request (B9) | makes the code, stores its hash and e-mails it; carries a user id or nothing; a code not sent is ended, and a permanent refusal of the recipient cancels the job | 4 |
| `admin_invite_mail` | adding an admin or sending the invite again, in its transaction (B8.7e) | makes the admin's invite link (24 hours, once; it replaces any earlier one) and e-mails it (`admin.InviteMailer`); nothing for an admin no longer invited or disabled; a link not sent is ended; without mail it logs and stops | 4 |
| `account_purge_images` | an account deletion, in its transaction | removes `users/<id>` from the storage directory | River's default (25, over about three weeks) |
| `storage_sweep` | the worker, hourly and at start | removes stored image files no image row names and older than an hour (`wardrobe.Sweeper`), each asked about once more just before it is removed; removes nothing and fails when it finds more of them than it may remove (by its own rule as many as the known files, at most 1000, always up to 50; or `STORAGE_SWEEP_MAX_REMOVALS` when that is set) or when the database holds no image row at all; names we never make are logged, never removed | 3 |
| `wardrobe_analyse_upload` | an accepted upload or its retry, in its transaction (B12), queue `analysis` with 4 workers | analyses the upload's stored picture and makes it its item, or ends it rejected or failed (`wardrobe.Analyses`); an answer the provider gave that cannot be used (not the expected JSON, or a broken contract) ends it failed at once, and on the last attempt any failure does, with its unit back | 6 (waits 1, 16, 81, 256, 625 s) |
| `wardrobe_remove_rejected_uploads` | the worker, hourly and at start | ends abandoned analyses (two hours, no live job) and removes rejected uploads older than a week, 500 of each a run; both parts run even when one fails | 3 |
| `telegram_sign_in_message` | the webhook, in the update's transaction (TG2), queue `telegram` with 4 workers; the code that links an account in the profile (TG3) on `telegram_link`, 4 more, which a worker from before it does not work | sends the bot's question for the number or the code (`telegram.Messenger`); carries the attempt's row id and which message; nothing for an attempt that moved on or is over; cancelled when the person blocked the bot or the token no longer works; when Telegram answers 429 it waits as long as asked (no attempt used), and gives up if the attempt would be over by then | 4 (waits 1, 16, 81 s) |
| `telegram_webhook_check` | the worker, every 5 minutes and at start | asks Telegram whether the bot's webhook works and keeps the answer; when Telegram cannot be reached, the last one stands | 3 |
| `telegram_notices` | the worker, every minute and at start (TG3), queue `telegram_notices` with 1 worker | finds the bot's notifications that are due and sends them (`notices.Service`), for 45 seconds at most (about 1,100); one run at a time (an advisory lock); after a 429 none before the time Telegram gave (`TelegramBot.sendAfter`); a failed run is not tried again, the next minute's goes on | 1 |
| `payx_check` | the worker, every minute (PX) | queue `payx` with 1 worker; asks PayX about unpaid invoices up to three days old that are due, the newest first, 30 a run at most and for 45 seconds, and pays the orders of paid ones (`payments.Service.CheckPayX`); gives up after three without an answer, which is no failure; a key PayX refuses is one | 1 |
| `ai_budget_check` | the worker, every 15 minutes and at start | compares this Tashkent month's AI cost with the budget (`admin.BudgetWarner`, B8.4); at 70% or 90% e-mails each active Super Admin the warning of the highest threshold reached, once a month per threshold, each e-mail audited (`ai.budget_warning_sent`); one check at a time (an advisory lock); a warning not sent is tried at the next check; sends nothing (and logs it) without mail or while the cost is unknown | 3 |

Job rows hold user, admin and attempt ids, never addresses, numbers, codes or tokens. River keeps finished jobs for a day.

## Storage

`internal/storage` defines `Store` (put, get, delete, delete an owner's images, list)
and the local driver over `STORAGE_LOCAL_DIR`, laid out as the Next.js server laid it
out: `users/<owner>/<uuid>.<jpg|png|webp>` (master), `_display.webp`, `_thumb.webp`.
Every key is checked against the pattern of the keys we make before a path is built
from it. A file is written under a temporary name and renamed into place, so a reader
never sees half of one; files are `0644` in `0755` directories, as the Next.js server
wrote them while both servers, in their own containers, shared the volume (until B7.6);
now `lookly serve` and `lookly worker`, in their own containers, share it. `DeleteOwner` removes
`users/<id>` (ids of the users' form only; a link in place of the directory is removed,
not followed).

The `r2` driver keeps the same keys in a Cloudflare R2 bucket through the S3 API, with
a small client of our own (ADR 0010; `internal/storage/r2.go`, `sigv4.go`): one signed
request per object, no redirects followed, no retries, failures reported by status and
error code only. At start, `serve` and `worker` ask the bucket one question
(`R2.Check`): a refusal of the request stops them, no answer is logged. It has not run
against a real S3-compatible service yet (ADR 0010).

## Wardrobe

`internal/wardrobe` lists, reads, corrects and deletes a user's items; every query names
the owner, so an item of another user is `NOT_FOUND`, never `FORBIDDEN`. The routes'
gate rules judge the path id (`ItemID`), the list query (`WardrobeListQuery`, which
also fills in the default limit and rewrites the query for the generated decoder) and
the correction body (`WardrobePatchBody`) by the Next.js schemas' golden cases.

- **List**: newest first, then by id; `cursor` is the id of the last item of the page
  before, and must be an item of the caller's (anything else is an empty last page).
- **Correct**: the item's row is locked, the patch is compared with it by the rules
  ported from the Next.js server (`apps/web/src/lib/wardrobe/corrections.ts`, removed in
  B7.6; git history at e57764f; golden vectors in `testdata/golden/wardrobe.json`), and the changed columns, `wasCorrected`, the
  appended `correctionLog` (its latest 100 entries) and `updatedAt` are written in one statement. A subcategory
  that does not belong to the category the item ends up with is `VALIDATION_ERROR`.
- **Delete**: the item's rows first (its image rows and outfit entries go by cascade),
  then its files, with a context of their own; a file that cannot be removed is logged
  and left to the sweep.
- **Upload** (`wardrobe.Uploads`, `internal/httpapi/server_upload.go`): the gate's
  header rule judges the `Idempotency-Key`, the declared length and the form's type
  before the body is read; the route has its own budget (10 MB, 90 s; the gate's
  `bodyLimit` and `timeout`). Then, in order: the idempotency claim
  (`internal/idempotency`: the Next.js API's rows and request hash), the item limit
  (1000), the day's count (100 a day of Uzbekistan time, in the rate limiter), the
  picture (`internal/imaging`), the three files, the analysis admission
  (`internal/vision`: the route, the blur check, the day's analysis unit), and one
  transaction that locks the user, checks the item limit again (items and uploads)
  and that fewer than ten of the user's uploads are analysing (429 `RATE_LIMITED`
  otherwise), creates the upload row (`WardrobeUpload`) and its analysis job and completes the
  claim. The answer is 202 with the upload, analysing (`docs/plan/B12.md`). A failure
  at any step gives back what was taken before it: the files, the day's count, the
  unit, the claim.
- **Analysis** (`wardrobe.Analyses`, job `wardrobe_analyse_upload` in its own worker
  queue): the worker analyses the stored master and, in one transaction, turns the
  upload into the item with the same id (done), marks it rejected (not one garment, or
  a picture the provider refused) or failed: after its last attempt, or at once when
  the provider's answer cannot be used, because it broke the contract or was not the
  expected JSON (it may have billed it, so it is not asked again). The unit is given back in the same transaction when it was not used, within the daily bound of refused answers (*Quotas*).
  `GET /wardrobe/uploads` lists what is not an item yet; `POST
  /wardrobe/uploads/{id}/retry` analyses a failed upload again (with the same limit of
  ten analysing); `DELETE /wardrobe/items/{id}` also removes an upload, locking the user
  first as the analysis's end does (a job that finds it gone writes nothing). The hourly
  `wardrobe_remove_rejected_uploads` (500 of each a run) removes rejected uploads older
  than a week and ends as failed, with the unit back, any upload still analysing two
  hours after it was sent or retried whose job is gone (the worker stopped during the
  last attempt, or that attempt could not write its end); an upload with a job that
  can still run is left to River, checked again under the upload's lock.
- **Answers** have the Next.js serializer's shape (`serializeWardrobeItem`): lists
  decoded, times with milliseconds, images as signed links (`url` is the display
  variant, or the master for an image from before the variants). Storage keys never
  leave the server.

## Media links

`internal/media` signs and checks the image links exactly as the Next.js server did
(`apps/web/src/lib/storage/media.ts`, removed in B7.6; git history at e57764f; golden
vectors in `testdata/golden/media.json`):
`/api/v1/media/<key>?exp=<unix seconds>&sig=<HMAC-SHA256 of key, newline, exp, unpadded
base64url>`, absolute with `PUBLIC_BASE_URL`. A link opens through its expiry second.
`GET /api/v1/media/<key>` is served by hand (`internal/httpapi/server_media.go`): the
key holds slashes, which a generated pattern matches as one segment, and the router's
wildcard would redirect paths with `..` or `//` instead of refusing them. Every path
under the prefix is that route, public in the gate (the link is the credential). A bad,
expired or unsigned link, a key we never make and a missing image all answer 404 alike;
an image is sent with its type by extension, `Cache-Control: private, max-age=3600`,
`X-Content-Type-Options: nosniff` and `Content-Security-Policy: default-src 'none'`.
The access log records the route pattern, never the path or the query (which hold the
key and the signature).

## Weather

`internal/weather` answers the weather of a place (`GET /api/v1/weather/current`, and
outfit generation). A place leaves the server, and is known to the cache, only as its
cell: both coordinates rounded to two decimals (about a kilometre), written as
JavaScript's `toFixed(2)` writes them (`weather.CellOf`).

- **Cache**: the `WeatherCache` table, one row a cell, 30 minutes, in the key and row
  format the Next.js API used (the two shared the table until B7.6). A row that is not a
  complete, sensible weather counts as no row and is replaced. Expired rows are removed
  by the cleanup.
- **Provider** (`WEATHER_PROVIDER`): Open-Meteo (`weather.OpenMeteo`: 5 s, no redirect
  followed, at most 64 KiB read) or the mock. An answer is a weather only when every
  member we use is there and within the range the API accepts in a client's weather
  snapshot; anything else is an error and nothing is cached. The chance of rain is the
  mean of the six hours from the hour of the answer, in the place's own time. The
  labels are the Next.js provider's (`testdata/golden/weather.json`).
- Requests for one cell at the same time share one question to the provider; it goes
  on when the request that started it gives up, and its answer is cached.
- A cell that is not in the cache costs a question to the provider, counted in the
  rate limiter: 30 an hour for a user, 300 an hour for everyone
  (`weather.AskPerUser`, `weather.AskShared`). Past that the weather route answers
  `RATE_LIMITED` and generation goes on without the weather; the cache still answers.
- A question has its own time limits (five seconds for the provider, ten with the
  cache write), whatever the request allows; a panic in it is its error.
- A provider's failure is `INTERNAL` on the weather route and "no weather" for outfit
  generation. The place is in no log line and no
  error: the address asked is cut out of the HTTP client's errors.

## Languages (B10)

`internal/i18n` holds the three languages (`uz`, `en`, `ru`; `docs/plan/B10.md`). The
request wrapper (`wrap`, before the gate) reads `Accept-Language` once per request (RFC 9110 weights, primary subtag, at most
32 ranges; Uzbek for anything else) and puts the language in the request's context; the
admin API is always Uzbek. Every user-facing text is an `i18n.Text` (or an `i18n.Plural`)
written with all three languages at its call site; a source test fails when one is
missing, blank or has different format verbs. Codes, statuses and machine values never
change with the language.

- **Stored language**: `UserPreferences.language` (`uz`, `en`, `ru`, a CHECK since
  migration 00019), set at registration (e-mail or phone, optional `language`) and through
  `PATCH /api/v1/profile` (`language` or `preferences.language`); `uz` for an account
  without preferences. The e-mails to a user use it, read when the job runs; a
  registration code (no account yet) carries the request's language in its job.
- **Engine and weather**: `tables.json` stays the Uzbek copy; the English and Russian
  explanation texts and catalog names are in `internal/engine/texts.go` and `names.go`,
  tested against the table's codes. The weather cache keeps the Uzbek label and the answer
  translates it (`weather.Label`).
- **Suggested language** (`GET /api/v1/app/language`, public, exempt from the version
  check and maintenance, `Cache-Control: no-store`): the country of the address
  `ClientAddr` trusts, looked up in `LOOKLY_GEOIP_DB` (`internal/geoip`, ADR 0017), and
  its language: `uz` for UZ, `ru` for RU, KZ, KG, TJ and BY, `en` otherwise. Only a public
  address is looked up; no database, no trusted proxy or an unknown address gives `null`
  for both. The address is neither stored nor logged.
- Not translated (open items in `docs/plan/B10.md`): the AI's own texts, the legal
  documents, the SMS text and the admin panel's e-mails.

## Outfits

`internal/engine` is the outfit engine: a pure function (no database, clock or
randomness) from a wardrobe, the weather, an occasion, the user's preferences, colour
profile and recent feedback to scored outfits with their reasons. It is the TypeScript
engine (`apps/web/src/lib/ai/outfit-engine.ts`, `outfit-engine-v2`; removed in B7.6, git
history at e57764f) ported rule by rule: its tables were generated from the TypeScript
modules (`apps/web/scripts/engine-copy.ts`) and `internal/engine/tables.json` is now
their only copy, and 163 golden cases (`testdata/golden/engine.json`) must give the same outfits in the same
order with every field equal, the unrounded scores to the bit. JavaScript's arithmetic
is reproduced where it differs from Go's (`internal/engine/jsnum.go`,
`platform.RoundHalfUp`).

`internal/outfits` is the use cases; every query names the owner.

- **Generate** (`POST /api/v1/outfits/generate`): at most 20 a minute for a user
  (`outfits.GeneratePerUser`, `RATE_LIMITED` past it). One read-only transaction reads the
  wardrobe, the preferences, the stored colour profile (only while it is allowed) and
  the feedback of the last 30 days; the weather is the client's snapshot, else the weather of the place (through
  the cache), else none; the engine; the deterministic explanation
  (`engine.Explanation`). Nothing is stored. The answer keeps the engine's order and
  texts; `pickId` names the stylist's choice that comes later (*AI*, below), or is null. Stored lists that are not lists count as empty
  here and are logged: one bad row does not stop the outfits.
- **Save** (`POST /api/v1/outfits`) judges in the order of the Next.js route it replaced: roles nobody
  has, an item twice, items that are not the user's (`FORBIDDEN`), a role its item's
  kind may not have, the composition (`engine.ValidateComposition`). The items are
  locked against removal until the outfit is stored; each item's row is a millisecond
  after the one before, which is the order they are read in.
- **List** (the 50 newest, all or saved), **read**, **change** (`isSaved`, `name`),
  **delete** (items and feedback go by cascade) and **feedback** (the feedback row and
  the change of `isSaved` it implies, in one transaction; at most 60 an hour for a user,
  `RATE_LIMITED` past it). An outfit of another user is
  `NOT_FOUND`.
- **Answers** are those of the Next.js routes it replaced, member by member, including the members of the
  database row that the contract allows but does not list (`userId`, `reasonsJson`, the
  weather as stored text after a write): the web tests read them. Cutting them is a
  contract change for a later stage.
- The gate's rules judge the bodies, the list's `saved` and the path id by the Next.js
  schemas' golden cases (`testdata/golden/outfit-validation.json`).

## Tokens, passwords and session encryption

`internal/auth` and `internal/session` hold the pure parts of sign-in, ported from the
TypeScript code with exact parity, so that the two servers accepted each other's sessions
until the cutover (B7.6; `docs/plan/B2.md`).

- **Golden vectors** (`apps/api/testdata/golden/auth.json`) are inputs and outputs
  recorded from the real TypeScript functions by `apps/web/scripts/golden-auth.ts`
  (removed in B7.6 with the TypeScript backend; git history at e57764f): a fixed record
  now. The Go tests load every record. A mismatch is investigated, never regenerated away. The
  vectors use fixed test secrets that exist nowhere else; `.gitleaks.toml` exempts that
  directory, and only it, from the secret scan.
- **Access token**: JWT, HS256, issuer `ai-fashion-stylist`, claims `sub`, `email`,
  `sid`. Go signs byte for byte what the TypeScript signer (jose) signs. The verifier is
  hand-written on the standard library: it reads member names exactly (a general JSON
  decoder would take `"Sub"` for `"sub"`), accepts only `HS256`, and refuses a `crit`
  header. It accepts what jose accepts, except four things our signers never produce:
  - a token without `exp` (jose would accept it for ever);
  - an empty `sub`;
  - any part that is not strict, unpadded base64url (so a token has one spelling);
  - characters around the token.
- **Authorization header**: `Bearer`, in any letter case, then spaces or tabs, then the
  token. Node also took the byte `0xA0` for a separator; Go does not.
- **Refresh token**: 32 random bytes as base64url; the database stores its SHA-256.
- **Successor ciphertext**: `v1.<keyId>.<nonce>.<ciphertext>.<tag>`, AES-256-GCM, bound to
  its two session rows by the additional data. Go produces the TypeScript bytes for the
  same key and nonce, and reads only the canonical form (12-byte nonce, 16-byte tag,
  strict base64url).
- **Refresh classification** (`session.Classify`): the pure decision table of
  `docs/architecture/sessions.md`, equal to the TypeScript one on 672 recorded cases
  around every boundary.
- **Session protocol** (`session.Service`, queries in `store/queries/sessions.sql`): the
  protocol of `docs/architecture/sessions.md` on the shared tables.
  - One read-committed transaction per request, with `lock_timeout` 5 s and
    `statement_timeout` 10 s. The request time is read from the database clock before
    any lock wait. The family is locked first, then the session, then its successor.
  - `Start` (sign-in), `Refresh` (rotation, grace replay, or a refusal with the contract's
    code) and `End` (sign-out, idempotent). `InTransaction` and `RevokeUserFamilies` are
    the building blocks of the password reset (B3).
  - A refusal that changes data (reuse, expiry) commits. A lock, statement or pool
    timeout, or a deadlock, rolls everything back and answers `SESSION_BUSY`. A request
    that was cancelled, or ran out of its own time, gets its context's error instead.
  - A session or family deleted while the request waited (account deletion, the
    cleanup) is `INVALID_TOKEN`. A replay whose ciphertext is gone or does not match is
    `SESSION_RACE`, and nothing is revoked.
  - Ids are generated in Go (`platform.NewID`: `c` and 24 characters of
    `[a-z0-9]`, the shape of Prisma's cuid). Stored client details (user agent 200,
    device name 100) are cut as the Next.js API cut them and cleaned of bytes
    PostgreSQL refuses.
  - Tested against a real PostgreSQL with the settable database clock, in a non-UTC
    server time zone, with two pools standing in for two instances: the 24 cases of
    `session-protocol.itest.ts` ported one by one, and the cases the B1 review named.
- **Demo accounts** (ADR 0028): `session.StartIn`, where every session is made, opens a demo
  account (a row in `DemoAccount`) only for the reviewers' sign-in (`accounts/demo.go`), and
  that sign-in opens nothing else. What such an account may not do is the flag `notDemo` in
  `httpapi/gate.go`; payments are off for it in `internal/subscriptions`.
- **Passwords**: bcrypt. New hashes use cost 12 and refuse more than 72 bytes (bcrypt
  would ignore the rest). A password being set (registration, reset; the demo seed's
  account too, with at least 16) needs at least 8 characters counted as UTF-16 units, a letter of any
  script and a digit 0-9 (`auth.AcceptableNewPassword`, owner decision 2026-11-28; the
  reset page of the website checks the same rule, `apps/web/src/lib/new-password.ts`).
  Sign-in never applies it: passwords set before the rule keep working. Hashes from the Next.js server (cost 10) verify, including
  passwords over 72 bytes compared by their first 72 as before, and `NeedsRehash` marks
  them for replacement after a successful sign-in.

## Rate limits

`internal/ratelimit` bounds attempts per subject with fixed windows in PostgreSQL
(table `RateLimitBucket`, added by a Prisma migration: ADR 0007). Every instance sees
the same counters and they survive a restart; the Next.js limiter kept them in process
memory.

- A window starts at the subject's first attempt and ends on the database clock.
- `Take` counts one attempt against several buckets at once (an account and an address),
  or against none: if any is at its limit, nothing is counted and the caller answers
  `RATE_LIMITED` with the wait. `Refund` gives an attempt back, which is how a
  successful sign-in ends up not counted while failures stay.
- Concurrent attempts are serialised per bucket: no more than the limit ever pass in a
  window (tested with 40 at once). Buckets are locked in key order, so overlapping
  attempts cannot deadlock.
- A bucket that cannot be counted (locked past 2 s, database error) is an error, never
  a pass.
- The stored key is an HMAC-SHA256 of the rule and the subject, with a key derived from
  `JWT_SECRET` for this purpose only. An email or an address is never stored, and a
  database dump cannot be tested against guesses without the server's secret.
- Ended windows are removed by the hourly cleanup.

## AI

Built in stage B6 (`docs/plan/B6.md`). No AI provider is called inside a request since B12 (ADR 0016, which supersedes ADR 0011): the upload's garment analysis runs in the worker since part 1 (`docs/plan/B12.md`), the stylist's answer and the stylist's choice among the outfits since part 2 (`docs/plan/B12-2.md`).

- **Providers** (`internal/ai`): `Client` gives a feature its text or vision provider
  from the settings (Gemini, OpenAI or the mock), with one retry, a deadline per call
  and one record per call for the monitoring. Errors are typed (`ai.Error` with a
  `Kind`); a key never appears in an error or a log line. What the adapters send is
  held to the Next.js adapters by golden request bodies
  (`testdata/golden/ai-providers.json`).
- **Quotas** (`internal/quota`): a user's calls per feature and day (stylist 10,
  garment analysis 30, outfit explanation 10, colour analysis 10; owner decision of
  2026-12-19), counted in
  `AiUsage` by one statement that cannot pass the limit however many requests arrive
  at once (tested with 80 against 30). The day is the calendar day in Tashkent
  (UTC+5) on the database clock. `Charge` answers with the time until the next day
  for `Retry-After`; `Refund` gives a unit back to the day it was taken from, never
  below zero, and is made even when the request has ended. Work that ends in the
  worker gives its unit back in the transaction that ends it (`quota.GiveBack`),
  once however often the job runs. When the provider did not answer (network, 429,
  5xx, a timeout, configuration) or nothing was sent, the unit always goes back.
  When it **answered and the server refused the answer** (malformed, filtered text,
  ungrounded or invalid after the one correction, an unusable garment analysis, or
  a refused answer whose correction got none), the provider was paid: at most
  `quota.RefusedRefunds` (3) such units go back per user and Tashkent day, over all
  AI features together (the `refused_answer` row of `AiUsage`); after that the unit
  stays used. For the stylist and the outfit choice, an attempt that got such an answer
  and is tried again marks the message or the choice (`refusedAnswer`), so the bound holds
  also when a later attempt gets no answer or the work is abandoned. So a user's paid work a day is bounded by the limits plus three.
- **Rollout** (`ai.Eligible`): a feature's switch, then the allowlist (SHA-256 digests
  of user ids, never the ids), then the user's stable bucket (0 to 99) against the
  percentage. The buckets and digests are the Next.js server's
  (`testdata/golden/ai-monitoring.json`), so a user kept their place across the
  cutover.
- **Garment analysis** (`vision.Analyzer`, in the upload, after the files are stored):
  the development mock for a user the rollout leaves out or when the vision provider is
  the mock; else the picture prepared by `imaging.PrepareVision` (upright, on white,
  within `AI_VISION_MAX_SIDE`, JPEG, no metadata), a blur check that answers "unclear"
  without asking, the day's quota, the provider with the instruction and schema of
  version v2, `vision.Interpret` (the only way a model's answer reaches the database:
  refused whole when it breaks the schema or the catalog) and the colour check, which
  can only lower the colour's confidence. Confidences shown are capped at 0.69; the
  model's own are stored beside them. The answers: `AI_UNAVAILABLE` (503, refunded),
  `AI_QUOTA_EXCEEDED` (429 to the next Tashkent midnight), `NOT_A_GARMENT` (422,
  charged when the model looked), `INVALID_IMAGE` (422).
- **The stylist's choice among the outfits** (`outfits.Picker`, B12-2): the answer is
  always the engine's order and texts. When the model may be asked (switch, rollout,
  real provider, the day's unit of 10 taken), the generation's record keeps what it is
  asked with the choice pending, in one transaction with its job, and the answer
  carries `pickId`. The job asks the model to choose one of the engine's candidates
  (O1…On: catalog values only, never ids) and explain it; one correction after an
  invalid answer. The choice ends `done` (the `tempId`, and the explanation when it
  follows the Uzbek output policy) or `none` with the unit given back once (a refused answer's within the daily bound, *Quotas*).
  `GET /api/v1/outfits/picks/{id}` reads it for its user for a day (404 otherwise); the
  hourly cleanup clears it after a day. The mock, the rollout, the switch, the quota or
  two of the user's choices already waiting give no choice (`pickId` null): generation never fails because of it.
  Home's own request for today's outfit (`automatic: true`, owner decision 2026-12-19)
  never asks: no unit is taken, nothing is told to the monitoring, and the generation
  is recorded as a plain one.
- **Stylist chat** (`stylist.Service`, `POST /api/v1/stylist/chat`, B12-2,
  `docs/plan/B12-2.md`): the request stores the message and the worker answers it.
  - *Admission* (`Accept`): the conversation's owner (else 404, never a new one),
    the `Idempotency-Key` (judged after the body; the hash is the Next.js
    `jsonRequestHash`; a replay answers 202 with the message as it is now), one
    answer at a time in a conversation (its last message still `answering`:
    409 `CONFLICT`), at most `MaxAnsweringPerUser` (3) of the user's messages
    waiting (429 `RATE_LIMITED`), the rollout (off: `AI_UNAVAILABLE` 503 with
    `Retry-After: 15`, nothing stored) and the day's quota (10; the mock takes
    none; over it `AI_QUOTA_EXCEEDED` 429 to the next Tashkent midnight). The
    message (`replyState` `answering`, with its event and weather), the key's
    completion and its River job (`stylist` queue) are written in one
    transaction; any failure stores nothing and gives the unit back. The answer
    is 202 with the conversation id and the message.
  - *The answer* (`Answer`, the worker; `jobs.StylistMaxAttempts` 3 attempts of
    at most the stylist's 50 s deadline plus 30 s each): a bounded context read
    when the job runs (at most 40 items as W1…Wn with catalog values only, never
    ids or stored free text; the engine's top 3 candidates for the event's
    occasion and a complete weather; the preferences; the last 12 meaningful
    messages, without the answers of prompts before v3 and their questions; never
    anything of a colour profile), the mock (labelled "Demo rejim:")
    or the provider with the prompt of version v3. The answer is validated and
    its references checked; unknown references get one correction. The answer
    is stored and the message ends `answered` in one transaction. A provider
    failure worth trying again is returned for the next attempt; a malformed or
    filtered answer, a contract-breaking one, the last attempt, or the stylist
    switched off meanwhile ends the message `failed` and gives its unit back,
    once, in the same transaction (refused answers within their daily bound, *Quotas*). The worker reads the switch from its own
    cache (`apppolicy`, 15 s), so a job that starts within 15 s of the switch
    going off may still be answered; the same holds for the stylist's choice.
    The rollout is judged at admission only: a job already queued when a user
    leaves the rollout is still answered.
  - *Again* (`Retry`, `POST /api/v1/stylist/messages/{id}/retry`): only the
    user's message whose answer failed and that is its conversation's last
    (else 404 / 409); the same admission rules and a new unit; the message goes
    back to `answering` with a new job. 202 with the message.
  - *Abandoned answers* (`EndAbandoned`, the worker's periodic job
    `stylist_end_abandoned_answers`): a message still
    `answering` 10 minutes after it was sent or retried, with no job that can
    still run, ends `failed` with its unit back.
  - The list shows the 50 latest changed conversations with their last message;
    a conversation shows its newest 1000 messages, oldest first, each user
    message with its `replyState`.
- **Colour profile** (`color.Service`, `/api/v1/color-profile`), off unless
  `LOOKLY_COLOR_PROFILE_ENABLED` and the admin's switch both say on
  (`docs/ai/color-profile.md`): a selfie (JPEG, PNG
  or WebP, at most 8 MB, shortest side at least 256) becomes a canvas in memory
  (`imaging.Processor.Canvas`: upright, within 320 pixels, on grey), is analysed by
  `color.AnalyzeCanvas` (color-analysis-v2: deterministic, no model, no network) and
  dropped; each analysis counts against the day's (`color_analysis`, 10 a day; a file
  its header refuses is not counted; given back when it was not made or not stored;
  over it `429 AI_QUOTA_EXCEEDED`); nothing of the picture is stored or logged. The result
  replaces the user's one profile and the user profile points at it, with the skin
  tone, undertone, hair and eye colour, in one transaction. Refusals:
  `PHOTO_QUALITY_TOO_LOW` (with the reason), `SKIN_NOT_VISIBLE`, `INVALID_IMAGE`,
  `IMAGE_DIMENSIONS`. DELETE removes the profile and those values.
- **AI content reports** (`aireports.Service`, `POST /api/v1/ai-reports`, R4,
  `docs/plan/R4.md`): a user reports a stylist answer, the stylist's choice, a saved
  outfit whose explanation is the stylist's, or the colour profile, with one of four
  reasons and a note of at most 500 UTF-16 code units (trimmed; only spaces is none; no
  control character but the line break). The report names a server object, never text
  from the app: the server finds the object among the user's own (one `NOT_FOUND`
  message for anything else) and stores a copy of what the user saw in `AiReport.content`
  (the answer and the question before it; the choice's text, occasion and time; the
  outfit's explanation, name, source and question; the colour result's 12 values), so
  the admin's view outlives the day-old choice text and a deleted outfit or profile.
  - *One report per AI text per user*: the subject key (`AiReport_subject_key`, user,
    subject kind, subject id and, for the colour profile, the analysis time, `NULLS NOT
    DISTINCT`). A saved outfit's subject is the answer or choice its text came from, so
    both share one report. A repeat answers 200 with the stored report and counts
    nothing.
  - *Limits*: 10 new reports an hour and 20 a Tashkent day per user, counted from the
    user's own rows under the user's row lock (so two reports at once are counted
    once); past either, `RATE_LIMITED` with `Retry-After` until the earliest moment a
    new one would pass. Repeats and refusals do not count. No AI is called and the AI
    switches do not apply.
  - *Marks*: the save marks an outfit's explanation as the stylist's
    (`Outfit."stylistSource"`, `"stylistSourceId"`) when it comes from "Obraz sifatida
    saqlash" or names a done choice (`pickId`) whose text it equals; the migration marked
    the earlier ones saved from answers. Conversation messages, the outfit page and the
    colour profile carry `reported`; the outfit page carries `explanationByStylist`.
  - The log line `ai content reported` holds the report's id and kind only.
  - The body's `id`, like a save's `pickId`, may not hold U+0000 (`VALIDATION_ERROR`).
- **Client error reports** (`clienterrors.Service`, `POST /api/v1/client-errors`, no
  session): 1 to 10 reports per request, each one `client error` line in the log at
  level ERROR, its texts scrubbed (e-mail addresses, Bearer values, JWTs, URL queries,
  long opaque values, Uzbek phone numbers with or without +998; ids in the route as `:id`) and redacted again as the Next.js log
  did; each report is also stored without its stack in `ClientError` for the admin
  panel's error statistics (P1.3, `clienterrors.Records`; a failed write is logged and
  the request still succeeds), deleted after 90 days by the cleanup. Limits: 30
  requests in 10 minutes per address (when the
  address is known), 300 for everyone. `GET /api/v1/openapi.json` serves the contract
  as it is (a copy in `internal/httpapi/contract`, kept by `scripts/generate.sh`).
- **Support contacts** (`appsettings.Service`, `GET /api/v1/app/support`, no session,
  `Cache-Control: no-store`): `{email, telegram, faqUrl}` for the app's "Ilova haqida
  va yordam" screen, read from `AppSetting` (`support.email`, `support.telegram`,
  `support.faqUrl`) at every request, so the owner's edits in the admin panel (B8)
  show at once. Each value is checked when it is read: an address (the registration
  pattern, at most 254 characters), a Telegram username without `@`
  (`^[A-Za-z0-9_]{5,32}$`; the app opens `https://t.me/<username>`), an absolute
  https URL with a host and no user or password, printable ASCII, at most 2048
  characters. A missing row, or a stored value that fails its check, is `null`; the
  failing key (never the value) is logged at WARN. An app below the minimum version
  gets `426 APP_UPDATE_REQUIRED` here as on every route not exempt.
- **Store links** (`GET /api/v1/app/landing`, no session, no version check,
  `Cache-Control: no-store`): `{googlePlay, appStore}` for the website's landing page,
  read from `AppSetting` (`store.googlePlayUrl`, `store.appStoreUrl`); each must be an
  https URL as above whose host is exactly `play.google.com` or `apps.apple.com`, its
  path starting with `/` right after the host (the contract's pattern), or it is `null`. A Super Admin edits these, the support contacts and the AI budget with
  `admin.SettingsService` (B8.6): each value is checked with `appsettings.Valid`, the
  rule the reading applies, and every changed value is audited.
- **The mobile app's version policy and maintenance mode** (P0,
  docs/plan/P0-app-policy.md): `AppSetting` keys `app.*` (the released version, its
  build and notes; per platform the minimum, force update and release status) and
  `maintenance.*`, with the store links above. `appsettings.PolicyFrom` reads them
  (an invalid value is ignored and named; a force update that cannot hold refuses
  nothing). The gate reads them from `apppolicy.Cache`: an in-process snapshot read
  again after 15 seconds, at once after a save (`SettingsService.AfterSave`), the
  last good one kept when a read fails, nothing enforced before the first good read;
  a change of state is logged once and shown in Tizim holati. A mobile request that
  names a platform (`X-Lookly-Platform`) is held to that platform's enforced minimum,
  one without to `LOOKLY_MIN_APP_VERSION`; while maintenance is active, a mobile
  request on a route that is not exempt gets `503 MAINTENANCE` with `Retry-After`.
  A save of these values is also checked against the stored ones under the settings'
  lock (the rules V5–V12), and refused with the field when it would break one.
- **Admin sign-in** (`admin.Auth`, B8.2): the e-mail and password (bcrypt; an
  unknown, disabled or invited e-mail costs the same bcrypt work against a decoy
  hash and gets the same answer), then the authenticator's code (RFC 6238, 6 digits,
  one step either side, compared in constant time; each step used once). The secret
  is sealed with AES-256-GCM under a key derived from `SESSION_ENC_KEY` and bound to
  the admin's id. Failures count against `SignInPerEmail` and `SignInPerAddress`; the
  sign-in's token is replaced when the code is accepted. Sign-in, sign-out, a password
  change and the authenticator's set-up are audited.
- **Users** (`admin.Service` list and card, `admin.UserActions`, B8.3): the list and
  the card are counts and dates only (no picture, storage key, wardrobe item, message
  or birth date; a test scans every admin read in the contract for seeded private
  values). Opening a card is audited in the read's transaction. A block (both roles)
  ends the user's session families with the reason `blocked` and marks the user in
  one session-protocol transaction; an unblock (both roles) lifts the mark. A deletion
  (Super Admin) needs the user's e-mail typed and a fresh authenticator code, both
  checked in the deletion's transaction with the admin's row locked (which must still
  be an enabled Super Admin's), and reuses the account deletion. Each action counts
  against `UserActionsPerAdmin` and is audited in its own transaction.
- **AI content reports** (`admin.AiReports`, `/api/admin/v1/ai-reports...`, both roles,
  R4): the list (25 a page, newest first, open by default, reviewed or all, by kind,
  with the total, read in one snapshot) carries the user's e-mail or number, the
  reason and whether there is a note, never the note or the content. Opening one report
  (`GET .../{id}`) is the panel's **one named exception to its privacy rule**: it shows
  the note and the copy of what the user sent for review, and is audited
  (`ai_report.opened`) in the read's transaction, so a report whose opening cannot be
  written is not shown; the privacy scan of every admin read names this operation as
  its only exception. The review (`POST .../{id}/review`) marks the report once
  (`ai_report.reviewed`), at the database clock; a repeat by any admin keeps the first
  mark and writes nothing, and its answer is the row and the mark without content. Reviews count
  against `AiReportReviewsPerAdmin` (120 an hour per admin, a 404 and a repeat
  included). The entries' target is the user and their details the report's id and
  kind only. The reviewer's e-mail shows while their admin record exists.
- **Dashboard and statistics** (`admin.DashboardService`, `admin.StatisticsService`,
  B8.5): counts per period (today, 7 or 30 Tashkent days) with the period before, from
  the rows' creation times, `UserActiveDay` and `OutfitGeneration`; wardrobe and outfit
  figures are aggregates without personal identifiers.
- **AI centre** (`admin.AICentreService`, B8.4): the AI call records (`AiCall`, one per
  call: feature, provider, model, outcome, error code, time taken, tokens, cost; no
  user text) by period, part and model, the last 20 failures, this month's cost
  against the budget, and the server's AI settings (keys only as set or not, prompt
  versions, daily limits). The worker's `ai_budget_check` e-mails every active Super
  Admin once a month per threshold when the month's cost reaches 70% and 90% of the
  budget (reaching 90% at once sends the 90% warning only; `admin/budget_warning.go`).
  P1.2 adds each part's median and 95th-percentile time of its successful calls and the
  period's failed calls per part, outcome and error code (at most 10).
- **Feature switches** (P1.4, `PUT /api/admin/v1/settings/features`, Super Admin): four
  `AppSetting` booleans (`features.*`, on unless stored as `false`) read with the app
  policy through `apppolicy.Cache` (15 s, refreshed after a save, fail-open). The
  colour profile is the exception, fail-closed: it is on only while stored as `true`
  and the server's `LOOKLY_COLOR_PROFILE_ENABLED` is 1 (`Cache.ColorProfileAllowed`);
  without the flag it is stored and shown as off, whatever is
  sent, and it goes off while the settings cannot be read. The stylist chat refuses new requests, and
  the colour profile every request but DELETE, with `FEATURE_DISABLED` (503) while
  off; the vision analyzer and the outfit ranker take an
  `ai.Allowed` (the cache's `VisionAIAllowed`, `OutfitAIAllowed`) and, when it says no,
  use their non-AI path with the reason `admin_disabled`. `GET /api/v1/app/version`
  sends `features`. `AdminSettings.features` also shows the server's own AI switches.
- **SMS service** (`admin.SMS`, `sms.Gateway`, `docs/plan/SP-sms-panel.md`): `/api/admin/v1/sms`
  shows what sends the SMS and connects the owner's gateway with its key and a daily limit
  (a Super Admin with a fresh code), `/sms/disconnect` removes it and `/sms/test-message` sends
  one real SMS. The key is sealed in `SmsGateway` (package `sealing`, as the bot's token) and
  is in no answer, log or audit entry. `sms.Gateway` is what `accounts` asks for the sender and
  the limit of each code: the panel's gateway, else the server's provider; read at most every
  15 seconds and at once after a change; a key that cannot be opened sends nothing.
- **Telegram bot** (`admin.Telegram` and `internal/telegram`, TG1, ADR 0026,
  `docs/plan/TG-telegram-bot.md`): `/api/admin/v1/telegram` shows the bot and connects
  (`PUT`), `/disconnect` removes it (both Super Admin with a new authenticator code),
  `/webhook` asks Telegram how it delivers, `/test-link` and `/test-message` try the bot in
  the admin's own chat. An admin has 30 of these an hour, and 120 of `/webhook`; the bot
  answers a chat at most 20 times in 10 minutes. `LOOKLY_TELEGRAM_API_URL` points the client
  at a stand-in, outside a deployed server only. The token is sealed in the one row of
  `TelegramBot`. A failure at Telegram is `TELEGRAM_UNAVAILABLE` (503). Telegram posts
  updates to `/api/v1/telegram/webhook`, which has no session: the secret in its header is
  the proof. It is exempt from the app's version and maintenance gates. Each update's number
  is kept in `TelegramUpdate` for two days, so a repeat does nothing. `/sign-in` turns the
  sign-in through the bot on and off, `/notifications` its notifications (TG3).
- **Payment ways** (`admin.PaymentKeys` and `internal/payments`, PX, ADR 0027,
  `docs/plan/PX-payment-keys.md`): `PUT /api/admin/v1/payments/keys/{click,payme,payx}` connects
  a way with its cabinet's keys and `/disconnect` removes them (Super Admin with a new
  authenticator code, 30 an hour); `GET /payments` says how each is connected. The keys are
  sealed in `PaymentKeys` and read for every payment; they stand in front of the settings'.
  PayX posts to `/api/v1/payments/payx`, signed; the server then asks PayX itself. The worker's
  `payx_check` asks every minute about invoices still open.
- **Insights** (`admin.InsightsService`, P1, `docs/plan/P1-admin-insights.md`):
  `GET /api/admin/v1/analytics` (the last 30 Tashkent days: active users today, in 7 and
  30 days and the stickiness from `UserActiveDay`; eight weekly sign-up cohorts and who
  came back after 1, 7 and 30 days; web and mobile users from the sessions created in
  the 30 days and their family's `clientType`; the new accounts' first steps) and
  `GET /api/admin/v1/client-errors` (the stored `ClientError` reports of a period:
  totals with the period before, per platform and app version, a series, the 20 most
  frequent groups). Both roles; counts only, read in one snapshot.
- **Audit log** (`admin.Service.Audit`, `GET /api/admin/v1/audit`, both roles, B8.7b):
  50 entries a page, newest first, with the total and every admin for the filter, read
  in one snapshot; filters by admin, action, period (named, or custom Tashkent days)
  and a target's whole e-mail (lowercased, so the label index serves it). The maker's
  kind (`admin`, `command`, `server`, `unknown`) is taken from the entry's admin and
  action, never from its e-mail text. Reading the log writes nothing.
- **System status** (`admin.SystemStatus`, `GET /api/admin/v1/status`, both roles,
  B8.7c): the database ping (2 s limit), the image storage check
  (`storage.CheckOf`: the local directory is written to, the R2 bucket asked for one
  object; kept 60 s; one check at a time that every request waits for, run on its
  own so a request that goes away stops waiting without cutting it short; a storage
  that does not answer in 10 s is down, and is not called again until that call
  ends; a failed ping or check is logged with its cause), and one
  snapshot of River's leader and jobs, the last 15 minutes of OpenAI call records and
  goose's last applied migration. River's and goose's tables are not in the
  migrations, so `internal/store/foreign` declares the columns read, for sqlc only;
  the integration tests run the queries against the real tables. The scheduled jobs
  and their intervals come from `jobs.Scheduled`, built from the same list River
  schedules. Without River's tables (before River's migrations, which `lookly
  migrate` runs) the request fails with 500. The thresholds are in `docs/plan/B8.md`
  (Tizim holati).
- **Admins** (`admin.Accounts`: List, ChangeRole, Disable, Enable, ResetTwoFactor;
  `/api/admin/v1/admins...`, Super Admin only, B8.7d): the list and the changes to
  another admin (`admin.Accounts`). Each change counts against `ChangesPerAdmin`
  with the settings saves, locks the acting admin and the admin acted on in id
  order, refuses an acting admin who is no longer an enabled Super Admin (403) and
  any change on oneself (409), ends the sessions on a role change either way, a
  disable and a 2FA reset (pending sign-ins included), ends the invite link on a
  disable, and writes its audit entry in
  the same transaction. Since only an enabled Super Admin acts and never on
  themselves, the last one cannot be disabled or demoted.
- **Invites** (`admin.Accounts.Add`, `ResendInvite`; `admin.Auth.AcceptInvite`;
  B8.7e, decision D2): adding an admin creates them with no password and queues
  `admin_invite_mail` in the same transaction; sending again ends the earlier link
  at once and queues another. Both run as the changes above (limit, locks, an
  enabled Super Admin) and are refused while the server sends no mail. The worker
  makes the link: 32 random bytes, only their SHA-256 in `inviteHash`, 24 hours in
  `inviteExpiresAt`, `<site>/admin/invite#token=…`. `POST /api/admin/v1/auth/invite`
  (public, `InvitePerAddress`, or `InviteShared` without an address) finds the admin
  by the hash (unexpired, no password,
  enabled), hashes the password outside the transaction, then locks the row and
  checks the link again, sets the password, clears the invite, makes a pending
  authenticator and starts an enrolment sign-in that `/auth/code` finishes.
- **Monitoring** (`ai.Monitor`): the events `ai.call`, `ai.request` and `ai.quota`,
  one JSON log line each, the event's name as the message. Every event passes a
  whitelist per event: only known fields of the right kind, and a text only when it is
  a short lowercase code, so that no prompt, answer, address or id can be written even
  when a caller passes one by mistake. `lookly ai-monitor` (`internal/aimonitor`) aggregates
  the lines.

## Process

- `lookly serve` validates the configuration, opens the pgx pool (lazily: the server
  starts while the database is down, and health reports it; every connection runs in
  UTC, so a cutoff from `atlas_now()` never moves with the server's time zone), and
  serves with these
  limits: header 5 s, read 30 s, write 60 s, idle 120 s, headers ≤ 16 KB. SIGINT or
  SIGTERM stops accepting connections and lets running requests finish within
  `LOOKLY_SHUTDOWN_GRACE`. After it, the remaining connections are closed, which cancels
  their requests. A second signal exits at once (130). Exit codes: 0 clean, 1 runtime
  failure or requests cut off, 2 usage or configuration error.
- `lookly worker` runs the background jobs (River) with the same configuration; on a
  signal it stops River within the grace period and cancels jobs still running after
  it. It refuses to start without River's tables and without the storage directory.
- `lookly serve` queues jobs (password reset, account deletion) and so needs River's
  tables too. It starts without them, as it starts without the database; until they
  exist those two operations answer 500 and the log says to run `lookly migrate river`
  (`lookly migrate` makes them too).
- `lookly migrate` brings a database to the newest schema (B7.3): the application's
  tables (`migrations.Migrate`: on an empty database every Go migration; on one Prisma
  made, with every migration of `migrations.PrismaHistory` applied and none failed, the
  baseline recorded as applied in goose's table and the later ones run; anything else,
  tables without a history or a Prisma history that is not exactly that one, refused
  with nothing changed), then River's. Runs at the same time wait for each other (an
  advisory lock on a connection outside the pool). It reads only `LOOKLY_ENV`,
  `DATABASE_URL`, `LOOKLY_DB_MAX_CONNS` and `LOOKLY_LOG_LEVEL`. `lookly migrate river`
  does River's part alone (idempotent). Against a shared or production database only
  with the owner's approval of the deploy.
- `lookly health` requests the local `/api/health` and exits 0 only on 200. The image is
  distroless (no shell or curl), so this is its Docker `HEALTHCHECK`.
- `GET /api/health` pings the database within 2 s: 200 `{status: ok, database: ok,
  version}` or 503 `{status: degraded, database: unreachable, version}`, `Cache-Control:
  no-store`. This was the Next.js behaviour.
- The version is stamped at build time (`-ldflags -X lookly/internal/app.version=…`,
  the image's `--build-arg VERSION`); `dev` otherwise. `deploy/compose.sh` passes the
  checked-out commit (`LOOKLY_VERSION`); a plain `docker compose` build is `dev`.

## Deployment notes

The stack and its runbook: `docker-compose.yml`, `deploy/`, `docs/deploy/staging.md`.

- goose keeps its version table (`goose_db_version`) in `public`, beside Prisma's
  `_prisma_migrations` on a database Prisma made (B7.3: kept, so the database still
  shows where it came from; no table of the application is changed by the recording).
- `lookly worker` writes a heartbeat (the one `WorkerHeartbeat` row) every 30 s once its
  River client has started, from a goroutine apart from River (P0-A). Its container's
  health check, `lookly health --worker`, fails when that row is missing or older than
  120 s. Healthy proves only that the worker process is alive and writes to the
  database, not that River fetches and runs jobs: if River loses the database it logs
  errors but keeps running, and the admin panel's system status (the leader's lease and
  the scheduled jobs' last runs) shows that. Compose restarts the worker when it exits,
  not when it is unhealthy; watch its log (`deploy/compose.sh logs worker`)
  (`lookly ai-monitor`, B7.8, reads the AI events only).
- Deploy order: `lookly migrate` before `serve` and `worker`. The worker needs the
  storage volume mounted at `STORAGE_LOCAL_DIR` (read-write), the mail settings and
  `PUBLIC_BASE_URL`; the server needs the same mail settings (it answers 503 on a reset
  request when mail is disabled).
- Account deletion relies on the schema's cascades. The foreign keys of the wardrobe's
  child tables have their indexes since the migration `20261126000000_wardrobe_child_indexes`
  (`WardrobeImage.wardrobeItemId`, `OutfitItem.outfitId`, `OutfitItem.wardrobeItemId`); it
  has to be run on every deployed database (owner's go-ahead). `AiConversation.userId`
  still has none (porting.md): a Go migration adds it with the first stage that lists
  conversations at scale.
- The storage sweep compares the storage with the worker's database. Stop the worker
  while a database is restored or replaced: against an older copy, the files uploaded
  since look like orphans. The sweep refuses to remove anything when the database holds
  no image row at all or when it finds more orphans than it may remove (see
  `STORAGE_SWEEP_MAX_REMOVALS`), and fails its job (`storage sweep failed` in the log)
  until somebody has looked.
- GeoIP (B10, ADR 0017): until a database file is mounted and `LOOKLY_GEOIP_DB` names
  it, `GET /api/v1/app/language` answers null and the app falls back to the device
  language. Choosing the data source, its licence, attribution and updates is the
  owner's decision (`docs/deploy/staging.md`).
- Mail: choose the provider, create its account and set SPF and DKIM for the sender's
  domain (owner). Send the first message on staging with the owner's approval; nothing
  here was verified against a real provider. The privacy policy names the provider.

- Docker stops a container after 10 s by default; `LOOKLY_SHUTDOWN_GRACE` is 20 s, so
  the API and the worker have `stop_grace_period: 25s` in `docker-compose.yml` (keep it
  at the grace plus 5 s if the grace changes).
- `DATABASE_URL` is pgx's: URL options pgx does not know (Prisma's `schema`,
  `connection_limit`, `pgbouncer`) pass the check, but PostgreSQL refuses them when pgx
  forwards them, and health then shows 503.
- The runtime base image is pinned by digest. The build image
  (`golang:1.26.12-bookworm`) is pinned by tag only: Docker Hub rate-limited the digest
  lookup in the B0 session. Pin it by digest before the first production image.

## Database

Since B7 the Go service owns the schema (ADR 0007): `lookly migrate` applies its
migrations. Prisma changed the schema until then; its migrations are kept as test data
(`apps/api/testdata/prisma/migrations`, from e57764f, the last commit with
`apps/web/prisma`) so the tests can build a database Prisma made.

- **Migrations** (`apps/api/migrations`, goose v3, embedded in the binary):
  - `00001_baseline.sql` equals the Prisma schema up to
    `20261126000000_wardrobe_child_indexes`, including the two `SystemMarker` rows.
  - It was produced from the Prisma migrations by `scripts/make-baseline.sh` (removed
    in B7.6 with Prisma; in git history at e57764f); it is never edited and has Up only.
  - On a database Prisma made, `lookly migrate` records the baseline as applied (not
    run) and runs the later migrations (B7.3).
  - The migrations after the baseline have Up and Down; Down is never run in
    production without a fresh backup and the owner's approval (ADR 0007).
    `00002_app_setting.sql` adds `AppSetting` (key, value, `updatedAt` timestamptz),
    the settings the admin panel edits (B8), seeded with `support.email` and
    `support.faqUrl`. `00003_birth_date_guardian_consent.sql` (B9, brought forward on
    2026-12-03) adds `User."birthDate"` (`date`, null; a CHECK holds it to 1900-01-01
    or later) and `LegalConsent."guardianConsent"` (`boolean`, not null, default false:
    the consents recorded before it confirmed being 18 or older instead).
    The admin panel (B8) adds `00004_admin.sql` (`AdminUser`, `AdminSession`,
    `AdminAuditLog`, `AiCall`, the user's block mark), `00005_ai_call_failures_index.sql`
    (the AI centre's last failures), `00006_outfit_generations.sql` (`OutfitGeneration`:
    when, whose, the occasion and how many candidates; no text),
    `00007_dashboard_indexes.sql` (the period counts), `00008_active_days_saved_at.sql`
    (`UserActiveDay`, one row per user and Tashkent day; `Outfit."savedAt"`) and
    `00009_feedback_index.sql`. R4 adds `00018_ai_report.sql` (`AiReport`, deleted
    with its user; the outfit's stylist mark and its backfill). Accepted: `Outfit` is
    locked during the backfill (ACCESS EXCLUSIVE until the commit); fine at today's data
    size. Each migration's header says what it adds and why.
- **Schema equality**: `migrations/schema_integration_test.go` applies Prisma's
  migrations (the test data above; `prisma_history_test.go` holds them to
  `PrismaHistory`) and the Go baseline to two fresh databases and compares their catalogs:
  - tables and columns (type, nullability, default);
  - constraints, indexes, functions, triggers and types;
  - the marker rows.

  Any difference fails CI and names the object. A second test holds the newest schema
  to the baseline plus exactly the objects and rows the later migrations declare, so a
  new migration lists what it adds there.
- **Queries** (`internal/store`, sqlc v1.31.1): SQL in `internal/store/queries/*.sql`,
  typed Go generated over the migrations (and `internal/store/foreign`, the columns
  of River's and goose's tables the system status reads) and committed
  (`scripts/generate.sh`).
  Timestamps are Prisma's `timestamp(3)` without time zone holding UTC: `time.Time` in
  UTC. Nullable columns are pointers. Times that decide security or retention are
  compared with the database clock `atlas_now()`, as the Node session protocol did.
- **Jobs** (`internal/jobs`, River v0.51.2): tables in the schema `river`, which Prisma
  did not manage, so it neither showed them as drift nor dropped them. `lookly migrate
  river` creates them. `lookly worker` runs the queue; it refuses to start without the
  tables or when the database cannot be reached (it says which, and gives the server's
  SQLSTATE, never the user, database or host). Periodic jobs run on the elected leader
  only.
- **Cleanup** (`internal/maintenance`, a periodic job: hourly and at every worker
  start; at most 3 attempts per run). It runs as one read-committed transaction with
  `lock_timeout` 5 s. Its locking follows the session protocol, so a refresh or a
  revocation racing it cannot deadlock (both cases tested):
  - it locks the dead families first, in id order, before any of their sessions;
  - session rows of live families (stale ciphertexts, old rotated rows) are taken with
    `SKIP LOCKED`: a row someone else holds is left to them or to the next run.

  Runs are not serialised: a job left "running" by a killed worker never blocks the
  next one, and several cleanups at once are safe (tested). It applies the manual Node
  script's rules
  (`docs/architecture/sessions.md`, Operations):
  - successor ciphertexts: cleared after 60 s;
  - rotated sessions and families dead for 30 days: deleted;
  - reset links: deleted once expired.

  It also deletes active days older than 62 Tashkent days (B8.5, the dashboard's
  active users), the admin panel's old records (B8.7: audit entries after 2 years, AI
  call records after 13 months, client error reports after 90 days (P1.3), AI content
  reports a year after their review (R4; open ones stay until reviewed), admin
  sessions 30 days after they were revoked or
  expired, the sessions with `SKIP LOCKED`, every cutoff on the UTC clock), clears the
  stylist's ended outfit choice from generation records older than a day (B12 part 2,
  `docs/ai/privacy.md`), deletes SMS and e-mail codes a day after they expired (B9) and the
  numbers of Telegram updates after 2 days (TG1), attempts to sign in through the bot, or to link in the profile, once they
  expired (TG2, TG3), the bot's notifications a week after they were over (TG3), the codes of a proof an hour after they expired and
  the mails about a changed way to sign in that could not be sent in a day (AP), and deletes expired idempotency keys, weather cache rows and ended rate-limit windows (last, and with
  `SKIP LOCKED`, so a sign-in never waits long for a bucket and the two cannot
  deadlock; tested). Consent records and quota history are never deleted. Each run
  logs its counts (`cleanup done`). A busy table makes the run give up and retry,
  instead of blocking sign-ins. Orphaned media files are the storage sweep's
  (`storage_sweep`, above).

## Tests and CI

- Handlers are tested over `httptest` through the real router and middleware. Every
  response body is validated against the contract (`internal/contracttest`: JSON Schema
  2020-12, ECMAScript regex; ADR 0008).
- Integration tests carry the build tag `integration` and need `LOOKLY_TEST_DATABASE_URL`
  (a PostgreSQL 16). They fail, never skip, when it is missing.
- CI job `api` does the following:
  - checks the generated code, `gofmt`, `go vet`, staticcheck v0.8.2 and govulncheck v1.9.0;
  - runs `go test -race -tags integration,nodynamic ./...` against a PostgreSQL 16 service
    (`nodynamic` on every build and test: the WebP encoder is the transpiled one, never
    a libwebp of the machine; ADR 0009);
  - builds the binary.

  The `docker` job builds the images, starts the whole stack of `docker-compose.yml`,
  runs `deploy/check-stack.py` through Caddy and validates the server overlay and the
  Caddyfile.
- **E2E** (CI job `e2e`, all against Go since B7.6): the browser suite
  (`apps/web/playwright.config.ts`) runs the website's production build with the Go
  server and worker behind `apps/web/e2e/go-front.mjs`, a test-only proxy that sends
  everything under `/api/` to Go and the pages to Next.js, as Caddy does;
  `apps/web/e2e/go-worker.mjs` runs `lookly migrate river` and the worker, which writes
  the reset mails to the outbox the specs read. The API journeys
  (`apps/web/playwright.api.config.ts`) drive the Go server as the phone does, every
  answer checked against the contract. Until B7.6 the browser suite also ran a "Go
  mode" against the Next.js server, comparing both (git history at e57764f). Locally:

  ```bash
  cd apps/api && go build -tags nodynamic -o /tmp/lookly-e2e ./cmd/lookly
  cd ../web && E2E_GO_BINARY=/tmp/lookly-e2e e2e/run-local.sh
  ```
