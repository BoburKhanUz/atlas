# Lookly security checklists

Answer each item yes/no for the areas a change touches. A "no" is a finding.

## Sessions and authentication

- [ ] Passwords hashed with bcrypt cost ≥ 12 (older hashes re-hashed after login); passwords over 72 bytes rejected when set or changed, never at login.
- [ ] Login and reset answers do not reveal whether an email exists (same message, similar timing).
- [ ] Rate limits are per IP and per account, counted on failures, stored durably, and cannot lock out other users.
- [ ] Access tokens: fixed algorithm (HS256), issuer and expiry checked, `none` refused; the session row is checked on every request so logout and deletion take effect at once.
- [ ] Refresh rotation follows `docs/architecture/sessions.md`; reuse after the grace window revokes the family; vectors in `docs/api/client-recovery-vectors.json` pass.
- [ ] Reset tokens are random, single-use, short-lived, stored hashed; using one revokes all sessions.
- [ ] Account deletion removes the user's rows and files, and nothing keeps working with the old tokens.

## Uploads and media

- [ ] Body size limited while reading (`http.MaxBytesReader`), not only by `Content-Length`.
- [ ] File type decided from decoded content, not the name or the client's MIME type; only JPEG, PNG, WebP.
- [ ] Dimension and pixel-count limits checked before full decode (decompression bombs).
- [ ] Metadata (EXIF, GPS) removed from every stored variant; orientation applied first.
- [ ] Per-user upload rate and storage cap enforced.
- [ ] Storage keys are server-generated, never built from user input; no path traversal.
- [ ] Signed URLs: HMAC over key and expiry, constant-time comparison, short expiry, 404 on any failure, `Content-Security-Policy: default-src 'none'` and `nosniff` on responses.

## AI integration

- [ ] User text and stored user data reach the model only as data in a separate, structured part of the request, never concatenated into the system prompt.
- [ ] The prompt tells the model the context is data; the code does not rely on that alone.
- [ ] Model output is parsed against a strict schema and validated against the catalog and the user's own items; anything else is refused (and the quota refunded per the rules).
- [ ] Output never triggers actions, URLs, SQL or file access; it is only displayed or stored as text.
- [ ] No ids, emails or other users' data in the context; selfies are not stored.
- [ ] Prompt and output are not logged; telemetry is content-free.
- [ ] Production refuses mock providers and unknown providers at startup.
- [ ] Prompt-injection regression tests cover the stylist and outfit paths.

## Quotas and abuse

- [ ] Every AI feature charges a quota before the provider call and refunds on provider error or invalid output.
- [ ] Expensive endpoints (upload, analysis, colour profile, generate, chat) have per-user limits.
- [ ] Idempotency keys are scoped to user and route and expire.

## Web cookies and CSRF

- [ ] Session cookies are HttpOnly, Secure in production, SameSite=Lax, Path=/.
- [ ] Every state-changing request without an `Authorization` header checks `Origin` and rejects another host, whether or not it carries a session cookie (SameSite=Lax cookies are not sent on cross-site writes, so a cookie-only check never fires: a posted sign-in form would still set them). This includes public writes: sign-in, registration, password reset.
- [ ] Security headers: HSTS (Caddy), `X-Content-Type-Options`, `Referrer-Policy`, frame-ancestors none, a CSP for web pages.
- [ ] No CORS wildcard; the API serves the web app from the same origin.

## Flutter storage and transport

- [ ] Tokens only in `flutter_secure_storage`; nothing sensitive in shared preferences, logs or crash reports.
- [ ] iOS Keychain survives reinstall: clear stored tokens on the first launch after install.
- [ ] Release builds use HTTPS only (no cleartext on Android, no ATS or local-networking exceptions on iOS).
- [ ] Logged-out state wipes tokens and cached user data.

## Admin

- [ ] Separate admin role checked on the server for every admin route (tested).
- [ ] TOTP second factor; short admin sessions.
- [ ] Every admin action written to an audit log (who, what, when, target).
- [ ] Destructive actions require confirmation and are rate-limited.

## Payments and subscriptions

Code: `apps/api/internal/payments` (website orders, Click, Payme, PayX, the keys), `internal/stores` (Google
Play, App Store, their notifications), `internal/subscriptions` (grants, state, trial,
restore), `internal/config/payments.go`, `internal/httpapi/server_payments.go` and
`server_subscriptions.go`. Rules: ADR 0018, 0019 and 0027, `docs/plan/B11.md`,
`docs/plan/PX-payment-keys.md`.

- [ ] Every callback and notification is authenticated before any state changes: Click's signature and service id, Payme's `Authorization` key, PayX's signature and time (and then PayX itself is asked), compared in constant time (`crypto/subtle`); Apple's signed payload verified to Apple Root CA - G3; Google's push token checked for issuer, audience and service account (`stores/pushauth.go`). A provider whose keys are missing refuses every call.
- [ ] The amount and the order are checked against the stored order (integer tiyin) before a payment is accepted; an order of another provider, a cancelled or expired order, or a wrong amount is refused.
- [ ] The payment ways' keys typed in the panel are sealed, in no answer, log, error or audit entry, changed only by a Super Admin with a fresh code, and kept to the kind of money the server takes (`internal/payments/keys.go`, `internal/admin/payment_keys.go`); keys that cannot be opened close the way.
- [ ] A repeated or concurrent callback for the same payment gives Premium once: the order and the provider's transaction are locked in the callback's transaction, the provider's transaction id is unique, and a test sends the same callback twice at once and counts one grant.
- [ ] Callbacks out of order end in the right state: a refund before or after the purchase, a replayed older store transaction, a notification after a refund (Premium comes back only with a new period that ends after the refunded one); each order is tested.
- [ ] The payment record and the Premium change are written in one database transaction (`payments.inTx`, `pay`, `refund`; the stores' grant through `subscriptions`): no path marks an order paid without its grant, or grants without the record.
- [ ] The payments audience (admin panel, ADR 0023: off, the test accounts, everyone) is enforced for the account concerned on the server for every path that starts something new: checkout, Click prepare, Payme check/create, store purchase submit, restore and the trial; never only by hiding buttons in the apps or the website. Where a path deliberately ignores it (callbacks of orders made before payments were turned off, store notifications of purchases already recorded), that is written in ADR 0018/0019 or `B11.md` and tested.
- [ ] A store's test purchase (a Google licence tester's, Apple's Sandbox) is taken only from a listed test account with payments on for it, on submit, restore and by notification; whether it is one is read from the store's signed or fetched answer, never from the app; it gives Premium only while the account stays listed and is left out of the counts. `LOOKLY_APPLE_ENVIRONMENT=Sandbox` still stops a production server, and staging refuses `everyone` and every real purchase; tested (ADR 0023).
- [ ] A store purchase linked to another account is refused (`PURCHASE_IN_USE`) on submit and on restore; one with no or an unknown account token gives nothing.
- [ ] No purchase token, signed transaction, merchant key or authorization header is written to a log, an error message or a crash report.
- [ ] A refund or revocation (Payme cancel of a performed transaction, a store refund or revoke) takes that payment's Premium time away (tested).
- [ ] Account deletion: subscriptions and their history go with the account, payment orders stay with an empty user; a later store notification of that purchase gives nothing to anyone; the user is told that a store subscription keeps renewing until cancelled in Google Play or the App Store (check the deletion screen and the legal texts).

## Secrets and CI

- [ ] No secret in the repository (gitleaks clean), in workflow logs, or in build artifacts.
- [ ] Workflows have least-privilege `permissions:`, pinned third-party actions, no `pull_request_target` with checkout of untrusted code (zizmor and actionlint clean).
- [ ] Dependencies scanned (`govulncheck`, `bun audit` in `apps/web`, OSV); new dependencies justified.
