# 0024. Adults only, and one consent record per purpose, checked again before anything is sent

- Status: accepted
- Date: 2026-12-28
- Decided by: the owner (18 and older; separate consents, each withdrawable); the engineer
  (how they are stored and enforced)
- Amends: the owner's decision of 2026-12-03 (13 and older with a guardian's consent, an
  optional birth date)

## Context

One box covered everything: the terms, the privacy policy and, under 18, a guardian's
agreement. The data law (O‘RQ-547) treats processing by an AI service, transfer abroad and
data describing a person's body as separate questions, and a user must be able to withdraw
one without losing the account. The AI work also moved to a queue (ADR 0011): minutes can
pass between the request and the call to the provider, and a consent can end in between.

## Decision

- **18 and older, with a required birth date.** An account without one, or under 18, is held
  where an account that has not accepted the texts is held: one gate, one screen. The gate
  is the server's; no route decides by itself.
- **`UserConsent`, one row per consent given**, with kind (`ai_processing`, `cross_border`),
  version, and the time and channel of giving and of withdrawing. At most
  one row per user and kind is open; a new version's consent closes the old row as
  replaced, which is not a withdrawal. Rows are never edited otherwise or deleted, except
  with the account. When the owner of an account's address confirms it for the first time
  (AU, `docs/plan/AU-one-sign-in.md`), the server withdraws the open consents itself
  (channel `server`) and marks the acceptance of the texts as ended
  (`LegalConsent."endedAt"`), because somebody else may have given them. Those rows stay too.
- **Both AI consents are needed for every AI function**, because the only providers are
  abroad. They stay two records: were a provider in Uzbekistan used, `ai_processing` alone
  would do.
- **Checked twice.** The gate refuses the request before its body is read; the AI client asks
  again before every request to the provider, so also before its own retry and before the
  correction of an invalid answer. A request carries its permission and is not sent without
  one. The second check also refuses a blocked account and one that
  is not an adult's. A check that cannot be made is a failure to try again, never a yes.
- **The list of kinds is open.** The colour profile will need its own; its architecture is
  decided separately. A kind is added in one constraint, one Go list and the contract, and
  the generated app client reads a kind it does not know as unknown.

## Consequences

- Nothing is carried over: every existing account must give the AI consents, and accounts
  without a birth date must give one, before the next use.
- Wardrobe items are added only through the AI analysis today, so a user who declines the AI
  consents can use what they have but add nothing. The app must say so plainly.
- An installed app version cannot give the new consents, and passes the consent step only for
  an account that has a birth date: the server and the app are released together, with the
  minimum app version raised.
- The selfie analysis and the saved colour profile are unchanged: they are covered by no
  consent of their own until that separate decision.
- The typed date can be false. The block reason `underage` is the remedy; no document is
  collected, which would be more sensitive data than it protects.

## Alternatives considered

- **One "AI" consent covering the transfer:** simpler to show; the owner's reviewer asked for
  two, and the purposes differ in law.
- **Boolean columns on `User`:** no history, so nothing to prove afterwards.
- **Only the gate's check:** a consent withdrawn while the work waits in the queue would
  still be followed by a call abroad.
- **Checking identity documents:** rejected for the first version (above).
