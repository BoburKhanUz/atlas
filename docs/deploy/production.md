# Production server runbook

Status: **code and configuration only** (task P0-E, `docs/plan/H1-P0.md`). No
production server exists yet; setting one up is step V5 of that plan, with the owner's
go-ahead. Production is set up like staging ([`staging.md`](staging.md)) with
`--env production`, on a server of its own; this page lists what differs.

## Staging and production never mix (owner decision D5, MR3)

| | Staging | Production |
|---|---|---|
| Server | the current VPS (to move to `staging.lookly.uz`, D5) | a new VPS of its own (`lookly.uz`) |
| `LOOKLY_ENV` in `deploy/server.env` | `staging` | `production` |
| Compose project (`deploy/stack.sh`) | `atlas` | `lookly-production` |
| Database and images volumes | `atlas_postgres-data`, `atlas_uploads` | `lookly-production_postgres-data`, `lookly-production_uploads` |
| Secrets | generated on the server by `deploy/new-server-env.sh` | the same, generated anew; never copied from staging |
| Backup bucket, token and path | staging's own, `offsite:<bucket>/staging` | production's own, `offsite:<bucket>/production` |
| Alert pings (healthchecks.io) | staging's own two checks | production's own two checks (the Telegram chat may be shared: each alert names its environment) |
| GitHub environment of the Deploy workflow | `server` | `production` |

The Compose project is chosen by `deploy/compose.sh` from `LOOKLY_ENV`; the server
overlay refuses to run without it, and a value in `deploy/server.env` cannot change it.
Staging keeps the name `atlas` because its server's volumes were made under it: another
name would start staging on new, empty volumes. The backup restore
(`deploy/backup/restore.sh`) and the monitor (`deploy/monitor/monitor.sh`) take the same
name, so each finds its own environment's volume and containers.

Both environments on one server are not supported by the setup: they would share
`/opt/lookly`, the container `lookly-caddy`, the network `edge-lookly`, the user
`lookly-deploy` and the systemd timers (planned in `docs/plan/H1.md`, P2-10). A
`deploy/server.env` of one environment makes `setup-server.sh --env` of the other stop.

## What production refuses at start

Each of these stops `lookly serve` and `lookly worker` at once, before anything
listens, with exit code 2 and one message; staging takes them. Tests:
`internal/app/environment_test.go` (each setting alone under production, the same under
staging, and a clean production), and `deploy/stack-test.sh production` in CI's docker
job, which runs the built API image as the server does.

| Staging-only setting | Production's message |
|---|---|
| Apple's Sandbox (`LOOKLY_APPLE_ENVIRONMENT=Sandbox`) | `LOOKLY_APPLE_ENVIRONMENT: Sandbox takes test purchases: not in production` |
| The fake SMS sender (`LOOKLY_SMS_PROVIDER=fake`) | `LOOKLY_SMS_PROVIDER: fake only writes files: ...` |
| A Payme checkout other than the live one (`LOOKLY_PAYME_CHECKOUT_URL`, such as `https://checkout.test.paycom.uz`) | `LOOKLY_PAYME_CHECKOUT_URL: must be https://checkout.paycom.uz (Payme's live checkout) in production; ...` |
| Draft legal texts (D7) | `LOOKLY_ENV=production refuses to start: the legal texts are not final: ...` |

Google Play's test purchases are no setting: the server takes them only outside
production, whatever the settings say (`TestNoSettingTurnsOnGoogleTestPurchasesInProduction`).
The mock AI, the demo weather and plain-http addresses are refused by staging and
production alike.

**Until the lawyer's texts are in, production does not start** (D7,
[`docs/release/legal-update.md`](../release/legal-update.md)): the API, the worker and the
website stop with the legal message, so a production setup stops at its step 7. CI's
production stack therefore runs PostgreSQL and `lookly migrate` and checks that the API
and the worker stop for the legal texts alone; a production server that answers requests
is proven by the Go tests with final test texts, and on the server only after the
lawyer's texts exist.

## Setting it up

The owner provides, for production only: the VPS and the domain's DNS A record; an
OpenAI key with a spending limit; the backup bucket and a token limited to it; the two
age public keys ([`backup-keys.md`](backup-keys.md)); the Telegram bot and chat; two
healthchecks.io checks (backups and the monitor); UptimeRobot on
`https://<domain>/api/health`. Then, on the new server:

```bash
sudo deploy/setup-server.sh --env production lookly.uz
```

Differences from staging:

- `deploy/new-server-env.sh --env production` requires every backup setting (both age
  keys, different and of one kind; a destination ending in `/production`; the bucket's
  address and token; the backup's ping address), the Telegram bot and chat and the
  monitor's ping address. A missing or malformed answer is asked again (three tries), or
  nothing is written.
- Before it starts Lookly, the setup runs `deploy/server-env-check.sh deploy/server.env`,
  which names what is missing (never a value) and stops the setup. A staging file whose
  backup destination ends in `/production` is refused the same way.
- Payment keys are not asked: real payments stay off (H1, Phase 1), and the stack passes
  no payment setting to the containers yet. `internal/config`'s other production rules
  are met by the stack itself (`sslmode=disable` on the stack's private network, log
  level `info`); Apple's root fingerprint and app id are needed only once the App Store
  is turned on, with the owner's approval.
- Run again on production, the setup rebuilds and restarts the live stack, which is a
  deployment (CLAUDE.md rule 8): it asks for the domain to be typed first.
- The Deploy workflow's secrets go into the GitHub environment `production` (Required
  reviewers: the owner), and a deployment is started with the target `production`.

## Rotating keys and secrets

Every change below is made on the server in `/opt/lookly` with `sudo`. On production a
restart is a configuration change: the owner's go-ahead first (CLAUDE.md rule 8).

- **GitHub's deployment key** (staging and production alike): `sudo deploy/setup-server.sh
  --env production --rotate-deploy-key <domain>` makes a new key, tests it, shows
  `DEPLOY_SSH_KEY` and `DEPLOY_SERVER` once and stops; nothing is updated, rebuilt or
  restarted. Replace both secrets in the GitHub environment `production`; the old key no
  longer works.
- **`SESSION_ENC_KEY`**: the staged rotation of
  [`docs/architecture/sessions.md`](../architecture/sessions.md), "Keys"; after each edit of
  `deploy/server.env`, `sudo deploy/compose.sh up -d api worker`.
- **`JWT_SECRET`, `MEDIA_SIGNING_SECRET`**: a new value (`openssl rand -base64 48`, each
  different) in `deploy/server.env`, then `sudo deploy/compose.sh up -d api worker`.
  Tokens and image links signed with the old value stop working at the restart (there is
  no staged rotation for these two).
- **`POSTGRES_PASSWORD`**: PostgreSQL keeps the password its volume was made with, so a
  new value in `deploy/server.env` alone stops the stack from reaching its database.
  Change the role's password in the database first, then the file, then
  `sudo deploy/compose.sh up -d`.
- **`OPENAI_API_KEY`**: replace it, then `sudo deploy/compose.sh up -d api worker`.
- **The backup bucket's token, the Telegram token, the ping addresses**: replace them in
  `deploy/server.env`; the next backup and the next monitor run read them (check with
  `sudo deploy/backup.sh` and `sudo deploy/monitor/monitor.sh --test`).
- **The age keys**: [`backup-keys.md`](backup-keys.md), "Rotating a key".
