# Changing the legal texts

The privacy policy and the terms of use are final since version `2027-01-01.1`. A production
server refuses to start while the texts it is built with are drafts (owner decision D7,
`docs/plan/H1.md`); staging, development and test serve either. This page says how new
texts are put in and versioned, and what the guard checks.

**No legal text is written by developers on their own.** The words come from the owner and
their lawyer. A developer copies them into the files below and asks about anything unclear
(a missing section, a placeholder left in, a heading that does not fit) instead of filling
it in.

## State of the texts (2027-01-01)

Version `2027-01-01.1` is the owner's fourth version, which the owner reports their lawyer has
read and approved (2027-01-01; the owner keeps the answer). It covers signing in by a code, the
Telegram bot and its notifications, 18+, the two AI consents, the buying check, ML Kit, backups
and the admin log, and was checked against the code. On the owner's word it was shortened when
it was put in: the operator is "Lookly egasi" (Lookly's owner) with `support@lookly.uz` as the
contact, and the hosting and mail providers are described without their names;
and three facts were put right after a review against the code (the city kept for the morning
outfit, the mails about a changed sign-in method, the IP address in a failed request's log
entry). A name, if one
is added later, goes in one place: the privacy policy's first section.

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
3. **Bump the version** in `version.ts`:
   - `LEGAL_VERSION`: the approval date and a number, without `-draft`, for example
     `2027-01-20.1`. A later change on the same day is `.2`, and so on.
   - `LEGAL_EFFECTIVE_DATE`: the date the texts take effect.
   - `LEGAL_DRAFT = false`.
4. **The same version in Go**, `apps/api/internal/legal/legal.go`:
   - `Version` = the new `LEGAL_VERSION`.
   - `MinConsentVersion`: raise it to the new version only when the change needs new
     consent (a new use of data, a new provider, new terms), not for wording fixes; it is
     never a draft once the texts are final (a Go test holds that). Changing it also
     means updating `apps/api/testdata/golden/legal.json` by hand (its test says how).
5. **Write the Go copy**:

   ```bash
   cd apps/web && bun scripts/legal-bundle.ts ../api/internal/legal/documents.json
   ```

6. **Nothing else expects the old texts.** Tests hold the current texts as final
   (`apps/api/internal/legal/final_test.go`, `apps/web/tests/unit/legal-final.test.ts`), and CI's
   docker job starts a production stack and the website's image with them
   (`deploy/stack-test.sh production`). The golden request bodies
   (`apps/api/testdata/golden/account-validation.json`, `auth-validation.json`) hold the current
   version: replace it there.
7. **Run the checks**: in `apps/web` `bun run test`, `bun run lint`, `bun run typecheck`;
   in `apps/api` the Go tests (`go test -race -tags nodynamic ./...`). Then the usual
   stage gate, staging, and only then production (`docs/deploy/staging.md`).
8. **After the deploy**, every existing account is asked once to accept the new texts
   when `MinConsentVersion` was raised (the app shows them; the API answers `CONSENT_REQUIRED`
   until then).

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
  runs the built image in production, where it must start, and with an environment it does
  not know, which the same check must refuse.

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
LOOKLY_ENV=production refuses to start: the legal texts are not final: the version "2027-01-20.1-draft" is a draft; the texts are marked as a draft (draft: true); a placeholder in 4 texts, the first "[Kompaniya nomi]" at documents[0].sections[0].paragraphs[0] (put in the lawyer's final texts: docs/release/legal-update.md)
```

What a refused production server looks like: `migrate` still runs first (it reads only
the database settings and does not check the texts), so the schema is brought up to date.
Then the API, the worker and the website stop at once. On a server they have `restart:
unless-stopped` (`deploy/compose.server.yml`), so Docker starts them again and again, in a
loop, each time with the same message, until the final texts are deployed; Caddy waits for
the API and the website to be healthy, so the site does not answer.

There is no switch to turn the guard off: production starts once the final texts are in.
