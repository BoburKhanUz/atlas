# 0027. The website's payment keys are connected in the panel, and PayX is a third way

- Status: accepted
- Date: 2026-12-30
- Decided by: the owner ("PayX va oynani qil", 2026-12-30); recorded by the PX work
- Amends: ADR 0018 (Click and Payme only, a password sign-in), ADR 0026 (its two exceptions to
  "secrets live only in the server's environment")

## Context

Click's and Payme's keys were settings of the server's file, which the owner does not edit; the
panel only said they were missing. The owner also wants PayX, which takes payments through Payme,
Click, Xazna and Oson with one contract. A key that takes payments is worth more to a thief than
the bot's token or the SMS key.

## Decision

- **Click, Payme and PayX are connected in the panel** as ADR 0026 has it: a Super Admin with a
  new authenticator code, the keys sealed in the database (`PaymentKeys`), in no answer, log line
  or audit entry. Google Play's and Apple's stay in the server's environment: they are files and
  accounts, not a key to paste.
- **The panel's keys stand in front of the settings'.** Broken ones close the way instead of
  falling back, so a payment is never checked with a key nobody chose.
- **The kind of money stays the server's.** No key in the panel makes a staging server take real
  payments or a production server take tests. Addresses are not settable in the panel.
- **PayX's word is taken only from PayX.** Its webhook is checked and then only prompts the server
  to ask for the invoice; that answer, its sum, its reference and its kind decide. What PayX says
  is paid is honoured however late: it cannot be refused beforehand, as Click and Payme can.
- **`/premium` signs in with a code too**, through the app's own endpoints.

## Consequences

- The owner connects and replaces keys without a deployment; connecting does not sell.
- Someone with the database and the server's environment has the keys. The remedy is a new key in
  the way's cabinet, connected in the panel.
- Losing the session encryption keys closes the ways until their keys are entered again.
- Money taken through PayX passes through another company, which keeps a share, decides on refunds
  and announces none: Premium is then ended by hand.

## Alternatives considered

- **Passing the settings to the containers**: the owner would edit a file on the server for each
  change, which was the complaint.
- **Trusting PayX's signed webhook alone**: simpler, but its key is by default the project's own,
  and a forged call would give Premium for nothing.
