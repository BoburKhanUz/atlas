# Staging server runbook

Status: **staging runs on the owner's VPS** (Ubuntu 24.04, `lookly.uz`), set up on 2026-12-07 with the quick setup below; the first Deploy from GitHub (commit 25409be) passed the same day, and `https://lookly.uz/api/health` answered with that version and a healthy database. Not yet checked there: the phone app against it, sign-up and an upload with the real OpenAI key, backups. The stack below was run locally on 2026-11-28 with the files of this repository: `lookly migrate`, the API, the worker, the website and Caddy, checked through Caddy by `deploy/check-stack.py` (also run by CI on every push), and a backup and restore. HTTPS on a real domain and the phone against it are not checked yet. The staging contract is in [`docs/ai/staging.md`](../ai/staging.md); every variable an operator sets is described in [`deploy/server.env.example`](../../deploy/server.env.example) and [`.env.example`](../../.env.example) (the website's `LOOKLY_API_INTERNAL_URL` is fixed in `docker-compose.yml`).

The stack (`docker-compose.yml`): PostgreSQL 16; `migrate` (the Go image, `lookly migrate`, once per start); `api` (`lookly serve`); `worker` (`lookly worker`: reset mail, the purge of a deleted account's images, the hourly cleanup and storage sweep); `web` (the website: landing page, legal pages, the reset-link page; the landing page reads its store links from `http://api:8080`, so its badges say "Tez kunda" while the API is down); `caddy`, Lookly's entry point, which sends `/api/*` to the API and everything else to the website. On a server no service of the stack publishes a port: the server's shared entrance (`/opt/edge`, from `deploy/edge/`) holds ports 80 and 443 and the HTTPS certificates of every project on the server, and passes the domain's requests to Lookly's Caddy (`lookly-caddy`) over Lookly's own Docker network `edge-lookly`, which only Lookly's Caddy and the entrance join. The layout, and how another project is added to the same server: [`server-layout.md`](server-layout.md).

Files:

| File | Purpose |
|---|---|
| `deploy/compose.server.yml` | Overlay on `docker-compose.yml`: no port on the host at all, Lookly's Caddy named `lookly-caddy` on the network `edge-lookly` (labelled `edge.entrance=true`, so the entrance joins it), `TRUSTED_PROXIES=private_ranges`, `LOOKLY_ENV` required, `PUBLIC_BASE_URL` from the domain, restart policies, memory limits, log rotation (5 × 10 MB per container); no build: the images are the ones CI tested ([ADR 0022](../adr/0022-servers-run-the-images-ci-tested.md)) |
| `deploy/caddy/Caddyfile` | Lookly's routing on plain http port 80, HSTS (the apps set their other security headers), and the visitor's address as the only `X-Forwarded-For` entry for the API; on a server it believes the entrance's header (`TRUSTED_PROXIES`). Its directory is mounted, not the file, so a changed file reaches the running Caddy, which each deployment reloads |
| `deploy/edge/` | The server's shared entrance (Caddy on 80/443 for every project; [`server-layout.md`](server-layout.md)), copied to `/opt/edge` once |
| `deploy/setup-server.sh`, `deploy/new-server-env.sh` | The one-script setup below |
| `deploy/remote-deploy.sh`, `deploy/check-images.py`, `deploy/deploy-sudoers.sh` | The server's side of the Deploy workflow (load, deploy, rollback), installed as `/usr/local/sbin/lookly-deploy` with its helpers in `/usr/local/lib/lookly-deploy`; its sudo rule |
| `deploy/github-deploy.sh` | The Deploy workflow's own steps, on GitHub's machine |
| `deploy/server.env.example` | Settings template with the AI configuration (OpenAI only, owner decision 2026-11-27); copied to `deploy/server.env` (git-ignored) on the server |
| `deploy/compose.sh` | `docker compose` with the base file, the overlay and `deploy/server.env`; refuses a `LOOKLY_ENV` other than `staging` or `production`; it runs the images of the checked-out commit (its full id is their tag, and `/api/health` shows it) and sets each container's memory limit |
| `deploy/check-stack.py` | Checks a running stack through Caddy: routing, security headers, sign-up, an upload, its signed image and its analysis by the worker, a reset request; it creates and deletes one test account, and refuses an address other than this machine without `--remote` |
| `deploy/check-web-api.js` | Run inside the website's container (CI's docker job): checks that the website reaches the API at `LOOKLY_API_INTERNAL_URL`, where the landing page reads its store links |
| `deploy/backup.sh` | One backup now: database and images, checked by a full restore, encrypted to two age keys, copied to the off-site bucket (`deploy/backup/`, the Compose service `backup`; [`backups.md`](backups.md)) |
| `deploy/systemd/lookly-backup.{service,timer}` | The daily backup at 03:15 Tashkent, installed by `deploy/setup-server.sh` |
| `deploy/monitor/monitor.sh`, `deploy/systemd/lookly-monitor.*` | The monitor: health checks every 5 minutes, alerts to Telegram and/or e-mail, a ping to healthchecks.io ([`monitoring.md`](monitoring.md)) |

## What the owner provides

| Item | Requirement |
|---|---|
| Server | Ubuntu 24.04 LTS (the setup script was written and tested for it), public IPv4, SSH key login. Estimate: 2 vCPU, 4 GB RAM (the default memory limits are made for it; nothing is built on the server), 40 GB disk |
| Domain | A host name such as `staging.<your domain>` with a DNS **A** record pointing at the server and no **AAAA** record (the server is reached over IPv4 only); with Cloudflare, the record stays "DNS only" (grey cloud), or the setup cannot see the domain point at the server. It serves the website and the API (`/api/*`), as `lookly.uz` will |
| AI key | `OPENAI_API_KEY` (text and clothing photos) from a billing-enabled account with a spending limit or budget alert set at the provider. Production and staging refuse Gemini at start (owner decision 2026-11-27: its terms forbid apps likely to be used by people under 18) |
| Data | Staging holds test accounts and test images only ([`docs/ai/staging.md`](../ai/staging.md)) |

## Quick setup: one script

Steps 1 to 3 below are done by `deploy/setup-server.sh` on a fresh Ubuntu 24.04 server, together with the first Deploy from GitHub, which brings the images and starts Lookly. Before it: point the domain's DNS **A** record at the server's public IPv4, allow TCP 22, TCP 80, TCP 443 and UDP 443 in the provider's firewall if the provider has one, and set a monthly spending limit in the OpenAI account (everyone who signs up on the server uses its AI). Log in as the server's sudo user, preferably over SSH, where the OpenAI key can be pasted (many web consoles cannot paste), then:

```bash
sudo apt-get install -y git        # only if git is missing
git clone -b claude/kind-lovelace-jcagr9 https://github.com/BoburKhanUz/atlas.git
cd atlas
sudo deploy/setup-server.sh <domain>
```

The clone needs no key while the repository is public (a private repository needs a read-only deploy key on the server, which the script does not set up). The script refuses a domain that is not a lower-case host name, output that goes to a pipe or a file (it shows a key once), SSH settings that would refuse GitHub's key (`AllowUsers`, `AllowGroups`, `PubkeyAuthentication no`), and warns when the server has less than about 4 GB of memory or 20 GB of free disk. Then it:

- clones the same branch and commit into `/opt/lookly`, owned by root, and continues from there: a deployment runs as root, so only root may change its files. The clone it was started from is not used again and can be deleted;
- updates the system (waiting while cloud-init holds the package lock), installs Docker (refusing the snap package) and limits every container's logs (`/etc/docker/daemon.json`, 5 × 10 MB, when the file does not exist yet);
- opens only SSH (port 22 and any other port sshd listens on), HTTP and HTTPS in ufw;
- installs and starts the shared entrance in `/opt/edge` if the server has none (it refuses when another program already holds port 80 or 443);
- writes `deploy/server.env` (`deploy/new-server-env.sh`): `LOOKLY_ENV=staging`, the domain, every secret generated with `openssl` and never shown, and the OpenAI key typed without echo (it shows only the key's length and last four characters), then the backup settings (the two age public keys, the bucket, its keys and the backup's healthchecks.io address; [`backups.md`](backups.md)), then the alert channels and the monitor's healthchecks.io address, each of which may be skipped on staging (the secrets and ping addresses typed without echo; [`monitoring.md`](monitoring.md));
- waits up to 15 minutes until the domain points to the server's public IPv4, and refuses a domain with an IPv6 (AAAA) record: behind Docker's port forwarding every IPv6 visitor would arrive with the same address and share one rate limit. On a provider that puts the server behind NAT it asks for the public address; it can also be given as `sudo LOOKLY_PUBLIC_IP=<address> deploy/setup-server.sh <domain>`;
- on a server where a release runs already, starts it with the current settings; on a new one nothing is started, because the images come with the first Deploy; gives `/opt/edge/reload.sh` the site file `lookly.caddy` (the domain to `lookly-caddy:80`), which checks the whole configuration with the file before installing it in `/opt/edge/sites/` and leaves `sites/` unchanged when it is refused; installs and starts the daily backup's timer (`lookly-backup.timer`, 03:15 Tashkent, and warns when the backup settings are empty) and the monitor's timer (`lookly-monitor.timer`, and warns when no alert channel is set);
- prepares the deployment from GitHub (below) and shows its two secrets once.

**Then, on a new server, in this order:**

1. in GitHub, the environment and its two secrets ("Deploy from GitHub" below), then Actions > **Deploy** > Run workflow (action `deploy`, target `staging`) and the approval. The database is empty, so this first deployment alone takes no backup;
2. on the server, `cd /opt/lookly && sudo deploy/setup-server.sh --first-admin <domain>`: it waits up to 5 minutes for HTTPS and asks for the first Super Admin (e-mail, name, password typed twice without echo; three tries).

Until step 1 is done the monitor reports that Lookly does not run, and a backup fails.

Run again from `/opt/lookly` (`cd /opt/lookly && sudo deploy/setup-server.sh <domain>`), it keeps `deploy/server.env`, Docker, the entrance and the release that runs (once one has been deployed, only a deployment or a rollback moves `/opt/lookly`), installs the current deployment command (not while an older release runs after a rollback) and repeats the other steps, which are safe to repeat; it refuses a `deploy/server.env` of another environment than the one asked for (`--env`, staging by default), and does not run while a deployment runs. **To take new versions from another branch** (such as `main` instead of a working branch), run the setup from a separate checkout of that branch (`git clone -b main https://github.com/BoburKhanUz/atlas.git && cd atlas && sudo deploy/setup-server.sh <domain>`): it asks for the branch's name to confirm, keeps the release that runs, and refuses a branch that does not contain it. Then select the new branch in GitHub too (Settings > Environments > `server` > Deployment branches). The stack runs as the Compose project `atlas` (`deploy/stack.sh`), the name its volumes `atlas_postgres-data` and `atlas_uploads` were made under; a production server is set up with `--env production` on a server of its own ([`production.md`](production.md)). Mail stays `disabled` and storage `local`: edit `deploy/server.env` for SMTP or R2 later, then `sudo deploy/compose.sh up -d`. Keep every edit a plain, unquoted `NAME=value` line, with one `LOOKLY_ENV` line and no `COMPOSE_*` setting: `compose.sh`, the deploy command and the restore refuse anything else and name the line ([`production.md`](production.md)). The file `new-server-env.sh` writes is already in that form; a hand edit made on the staging server before this rule should be checked once with `sudo deploy/server-env-check.sh deploy/server.env` before the first deployment after it.

After a quick setup every command below runs in `/opt/lookly` with `sudo` (`compose.sh` says so when it cannot read the settings): `deploy/compose.sh`, `deploy/backup.sh` (the daily systemd timer runs it; [`backups.md`](backups.md)) and `git`. The log stream in step 4 runs as `ssh -t <server> 'cd /opt/lookly && sudo deploy/compose.sh logs ...'`. CI's docker job tests `deploy/new-server-env.sh`, `deploy/compose.sh`, the server overlay, the entrance's files and the deploy command's request check (`deploy/compose-test.sh`); the script as a whole ran on the staging server on 2026-12-07 (Ubuntu 24.04).

## 1. Prepare the server (once)

```bash
sudo apt update && sudo apt -y upgrade
# Docker Engine with the Compose plugin (https://docs.docker.com/engine/install/ubuntu/)
curl -fsSL https://get.docker.com -o get-docker.sh
sudo sh get-docker.sh
sudo usermod -aG docker "$USER"     # log out and in again
# Firewall: SSH, HTTP (certificate challenge, redirect) and HTTPS
sudo ufw allow OpenSSH
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw allow 443/udp
sudo ufw enable
```

Ports that Docker publishes bypass ufw. The overlay therefore publishes none: only the shared entrance publishes 80 and 443 ([`server-layout.md`](server-layout.md)), and PostgreSQL, the API and the website are reachable only inside the Compose network. Without the quick setup, install the entrance by hand as `server-layout.md` shows before step 3. The overlay uses Compose's `!reset` tag; it was checked with Docker Compose v5.3.1, so use the current Compose plugin that the script installs.

## 2. Code and settings

```bash
git clone https://github.com/BoburKhanUz/atlas.git   # private: use a deploy key or a read-only token
cd atlas
git checkout <branch to deploy>                        # today: claude/kind-lovelace-jcagr9
cp deploy/server.env.example deploy/server.env
chmod 600 deploy/server.env
```

Fill in every empty value in `deploy/server.env`. Generate each secret separately:

```bash
openssl rand -hex 24      # POSTGRES_PASSWORD
openssl rand -base64 48   # JWT_SECRET, then again for MEDIA_SIGNING_SECRET
openssl rand -base64 32   # SESSION_ENC_KEY
```

Set `ATLAS_DOMAIN` to the host name only (no `https://`) and `LOOKLY_ENV` to `staging` (or `production`). Keep the file on the server; never copy it into the repository, a chat or a ticket.

E-mail (sign-in codes and password reset): fill in the `SMTP_*` values and `MAIL_FROM` of any SMTP provider, then set `MAIL_TRANSPORT=smtp`. With `MAIL_TRANSPORT=disabled` (the template's value) the rest works, the app does not offer signing in with an e-mail address, and "forgot password" says reset is unavailable. The new app has no password sign-in (`docs/plan/AU-one-sign-in.md`): with mail and SMS sign-in both off nobody can get in, so turn on at least one of them before releasing it. The links point to `https://<ATLAS_DOMAIN>/reset-password`. Check it once after the start: request a reset for your own account; a failed send shows in the log as `password reset request failed` with the reason, for example `unable to verify the first certificate` or an authentication error (the user still sees the neutral answer).

The Telegram bot (`docs/plan/TG-telegram-bot.md`, "Connecting the bot") is connected in the
admin panel, not here. Staging needs a bot of its own: a bot sends its updates to one server.

SMS sign-in codes (B9, `docs/plan/B9.md`) go through the owner's gateway once a Super Admin
connects it in Tizim sozlamalari → "SMS xizmati" (`docs/plan/SP-sms-panel.md`): the key, the
daily limit, a test SMS and the switch are there, and nothing of it is set here. What
follows is the other way, for a server without a gateway connected in the panel; one
connected there comes first.

It is off by default, twice over. With
`LOOKLY_SMS_PROVIDER` empty (the template's value) the server has no SMS provider and
the four phone routes answer `FEATURE_DISABLED` whatever the switch says; with a
provider set, phone sign-in still stays off until a Super Admin turns on "SMS orqali
kirish" in Tizim sozlamalari. On staging use `LOOKLY_SMS_PROVIDER=fake`: nothing is
sent, each code is written to a file in the API container's `/data/sms-outbox`
(readable only by the container's user; lost when the container is recreated). The
image has no shell, so copy the files out to read a code, for example
`deploy/compose.sh cp api:/data/sms-outbox /tmp/sms-outbox`, and delete the copy
afterwards (each file holds a code that signs in). `fake` is refused in production.
Real SMS go through Eskiz (`LOOKLY_SMS_PROVIDER=eskiz`) with `LOOKLY_SMS_ESKIZ_EMAIL`,
`LOOKLY_SMS_ESKIZ_PASSWORD` (a secret: only in `deploy/server.env`) and
`LOOKLY_SMS_ESKIZ_FROM`; every SMS is paid, the text (and that of the panel's
test SMS, `sms.TestText`) must first be registered as a template in the Eskiz cabinet, and a live send needs the owner's approval with a cost
cap. Or they go through the owner's gateway (`LOOKLY_SMS_PROVIDER=onlinegroup`) with
`LOOKLY_SMS_ONLINEGROUP_API_KEY` (a secret: the `sk_...` key shown once when the app is
made in the gateway's cabinet, with the `sms:send` scope; only in `deploy/server.env`)
and, only for another gateway than `https://sms.onlinegroup.uz`,
`LOOKLY_SMS_ONLINEGROUP_BASE_URL` (https only). The gateway queues each message and
sends it later from its phones' SIM cards; a queued code that is not sent within its
5 minutes is dropped. A staging gateway may queue but never send to numbers outside
its allowed list (`BLOCKED_NOT_ALLOWED` in its dashboard). A live send needs the
owner's approval too.

`LOOKLY_SMS_PER_DAY` (empty: 1000) is the most codes the whole server sends by SMS in a
Tashkent day, for all users and purposes together: with the price of one SMS it is the
most a day can cost. **The trade-off:** once it is reached, nobody can sign in or link a
number by SMS until midnight, whoever used it up; the app says to try again tomorrow,
and e-mail and Telegram sign-in go on (a Telegram sign-in that needs an SMS proof does
not). So keep it well above a busy day's real use, and raise it (then restart the API)
when growth needs it. The API's log has one `sms.day_ceiling` warning a day at 80
percent (`"state":"near"`) and one when it is reached (`"state":"reached"`):
`sudo deploy/compose.sh logs api | grep sms.day_ceiling`.

## 3. Start

A server runs the images CI tested and builds nothing, so they must be there first: by the Deploy workflow (above), or by hand from the artifact `images-<commit>` of that commit's CI run (Actions > CI > the run > Artifacts; checked out here must be the same commit):

```bash
sha256sum -c images-<commit>.tar.gz.sha256
docker load -i images-<commit>.tar.gz
deploy/compose.sh up -d --no-build
deploy/compose.sh up -d --no-build --wait api web caddy   # until the API, the website and Caddy are healthy
deploy/compose.sh ps
# The domain at the entrance (it also joins Lookly's network edge-lookly, made by the first command)
printf '%s {\n\treverse_proxy lookly-caddy:80\n}\n' "<ATLAS_DOMAIN>" > /tmp/lookly.caddy
sudo /opt/edge/reload.sh /tmp/lookly.caddy && rm /tmp/lookly.caddy
curl -fsS "https://<ATLAS_DOMAIN>/api/health"
```

Order: PostgreSQL starts; `migrate` makes or continues the schema and exits; the API and the worker start (each refuses to start when a secret, the storage, the mail or the AI configuration is invalid, and `deploy/compose.sh logs api` names the variable; in production also while the legal texts are drafts, `docs/release/legal-update.md`); the website starts (in production it too refuses draft legal texts); Caddy starts once the API and the website are healthy. The entrance obtains the certificate within a minute of `reload.sh` installing `/opt/edge/sites/lookly.caddy`. The second command waits for the services that serve the site (the API, the website, Caddy); the worker is not waited for, so a worker that cannot start does not hold the deploy, and its state shows in `deploy/compose.sh ps` (its health check, `lookly health --worker`, turns healthy at its first heartbeat, written once its job queue has started). Certificate problems (DNS not pointing here, port 80 closed) show in `sudo docker compose -f /opt/edge/compose.yml logs caddy`. Caddy's `reverse_proxy` sets no response timeout by default and neither `deploy/caddy/Caddyfile` nor the entrance sets one. Since B12 no request waits for an AI provider (ADR 0016): the garment analysis, the stylist's answer and the stylist's choice among the outfits run in the worker, which reads the same AI settings and key as the API. The longest request is an upload on a slow connection (the API allows any request 30 s and an upload 90 s), so a proxy timeout, if one is ever added, must stay above 90 s.

### The first Super Admin

The admin panel (`https://<ATLAS_DOMAIN>/admin`) has no sign-up: the first Super Admin
is made on the server, and invites the other admins from the panel (Adminlar). Run it
in the API's image with the server's settings, from the repository root; the password
is passed through the environment (`-e ADMIN_PASSWORD` without a value), so it is never
on a command line, in the shell history or the process list:

```bash
read -rs ADMIN_PASSWORD; export ADMIN_PASSWORD   # at least 12 characters, a letter and a digit
deploy/compose.sh run --rm --no-deps -e ADMIN_PASSWORD api admin create --email <e-mail> --name "<name>"
unset ADMIN_PASSWORD
```

Then sign in at `/admin/login` with that e-mail and password and connect an
authenticator app (the page shows a QR code and the key). An admin who lost both the
password and the authenticator is recovered the same way with
`api admin reset --email <e-mail>`: a new password, the sessions ended, the
authenticator set again at the next sign-in. Both commands are written to the audit
log (`apps/api/README.md`, "Operator commands").

## 4. Check it (from a development machine)

```bash
python3 -I -B deploy/check-stack.py https://<ATLAS_DOMAIN> --remote
```

It holds no key. With the stack's AI on (the template's staging settings), its one upload is one paid clothing analysis: run it with the owner's approval (CLAUDE.md rule 4). Never against production: it creates (and deletes) a test account. On a server the reset mail is sent or disabled, not written to a volume, so the worker is not checked here: `deploy/compose.sh logs worker` shows its jobs. Then the AI smoke (a dedicated smoke account needs a birth date and both AI consents first, [`docs/ai/staging.md`](../ai/staging.md); the upload's analysis, the stylist, the outfit explanation, the colour profile, and the log's monitoring and privacy), in real mode about 5 billable requests, also with the owner's approval:

```bash
# The API's log streams into a file on this machine during the run (the log step reads it at the end):
ssh <server> 'cd /opt/lookly && sudo deploy/compose.sh logs -f --no-color --no-log-prefix --since 1m api' > /path/outside/repo/staging.log &
cd apps/web
STAGING_BASE_URL=https://<ATLAS_DOMAIN> STAGING_SMOKE_PROVIDER=real STAGING_SMOKE_REAL_PROVIDER_OPT_IN=1 \
  STAGING_SMOKE_LOG_FILE=/path/outside/repo/staging.log LOOKLY_BINARY=<built lookly> \
  bunx playwright test -c playwright.staging.config.ts
```

Stop the `ssh` afterwards (`kill %1`) and delete the log file: it is the server's log. Details and the mock mode: [`docs/ai/staging.md`](../ai/staging.md).

## 5. Phone build against staging

```bash
cd apps/mobile
cat > config/staging.json <<'JSON'
{ "ATLAS_ENV": "staging", "ATLAS_API_BASE_URL": "https://<ATLAS_DOMAIN>" }
JSON
flutter build apk --release -PallowDebugSigning=true --dart-define-from-file=config/staging.json
adb install -r build/app/outputs/flutter-apk/app-release.apk   # or copy the APK to the phone
```

Without a local Android toolchain, GitHub builds the same APK: Actions > **Staging APK** > Run workflow (the branch, and the server's domain, `lookly.uz` by default). In about 15 minutes the run's page holds `lookly-staging-apk`, a zip with `lookly-staging-<commit>.apk`, kept 14 days (`.github/workflows/staging-apk.yml`; no secrets, the debug key).

`config/staging.json` is git-ignored. A debug-signed release build is for the team's own test phones only: never publish or share it outside the team ([`apps/mobile/config/README.md`](../../apps/mobile/config/README.md)).

## Deploy from GitHub

After a quick setup, a new version goes to the server with GitHub > Actions > **Deploy** > Run workflow on the branch the server was set up with, action `deploy` and the target `staging`, then the owner's approval of the run (`.github/workflows/deploy.yml`, [ADR 0022](../adr/0022-servers-run-the-images-ci-tested.md)). Only by hand: each deployment is the owner's decision, and on production one needs the owner's go-ahead (CLAUDE.md rule 8), which also covers the database migrations and the backup every deployment makes.

**Once, in GitHub** (the setup script shows these steps with the repository's link): Settings > Environments > New environment `server` (staging's; production has its own environment `production`, [`production.md`](production.md)); Required reviewers: the owner (each run waits for the owner's approval); Deployment branches and tags: the deployed branch only; then the two environment secrets `DEPLOY_SSH_KEY` and `DEPLOY_SERVER`. Environment secrets are given only to a job that names the environment, from an allowed branch, after the approval, so another workflow or branch cannot read the key, as it could read a repository secret.

The workflow:

1. refuses a commit whose latest CI run for a push to that branch did not pass, or skipped a job (CI runs for pushes only on the branches named under `push` in `.github/workflows/ci.yml`: a server set up with another branch needs it added there first; one exception: GitHub had no Mac to start an iOS job on, and every other job is green; the log then warns that the iPhone app of this commit is not tested), and downloads the images that very run built and tested (the artifact `images-<commit>`, kept for 30 days; GitHub re-runs a CI run only in that time too, so for an older commit push a new one, wait for its green CI and deploy that), checking their sha256. If they are missing, it stops before it contacts the server;
2. rebuilds the key from what lies between its BEGIN and END lines (copying from a terminal can join its lines or add spaces and carriage returns), checks it, and logs in as `lookly-deploy`, checking the server's host key from `DEPLOY_SERVER`. `DEPLOY_SERVER` is one line, `lookly-deploy@<IP address>[:port] <domain> <key type> <key>`, such as `lookly-deploy@203.0.113.7 lookly.uz ssh-ed25519 AAAA...`: SSH goes to the IP address, so a Cloudflare proxy turned on later cannot break it, and the domain is used for the health check in step 5;
3. sends the images (`load <commit> <sha256>`): the server checks their size (also with every layer unpacked, against the free disk), their sha256 and that the archive holds exactly Lookly's three images of that commit, and only then gives it to Docker. Nothing that runs changes;
4. asks `deploy <commit>`. The server fetches the branch from the GitHub address in `/etc/lookly-deploy.conf` and takes only the branch's latest commit, and only if it contains the running version (an older commit, or the branch force-pushed back, would be a downgrade); refuses local changes in `/opt/lookly` and incomplete settings; **makes a backup (`pre-deploy`)**; runs the database migrations alone; switches the API, the worker, the website and Caddy, without building anything; waits until all are healthy; writes the release to `/var/lib/lookly/releases`; removes Lookly's own images older than the last 5 releases. A step that fails stops the ones after it: until the switch the version before keeps running and `/opt/lookly` goes back to it;
5. waits until `https://<domain>/api/health` shows the commit's version.

One request runs at a time. A deployment and a rollback run in their own session with their output in `/var/lib/lookly/deploy.log` (root's only), so a cancelled run or a dropped connection does not stop them half-way.

The run's log on GitHub is public while the repository is. So it says only that the backup or the migrations failed; what they printed themselves (a database error can quote a user's data) is on the server, until the next deployment: `sudo cat /var/lib/lookly/deploy-details.log`. Do not copy that text into a chat or an issue before reading it.

**The backup settings must be filled in** (`LOOKLY_BACKUP_*` in `deploy/server.env`, [`backups.md`](backups.md)), on staging too: without a working backup there is no deployment. The one exception, decided by the owner on 2026-12-29: a **staging** server whose `deploy/server.env` says `LOOKLY_BACKUPS=off` deploys without one, runs no daily backup and gets no backup alert. Data that a migration or a fault damages there cannot be brought back. Production refuses the setting. After changing it, run the setup again (it switches the daily timer).

### Going back to an earlier version

Actions > Deploy > Run workflow with action `rollback`, the target, and in `commit` the full id of the release to go back to; then the approval. The end of each deployment's log lists the releases that can be chosen: up to 5, whose images are still on the server. A rollback starts that release's containers with its own compose files, runs no migration and never touches the database. Going forward again is the same, `rollback` with the newer commit, as long as both releases have the same database schema; otherwise, and always after a restore, it is a new deployment, which migrates.

If the database has a migration newer than that release knows, the server **refuses and changes nothing**, because older code on a newer schema can fail or damage data. Then either deploy a fix (usually better: nothing is lost), or, with the owner's approval, go back together with the database: the refusal names the backup made before the newer release and the command to restore it ([`backups.md`](backups.md), "Going back to an older release together with the database"). Everything users did since that backup is lost. The named backup may be gone (pre-deploy backups are deleted after `LOOKLY_BACKUP_KEEP_PRE_DEPLOY_DAYS`): then take the newest one from before that release.

Never start an older release by hand on such a database: one older than sign-in through the Telegram bot (migration 00028) leaves Telegram links that must be cleared before the newer release starts again. The step is in [`TG-telegram-bot.md`](../plan/TG-telegram-bot.md), "Rolling the server back".

### After a security fix: retire the releases that have the hole

A rollback starts an old release with everything that was wrong in it. So once a security fix is deployed, take away the way back to the releases without it, on the server:

```bash
sudo lookly-deploy check                                # lists the releases a rollback can go to
sudo lookly-deploy retire <full commit id> <another>    # each one that has the hole: usually all but the newest
```

The server then never loads, deploys or goes back to these commits again, whoever asks, and removes their images. The running release cannot be retired: deploy the fix first. GitHub's key cannot ask for this. It is final, and with all older releases retired the way out of a bad deployment is the next fix, so do it when the fix has proved healthy, the same day.

### How the server side is limited

`lookly-deploy` is a system user with no password; its only key, in a root-owned `/var/lib/lookly-deploy/.ssh/authorized_keys`, can run nothing but `/usr/local/sbin/lookly-deploy` (`restrict,command=...`: no shell, no forwarding, no terminal); `/etc/sudoers.d/lookly-deploy` lets it run that one command as root, with the exact arguments of `check`, `load`, `deploy` and `rollback` only (every hex digit is spelled out in the rule, `deploy/deploy-sudoers.sh`); root's script uses only root's files. Before showing the key, the setup logs in with it once (`check`), so a refused key is found on the server, not in GitHub.

Anyone who can push to the deployed branch decides what runs on the server once the owner approves a run. Keep that branch's push access to the owner (and Claude's session), and protect it in GitHub (Settings > Branches: no force-push, no deletion).

**Whoever holds the key itself needs no approval.** The approval is GitHub's, and guards the key inside GitHub; the server checks the images' names and digests, not who built them. With a stolen key somebody can load images of their own under the id of the branch's latest commit, if that has not been deployed yet, and start them. They then run as Lookly: with the live database, the users' photos and every secret in `deploy/server.env` the containers get. They cannot open old backups (the private keys are not on the server), and are not root on the server itself by this alone.

### If the key may be stolen

At once, in this order, on the server (production: `--env production`, and [`production.md`](production.md), "Rotating keys and secrets"):

1. **Remove the key and end its connections**, which waits for nothing: `sudo rm /var/lib/lookly-deploy/.ssh/authorized_keys`, then `sudo pkill -u lookly-deploy`. A deployment that is already running goes on without the key. See whether there is one: `pgrep -af 'lookly-deploy run'` prints nothing when there is none. If there is one, and GitHub > Actions > Deploy shows the same run, started by you, let it end (`sudo tail -f /var/lib/lookly/deploy.log`). If there is one that nobody on your side started, or you are not sure, stop it before its images can start: `sudo pkill -f 'lookly-deploy run'`, then stop every container of Lookly on this server, one that makes a backup or migrates among them (`sudo docker ps --format '{{.Names}}'` shows them, `sudo docker stop <names>` stops them). The run ends only after the command it is in, which can still start a container: repeat both until `pgrep` prints nothing and no container of Lookly is left. Lookly is then down, and nobody reads its data; go on at step 3. Then make the new key, which is refused while a deployment runs: `cd /opt/lookly && sudo deploy/setup-server.sh --rotate-deploy-key <domain>`, and put the two new secrets into the GitHub environment.
2. **Look at what ran:** `sudo cat /var/lib/lookly/releases` (each start with its time, commit and the three images' ids). Every line must be a run you know from GitHub > Actions > Deploy. Then compare the images that run now, `sudo docker ps --no-trunc --format '{{.Names}} {{.Image}}'` and `sudo docker image inspect -f '{{.Id}}' lookly-api:<commit> lookly-web:<commit> lookly-backup:<commit>`, with the ones CI built: download the artifact `images-<commit>` of that commit's CI run on another computer, `docker load` it there and print the same ids. (Docker's two image stores name an image differently: compare on a computer with the same Docker version.)
3. **A start you do not know, or an id that differs:** take it as a break-in. Users' data was open to somebody: tell the owner first. Stop the app (`sudo deploy/compose.sh stop api worker web`), keep `/var/lib/lookly` and the containers' logs as evidence, and set up a new server with a checked backup from before rather than clean this one.
4. **Change every secret in `deploy/server.env`**, even when nothing was found: the database password, `JWT_SECRET`, `MEDIA_SIGNING_SECRET`, `SESSION_ENC_KEY`, the OpenAI key, the mail and SMS keys, the photo and backup buckets' tokens, the alert bot's token and the ping addresses ([`production.md`](production.md) shows how for each). The token of the bot connected in the panel is in the database, sealed under `SESSION_ENC_KEY`: send `/revoke` to BotFather, then Tizim sozlamalari → Telegram bot → "Uzish" and "Botni ulash" with the new token (that, unlike "Tokenni almashtirish", makes a new webhook secret too). The key of the SMS gateway connected in the panel is there as well: delete it in the gateway's cabinet, make a new one, then Tizim sozlamalari → SMS xizmati → "Kalitni almashtirish".
5. **Retire** every release you do not know (above), then push a new commit and deploy it: its images come from CI again.

- **A new key** (the old one stops working): `cd /opt/lookly && sudo deploy/setup-server.sh --rotate-deploy-key <domain>` makes the key alone (no update, no restart, and nothing else installed; it shows the two secrets again). Or, as before, `cd /opt/lookly && sudo deploy/setup-server.sh <domain>` again (it updates the system and applies the settings; answer `n` at the admin question), answer `y` at the key question, then replace `DEPLOY_SSH_KEY` in the environment.
- **A changed `deploy/remote-deploy.sh`**, `stack.sh` or `check-images.py` reaches the server's installed copies only when the setup runs again (`cd /opt/lookly && sudo deploy/setup-server.sh <domain>`, after the deployment that brings it). A rollback never brings back older checks, nor does the setup run while an older release serves, nor a new key.
- **A server set up before 2026-12-27** (staging) has a deployment command that knows no `load`; the workflow stops there with nothing changed. Once, before its first deployment with this version, in this order, so that a wrong backup setting shows while everything still works as before (with `LOOKLY_BACKUPS=off`, add that line to `/opt/lookly/deploy/server.env` instead of steps 1 and 2):
  1. make the backup bucket and its lock rule ([`backups.md`](backups.md), "The bucket lock"), then fill in the `LOOKLY_BACKUP_*` values (add the lines from `deploy/server.env.example` if they are missing) in `/opt/lookly/deploy/server.env`;
  2. `cd /opt/lookly && sudo deploy/backup.sh`, with the scripts that are there now. Go on only when it ends with "done": every deployment makes such a backup and stops without it. (If `ls deploy/backup/backup.sh` finds nothing, the server's version is from before ADR 0021: its `deploy/backup.sh`, if there is one, only writes a plain copy on the server and never reads these settings, so nothing can test them here: the first Deploy's own backup does, and when it fails nothing is migrated or switched; correct the setting and start Deploy again);
  3. `sudo git pull && sudo deploy/setup-server.sh <domain>` (answer `n` at the key question). The running version is left as it is, and the script says so;
  4. run Deploy **the same day**: from the `git pull` until that deployment, `deploy/compose.sh` and the nightly backup look for images that only the deployment brings.

  This first deployment has no release to roll back to: the version from before was built on the server and is in no list. If it goes wrong, the way out is a fix in a new commit; the backup from before its migrations is there as well (not with `LOOKLY_BACKUPS=off`: then nothing brings the old data back).
- **A failed or interrupted deployment:** the run's log says what runs now and what to do (on the server: `sudo cat /var/lib/lookly/deploy.log`). Nothing is rolled back by itself. After a passing cause, run Deploy again.

Tests: `deploy/remote-deploy-test.sh` (CI's ops job: requests, sudo's rule, hostile archives, the order of the steps, refusals, cleanup), `deploy/setup-server-test.sh` (the ops job: a new key alone, another branch, the setup after a rollback and over an older version, with fakes for Docker, SSH and the network), `deploy/github-deploy-test.sh` (the workflow's steps) and `deploy/rollback-test.sh` (CI's docker job: real images and a real database, a migration, a refused rollback, rollbacks, the restore). No server has run this version of the command yet.

The first version of the deploy command was tested here on 2026-12-07 against a local sshd, with the user, key and sudo rule as the setup makes them and Docker replaced by a stub: `check` and `deploy` work over SSH and the deployment's exit status reaches the caller; a shell, other requests, an older commit, a branch force-pushed back to an older commit, local changes, a second deployment at the same time, a file in the clone not owned by root and a world-writable file are refused; the account cannot change its key or run the script's internal `run` step or anything else with sudo; the log is root's alone (mode 600 in a 750 directory); a deployment finishes when the SSH client is killed half-way, and the lock is free afterwards. On 2026-12-07 a Deploy run from GitHub, approved by the owner, updated the staging server to 25409be.

## 6. Deploy a new version

GitHub > Actions > Deploy ("Deploy from GitHub" above). It makes the backup itself. When GitHub Actions cannot be used, on the server, with the commit's images loaded as in step 3 and its id as `<commit>`:

```bash
cd /opt/lookly
sudo deploy/backup.sh --reason pre-deploy     # go on only when it ends without an error
sudo git fetch && sudo git merge --ff-only <commit>
sudo deploy/compose.sh up -d --no-build
sudo deploy/compose.sh up -d --no-build --wait api web caddy
```

A version started by hand is not in the list of releases a rollback can go to, and its migrations are not written there either: a later refusal of a rollback can then name an older backup than the one just made. Write down that backup's id (the last line `backup.sh` prints), and run Deploy when GitHub is back.

`migrate` runs again before the API and the worker restart; each gets 25 s to finish what it is doing, and requests fail for the seconds the API restarts. Rate limits and the job queue are in PostgreSQL, so nothing is lost on a restart. Compose restarts the worker when it exits. Its health check, `lookly health --worker`, marks it unhealthy when its heartbeat in the database is missing or older than 120 s; healthy proves only that the worker process is alive and writes to the database, not that its jobs run (the admin panel's system status shows those). Compose does not restart an unhealthy container by itself; `deploy/compose.sh ps` shows the state, and its log shows failing jobs (`deploy/compose.sh logs worker`). The monitor restarts an unhealthy worker once and sends an alert when it is still unhealthy 5 minutes later; it also alerts when the job queue has no leader or a job waits more than 15 minutes ([`monitoring.md`](monitoring.md)).

### Sending old apps to the update screen

Since P0 (docs/plan/P0-app-policy.md) a Super Admin sets the minimum per platform in the admin panel (Tizim sozlamalari → Mobil ilova): the minimum version, "Majburiy yangilash" (only while it is on are older apps refused) and the release status, and the change applies at once, without a restart. The maintenance mode is set there too (Texnik tanaffus); it stops only the mobile app, never the panel, the website or the health check. Both are audited.

`LOOKLY_MIN_APP_VERSION` in `deploy/server.env` now applies only to mobile requests that name no platform (`X-Lookly-Platform`), which is every build before the app sends that header (`x.y.z`, such as `1.2.0`; empty: every version). Raise it only after the newer version is live in the stores, then `deploy/compose.sh up -d --wait api web caddy`. Empty it once a build that sends the platform header is in production; it is to be removed later (owner decision, 2026-12-06). An older app shows "Yangi versiya chiqdi" with its store link; the user stays signed in (docs/plan/M7.md). On production this is a configuration change: the owner's go-ahead first (CLAUDE.md rule 8). Check the answer for each platform with `curl -s -H 'X-Lookly-Platform: android' https://<domain>/api/v1/app/version`; Tizim holati shows each platform's enforced minimum and whether the server could read the policy ("Ilova siyosati").

### The suggested language (GeoIP, B10)

`GET /api/v1/app/language` suggests the app's first language from the caller's country, read from a GeoIP database file on the server (ADR 0017). Without one it answers `{"country":null,"language":null}` and the app falls back to the phone's language, so nothing breaks while it is missing. Not wired into the deployment yet; to turn it on:

1. The owner chooses the data source and accepts its licence: MaxMind GeoLite2 Country (a free MaxMind account and licence key) or DB-IP "IP to Country Lite" (no account). Both ask for an attribution, and the privacy policy should say that the country is looked up on our own server from the address and not kept. Check their current terms first.
2. The file (`.mmdb`) is put on the server, for example `/opt/lookly/geoip/country.mmdb`, readable by the API container, and replaced monthly (by hand or a timer; a stale file only makes the suggestion less accurate).
3. `docker-compose.yml` passes `LOOKLY_GEOIP_DB` to the `api` service and mounts the file read-only at that path (not done in B10: the deployment files were outside its scope); `deploy/server.env` sets it, for example `LOOKLY_GEOIP_DB=/geoip/country.mmdb`.
4. `deploy/compose.sh up -d --wait api`. A path that cannot be read stops the API at start with `LOOKLY_GEOIP_DB: ...` in its log; fix it or empty the variable. On production this is a configuration change: the owner's go-ahead first (CLAUDE.md rule 8).
5. Check: `curl -s https://<domain>/api/v1/app/language` from a phone network in Uzbekistan answers `{"country":"UZ","language":"uz"}`. It needs `TRUST_PROXY=1`, as the deployment already sets.

## 7. Backups and restore

Backups, the daily timer, the restore drill and a restore of the live server:
[`backups.md`](backups.md); the two encryption keys: [`backup-keys.md`](backup-keys.md).
In short: `sudo deploy/backup.sh` makes one backup now (the timer does it every day at
03:15 Tashkent once the `LOOKLY_BACKUP_*` settings are filled in, with this environment's
own bucket and token), and the owner's restore drill, on the owner's own computer, checks
that a backup opens and restores. A restore into the live server runs only with the
owner's go-ahead.

## Before production (not covered here)

- **Staging takes no real money** (owner decision, 2026-12-25): it refuses to start with Apple's Production environment, a Payme checkout other than the test one, or a Click key, and refuses a real Google Play purchase. Two limits: Payme's live key cannot be told from its test one, and the stores charge before the server refuses, so a staging app goes to testers only ([`production.md`](production.md), "What staging refuses at start: real money").

- **Hosting location.** Uzbekistan's Law on Personal Data, Article 27-1 (added by law ZRU-666 of 14 January 2021, in force since 15 April 2021), requires personal data of Uzbek citizens to be stored on technical means physically located in Uzbekistan and registered in the State Register of personal databases ([Mondaq summary](https://mondaq.com/data-protection/1197754/the-law-on-personal-data-has-been-amended)). The production host, and the clothing photos and texts sent to the AI providers abroad, need legal review.
- **Legal texts.** The privacy policy and terms of use are in the app as drafts (`apps/web/src/lib/legal/documents.ts`, `LEGAL_DRAFT`): public at `/privacy` and `/terms`, in the mobile app, and registration records the accepted version and the consent box (the terms, the privacy policy and being 18 or older; the apps released from 2026-12-03 to 2026-12-28 send the former guardian's box) and the birth date, which is required and must be an adult's (A1, ADR 0024). The texts themselves still say what was decided on 2026-12-03 (`2026-12-03.1-draft`: minors with a guardian's consent, an optional birth date) and change only with the lawyer's approved text; they name OpenAI as the only AI provider, matching the production configuration (Gemini's terms forbid apps likely to be used by people under 18). Counsel fills the `[placeholders]` and approves them; then `LEGAL_DRAFT` becomes false, `LEGAL_VERSION` (and Go's `legal.Version`) changes and Go's `legal.MinConsentVersion` is raised to it (a Go test requires that once the texts are final), so every existing account accepts the approved texts once: the mobile app shows them for acceptance, and the API answers `CONSENT_REQUIRED` until then. Until then a production server refuses to start (D7): the API, the worker and the website stop with one message naming the reason; staging serves the drafts. The steps: [`docs/release/legal-update.md`](../release/legal-update.md).
- The release signing key and log monitoring ([`docs/ai/monitoring.md`](../ai/monitoring.md)). Server monitoring and alerts are built ([`monitoring.md`](monitoring.md)); on each server the owner still sets up the Telegram bot, healthchecks.io and UptimeRobot and checks that a test alert arrives.
- **Web dependencies.** Done on 2026-12-06 (owner decision of the same day): the 28 advisories `bun audit` reported on 2026-12-05 in the website's development and build tools are fixed (eslint's cross-spawn, minimatch and Babel; vitest, now 4, with vite and tinypool; postcss's source-map-js; the OpenAPI parser's undici; ajv's fast-uri; zod), and `bun audit` reports none. Nothing visitors load changed. Before the release, run `bun audit` again; resolve dependency updates with `bun install --minimum-release-age=604800` (7 days), so a release published days ago, where hijacked npm accounts strike, is not taken in.
