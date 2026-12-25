# Google refund of an older order: which Premium it takes away

Status: **option A accepted by the owner as the interim policy for the launch
(2026-12-24); not the final business decision.** Raised with the Google refund fix on
`claude/google-refund-fix`. This is a policy question, not a defect: the code does what is
described under "Today", and that behaviour is pinned by tests. Option B is to be
reconsidered once exact refund data from Google Play exists.

## The case

A Google Play subscription is one purchase token that renews month after month; each paid
month is a separate Google order. Google can refund (void) one order of it: a refund the
team grants in Play Console, a refund Google grants on the user's request, or a chargeback
from the user's bank. The refund can be of the month that is running now, or of an earlier
month the user has already had.

Example: the user pays for October, November and December. In December Google refunds the
October order. The user has paid for December and still has the subscription.

## Today

- The voided-purchase notification is read for its purchase token and product type only
  (`apps/api/internal/stores/service.go`, `VoidedPurchaseNotification`). Which order was
  refunded is not read or compared.
- Any refund of a subscription revokes the grant of that purchase token at once: Premium
  ends now, renewal is shown off, the history records `refunded`
  (`docs/plan/B11.md`, "Refunds per store", "Which later word clears a Google refund").
- Premium comes back only with the purchase's next paid period (the next renewal, or the
  recovery from hold). A refund of a purchase Google has ended (`EXPIRED`) is final for it.
- So in the example the user loses Premium in December although December is paid, and gets
  it back at the January renewal, if Google renews.
- The user's other purchases (another Google token, an App Store subscription, a website
  payment) are never touched.

## Options

| | Rule | For | Against |
|---|---|---|---|
| A (today) | Any refund of the subscription ends the current Premium period until the next paid period | No path gives Premium for money returned; simple; already built and tested | A user who paid for this month loses it when an older month is refunded; may bring support tickets and bad reviews |
| B | Read the refunded order id; end Premium only when it is the order of the period running now. A refund of an older order is recorded in the history (and shown on the admin user card) but keeps the current period | Fair to the user who paid for this month | Needs a code change, tests, and checking against a real Play account how Google names the order of each period (renewal orders carry a `..0`, `..1` suffix); a refund of an older month is then money lost to us |
| C | As B, and a refund of an older order also shortens the current period by the refunded month | Money and access match | Most complex; users see Premium end on an unexpected date; hard to explain |

## Notes for the decision

- How often it happens is not known yet: real payments are off, so there is no data.
  Refunds the team grants in Play Console are usually of the latest order.
- A chargeback is decided by the bank, not by us; Google passes it on as a voided purchase.
- Whatever is chosen, the admin user card already shows the `refunded` history entry, so
  support can see what happened.
- This note is about Google only. An App Store refund notification names its transaction;
  how a refund of an older Apple transaction is treated is not reviewed here.

## Recommendation

Keep A for the first paid launch (it is built, tested and never gives Premium for money
returned) and decide on B once the first months of real refund data exist. If the owner
prefers B now, it is a separate slice: code, tests against real PostgreSQL, and a check on
a Play test account before real payments are turned on.
