# 0018. Premium is bought on the website with a user sign-in; the app sells through its store

- Status: accepted; amended by 0023 (payments are on for an audience; the plans depend on the signed-in account) and 0027 (PayX, keys from the panel, sign-in with a code)
- Date: 2026-12-23
- Decided by: the owner (B11 decisions of 2026-12-23); recorded by the B11 work
- Amends: ADR 0012 (the website gains one signed-in page)

## Context

ADR 0012 made lookly.uz a landing page with no user session. B11 (docs/plan/B11.md)
adds Premium. The owner decided that Premium is sold in two ways: in the phone app
through Google Play Billing and Apple in-app purchase (the stores require their own
billing for digital goods bought in the app, and the app must not link to another
way to pay), and on lookly.uz through Click and Payme, the Uzbek payment services,
which need a page the provider sends the buyer to and back from. A payment must
name the account it pays for, so the website must know who the buyer is.

## Decision

- `apps/web` serves two more pages: `/premium` (the offer, the sign-in, the choice
  of plan and provider) and `/premium/return` (the order's state after the
  provider's page). Neither is indexed; nothing in the app links to them.
- The buyer signs in with the account's e-mail and password through the existing
  Go endpoint (`POST /api/v1/auth/login`) as a web client: the Go server sets its
  HttpOnly session cookies (`atlas_at`, `atlas_rt`, the web mode that ADR 0012 kept)
  and the page never sees a token. A phone-only account (signed in with an SMS
  code) is told to buy in the app; a phone sign-in on the website is not added.
- The checkout endpoints (`POST /api/v1/billing/checkout`,
  `GET /api/v1/billing/orders/{id}`) answer only a cookie session of a web client:
  a bearer token or the mobile client header is refused, so the app cannot open a
  website payment. The plans (`GET /api/v1/billing/plans`) need no sign-in but are
  refused to a mobile client or a bearer token in the same way, so no website price
  reaches the app; the app's generated client leaves out every billing and provider
  operation, and a website-paid Premium reaches the app only as the source `website`.
- The page sends the browser only to Click's or Payme's own https page (an
  allowlist of their hosts); the order is paid only when the provider confirms it
  to the server (the Click SHOP API and the Payme Merchant API callbacks), never
  from the return address.
- The pages call the Go API on the same origin only; the Content Security Policy
  is unchanged (`connect-src 'self'`, `form-action 'self'`).

## Consequences

- The website now holds a user session for the length of a checkout. The cookies
  are the Go server's (HttpOnly, SameSite=Lax, Secure in production); the existing
  cross-site write guard applies to the checkout.
- The browser suite tests the pages (`apps/web/e2e/premium.spec.ts`): the
  sign-in is the real server's; the plans, orders and the provider's page are
  answered by the test, because the suite keeps payments off and no provider is
  called.
- Website subscriptions do not renew by themselves (Click and Payme take a
  one-off payment); the buyer pays again for another period.
- Accounts made by a code have no password (AU): since ADR 0027 `/premium` signs in with a code
  as the app does, and keeps the password for the older accounts.

## Alternatives considered

- Sell only in the app: not chosen; the owner decided on website payments with
  Click and Payme as well (B11 decision 4).
- A token for the website kept in browser storage: refused; HttpOnly cookies keep
  the token away from page scripts.
