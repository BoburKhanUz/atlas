# RV: the store reviewers' sign-in

- Asked by the owner on 2026-12-31 (re-audit finding P0-3). Started at `902e6549`.
- Decision record: ADR 0028.

## The problem

The app signs in only with a code sent to a phone or a mailbox. The reviewers of Google Play and
the App Store get a user name and a password from us and could not enter.

## What was asked

1. A safe demo sign-in for the stores' reviewers.
2. It opens the special demo accounts only.
3. Real users' sign-in is not weakened.
4. No payments and no Premium purchases on demo accounts.
5. A demo account's data is apart from other users'.
6. The sign-in is covered by automatic tests.

## Behaviour

**The app.** While `features.demoSignIn` is on, the sign-in screens and the screen for a closed
sign-in show a small line under everything else, "Demo hisob bilan kirish". It opens a page with
an e-mail, a password and "Kirish". Wrong details, too many tries, a blocked account and no
network are told on the page, and what was typed stays. When the switch goes off meanwhile, the
app says so and returns to the first sign-in screen.

**The server.** `POST /api/v1/auth/demo/login`:

| Case | Answer |
|---|---|
| The switch is off | 503 `FEATURE_DISABLED` |
| Not the app | 403 `FORBIDDEN` |
| Unknown address, an ordinary account's address, a wrong password | 401 `UNAUTHORIZED` with one text, the same for all |
| The right password of a blocked demo account | 403 `ACCOUNT_BLOCKED` |
| Too many tries | 429 `RATE_LIMITED`: from one address in 15 minutes 10 for one account and 20 in all, so nobody elsewhere can lock the reviewers out; a successful sign-in gives its try back |
| The right password | 200, a session as any sign-in makes |

**A demo account** (a row in `DemoAccount`, migration 00034):

- no other sign-in opens it, and this one opens nothing else;
- the trial, store purchases, restoring, the website's checkout and every change of the ways to
  sign in answer 403 `FORBIDDEN`, "Demo hisobda bu amal yopiq.";
- payments are off for it, and the panel refuses it as a test account;
- "forgot the password" for its address is answered as for an address without an account, and
  changes nothing;
- deleting the account works, because the stores test it;
- the panel's statistics leave it out, and the users' list marks it "Demo".

**The command** `lookly demo-seed` (`deploy/demo/README.md`) is the only way to make one. It
refuses an address that belongs to an ordinary account and a password under 16 characters.

**The panel.** "Do‘kon tekshiruvchilari uchun kirish" in the switches, off until turned on; both
directions ask first.

## Before a review (the owner, with Claude)

1. Make one demo account for each store with the command, each with its own password, at an
   address of a mailbox we hold. Before every later review check in the panel that both are
   still there: a reviewer may have deleted theirs.
2. Turn the switch on, and sign in with each account once in the build that is sent.
3. Put the address and the password into the store's console, never into the repository or a chat.
   The note for the reviewer: "Tap 'Demo hisob bilan kirish' at the bottom of the first screen."
4. After the review turn the switch off and change the password with the command (`--apply --reset`),
   which also ends the sessions. Updates are reviewed too: turn it on again before sending one.

## Out of scope

- A review of Premium with a purchase (ADR 0028, consequences).
- A real submission; production.
