# Monitoring and alerts

Status: built and tested with fakes (`deploy/monitor/test.sh`, CI job `monitor`, task
P0-D of `docs/plan/H1-P0.md`). **Not yet checked on a real server:** a message
arriving in your Telegram, an e-mail arriving, healthchecks.io and UptimeRobot. Those
need your accounts and are done together in step V of the plan.

The backup check reads the backups made by `deploy/backup.sh` ([backups](backups.md)):
until the first backup on a server has finished, the `backup` alert reports that no
complete backup exists.

## What watches the server

Three watchers, so that one failure cannot silence all of them:

| Watcher | Where it runs | What it catches |
|---|---|---|
| The monitor (`deploy/monitor/monitor.sh`) | On the server, every 5 minutes (systemd timer `lookly-monitor.timer`) | Everything in the list below, with a message to Telegram and/or e-mail |
| healthchecks.io ("dead-man switch") | Outside | The monitor did not report in: the server is off, frozen, or the monitor itself is broken. healthchecks.io then e-mails you |
| UptimeRobot | Outside | `https://<domain>/api/health` does not answer from the internet (DNS, the provider's network, the certificate as browsers see it) |

Each server (staging and production) has its own settings in its own
`deploy/server.env`. Every message starts with `[Lookly staging | <server name>]` or
`[Lookly production | <server name>]`, so messages from the two servers cannot be
confused even in one chat.

## How messages behave

- A problem is reported **once**. While it lasts, nothing more is sent.
- When it gets worse or better (a disk from 85 % to 92 % and back), or the kind of
  problem changes (the job queue first has no leader, then jobs wait), one more message
  is sent. A number that only moves (a disk from 81 % to 83 %) sends nothing.
- A problem near its limit does not flap: a disk alert clears only under 77 %, a
  server-error alert only after two quiet runs in a row.
- When it is fixed, a **RECOVERED** message is sent.
- If Telegram or the mail server does not take a message, the monitor writes that in
  its log and tries again 5 minutes later. It also tells healthchecks.io that the run
  failed, so healthchecks.io e-mails you: you hear about it through another road.
- Times in messages are Tashkent time.
- During a deployment from GitHub the monitor skips its checks (containers are being
  replaced on purpose). The nightly backup holds the same lock for its whole run, but
  replaces nothing, so during a backup the checks run as usual: the backup also holds
  `/run/lookly-backup.lock` while it holds the deployment lock, which tells the monitor
  it is the backup (systemd alone cannot: the backup unit reads "activating" both while
  it runs and while it waits behind a deployment).
- Each run has a time limit for asking Docker (150 s, setting
  `LOOKLY_MONITOR_TIME_BUDGET`). The server's own checks (the website, disk, backup,
  certificate) run first, so a Docker that hangs cannot hide them.

## What each alert means and what to do

Each message ends with `Alert: <name>`. Commands run on the server in `/opt/lookly`.

| Alert | What it means | What to do |
|---|---|---|
| `api` (critical) | `https://<domain>/api/health`, asked on the server itself, does not answer: the app and the website are down for everyone | `sudo deploy/compose.sh ps` and `sudo deploy/compose.sh logs --tail 100 api`. Often one of the container alerts below came with it and names the cause |
| `container-<name>` (critical) | One part of Lookly (`postgres` the database, `api`, `worker`, `web` the website, `caddy`; the containers of this environment's Compose project, `atlas` on staging or `lookly-production` in production, `deploy/stack.sh`) is missing, stopped, crashing again and again, or failing its own health check | `sudo deploy/compose.sh up -d` starts what is missing; `sudo deploy/compose.sh logs --tail 100 <name>` shows why it fails |
| `restarts-<name>` (warning) | That part crashed and Docker restarted it by itself. Lookly works again, but something made it crash | Look at `sudo deploy/compose.sh logs --tail 200 <name>`; once is a hint, several in a day is a fault to fix. The RECOVERED message 5 minutes later only means "no new crash" |
| `worker` (critical) | The worker (photo analysis, stylist answers, reset mails, cleanups) stopped writing its heartbeat. The monitor already restarted it once and it is still not well | `sudo deploy/compose.sh logs --tail 200 worker`. The monitor restarts the worker by itself at most once every 6 hours; after that it waits for a person |
| `jobs` (critical) | The job queue has no leader, or a job has waited more than 15 minutes to start: photos stay "analysing", stylist answers do not come, even if the worker looks alive | Restart the worker: `sudo deploy/compose.sh restart worker`, then check its log. The admin panel's system status page shows the same queue |
| `db-read` (warning) | The monitor could not ask the database its size and queue | Usually comes with `container-postgres`; otherwise see `sudo deploy/compose.sh logs --tail 100 postgres` |
| `db-growth` (warning) | The database grew by more than 1 GB in 24 hours (setting `LOOKLY_MONITOR_DB_GROWTH_MB`). Normal growth is far smaller | Someone may be abusing sign-up or uploads, or a fault writes too much. Tell the developer; watch the disk alert |
| `http-5xx` (warning) | More than 20 server errors in the last 5 minutes (setting `LOOKLY_MONITOR_5XX_THRESHOLD`): users see "something went wrong" | `sudo deploy/compose.sh logs --since 10m api \| grep '"level":"ERROR"'` shows the errors (no personal data is logged). Tell the developer |
| `disk-<place>` | The disk is 80 % full (warning) or 90 % full (critical). At 100 % the database stops | `df -h` and `sudo docker system df` (Lookly keeps the images of its last 5 releases, about 1 GB each at most, much of it shared; other projects' images and build cache: [`server-layout.md`](server-layout.md)). If photos or the database fill it, the server needs a bigger disk |
| `disk-read` (warning) | The disk usage could not be read | Rare; look at the monitor's log (below) |
| `backup` (critical) | The newest complete backup on the server is older than 26 hours, or there is none: the daily backup does not work (silent on a staging server with `LOOKLY_BACKUPS=off`; pause its healthchecks.io backup check too, if it has one) | `systemctl status lookly-backup.service` and `journalctl -u lookly-backup.service -n 100` ([backups](backups.md)) |
| `tls` (warning) | The HTTPS certificate expires within 14 days, or cannot be read. Caddy renews it about 30 days before the end, so renewal is failing. When it expires, the app and browsers refuse the site | `sudo docker compose -f /opt/edge/compose.yml logs --tail 200 caddy` shows why (often: the domain no longer points here, or port 80 is closed) |
| `docker` (critical) | Docker itself does not answer: nothing of Lookly runs | `sudo systemctl status docker`, then `sudo systemctl restart docker` |
| `monitor-time` (warning) | Docker answers so slowly that some checks could not finish in time; the message names them. healthchecks.io also gets a "fail" | `sudo systemctl status docker`; `sudo docker ps` should answer within seconds. A restart of Docker (`sudo systemctl restart docker`) restarts Lookly too |
| `settings` (warning) | A monitor setting in `deploy/server.env` is malformed (the message names it, never its value), for example an alert e-mail without an SMTP server. The channels that work still carry alerts | Fix the named line in `sudo nano /opt/lookly/deploy/server.env`; the next run reports the recovery |

## Setting it up (once per server)

Never paste a token, password or ping address into a chat, an e-mail or a ticket,
including a chat with Claude. You type them only on the server.

### 1. A Telegram bot

1. In Telegram, open **@BotFather**, send `/newbot`, choose a name (for example
   "Lookly alerts") and a user name ending in `bot`. BotFather answers with a **token**
   (digits, a colon, then letters). Keep that message; it is the bot's password.
2. Open your new bot in Telegram and press **Start** (a bot cannot write to you before
   you write to it). For a group, add the bot to the group and send one message there.
3. Put the token on the server: `sudo nano /opt/lookly/deploy/server.env`, find
   `LOOKLY_ALERT_TELEGRAM_TOKEN=` and paste the token right after the `=`, with no space
   (quotes around it are allowed but not needed). Save (Ctrl+O, Enter, Ctrl+X).
4. Find your chat id with this command on the server. It reads the token from the file
   and never shows it; it prints the chat ids that wrote to the bot:

   ```bash
   sudo awk 'index($0, "LOOKLY_ALERT_TELEGRAM_TOKEN=") == 1 { print "url = \"https://api.telegram.org/bot" substr($0, 29) "/getUpdates\"" }' /opt/lookly/deploy/server.env \
     | curl -fsS -K - | grep -o '"chat":{"id":-\?[0-9]*' | sort -u
   ```

   Put the number (with its minus sign, if any) after `LOOKLY_ALERT_TELEGRAM_CHAT=`.
5. Send a test message: `sudo /opt/lookly/deploy/monitor/monitor.sh --test`. It must
   say `Test message sent`, and the message must arrive.

`deploy/setup-server.sh` (through `deploy/new-server-env.sh`) also asks for these when
it writes a new `server.env`; the token is typed hidden. On staging, press Enter to skip
any of them and add it later as above; production requires the bot token, the chat and
the healthchecks.io address (`--env production`, [production](production.md)).

### 2. E-mail (optional, in addition to Telegram)

Set `LOOKLY_ALERT_EMAIL_TO=` to your address. The monitor sends through the same mail
server the app uses for password reset (`SMTP_HOST`, `SMTP_PORT`, `SMTP_SECURE`,
`SMTP_USER`, `SMTP_PASSWORD`, `MAIL_FROM` in the same file), so those must be filled in.
Without `SMTP_HOST` the address is not used and the `settings` alert says so; for that
reason `deploy/new-server-env.sh` asks for the address only when the SMTP server is
already set. Test with `--test` as above.

### 3. healthchecks.io (the dead-man switch)

1. Make a free account at healthchecks.io and **Add Check**, one per server, named for
   example "Lookly staging monitor".
2. Schedule: **Period 5 minutes, Grace 30 minutes.** The grace covers a deployment, during
   which the monitor does not report.
3. Integrations: e-mail is on by default; Telegram can be added too.
4. Copy the check's **ping URL** (`https://hc-ping.com/...`) and put it after
   `LOOKLY_MONITOR_PING_URL=` in `server.env` (anyone with that address could report "all
   good" for your server, so treat it like a password). **Never put one server's ping
   address on another server:** staging's "all good" would then hide a dead production.
5. Within 5 minutes the check turns green. If the monitor fails (for example an alert
   could not be delivered), healthchecks.io gets a "fail" report and tells you at once.

### 4. UptimeRobot (the check from outside)

1. Make a free account at uptimerobot.com, **Add New Monitor**: type **HTTP(s)**, URL
   `https://<domain>/api/health` (for example `https://lookly.uz/api/health`), interval
   5 minutes.
2. Alert contacts: your e-mail (and Telegram if you like).
3. One monitor per server (staging and production), with the environment in its name.

UptimeRobot needs nothing on the server.

## Where to look on the server

```bash
systemctl list-timers lookly-monitor.timer        # when it runs next
journalctl -u lookly-monitor.service -n 50        # the last runs: every check's result
sudo /opt/lookly/deploy/monitor/monitor.sh        # one run now, printed on screen
sudo ls /var/lib/lookly-monitor                   # alert.<name>: problems already reported
```

The monitor's settings take effect at its next run; nothing needs restarting. A change
to `deploy/systemd/lookly-monitor.*` is installed by running `deploy/setup-server.sh`
again.

## Decisions and limits

- **Simple tools.** One shell script and a systemd timer, no monitoring server: one VPS
  per environment, a single owner, and nothing else to keep running and patched. The
  outside watchers are free services. Revisit when there are several servers.
- **API health is asked on the server, through the shared entrance** (`curl --resolve
  <domain>:443:127.0.0.1`): the whole chain (the entrance, its certificate, Lookly's
  Caddy, the API and its database) without depending on DNS. UptimeRobot covers DNS and
  the internet path.
- **Server errors are counted from the API's own request log.** The API writes one line
  per request with its status (`"msg":"request"`, `"status":503`) and Docker keeps it;
  the Caddy servers write no access log. This needs `LOOKLY_LOG_LEVEL=info` (the
  template's value). Errors Caddy produces itself (a 502 while the API is down) are not
  counted there; the `api` alert covers that case.
- **The worker: heartbeat and job queue.** The heartbeat (`lookly health --worker`)
  proves that the worker's process runs and reaches the database, not that jobs run: a
  stuck job queue with a live process would stay "healthy". So the monitor also reads
  the job queue (River) directly: whether a leader holds the lease (the same rule as the
  admin panel's system status page, a lease that ended under 2 minutes ago) and whether
  any job has waited more than 15 minutes to start.
- **The job queue query is a file, tested against the real tables.** The monitor runs
  `deploy/monitor/jobs.sql` with `psql` in the database container;
  `apps/api/migrations/monitor_sql_integration_test.go` runs the same file against a
  database built by Lookly's and River's migrations (a live leader, no leader, a job
  waiting more than 15 minutes), so a renamed table fails in CI, not on the server.
- **One automatic restart.** An unhealthy worker is restarted once, and again at most
  every 6 hours; a worker that keeps failing gets an alert instead of endless restarts
  that would hide the fault.
- **Delivery.** An alert counts as delivered when at least one channel took it; a
  channel that failed is logged and makes the run report "fail" to healthchecks.io, but
  the message is not sent again on the channel that worked. A malformed setting is one
  `settings` alert through the channels that work, not a failed run every 5 minutes;
  only "no channel at all" makes every run fail.
- **Time.** Every Docker command has its own limit, cut to what is left of the run's
  budget; a command that only ran out of time is never taken as a fault (no worker
  restart for a heartbeat check that timed out), it is listed in the `monitor-time` alert
  and the run reports "fail". The unit stops a run after 4 minutes; the budget leaves
  time for the messages.
- **Backups are judged from the server's own copies.** `deploy/backup.sh` writes each
  backup into `deploy/backups/<UTC time>-<reason>/` and gives the folder that name only
  after the off-site copy was checked; its `manifest.txt` has a `created` line. The
  monitor takes the newest such folder that has a manifest. Local copies are kept 2
  days, so a backup that stopped running is seen well within that time.
- **Secrets.** The bot token, the SMTP password and the ping address are read from
  `deploy/server.env` (root only; no container receives them), are never printed, and
  reach `curl` through its configuration on standard input, never on a command line that
  other users of the server could see. What the monitor remembers is in
  `/var/lib/lookly-monitor`, readable by root only. The systemd unit runs it with the
  whole file system read-only except that directory, home directories read-only, no
  devices, and no kernel or control-group changes. The values in `server.env` are read
  the way Compose reads simple ones: `NAME=value`, optionally in single or double quotes.
