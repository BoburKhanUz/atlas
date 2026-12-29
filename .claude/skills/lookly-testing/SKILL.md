---
name: lookly-testing
description: Test-first development and verification rules for Lookly (Go backend, Flutter app, Next.js web, e2e). Use before writing or changing any code, when fixing a bug, when a test fails or is flaky, and before claiming that anything works, passes or is fixed. Do NOT use for documentation-only changes.
---

# Lookly testing

Tests are the evidence the owner relies on. A claim without a test run from this
session is not a result.

## The rules

1. **Red, then green.** Write the test first, run it, and see it fail for the expected
   reason. Then write the smallest code that makes it pass, then run the tests of
   the changed part ("How much to run"). Code written before its test is rewritten test-first.
2. **Every bug gets a regression test** that fails on the old code before it is fixed.
3. **Test behaviour through public interfaces** at the agreed seam: the HTTP handler for
   the backend, the notifier or the screen for Flutter, the page for web. Do not test
   private helpers or call order.
4. **Expected values come from independent sources** (a literal worked out by hand, a
   golden vector from the old implementation), never from the code under test.
5. **Mock only at system boundaries:** AI providers, mail, weather, clock, randomness,
   object storage, the network. Use the real PostgreSQL for anything that touches SQL.
6. **Never skip, disable, loosen or delete a test to get green.** A flaky test is a bug:
   find the race or the hidden dependency and fix it. Re-running until green is not a fix.
7. **Verify before you claim.** Run the command, read the whole output, report the
   numbers ("754 passed, 0 failed"). Do not rely on a claim (a subagent's, a summary's):
   read that run's own output, or CI's log, for the very code you report on; run it
   yourself when there is none. Say plainly what you did not run.

## How much to run (owner decision, 2026-12-29)

- **While working:** only the tests of what changed: the test file, its package or
  folder, and the tests elsewhere that read the changed files (`JOBS_OF` in
  `.github/scripts/changed_parts.py` names the files other apps' tests read).
- **Never repeat a run that passed on unchanged code**, by you, a subagent or CI. A run
  counts for the code it ran on; any later change to what it covers ends that.
- **At the end, one full run** on the finished code: every suite of the touched apps. A CI
  run that ran those suites on the same code is that run: do not repeat it locally. A
  pull request's CI skips the parts the change does not concern; the push to `main`
  after the merge runs everything.

## What a finished change has

- Unit tests for each rule or branch added (happy path, each error path, boundaries:
  empty, one, max, max+1, unicode, zero/negative).
- A test at the seam for each user story in the spec.
- For a bug: the regression test, plus a search for the same mistake elsewhere.
- For security-relevant code (auth, tokens, uploads, quotas): tests for the refusal
  paths, not only the success path.

## Go backend (`apps/api`)

```bash
go vet -tags nodynamic ./... && go run honnef.co/go/tools/cmd/staticcheck@v0.8.2 -tags integration,nodynamic ./... && go test -race -tags nodynamic ./...
LOOKLY_TEST_DATABASE_URL=... go test -race -tags integration,nodynamic ./...   # real PostgreSQL 16
```

- Table-driven tests; `t.Parallel()` where the test owns its data.
- When a change touches files outside `apps/api` (web, mobile, docs), run the Go tests
  with `-count=1`: Go's test cache does not notice a changed or deleted file outside the
  module, so a cached "ok" can hide a test that now fails (B7.6). Likewise run the
  Flutter tests whenever a change touches what they read (`docs/api`, `apps/api`).
- SQL, transactions and locks are tested against a real PostgreSQL 16 (a throwaway
  database per test package). Never mock the database.
- Handlers are tested over `httptest` with the real router, middleware and error
  envelope; assert status, `code` and body shape against the contract.
- Contract tests: every response in the tests is validated against `docs/api/openapi.json`.
- Parity with the old TypeScript backend: see `references/parity.md`.
- Fuzz (`go test -fuzz`) parsers and anything that reads untrusted bytes: image sniffing,
  signed URL verification, request decoding. Commit the interesting corpus entries.

## Flutter (`apps/mobile`)

```bash
dart format --output=none --set-exit-if-changed lib test tool integration_test
flutter analyze
TZ=UTC env -u GEMINI_API_KEY -u OPENAI_API_KEY flutter test   # goldens need UTC
```

- Override providers with `ProviderScope(overrides: ...)`; the fake backend harness is
  `test/support/fake_session.dart` (`SessionHarness`, `appOverrides`).
- `pump()` for one frame, `pumpAndSettle()` only when no infinite animation runs
  (skeletons and spinners never settle: pump a fixed duration instead).
- Golden tests (`test/goldens/main_screens_golden_test.dart`): every main screen in
  light and dark, 360×800 logical size, text scale 1.0 and 2.0 (the app's cap,
  `kAtlasMaxTextScale` in `lib/core/design/tokens.dart`); they need `TZ=UTC`. Generate
  goldens with `--update-goldens` only for an intended change, and look at the image
  before committing.
- `integration_test/journeys_test.dart` covers the five main journeys on an emulator or
  simulator against Go (`tool/device_journeys/server.sh`, steps in `docs/plan/M6.md`).
- `test/integration/` talks to a real backend and skips itself unless
  `ATLAS_IT_BASE_URL` is set; some tests also need `ATLAS_IT_PSQL` (a `psql` command for
  the backend's database) or `ATLAS_IT_MAIL_OUTBOX` (the mail outbox directory). That
  skip is by design, not a skipped test in the sense of rule 7. **Some of these tests
  write to the database through `psql`** (for example `backend_consent_test.dart`
  changes consent rows; the helper insists on a database named `itest_*`): run them only
  against a local throwaway backend and database, never against staging or production.
- Test the keyboard-real inputs: apostrophes `'` `’` `ʻ` in Uzbek text, pasted text,
  empty and very long input.

## Web and e2e (`apps/web`)

```bash
bun run lint && bun run typecheck
env -u GEMINI_API_KEY -u OPENAI_API_KEY bun run test
E2E_GO_BINARY=<built lookly> e2e/run-local.sh   # the website's pages against Go, PostgreSQL 16
E2E_GO_BINARY=<built lookly> E2E_DATABASE_URL=... bun run test:api-e2e   # API journeys
LOOKLY_BINARY=<built lookly> bun run test:eval-go                         # AI evaluation, offline
```

- e2e tests drive the real servers (the web app's production build and the Go API with
  its worker) with mock AI providers. Wait for the page's own first requests before changing server state
  underneath it, or the test races the page.
- In a cloud session the installed Chromium revision may differ from the one Playwright
  expects; point `PLAYWRIGHT_BROWSERS_PATH` at a directory that links the expected
  revision name to the installed browser rather than downloading another.

## Reporting results

State, per app: the command, passed/failed/skipped counts, and anything not run
(device, iOS, live AI). If a test failed and you fixed it, say what the cause was.
