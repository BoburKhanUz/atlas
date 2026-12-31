# 0028. Store reviewers sign in with a password that opens demo accounts only

- Status: accepted
- Date: 2026-12-31
- Decided by: the owner (a safe demo sign-in for Google Play's and Apple's reviewers; demo
  accounts only; real users' sign-in not weakened; no payments or Premium purchases on demo
  accounts; their data apart from other users'); the engineer (the rest)

## Context

The app signs in only with a code sent to a phone or a mailbox (`docs/plan/AU-one-sign-in.md`).
A store reviewer has neither the phone nor the mailbox of the account they are given, so they
could not get in, and a store refuses an app its reviewers cannot open. Google Play and the App
Store both have a field for a user name and a password.

## Decision

- **An endpoint of its own**, `POST /api/v1/auth/demo/login`, with an e-mail and a password. It
  reads the table `DemoAccount` and nothing else: an ordinary account's password never works
  there, whatever it is.
- **What makes an account a demo one is a row in `DemoAccount`**, with the reviewers' password
  hash. Only the server's command `lookly demo-seed` writes it, in the transaction that creates
  the user. No request and no panel page makes a demo account, and an account somebody
  registered never becomes one: the command refuses its address.
- **One guard where every session is made** (`session.StartIn`). A demo account gets a session
  only from the reviewers' sign-in, and the reviewers' sign-in makes a session only for a demo
  account. The rule does not depend on each sign-in remembering it.
- **Off by default.** The owner turns it on in the panel (`features.demoSignIn`) for a review.
  Off, the endpoint answers `FEATURE_DISABLED` and the app shows no way to it.
- **The app only.** The website has no such sign-in and is refused.
- **A long password**: at least 16 characters, and limits of its own on wrong tries, counted for
  each client address, so that nobody can lock the reviewers out from elsewhere. A wrong password, an unknown address and an ordinary
  account's address get one answer for one amount of work.
- **No money.** For a demo account payments are off whatever the payments audience says, and the
  gate refuses the trial, store purchases, restoring and the website's checkout. It cannot be
  added to the test accounts' list (ADR 0023).
- **Its ways to sign in cannot be changed**: number, address, password and Telegram are
  refused, and "forgot the password" treats it as no account.
- **Counted apart**: the panel's statistics leave demo accounts out, and the users' list marks
  them "Demo".

## Consequences

- One password is known to people outside Lookly. It opens an account with prepared photos and
  nothing else.
- Everybody sees the line "Demo hisob bilan kirish" on the sign-in screen while the switch is
  on. It is visible on purpose: the stores do not accept hidden features. It is turned off after
  the review.
- Turning the switch off stops new sign-ins. A session already open goes on until the account is
  blocked in the panel, its password is changed with the command, or it runs out.
- A reviewer can use up the demo account's daily AI limits and can delete the account, which the
  stores test. The command makes it again. One account for each store keeps the two reviews apart.
- **A review of Premium is not covered.** While payments are off there is nothing to buy. Before
  payments are turned on in a store build, the owner decides how its reviewers see a purchase.
- Migration 00034 cannot be rolled back while a demo account exists: without its row the account
  would be an ordinary one.

## Alternatives considered

- **A fixed code for a chosen number or address.** The usual trick, but it puts a way around the
  code into the sign-in that real users have, and one mistake there opens any account.
- **The old password sign-in (`/auth/login`) in the app.** It works for every account that has
  a password, so it would bring back for all what AU removed.
- **A flag on the user's row.** Every query that writes the row could change it; a table that one
  command writes cannot be changed by accident.
- **A demo mode in the app without an account.** Reviewers must see the real app, and the stores
  ask for an account when the app has them.
