# Staging server runbook

Status: **not provisioned yet** (owner decision 2026-11-28: the deployment to the VPS is a later stage). The stack below was run locally on 2026-11-28 with the files of this repository: `lookly migrate`, the API, the worker, the website and Caddy, checked through Caddy by `deploy/check-stack.py` (also run by CI on every push), and a backup and restore. HTTPS on a real domain and the phone against it are not checked yet. The staging contract is in [`docs/ai/staging.md`](../ai/staging.md); every variable an operator sets is described in [`deploy/server.env.example`](../../deploy/server.env.example) and [`.env.example`](../../.env.example) (the website's `LOOKLY_API_INTERNAL_URL` is fixed in `docker-compose.yml`).

The stack (`docker-compose.yml`): PostgreSQL 16; `migrate` (the Go image, `lookly migrate`, once per start); `api` (`lookly serve`); `worker` (`lookly worker`: reset mail, the purge of a deleted account's images, the hourly cleanup and storage sweep); `web` (the website: landing page, legal pages, the reset-link page; the landing page reads its store links from `http://api:8080`, so its badges say "Tez kunda" while the API is down); `caddy`, the only published service, which sends `/api/*` to the API and everything else to the website.

Files:

| File | Purpose |
|---|---|
| `deploy/compose.server.yml` | Overlay on `docker-compose.yml`: Caddy on ports 80/443 for `ATLAS_DOMAIN`, no database port on the host, `LOOKLY_ENV` required, `PUBLIC_BASE_URL` from the domain, restart policies, log rotation (5 × 10 MB per container) |
| `deploy/Caddyfile` | The routing, and HTTPS for `ATLAS_DOMAIN`: Caddy obtains and renews the certificate and sends HSTS (the apps set their other security headers) |
| `deploy/server.env.example` | Settings template with the AI configuration (OpenAI only, owner decision 2026-11-27); copied to `deploy/server.env` (git-ignored) on the server |
| `deploy/compose.sh` | `docker compose` with the base file, the overlay and `deploy/server.env`; refuses a `LOOKLY_ENV` other than `staging` or `production` and stamps the images with the checked-out commit (shown by `/api/health`) |
| `deploy/check-stack.py` | Checks a running stack through Caddy: routing, security headers, sign-up, an upload and its signed image, a reset request; it creates and deletes one test account, and refuses an address other than this machine without `--remote` |
| `deploy/check-web-api.js` | Run inside the website's container (CI's docker job): checks that the website reaches the API at `LOOKLY_API_INTERNAL_URL`, where the landing page reads its store links |
| `deploy/backup.sh` | Database dump and images archive into `deploy/backups/<UTC time>/` (git-ignored, readable by the owner of the files only) |

## What the owner provides

| Item | Requirement |
|---|---|
| Server | Ubuntu 24.04 or 26.04 LTS, public IPv4, SSH key login. Estimate: 2 vCPU, 4 GB RAM (the images are built on the server), 40 GB disk |
| Domain | A host name such as `staging.<your domain>` with a DNS **A** record pointing at the server; it serves the website and the API (`/api/*`), as `lookly.uz` will |
| AI key | `OPENAI_API_KEY` (text and clothing photos) from a billing-enabled account with a spending limit or budget alert set at the provider. Production and staging refuse Gemini at start (owner decision 2026-11-27: its terms forbid apps likely to be used by people under 18) |
| Data | Staging holds test accounts and test images only ([`docs/ai/staging.md`](../ai/staging.md)) |

## Quick setup: one script

Steps 1 to 3 below, and the first Super Admin, are done by `deploy/setup-server.sh` on a fresh Ubuntu 24.04 server. Before it: point the domain's DNS **A** record at the server's public IPv4, allow TCP 22, TCP 80, TCP 443 and UDP 443 in the provider's firewall if the provider has one, and set a monthly spending limit in the OpenAI account (everyone who signs up on the server uses its AI). Log in as the server's sudo user, preferably over SSH, where the OpenAI key can be pasted (many web consoles cannot paste), then:

```bash
sudo apt-get install -y git        # only if git is missing
git clone -b claude/kind-lovelace-jcagr9 https://github.com/BoburKhanUz/atlas.git
cd atlas
sudo deploy/setup-server.sh <domain>
```

The clone needs no key while the repository is public; for a private one, use a deploy key or a read-only token as in step 2. The script refuses a domain that is not a lower-case host name and warns when the server has less than about 4 GB of memory or 20 GB of free disk. Then it:

- updates the system (waiting while cloud-init holds the package lock) and installs Docker (refusing the snap package);
- opens only SSH (port 22 and any other port sshd listens on), HTTP and HTTPS in ufw;
- writes `deploy/server.env` (`deploy/new-server-env.sh`): `LOOKLY_ENV=staging`, the domain, every secret generated with `openssl` and never shown, and the OpenAI key typed without echo (it shows only the key's length and last four characters);
- waits up to 15 minutes until the domain points to the server's public IPv4, and warns about an IPv6 (AAAA) record. On a provider that puts the server behind NAT it asks for the public address; it can also be given as `sudo LOOKLY_PUBLIC_IP=<address> deploy/setup-server.sh <domain>`;
- builds and starts the stack, waits up to 5 minutes for HTTPS, and asks for the first Super Admin (e-mail, name, password typed twice without echo; three tries);
- prepares the deployment from GitHub (below): it installs `deploy/remote-deploy.sh` as `/usr/local/sbin/lookly-deploy`, records the checkout and its branch in `/etc/lookly-deploy.conf`, lets the sudo user run that one command as root without a password (`/etc/sudoers.d/lookly-deploy`), puts a new key in that user's `authorized_keys` that can run nothing else (`restrict,command="/usr/local/sbin/lookly-deploy"`), and prints the two repository secrets once; the private half of the key is then deleted from the server.

Run again, it keeps `deploy/server.env` and the Docker installation and repeats the other steps, which are safe to repeat; it refuses a `deploy/server.env` that is not `LOOKLY_ENV=staging`. Mail stays `disabled` and storage `local`: edit `deploy/server.env` for SMTP or R2 later, then `sudo deploy/compose.sh up -d`.

After a quick setup the checkout belongs to the sudo user and `deploy/server.env` to root, and the sudo user is not in the docker group. So every `deploy/compose.sh` and `deploy/backup.sh` command below runs with `sudo` (`compose.sh` says so when it cannot read the settings), the backup's cron entry goes in root's crontab (`sudo crontab -e`), the log stream in step 4 runs as `ssh -t <server> 'cd atlas && sudo deploy/compose.sh logs ...'`, and a manual `git pull` runs without `sudo`, so `.git` keeps its owner (a deployment from GitHub checks out a commit, so check out the branch again before pulling by hand). CI's docker job tests `deploy/new-server-env.sh` and `deploy/compose.sh` (`deploy/compose-test.sh`); the script as a whole was not yet run on a real server.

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

Ports that Docker publishes bypass ufw. The overlay therefore publishes only 80 and 443; PostgreSQL, the API and the website are reachable only inside the Compose network. The overlay uses Compose's `!reset` tag; it was checked with Docker Compose v5.3.1, so use the current Compose plugin that the script installs.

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

Password reset e-mail: fill in the `SMTP_*` values and `MAIL_FROM` of any SMTP provider, then set `MAIL_TRANSPORT=smtp`. With `MAIL_TRANSPORT=disabled` (the template's value) the rest works and "forgot password" says reset is unavailable. The links point to `https://<ATLAS_DOMAIN>/reset-password`. Check it once after the start: request a reset for your own account; a failed send shows in the log as `password reset request failed` with the reason, for example `unable to verify the first certificate` or an authentication error (the user still sees the neutral answer).

## 3. Start

```bash
deploy/compose.sh up -d --build
deploy/compose.sh up -d --wait api web caddy   # until the API, the website and Caddy are healthy
deploy/compose.sh ps
curl -fsS "https://<ATLAS_DOMAIN>/api/health"
```

Order: PostgreSQL starts; `migrate` makes or continues the schema and exits; the API and the worker start (each refuses to start when a secret, the storage, the mail or the AI configuration is invalid, and `deploy/compose.sh logs api` names the variable); the website starts; Caddy starts once the API and the website are healthy and obtains the certificate. The second command waits for the services that have a health check (the worker has none; older Compose versions refuse to wait for it). Certificate problems (DNS not pointing here, port 80 closed) show in `deploy/compose.sh logs caddy`. Caddy's `reverse_proxy` sets no response timeout by default and `deploy/Caddyfile` sets none, which ADR 0011 relies on: the garment analysis, the stylist and the outfit ranking wait for the AI provider inside the request (up to about 60 s), so the proxy's timeouts must stay above 60 s if any are ever added.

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

It holds no key. With the stack's AI on (the template's staging settings), its one upload is one paid clothing analysis: run it with the owner's approval (CLAUDE.md rule 4). Never against production: it creates (and deletes) a test account. On a server the reset mail is sent or disabled, not written to a volume, so the worker is not checked here: `deploy/compose.sh logs worker` shows its jobs. Then the AI smoke (the upload's analysis, the stylist, the outfit explanation, the colour profile, and the log's monitoring and privacy), in real mode about 5 billable requests, also with the owner's approval:

```bash
# The API's log streams into a file on this machine during the run (the log step reads it at the end):
ssh <server> 'cd atlas && deploy/compose.sh logs -f --no-color --no-log-prefix --since 1m api' > /path/outside/repo/staging.log &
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

`config/staging.json` is git-ignored. A debug-signed release build is for the team's own test phones only: never publish or share it outside the team ([`apps/mobile/config/README.md`](../../apps/mobile/config/README.md)).

## Deploy from GitHub

After a quick setup, a new version goes to the server with GitHub > Actions > **Deploy** > Run workflow, on the branch the server was set up with (`.github/workflows/deploy.yml`). Only by hand: each deployment is the owner's decision, and on production one needs the owner's go-ahead (CLAUDE.md rule 8). The workflow:

1. refuses a commit whose CI did not pass;
2. logs in with `DEPLOY_SSH_KEY`, checking the server's host key from `DEPLOY_SERVER` (`user@host` and the key `deploy/setup-server.sh` printed), and asks `deploy <commit>`;
3. on the server, `lookly-deploy` accepts only a full commit id of the configured branch, fetches and checks it out as the checkout's owner, runs the two `deploy/compose.sh up` commands of step 6, and removes the unnamed images of earlier versions; one deployment runs at a time;
4. waits until `https://<host>/api/health` shows the commit's version.

The two secrets are added once under Settings > Secrets and variables > Actions. A new key (the old one stops working): run `sudo deploy/setup-server.sh <domain>` again and answer `y` at the key question, then replace `DEPLOY_SSH_KEY`. Tested here against a local sshd: the key runs nothing but the deploy command, a wrong host key is refused, other requests, other branches' commits and a second deployment at the same time are refused; not yet run against the real server.

## 6. Deploy a new version

```bash
git pull
deploy/compose.sh up -d --build
deploy/compose.sh up -d --wait api web caddy
```

`migrate` runs again before the API and the worker restart; each gets 25 s to finish what it is doing, and requests fail for the seconds the API restarts. Rate limits and the job queue are in PostgreSQL, so nothing is lost on a restart. The worker has no health check: Compose restarts it when it exits, and its log shows failing jobs (`deploy/compose.sh logs worker`).

### Sending old apps to the update screen

Since P0 (docs/plan/P0-app-policy.md) a Super Admin sets the minimum per platform in the admin panel (Tizim sozlamalari → Mobil ilova): the minimum version, "Majburiy yangilash" (only while it is on are older apps refused) and the release status, and the change applies at once, without a restart. The maintenance mode is set there too (Texnik tanaffus); it stops only the mobile app, never the panel, the website or the health check. Both are audited.

`LOOKLY_MIN_APP_VERSION` in `deploy/server.env` now applies only to mobile requests that name no platform (`X-Lookly-Platform`), which is every build before the app sends that header (`x.y.z`, such as `1.2.0`; empty: every version). Raise it only after the newer version is live in the stores, then `deploy/compose.sh up -d --wait api web caddy`. Empty it once a build that sends the platform header is in production; it is to be removed later (owner decision, 2026-12-06). An older app shows "Yangi versiya chiqdi" with its store link; the user stays signed in (docs/plan/M7.md). On production this is a configuration change: the owner's go-ahead first (CLAUDE.md rule 8). Check the answer for each platform with `curl -s -H 'X-Lookly-Platform: android' https://<domain>/api/v1/app/version`; Tizim holati shows each platform's enforced minimum and whether the server could read the policy ("Ilova siyosati").

## 7. Backups and restore

```bash
deploy/backup.sh    # writes deploy/backups/<UTC time>/atlas.dump and uploads.tgz
```

Copy each backup off the server (for example with `scp`). A daily cron entry: `0 3 * * * /path/to/atlas/deploy/backup.sh >> /path/to/backup.log 2>&1`. On production the backups hold personal data and need the same protection as the database. With `STORAGE_DRIVER=r2` the images are in the bucket, not in `uploads.tgz`.

Restore (replaces the current data):

```bash
deploy/compose.sh stop api worker caddy
deploy/compose.sh exec -T postgres sh -c 'pg_restore -U "$POSTGRES_USER" -d "$POSTGRES_DB" --clean --if-exists --no-owner' < deploy/backups/<time>/atlas.dump
deploy/compose.sh run --rm --no-deps -T --entrypoint tar -v atlas_uploads:/uploads postgres -xzf - -C /uploads < deploy/backups/<time>/uploads.tgz
deploy/compose.sh up -d
deploy/compose.sh up -d --wait api web caddy
```

## Before production (not covered here)

- **Hosting location.** Uzbekistan's Law on Personal Data, Article 27-1 (added by law ZRU-666 of 14 January 2021, in force since 15 April 2021), requires personal data of Uzbek citizens to be stored on technical means physically located in Uzbekistan and registered in the State Register of personal databases ([Mondaq summary](https://mondaq.com/data-protection/1197754/the-law-on-personal-data-has-been-amended)). The production host, and the clothing photos and texts sent to the AI providers abroad, need legal review.
- **Legal texts.** The privacy policy and terms of use are in the app as drafts (`apps/web/src/lib/legal/documents.ts`, `LEGAL_DRAFT`): public at `/privacy` and `/terms`, in the mobile app, and registration records the accepted version and the consent box (the terms, the privacy policy and, for a user under 18, a parent's or guardian's consent; older apps still send the former 18+ confirmation). Since 2026-12-03 (`2026-12-03.1-draft`) the texts allow minors with that consent, name the optional birth date and name OpenAI as the only AI provider, matching the production configuration (Gemini's terms forbid apps likely to be used by people under 18). Counsel fills the `[placeholders]` and approves them; then `LEGAL_DRAFT` becomes false, `LEGAL_VERSION` (and Go's `legal.Version`) changes and Go's `legal.MinConsentVersion` is raised to it (a Go test requires that once the texts are final), so every existing account accepts the approved texts once: the mobile app shows them for acceptance, and the API answers `CONSENT_REQUIRED` until then.
- The release signing key, off-server backups and log monitoring ([`docs/ai/monitoring.md`](../ai/monitoring.md)).
- **Web dependencies.** Done on 2026-12-06 (owner decision of the same day): the 28 advisories `bun audit` reported on 2026-12-05 in the website's development and build tools are fixed (eslint's cross-spawn, minimatch and Babel; vitest, now 4, with vite and tinypool; postcss's source-map-js; the OpenAPI parser's undici; ajv's fast-uri; zod), and `bun audit` reports none. Nothing visitors load changed. Before the release, run `bun audit` again; resolve dependency updates with `bun install --minimum-release-age=604800` (7 days), so a release published days ago, where hijacked npm accounts strike, is not taken in.
