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

The Compose project is chosen by `deploy/compose.sh` from `LOOKLY_ENV` and given to
Compose with `-p`, which stands above anything Compose reads from `deploy/server.env`; the
server overlay refuses to run without `compose.sh`. Compose would also read a
`COMPOSE_PROJECT_NAME` (or any `COMPOSE_*`) line from that file, and it takes the last of
several `LOOKLY_ENV` lines and forms the scripts do not read (`export LOOKLY_ENV=...`,
` LOOKLY_ENV=...`, `LOOKLY_ENV =...`, `LOOKLY_ENV: ...`), and after a closing quote it
reads another setting on the same line (`FOO='x' LOOKLY_ENV=...`). So `deploy/compose.sh`,
`deploy/server-env-check.sh` and the deploy command refuse a `deploy/server.env` with a
`COMPOSE_*` setting, a second `LOOKLY_ENV` line, a quoted value, or any line that is not a
plain `NAME=value` (`stack_env` in `deploy/stack.sh`; the message names the line, never a
value).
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
listens, with exit code 2 and one message; staging takes them (of the Payme checkouts only
the two test ones; the Click address alone, but no Click key: below). Tests:
`internal/app/environment_test.go` (each setting alone under production, the same under
staging, and a clean production), and `deploy/stack-test.sh production` in CI's docker
job, which runs the built API image as the server does.

| Staging-only setting | Production's message |
|---|---|
| Apple's Sandbox (`LOOKLY_APPLE_ENVIRONMENT=Sandbox`) | `LOOKLY_APPLE_ENVIRONMENT: Sandbox takes test purchases: not in production` |
| The fake SMS sender (`LOOKLY_SMS_PROVIDER=fake`) | `LOOKLY_SMS_PROVIDER: fake only writes files: ...` |
| A Payme checkout other than the live one (`LOOKLY_PAYME_CHECKOUT_URL`, such as `https://checkout.test.paycom.uz`) | `LOOKLY_PAYME_CHECKOUT_URL: must be https://checkout.paycom.uz (Payme's live checkout) in production; ...` |
| A Click checkout other than the live one (`LOOKLY_CLICK_CHECKOUT_URL`, such as `https://test.click.uz`) | `LOOKLY_CLICK_CHECKOUT_URL: must be https://my.click.uz/services/pay (Click's live checkout) in production; ...` |
| Draft legal texts (D7) | `LOOKLY_ENV=production refuses to start: the legal texts are not final: ...` |

For both checkouts the scheme and host may differ in case and a trailing `/` is dropped;
any other host (a lookalike such as `checkout.paycom.uz.example.com`), plain `http`, a
user part, another path or a port is refused (`TestProductionPinsEachCheckoutToTheLiveOrigin`).

Test purchases of Google Play and Apple are no setting of the server
(`TestNoSettingTakesTestPurchases`): on every server they are taken only from a test
account that payments are on for, which a Super Admin lists in the admin panel (ADR 0023).
The mock AI, the demo weather and plain-http addresses are refused by staging and
production alike.

## What staging refuses at start: real money

A real payment never gives Premium on staging, and staging sends nobody to a real checkout
(owner decision, 2026-12-25). Each of these stops
`lookly serve` and `lookly worker` on staging with exit code 2 and its message
(`TestStagingRefusesEachRealPaymentSetting`; `deploy/stack-test.sh staging` in CI):

| Setting that takes real money | Staging's message |
|---|---|
| Apple's Production (`LOOKLY_APPLE_ENVIRONMENT=Production`) | `LOOKLY_APPLE_ENVIRONMENT: Production takes real purchases: not on staging` |
| Payme with any checkout but its test one, or with keys and no checkout set | `LOOKLY_PAYME_CHECKOUT_URL: must be Payme's test checkout on staging ...` |
| Any Click key (Click has no test checkout) | `LOOKLY_CLICK_SERVICE_ID: Click has no test checkout: not on staging ...` |

Keys connected in the admin panel follow the same rule (ADR 0027): staging refuses Click there,
sends Payme's buyers to the test checkout, and takes only a PayX key whose payments PayX itself
marks as tests; production refuses such a key.

A real Google Play purchase is no setting: staging asks Google about the purchase and
refuses one Google does not mark as a test, whatever the app says
(`TestGooglePurchasesAreTakenByTheirKind`). Not decidable by the server: Payme's test and
live cabinet keys look alike, so staging is given the **test** cabinet's key; with the live key
and that cabinet's address set to staging, staging would take real payments.

**The stores charge before the server is asked.** A real purchase in an app that talks to
staging is refused by the server after Google or Apple has taken the money. Google gives
it back by itself (an unacknowledged purchase, after about 3 days); for Apple no such
refund is known: it would be asked of Apple by hand. So an app built for staging goes only
to licence testers (Google) and TestFlight or sandbox testers (Apple), never to the public.
Their Lookly accounts must also be in the admin panel's list of test accounts: a test
purchase of any other account gives no Premium (ADR 0023).

## What a production start proves today

**Until the lawyer's texts are in, production does not start** (D7,
[`docs/release/legal-update.md`](../release/legal-update.md)): the API, the worker and the
website stop with the legal message, so the first Deploy fails at its health wait, after
the migrations, and says so.

What CI's production stack (`deploy/stack-test.sh production`, docker job) boots, and no
more: PostgreSQL, then `lookly migrate` on it; then it runs `lookly serve` and
`lookly worker` once each from the built API image and checks that each stops with exit 2
and its one message: for the legal texts alone with clean settings, and for the fake SMS
sender, Apple's Sandbox and Payme's test checkout one at a time. The API never answers a
request there, and the worker, the website and Caddy never run: **a full production boot
is blocked by D7**. The owner accepted this partial check on 2026-12-25, with no way around
the legal guard; the full check (a production stack that starts, answers and turns
healthy) is added to CI when the lawyer's final texts are in, before the first production
deployment. A production server that answers requests is proven only by the Go
tests with final test texts, and on a server only after the lawyer's texts exist.
`deploy/check-stack.py` (the check through Caddy) runs in CI on a development stack only:
it takes the outbox volume by name (`--outbox-volume`), not a Compose project, and is not
run against a production stack.

## Setting it up

The owner provides, for production only: the VPS and the domain's DNS A record; an
OpenAI key with a spending limit; the backup bucket **with its lock rule of 7 days or more**
([`backups.md`](backups.md), "The bucket lock": no script notices when it is missing) and a
token limited to it; the two
age public keys ([`backup-keys.md`](backup-keys.md)); the Telegram bot and chat; two
healthchecks.io checks (backups and the monitor); UptimeRobot on
`https://<domain>/api/health`. Then, on the new server:

```bash
git clone -b main https://github.com/BoburKhanUz/atlas.git
cd atlas
sudo deploy/setup-server.sh --env production lookly.uz
```

It builds and starts nothing: Lookly starts with the first Deploy from GitHub (target
`production`), and then, in `/opt/lookly`, `sudo deploy/setup-server.sh --env production
--first-admin lookly.uz` checks HTTPS and creates the first Super Admin
([`staging.md`](staging.md), "Quick setup").

Differences from staging:

- On a first run the production settings are asked first, before the system update,
  Docker, the firewall and the entrance change anything, so a missing backup or alert
  value stops the setup with the server untouched (staging asks at step 5).

- `deploy/new-server-env.sh --env production` requires every backup setting (both age
  keys, different and of one kind; a destination ending in `/production`; the bucket's
  address and token; the backup's ping address), the Telegram bot and chat and the
  monitor's ping address. A missing or malformed answer, or a pair of keys that are equal
  or of two kinds, is asked again on a terminal (three tries); without a terminal it is
  refused at once. Either way nothing is written until every answer is right.
- Before it starts Lookly, the setup runs `deploy/server-env-check.sh deploy/server.env`,
  which names what is missing (never a value) and stops the setup. A staging file whose
  backup destination ends in `/production` is refused the same way.
- Payment keys are not asked: real payments stay off (H1, Phase 1), and the stack passes
  no payment setting to the containers; Click, Payme and PayX are connected in the admin
  panel (ADR 0027). `internal/config`'s other production rules
  are met by the stack itself (`sslmode=disable` on the stack's private network, log
  level `info`); Apple's root fingerprint and app id are needed only once the App Store
  is turned on, with the owner's approval.
- Run again on production, the setup updates the server and can restart the live stack
  (CLAUDE.md rule 8): it asks for the domain to be typed first.
- Payme's cabinet has a test key and a live key, and nothing in the key tells them apart:
  once payments are turned on, production's Payme key (the panel's or `LOOKLY_PAYME_KEY`) is the **live** cabinet key
  only, never the test one. With the test key on production, real payments fail, and a test
  payment, made with no real money, could give real Premium: the server cannot see the
  mistake. After every change of this key the small real payment below is made again.
  Owner decision, 2026-12-25; the check before sales is below.
- **Every deployment makes its own backup** before the migrations and stops when it fails
  ([ADR 0022](../adr/0022-servers-run-the-images-ci-tested.md)); none has to be made by hand.

## Before sales open: one small real payment

Owner decision, 2026-12-25. Real payments stay off until the owner approves turning them
on, and the payment itself is a second approval. In order, each with the owner present:

1. The lawyer's texts are final and production runs with payments off.
2. The Google refund fix (merged on 2026-12-25, `docs/plan/H1.md`, R1) is in the version
   running in production. How it is proven there is still to be agreed with the owner:
   until it is, no Premium sale starts (owner, 2026-12-24).
3. The owner approves turning payments on for the check. In the admin panel's settings the
   owner's own account goes on the list of test accounts, and payments are turned on for
   the listed accounts only, never for everyone (ADR 0023).
4. The owner connects the live Payme key in the admin panel ("To‘lov usullari"), never in a chat.
5. One payment of the smallest plan from the owner's account, then its refund from Payme's
   cabinet: Premium starts after the payment and ends after the refund, and the amounts in
   the admin panel and in Payme's cabinet agree.
6. Click is not covered by this: it has no test checkout, so its first payment would be a
   real one. Before Click is offered the owner decides on the same check for it.
   PayX with its live key needs the same check, except that its refund is not announced:
   Premium is ended by hand on the user's card (`docs/plan/PX-payment-keys.md`).
7. The result goes to `docs/plan/H1.md`, section 8. Opening sales is a separate approval.

## GitHub's `production` environment (before the first Deploy to production)

**Decided by the owner on 2026-12-25: protected before the first production deployment.**
The owner sets it up. The protected `main` branch it needs exists since 2026-12-27. A run that
day named `production` before this was done and stopped at its missing secrets
(`docs/plan/H1.md`, section 8): GitHub may have made the environment then, without protection,
so look for it under Settings > Environments first and protect that one.

Set it up in GitHub (Settings > Environments) **before** Deploy is first run with the
target `production`: a run for an environment that does not exist makes one with no
protection, and the run would get no approval step.

- **Required reviewers**: the owner. Each production deployment waits for the owner's
  approval. "Prevent self-review" stays off while the owner is the only reviewer and
  starts each run (on, nobody could approve); turn it on once a second reviewer exists, so
  whoever starts a run (a bot, a session acting for the owner) cannot approve it too.
- **Deployment branches and tags**: Selected, with the protected `main` branch only (Settings
  > Branches: no force-push, no deletion), never `claude/*` or another working branch.
- **Environment secrets** `DEPLOY_SSH_KEY` and `DEPLOY_SERVER`, the ones the production
  setup showed.
- **No repository secrets of the same names**: under Settings > Secrets and variables >
  Actions > Repository secrets there must be no `DEPLOY_SSH_KEY` or `DEPLOY_SERVER`; a
  repository secret stands in for a missing environment secret and would bypass the
  environment's protection.

A deployment, and a rollback, is started with the target `production`. The workflow then
ends each of its requests to the server in `production` (`load`, `deploy`, `rollback`);
staging's have no such word. Each server compares the request with its own `LOOKLY_ENV`
(`deploy/remote-deploy.sh`, `stack_target_matches` in `deploy/stack.sh`) and refuses one
meant for the other server, naming both, with nothing changed: staging's key and address
filed by mistake under `production` (or the reverse) can do nothing on the wrong server.

## Rotating keys and secrets

Every change below is made on the server in `/opt/lookly` with `sudo`. On production a
restart is a configuration change: the owner's go-ahead first (CLAUDE.md rule 8).

- **GitHub's deployment key** (staging and production alike): `sudo deploy/setup-server.sh
  --env production --rotate-deploy-key <domain>` makes a new key, tests it, shows
  `DEPLOY_SSH_KEY` and `DEPLOY_SERVER` once and stops; nothing else is installed, updated
  or restarted (it refuses a server without the deployment command: set that server up
  first). If the old key may be stolen, do not begin here:
  [`staging.md`](staging.md), "If the key may be stolen", removes it first. Replace both
  secrets in the GitHub environment `production`; the old key no longer works. The old key
  is replaced before the new one is tested: if SSH refuses the new one, the setup removes
  it and stops, and GitHub cannot deploy until a key works; fix what it names, then run the
  same command again.
- **`SESSION_ENC_KEY`**: the staged rotation of
  [`docs/architecture/sessions.md`](../architecture/sessions.md), "Keys"; after each edit of
  `deploy/server.env`, `sudo deploy/compose.sh up -d api worker`.
- **The Telegram bot's token** is not in `deploy/server.env`: BotFather's `/revoke`, then
  Tizim sozlamalari → Telegram bot → "Tokenni almashtirish" (ADR 0026).
- **The SMS gateway's key**, when connected in the panel: make a new key in the gateway's
  cabinet, Tizim sozlamalari → SMS xizmati → "Kalitni almashtirish", then delete the old key in
  the cabinet.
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
