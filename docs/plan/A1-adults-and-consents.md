# A1: Adults only, and a separate consent for each purpose

Started at `42bb0565` (2026-12-28). Branch `claude/adults-and-consents`; its own pull
request. Decision record: [ADR 0024](../adr/0024-adults-only-and-purpose-consents.md).

## Owner decisions (2026-12-28)

- The first version is for adults: the minimum age is **18**, the birth date is required,
  nobody under 18 is registered. Minors are considered again in a later version.
- The typed birth date alone is not enough: a mechanism for false ages is needed.
- The review the owner sent asks that sending data to the AI service and transferring it
  abroad are **two consents, not one**, that each can be withdrawn on its own, and that a
  consent record holds who, what, which text version, when given, when withdrawn, and
  through which device or channel.
- Being for adults only settles none of the questions about biometric data, transfer
  abroad, storage or consent.
- The colour profile gets a new architecture: an audit and a plan come first, and no
  colour-profile code changes before the owner approves the plan. This stage leaves it as
  it is.

## Behaviour

### Age

1. `birthDate` is required at registration. A date of someone under 18 today in Tashkent is
   refused (`VALIDATION_ERROR` on `birthDate`) and no account is made.
2. An account without a birth date (one made by a code sent to a phone number or, since AU,
   to an e-mail address; an account made before this rule; one whose address was confirmed for
   the first time, `AU-one-sign-in.md`) or
   with one under 18 is held at the consent step: every route except "who am I", the legal
   texts, the consents, sign-out and account deletion answers `CONSENT_REQUIRED`.
   `GET /auth/me` says why in `ageStatus`: `ok`, `missing` or `under_age`.
3. `POST /legal/consent` takes `birthDate` from an account that has none, together with the
   acceptance. An account that has one keeps it there: the same date is accepted again (a
   repeated request), another is refused.
4. The profile can change the date to another adult one; it can no longer clear it.
5. **False ages.** The typed date is not checked against a document. What there is:
   an admin who has reason to believe an account is a minor's blocks it with the reason
   `underage` ("18 yoshga to‘lmagan"); the block ends its sessions at once and stops its
   queued AI work; after the check a Super Admin deletes the account or an admin unblocks
   it. No identity document is asked for and no admin sees the birth date. The app adds a
   neutral date field, one question whether a date under 18 is right, and a pause of 24
   hours on that phone after it is confirmed. The pause is a brake, not a check: clearing
   the app's data ends it, and the server keeps no record of refused dates. A
   sign-in by code with a new number or a new e-mail address (AU) still makes an account before
   the date is asked for; without
   an adult's date it stays at the consent step, where it can only be left or deleted.

### Consents

Two purposes, each its own record, given and withdrawn on its own, none a condition of
having an account:

| Kind | What it covers | What needs it |
|---|---|---|
| `ai_processing` | Clothing photos, stylist messages and the summary that goes with them are processed by the AI service | Every AI function, with `cross_border` |
| `cross_border` | That data leaves Uzbekistan | Every AI function, with `ai_processing` |

1. `GET /api/v1/consents` lists every kind with whether each is in force now.
   `PUT /api/v1/consents/{kind}` gives or withdraws one. Both also work while the account
   is held at the consent step, except that nothing can be given there.
2. Registration and `POST /legal/consent` take `aiProcessingConsent` and
   `crossBorderConsent`: optional, false by default, never a reason to refuse. The app
   sends neither: it asks for both before the first AI function (owner decision,
   2026-12-29, after seeing the registration screen with three boxes). An account
   gives at most 30 consents in an hour, there and with `PUT`; over it a `POST` that gives
   one is refused whole (429), and one that gives none still passes. A request that records
   nothing (refused, or `SESSION_BUSY`) is not counted.
3. A consent is given to the legal texts' current version and lapses with it, by the rule
   the acceptance of the texts follows (`legal.StillValid`).
4. Without both AI consents the routes that send something to the AI service answer
   `AI_CONSENT_REQUIRED` (403) before the body is read: add an item, retry an upload,
   check a purchase, retry a check, ask the stylist, retry a message. Outfit generation
   works without AI: the engine's order, no choice by the stylist (`pickId` null).
5. **The worker asks again** before every request to the provider, the retry after a failure
   and the correction of an invalid answer included: both consents in force, the account not
   blocked and of an adult. If not, the work ends without another call, the day's unit is
   given back, and a retry answers `AI_CONSENT_REQUIRED`.
6. A record holds the user, the kind, the version, when and through which channel (web,
   Android, iOS, with the app's version when named) it was given and withdrawn. Records are
   kept as history and go with the account.
7. Another kind later is a small addition: the `UserConsent_kind_check` constraint in a
   migration, `legal.Kinds` in Go and the contract's `ConsentKind`.

## Not in this stage

- The wording of the legal texts: they still say 13 and a guardian's consent, and change
  only with the lawyer's approved text (`docs/release/legal-update.md`).
- Everything about the colour profile: its own consent, the selfie analysis, the saved
  profile and what the stylist, the outfit choice and the purchase check read from it.
- An SMS check for requests made by phone, day-based log retention.

## Slices

| Slice | What | Proof |
|---|---|---|
| A1.1 | Contract, generated clients, migration 00024 | generation checks, schema tests |
| A1.2 | Age: body rules, the held account, `ageStatus` | body rule tests, HTTP integration tests |
| A1.3 | Consent records and their routes | service and HTTP integration tests |
| A1.4 | Enforcement in the gate and in the workers | HTTP and worker integration tests that count provider calls |
| A1.5 | Block reason, demo account, web panel, browser and API suites, docs | web tests, both suites |
| A1.6 | The app: birth date, Profile → "Roziliklar", asking for both consents before the first AI function | notifier, screen and golden tests; the five device journeys |

## Test seams

HTTP handlers over the real router and PostgreSQL; the job's method for the worker, with a
provider that counts its calls; the migration against a database at 00023.

## Exit criteria

Every gate in `CLAUDE.md` for the server, the web and the app is green; both review axes
and the security gate have no open blocking finding; CI is green on the pull request.

## Status

Built, reviewed and tested; the pull request to `main` is open and not merged, nothing is
deployed. On `7a21053f` every CI job passed (GitHub Actions run 52271559757), the iOS
build and both device-journey jobs included. Two reviews of the server part and two of the
app part: 0 blocking, the confirmed findings are fixed with tests.

- The real-server app tests (`apps/mobile/test/integration`, not in CI) pass 62 of 64
  against a local server. The two "lost answer" stylist tests time out the same way
  without this change; they are left as they are and need their own fix.
- Not verified: real phones, live AI, staging, production.
- The owner approved the registration screen and the consent step with one box on
  2026-12-29 ("Hop"), from pictures; both AI consents moved to the sheet before the first AI
  function.
- Open: the lawyer's look at the consent sentences.
