# Putting in the lawyer's legal texts

The privacy policy and the terms of use are drafts until counsel approves them. A
production server refuses to start while they are drafts (owner decision D7,
`docs/plan/H1.md`); staging, development and test keep serving the drafts. This page
says how the lawyer's final texts are put in and versioned, and what the guard checks.

**No legal text is written by developers** (or by Claude). The words come from the lawyer
only, as they sent them. A developer copies them into the files below, changes nothing in
them, and asks the lawyer about anything unclear (a missing section, a placeholder left
in, a heading that does not fit) instead of filling it in.

## What the lawyer must bring up to date

The drafts were written before signing in by a code (`docs/plan/AU-one-sign-in.md`). Tell the
lawyer the facts below and ask for the new wording; do not write it yourself.

- **Passwords.** What the privacy policy says about passwords: the new app has none, people
  sign in with a code sent to their number or address. Accounts made earlier may still have
  one, kept as a hash; it is removed when the account's address is confirmed for the first time.
- **The Telegram bot** (off until the owner turns it on; `docs/plan/TG-telegram-bot.md`). A person
  who signs in through it shares their number with the bot, and Telegram, whose servers are
  abroad, delivers the bot's messages, the one-time code among them. Lookly keeps the Telegram
  account's id while it is linked to the account; an attempt's number and id are deleted when it
  ends, or by the hourly clean-up after it expires.
- **The bot's notifications** (off until the owner turns them on; bring the text up to date before
  that). A person who links their Telegram in the profile gets messages through Telegram: a new sign-in,
  a payment and the end of Premium, unless they switch them off; photos analysed and the morning outfit
  only when they switch them on. The morning outfit names their garments, the city they chose and its
  weather. The city is stored on the server only while the morning outfit is on. That a message was
  due, its kind, time and counts, not its text, is kept for a week after it is over. A Telegram account that loses its link gets one last word
  about it, for which its id is kept an hour at most.
- **The mail service.** What the policy says it gets: the e-mail address together with a
  one-time code (to sign in, link the address, register or reset a password), not only a reset
  link.

Section by section, what the new sign-in makes untrue or incomplete (checked against the code on
2026-12-29):

- **Privacy, section 2, the account.** The draft names the phone number as the only way to an
  account without a password. An account made with a code sent to an e-mail address has none either.
- **Privacy, section 2, the codes.** Only SMS codes are described. Codes also go by e-mail: six
  digits, valid for 10 minutes, for signing in, linking an address, registering in an older app and
  resetting a password. The code itself is not stored, only a keyed hash of it. The record, with the
  address it was sent to, is deleted when the code is used, otherwise by the regular clean-up once a
  day has passed since it expired.
- **Privacy, section 2, the IP address.** The draft says it is not stored. The IP address a code was
  asked from is stored in the code's record, for SMS and for e-mail alike, until that record is
  deleted. The request limits keep only a keyed hash of it.
- **Privacy, section 3, account security.** The purposes name confirming the phone number by SMS and
  resetting the password. Signing in, and confirming an e-mail address, by a mailed code are missing.
- **Privacy, section 4, the mail service.** The draft says it gets the address and a one-time link,
  for password resets only. It also gets the codes above.
- **Privacy, section 6, the user's rights.** Only the phone number is said to be linked and replaced
  in the profile. The e-mail address can be too. Neither can be taken away without replacing it. When
  an account's own unconfirmed address is confirmed for the first time, its phone number is taken off
  and can be linked again.
- **Terms, section 2.** It speaks of registering, of the consent box at registration, of a birth date
  that may be left out, and of keeping one's password secret. The app has no registration and no
  password: a new number or address makes the account, and the step after it asks for the birth date
  (required) and has the box. What must be kept secret now is the code.

## Where the texts live

| File | What |
|---|---|
| `apps/web/src/lib/legal/documents.ts` | The source: both documents, section by section (a heading and its paragraphs; a paragraph starting with `• ` is a list item). The website shows them at `/privacy` and `/terms` |
| `apps/web/src/lib/legal/version.ts` | `LEGAL_VERSION`, `LEGAL_EFFECTIVE_DATE`, `LEGAL_DRAFT` |
| `apps/api/internal/legal/documents.json` | The Go server's copy, written from the source by a script; the body of `GET /api/v1/legal`, which the mobile app shows |
| `apps/api/internal/legal/legal.go` | `Version` (the version consent is recorded to) and `MinConsentVersion` |

The two apps never drift apart: a web test fails when `documents.json` is not the
script's output of `documents.ts`, and a Go test fails when `legal.Version` is not
`LEGAL_VERSION` or `documents.json` holds another version.

## Steps

1. **Get the final texts from the lawyer** in writing, with the date they take effect and
   the lawyer's confirmation that they are final. Keep that message: it is the record of
   approval.
2. **Copy the texts into `documents.ts`** exactly: titles, headings and paragraphs as
   sent. Every `[...]` placeholder of the draft must be gone, replaced by the lawyer's
   words (company name, contact address, hosting provider and location, retention
   periods, liability). Square brackets are reserved for placeholders: the final texts
   use parentheses. There is no link syntax: neither the website nor the app renders
   links (each paragraph is shown as plain text), so a URL or an e-mail address is
   written out as plain text, such as `https://lookly.uz/privacy` or
   `support@lookly.uz`, and a Markdown link `[text](url)` counts as a placeholder.
   Remove the `DRAFT` paragraph of the file's header comment.
3. **Bump the version** in `version.ts`:
   - `LEGAL_VERSION`: the approval date and a number, without `-draft`, for example
     `2027-01-20.1`. A later change on the same day is `.2`, and so on.
   - `LEGAL_EFFECTIVE_DATE`: the date the texts take effect.
   - `LEGAL_DRAFT = false`.
4. **The same version in Go**, `apps/api/internal/legal/legal.go`:
   - `Version` = the new `LEGAL_VERSION`.
   - `MinConsentVersion` = the new version as well: the first final texts need every
     user's consent again (a Go test refuses final texts while consent to a draft still
     counts). For later changes, raise it only when the change needs new consent (a new
     use of data, a new provider, new terms), not for wording fixes. Changing it also
     means updating `apps/api/testdata/golden/legal.json` by hand (its test says how).
5. **Write the Go copy**:

   ```bash
   cd apps/web && bun scripts/legal-bundle.ts ../api/internal/legal/documents.json
   ```

6. **Update the two tests that hold the drafts as drafts**: they are there so the current
   drafts are known to be refused. With final texts they now fail by design;
   change them to expect final texts:
   - `apps/api/internal/legal/final_test.go`, `TestTheCurrentTextsAreDrafts`;
   - `apps/web/tests/unit/legal-final.test.ts`, "finds the current texts to be drafts".

   Two CI checks expect the same: `deploy/stack-test.sh production` (the API and the
   worker stop for the draft texts; with final texts it must instead boot the production
   stack and check it healthy) and the docker job's step "The website image refuses draft
   legal texts in production" in `.github/workflows/ci.yml`. Change both in the same commit.
7. **Run the checks**: in `apps/web` `bun run test`, `bun run lint`, `bun run typecheck`;
   in `apps/api` the Go tests (`go test -race -tags nodynamic ./...`). Then the usual
   stage gate, staging, and only then production (`docs/deploy/staging.md`).
8. **After the deploy**, every existing account is asked once to accept the final texts
   (the app shows them; the API answers `CONSENT_REQUIRED` until then).

## What the guard checks

At start-up, with `LOOKLY_ENV=production`:

- the Go server (`lookly serve`, `lookly worker` and `lookly demo-seed`, before they touch
  the database) checks the texts it is built with (`legal.Current().CheckFinal()`,
  `apps/api/internal/legal/final.go`);
- the website checks its own texts when the Node.js server starts
  (`apps/web/src/instrumentation.ts`, rules in `apps/web/src/lib/legal/final.ts`). The
  website learns its environment from `LOOKLY_ENV`, which `docker-compose.yml` and the
  server overlay `deploy/compose.server.yml` give it from the same setting as the API
  (`deploy/server.env` on a server; `deploy/compose-test.sh` checks it). `next build`
  does not run the check, so one image serves staging and production; CI's docker job
  runs the built image with `LOOKLY_ENV=production` and expects the refusal.

Either refuses to start, with exit code 2 (Go) or 1 (website) and one message naming
every reason, when:

- the version contains `draft` (any letter case);
- the texts are marked as a draft (`draft: true`, `LEGAL_DRAFT = true`);
- any text (a title, a heading, a paragraph, the effective date, any other field) holds a
  placeholder: an ASCII square bracket, `[` or `]`, anywhere. An unclosed bracket counts,
  and so does a Markdown link `[text](url)`. The cases are in
  `apps/api/testdata/golden/legal-placeholders.json`, shared by both apps;
- (Go) the texts are of another version than `legal.Version`, or cannot be read (not one
  JSON object, no version, no draft flag, no documents): a server that cannot tell never
  starts.

The website also refuses a `LOOKLY_ENV` it does not know (as the Go server does); unset,
it is not a server (`next dev`, the e2e runs) and serves the drafts.

The message looks like this, in the API's or the website's log
(`deploy/compose.sh logs api web`):

```
LOOKLY_ENV=production refuses to start: the legal texts are not final: the version "2026-12-13.1-draft" is a draft; the texts are marked as a draft (draft: true); a placeholder in 11 texts, the first "[Kompaniya nomi]" at documents[0].sections[0].paragraphs[0] (put in the lawyer's final texts: docs/release/legal-update.md)
```

What a refused production server looks like: `migrate` still runs first (it reads only
the database settings and does not check the texts), so the schema is brought up to date.
Then the API, the worker and the website stop at once. On a server they have `restart:
unless-stopped` (`deploy/compose.server.yml`), so Docker starts them again and again, in a
loop, each time with the same message, until the final texts are deployed; Caddy waits for
the API and the website to be healthy, so the site does not answer.

There is no switch to turn the guard off: production starts once the final texts are in.
