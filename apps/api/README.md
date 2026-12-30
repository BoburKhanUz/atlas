# Lookly API (Go)

The Lookly backend: the API the phone and the website call (`docs/api/openapi.json`),
which replaced the Next.js API in B7. Design and rules:
`docs/architecture/backend.md`, `.claude/skills/lookly-go-backend/SKILL.md`. Stage plan:
`docs/plan/README.md` (B0–B8).

## Run

The Go toolchain switches itself to the version pinned in `go.mod` (Go 1.26).

```bash
cd apps/api
export LOOKLY_ENV=development
export DATABASE_URL=postgresql://user@localhost:5432/lookly
export JWT_SECRET="$(openssl rand -base64 48)"
export MEDIA_SIGNING_SECRET="$(openssl rand -base64 48)"
export SESSION_ENC_KEY="$(openssl rand -base64 32)"
export STORAGE_LOCAL_DIR=/absolute/path/to/storage/uploads   # where the images are
go run ./cmd/lookly serve
curl -s localhost:8080/api/health
```

The schema (the application's tables and the job queue's), once per database and after
each update; it reads only `LOOKLY_ENV` and `DATABASE_URL` (and the pool and log
settings), no secret:

```bash
go run ./cmd/lookly migrate
```

Background jobs, with the server's environment:

```bash
go run ./cmd/lookly worker
```

The server queues jobs too (password reset mail, the e-mail codes of B9, removal of a
deleted account's images), so run `migrate` before using those. In development, mail is written to
files (`MAIL_OUTBOX_DIR`, default `./storage/mail-outbox`); nothing is sent.

Premium (B11, `docs/plan/B11.md`) is off until the admin panel turns payments
on, for the test accounts or for everyone (ADR 0023). Each payment way has its own variables (`LOOKLY_CLICK_*`,
`LOOKLY_PAYME_*`, `LOOKLY_GOOGLE_*`, `LOOKLY_APPLE_*`, listed in
`docs/architecture/backend.md`), or its keys from the admin panel (below); a way without its keys is not offered and its
callbacks are refused. Tests never call Click, Payme, Google or Apple: their
requests are written by the tests and the stores are answered by local fakes
(`internal/stores/storestest`).

SMS sign-in (B9, `docs/plan/B9.md`) needs an SMS provider and the admin panel's
"SMS orqali kirish" switch, which is off until turned on. For development, set
`LOOKLY_SMS_PROVIDER=fake`: each code is written as a JSON file to
`LOOKLY_SMS_OUTBOX_DIR` (default `./storage/sms-outbox`) and nothing is sent.
`eskiz` and `onlinegroup` send real SMS; never use them in tests.
A gateway connected in the admin panel (`docs/plan/SP-sms-panel.md`) comes before this
setting; tests point it at a stand-in with `LOOKLY_SMS_ONLINEGROUP_BASE_URL`
(`apps/web/e2e/sms-fake.mjs` is one).

The e-mail code at registration (B9, `docs/plan/B9-email.md`) needs mail
(`MAIL_TRANSPORT` not `disabled`) and the admin panel's "Emailni kod bilan tasdiqlash"
switch, which is off until turned on. In development the codes arrive in the mail
outbox like any other message.

The Telegram bot (`docs/plan/TG-telegram-bot.md`, ADR 0026) is connected in the admin
panel and needs a `PUBLIC_BASE_URL` that Telegram can reach (https). Tests and
development never call Telegram: `LOOKLY_TELEGRAM_API_URL` points the server at a
stand-in (`apps/web/e2e/telegram-fake.mjs` is one) and is refused in staging and
production.

Click, Payme and PayX are connected in the admin panel (`docs/plan/PX-payment-keys.md`,
ADR 0027) or, Click and Payme, by the settings; PayX needs a `PUBLIC_BASE_URL` it can reach.
Tests and development never call PayX: `LOOKLY_PAYX_API_URL` points the server at a stand-in
(`apps/web/e2e/payx-fake.mjs` is one) and is refused in staging and production.

AI content reports (R4, `docs/plan/R4.md`: a user reports an AI text or the colour
profile, admins review it in "Shikoyatlar") need no configuration and call no AI. They
live in `AiReport`, which `migrate` creates. A user may make 10 new reports an hour and
20 a Tashkent day, and an admin may make 120 reviews an hour. The worker's hourly
cleanup deletes reports a year after their review. Opening a report in the admin panel
shows what the user sent, the panel's one exception to its privacy rule, and every
opening is audited: `docs/architecture/backend.md` (AI, the two "AI content reports" items).

Languages (B10, `docs/plan/B10.md`): the server answers in the language of
`Accept-Language` (`uz`, `en`, `ru`; Uzbek otherwise). Every new user-facing text is
written with `i18n.T(uz, en, ru)` (or `i18n.P` for a count) at its call site; a test
fails when a language is missing. The suggested language of `GET /api/v1/app/language`
needs a GeoIP database file (`LOOKLY_GEOIP_DB`, ADR 0017); without one it answers
null. To try it locally, point it at MaxMind's test database:
`export LOOKLY_GEOIP_DB=$PWD/internal/geoip/testdata/GeoIP2-Country-Test.mmdb TRUST_PROXY=1`,
then `curl -s -H 'X-Forwarded-For: 81.2.69.142' localhost:8080/api/v1/app/language`.

The colour profile is off by default; to work on it locally, start the server with
`LOOKLY_COLOR_PROFILE_ENABLED=1` and switch it on in the admin panel
(`docs/ai/color-profile.md`). A production or staging server refuses the variable.

Configuration variables and their rules: `docs/architecture/backend.md#configuration`.
Database, migrations, queries and jobs: `docs/architecture/backend.md#database`.

## Operator commands

Two tools for the operator that read no configuration, no database and no network,
one that writes the demo account with the server's settings, and one that creates or
recovers an admin of the admin panel.

```bash
go run ./cmd/lookly ai-digest <user id> [<user id> ...]    # each id's AI_ROLLOUT_ALLOWLIST digest, one per line
go run ./cmd/lookly ai-monitor --input=api.log [--from=ISO] [--to=ISO] [--baseline=last-week.log] [--json]
DEMO_EMAIL=... DEMO_PASSWORD=... go run -tags nodynamic ./cmd/lookly demo-seed --manifest <file> [--apply] [--reset]
ADMIN_PASSWORD=... go run ./cmd/lookly admin create --email <e-mail> --name <name>
ADMIN_PASSWORD=... go run ./cmd/lookly admin reset --email <e-mail>
```

- `ai-digest`: the environment holds digests, never user ids (`docs/ai/rollout.md`).
- `ai-monitor`: the AI dashboard and the alerts that fire, from the server's JSON log
  lines (`ai.call`, `ai.request`, `ai.quota`); exit 2 when an alert fires, 0 when none
  does, 1 when a file cannot be read. The thresholds are still the INITIAL ones
  (`docs/ai/monitoring.md`).
- `demo-seed`: the store reviewers' demo account from a manifest and its photos, no AI
  call (`deploy/demo/README.md`, including how to run it in the API container). Dry run
  without `--apply`; `--reset` replaces an existing demo wardrobe. The account gets a
  birth date and the consents, except one that existed and this command had not made:
  those stay its user's to give, and the command says so. It needs the server's
  configuration (database, storage) and refuses an invalid one; the password comes from
  `DEMO_PASSWORD` and is never printed. Exit 0 ok, 1 a failure, 2 usage or configuration.
- `admin` (B8, `docs/plan/B8.md` stories 1 and 1a): the admin panel's way in from the
  server. `create` adds a Super Admin (meant for the first one: the others are
  invited from the panel; it refuses an e-mail that is already an admin's) and `reset` gives an admin a new password, re-enables them, ends
  their sessions and asks for the authenticator again at the next sign-in. Both are
  audited (`admin.created_by_command`, `admin.reset_by_command`). The password comes
  from `ADMIN_PASSWORD` (at least 12 characters with a letter and a digit, at most 72
  bytes) and is never printed; the authenticator is set at the first sign-in. It needs
  the database only (`DATABASE_URL`). Exit 0 ok, 1 a failure, 2 usage or configuration.
  On a server: `docs/deploy/staging.md`, "The first Super Admin".

## Check

```bash
scripts/generate.sh --check                      # generated code matches docs/api/openapi.json
gofmt -l .                                       # prints nothing
go vet -tags nodynamic ./... && go vet -tags integration,nodynamic ./...
go run honnef.co/go/tools/cmd/staticcheck@v0.8.2 -tags integration,nodynamic ./...
go test -race -tags nodynamic ./...
LOOKLY_TEST_DATABASE_URL=postgresql://user@localhost:5432/lookly_test go test -race -tags integration,nodynamic ./...
go run golang.org/x/vuln/cmd/govulncheck@v1.9.0 ./...
```

The performance measurement (F1, `docs/plan/F1.md`) is a release check, not part of every
push: its limits are times, which a busy CI runner would turn into noise (CI only vets it).
It seeds 51 users with 500 items, 200 saved outfits, a year of calendar days, a month of
feedback, a profile and signed-in devices each, checks what each endpoint answers, times
the main endpoints on the server alone, and fails over a limit or when a statement, in its
custom or its generic plan, reaches a big table other than by an index on its owner's key:

```bash
LOOKLY_PERF_PLANS="$PWD/../../docs/plan/F1-query-plans.txt" LOOKLY_TEST_DATABASE_URL=... \
  go test -count=1 -tags integration,nodynamic,perf -run 'TestPerformance|TestThePlanChecker' -v ./internal/httpapi/
```

Upload time is the image work: `go test -tags nodynamic -run '^$' -bench BenchmarkPhonePhoto ./internal/imaging/`.

## Change a query or the schema

- A query: edit `internal/store/queries/*.sql`, run `scripts/generate.sh`.
- The schema: add a goose migration in `migrations/` (the next number; never edit an
  applied one, ADR 0007) and run `scripts/generate.sh` (sqlc reads the migrations, and
  `internal/store/foreign` for the tables River and goose own).
  Prisma's migrations, kept in `testdata/prisma` for the tests, never change.

## Golden vectors

`testdata/golden/*.json` are inputs and outputs recorded from the TypeScript backend;
the Go code must reproduce them (`.claude/skills/lookly-testing/references/parity.md`).
They are fixed records now: the scripts that wrote them (`apps/web/scripts/golden-*.ts`)
went with the TypeScript backend in B7.6 and are in git history at e57764f. A new case
is written here by hand, from an independent source.

The legal texts the server embeds (`internal/legal/documents.json`) are a copy of the
web app's, written by its script; a test in each app fails when it is stale:

```bash
bun scripts/legal-bundle.ts ../api/internal/legal/documents.json
```

With `LOOKLY_ENV=production` the server refuses to start while those texts are drafts;
how the lawyer's final texts are put in: `docs/release/legal-update.md`.

A Go test that fails on a recorded case is a difference to investigate, not a reason to
regenerate. A deliberate difference is listed by name in the test, with its reason.

## Change the contract

The contract is hand-owned (ADR 0003, since B7.5): change `docs/api/openapi.json`, check
it with `bun run openapi:validate` in `apps/web`, run `scripts/generate.sh` here and
`apps/mobile/tool/openapi/generate_api.sh` for the phone. To serve a new operation, add its id to
`internal/httpapi/contract/oapi-codegen.yaml`, remove it from `notYetImplemented` in
`coverage_test.go`, regenerate, and implement the new `Server` method.

## Image

```bash
docker build --build-arg VERSION=<version> apps/api
```

A static binary on `gcr.io/distroless/static-debian12:nonroot` (pinned by digest). `lookly health` is the
Docker health check. The worker container's is `lookly health --worker` (`docker-compose.yml`): it reads
only the database settings (`LOOKLY_ENV`, `DATABASE_URL`, `LOOKLY_DB_MAX_CONNS`, `LOOKLY_LOG_LEVEL`), and
fails when the worker's heartbeat (the `WorkerHeartbeat` row the worker writes every 30 s once River has
started, from a goroutine apart from River) is missing or older than 120 s, or the database does not answer
within 3 s. Healthy proves the worker process is alive and writes to the database, not that River fetches
jobs (the admin panel's system status shows the leader and the scheduled jobs).
