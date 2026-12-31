# 0023. Payments are on for an audience, and a store's test purchase belongs to a test account

- Status: accepted
- Date: 2026-12-27
- Decided by: the owner (H1 decision D6; Phase 2 started 2026-12-27); recorded by the H1 Phase 2 work
- Amends: ADR 0018 and 0019 (what "payments are on" means; test purchases in production)

## Context

Apple's and Google's reviewers buy with **test** purchases (Apple's Sandbox, a Google Play
licence tester) in the released app, which talks to the production server. That server
refused every test purchase, so a review of Premium would have failed. Taking them from
anyone would give free Premium to whoever has a Sandbox or licence tester account.

Separately, the first real payment must be tried by the owner alone, while the payments
switch had two positions: nobody or everybody.

## Decision

- `payments.audience` replaces the on/off setting: `off` (the default, and the meaning of
  any unknown or unreadable value), `listed` (the test accounts) or `everyone`. Staging
  refuses to save `everyone`, and counts a stored one as `off` (the panel says so).
- `payments.testAccounts` lists up to 20 user ids. A Super Admin saves both settings;
  each change is in the audit log, without contact details.
- **One question decides everywhere:** are payments on for this account? Prices, locks,
  limits, the trial, checkout, the providers' callbacks and the stores' purchases all ask
  it. An account outside the audience is served exactly as with payments off. An order is
  decided by its own user, whoever calls.
- **A test purchase is taken only from a test account** that payments are on for, on every
  server. What makes it a test is the store's own answer: the `environment` inside Apple's
  signed transaction (verified to the same pinned root), or `testPurchase` in the answer of
  Google's API. Nothing the app sends is believed.
- A grant records its environment (`Subscription.environment`, migration 00023). A test
  grant counts as Premium only while its account is listed, is left out of the admin
  panel's numbers and is marked there. A purchase is unique per store **and environment**,
  so a test purchase can never change a real one with the same id.
- The admin panel names test accounts by a masked contact. Their ids come from the user
  card. On the website a test account signs in at `/premium?signin`; the ordinary page
  shows no sign-in while Premium is not on sale to everyone.

`LOOKLY_APPLE_ENVIRONMENT` keeps its meaning: `Sandbox` still stops a production server.

## Consequences

- The stores can review Premium on production, and the owner can make the first real
  payment, before anyone else sees a price.
- A test account gets Premium free of charge as often as it likes. The list is therefore
  the thing to guard: a Super Admin only, 20 accounts, audited, and leaving the list ends
  the Premium of a test purchase: at once in the process that saved it, within 15 seconds
  in the others, and while the settings cannot be read the last list read still holds.
  A trial the account started is its own and runs to its end, as for anyone.
- Before each review somebody must check that the reviewers' account is listed
  (`docs/release/mobile-release-readiness.md`). *Changed by ADR 0028 (2026-12-31): the
  reviewers' demo accounts cannot be listed and cannot buy; how a review of Premium is done is
  decided before payments are turned on in a store build.*
- `GET /api/v1/billing/plans` now depends on who is signed in, so the website asks for the
  user first and for the plans again after a sign-in or sign-out.
- The payment tests cover every combination of audience, listed or not, store environment
  and server environment (`payment_gate_matrix_integration_test.go`).

## Alternatives considered

- **Take test purchases from everyone in production.** Anyone who gets hold of a
  tester's account would have free Premium, and test sales would mix with real ones.
- **A second server for reviews.** The reviewed app is the released app, which knows one
  address; a build for a review server would not be what users get.
- **Open sales to everyone for the length of a review.** Real users would see and pay for
  Premium before the owner opens sales.
- **An environment variable with the accounts.** A change would need a deployment, would
  not be audited, and the owner could not do it.
