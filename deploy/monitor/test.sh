#!/usr/bin/env bash
# Tests of deploy/monitor/monitor.sh with fakes for curl, docker, df, openssl,
# flock, systemctl and the clock (date), put first on PATH. No network, no
# Docker, no real secret. For every check: the alert is sent once, is not
# repeated while the problem lasts, and a recovery is sent when it clears.
# Also: the worker is restarted once before its alert, an undelivered alert or
# recovery is retried, a slow Docker stops at the time budget, a run during a
# deployment is skipped (not during the nightly backup), the settings are
# checked, new-server-env.sh asks for an alert e-mail only with an SMTP server,
# and no secret is ever on a command line or in the log. Run by CI (job monitor):
#   deploy/monitor/test.sh
# The steps that break and fix each check, and some checks, are code run
# later (eval, bash -c), so their $ stays unexpanded on purpose:
# shellcheck disable=SC2016
set -uo pipefail

src=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/monitor.sh
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/fake" "$T/repo/deploy/monitor" "$T/repo/deploy/backups"
cp "$src" "$(dirname "$src")/jobs.sql" "$T/repo/deploy/monitor/"
cp "$(dirname "$src")/../stack.sh" "$T/repo/deploy/"
real_date=$(command -v date)
host=$(uname -n)

# Fake secrets: each is looked for in every recorded command line and log.
TOKEN=4242424242:test-token-not-real_SECRET1
PING=https://hc-ping.example/test-ping-SECRET2
SMTP_PASS=smtp-pass-SECRET3

# ── Fakes ───────────────────────────────────────────────────────────────────
# Each fake writes its command line to argv.log; what it sends to the outside
# world goes to sent.log (alerts) and pings.log; curl's configuration read
# from standard input goes to curl-config.log.
cat >"$T/bin/curl" <<'EOF'
#!/usr/bin/env bash
d=$FAKE_DIR
{ printf 'curl'; printf ' %q' "$@"; echo; } >>"$d/argv.log"
cfg='' url='' text='' upload='' prev=''
for a in "$@"; do
  if [[ $prev == -K && $a == - ]]; then cfg=$(cat); printf '%s\n' "$cfg" >>"$d/curl-config.log"; fi
  [[ $prev == --url ]] && url=$a
  [[ $prev == --upload-file ]] && upload=$a
  [[ $prev == --data-urlencode && $a == text@* ]] && text=${a#text@}
  [[ $a == https://* ]] && url=$a
  prev=$a
done
from_cfg=$(sed -n 's/^url = "\(.*\)"$/\1/p' <<<"$cfg")
[[ -n $from_cfg ]] && url=$from_cfg
case $url in
  https://*/api/health)
    [[ $(cat "$d/fake/api") == ok ]] && exit 0
    echo "curl: (7) Failed to connect to staging.example.com port 443" >&2
    exit 7
    ;;
  https://api.telegram.org/*)
    if [[ -e $d/fake/telegram-fail ]]; then echo "curl: (22) The requested URL returned error: 502" >&2; exit 22; fi
    printf 'telegram\t%s\n' "$(head -n 1 "$text")" >>"$d/sent.log"
    ;;
  smtp://* | smtps://*)
    printf 'email\t%s\n' "$(sed -n 's/^Subject: //p' "$upload")" >>"$d/sent.log"
    cp "$upload" "$d/last-mail"
    ;;
  https://hc-ping.example/*) printf 'ping\t%s\n' "$url" >>"$d/pings.log" ;;
  *) echo "fake curl: unexpected address" >&2; exit 99 ;;
esac
EOF

# containers: one line per container: service id state health restarts
# [oneoff: True for a leftover `compose run` container].
cat >"$T/bin/docker" <<'EOF'
#!/usr/bin/env bash
d=$FAKE_DIR
{ printf 'docker'; printf ' %q' "$@"; echo; } >>"$d/argv.log"
if [[ -e $d/fake/docker-down ]]; then echo "Cannot connect to the Docker daemon at unix:///var/run/docker.sock" >&2; exit 1; fi
case $1 in
  info) cat "$d/fake/docker-root" ;;
  ps)
    # Only the containers of the environment's Compose project (fake/project).
    [[ " $* " == *" label=com.docker.compose.project=$(cat "$d/fake/project") "* ]] || exit 0
    if [[ " $* " == *" label=com.docker.compose.oneoff=False "* ]]; then
      awk '$6 != "True" { print $2 }' "$d/fake/containers"
    else
      awk '{ print $2 }' "$d/fake/containers"
    fi
    ;;
  inspect)
    shift 3 # inspect --format <format>
    for id in "$@"; do awk -v id="$id" '$2 == id { print $1 "|" $2 "|" $3 "|" $4 "|" $5 }' "$d/fake/containers"; done
    ;;
  exec)
    [[ -e $d/fake/docker-slow ]] && sleep "$(cat "$d/fake/docker-slow")"
    if [[ $3 == /lookly ]]; then
      if [[ $(cat "$d/fake/worker") == ok ]]; then echo "healthy: the worker's last heartbeat was 12s ago"; exit 0; fi
      echo "unhealthy: the worker's last heartbeat was 9m30s ago" >&2
      exit 1
    fi
    # The query must be deploy/monitor/jobs.sql, as the Go test runs it.
    [[ ${*: -1} == "$(cat "$d/repo/deploy/monitor/jobs.sql")" ]] || { echo "fake docker: not the query of jobs.sql" >&2; exit 1; }
    cat "$d/fake/db"
    ;;
  restart)
    [[ -e $d/fake/restart-fail ]] && { echo "Error response from daemon: Cannot restart container $2: timeout" >&2; exit 1; }
    echo "$2"
    ;;
  logs)
    [[ -e $d/fake/logs-fail ]] && { echo "Error response from daemon: configured logging driver does not support reading" >&2; exit 1; }
    cat "$d/fake/api-logs"
    ;;
  *) echo "fake docker: unexpected command $1" >&2; exit 99 ;;
esac
EOF

cat >"$T/bin/df" <<'EOF'
#!/usr/bin/env bash
d=$FAKE_DIR
{ printf 'df'; printf ' %q' "$@"; echo; } >>"$d/argv.log"
echo "Filesystem 1024-blocks Used Available Capacity Mounted on"
shift # -P
for path in "$@"; do
  if [[ $path == "$(cat "$d/fake/docker-root")" && -e $d/fake/docker-mount ]]; then
    echo "/dev/vdb1 41152736 1000 1000 $(cat "$d/fake/docker-mount")% /var/lib/docker"
  else
    echo "/dev/vda1 41152736 1000 1000 $(cat "$d/fake/disk")% /"
  fi
done
EOF

cat >"$T/bin/openssl" <<'EOF'
#!/usr/bin/env bash
d=$FAKE_DIR
{ printf 'openssl'; printf ' %q' "$@"; echo; } >>"$d/argv.log"
case $1 in
  s_client)
    # Without the domain's name (SNI) the entrance has no certificate to show.
    [[ " $* " == *" -servername staging.example.com "* ]] || exit 1
    [[ -e $d/fake/cert-fail ]] && exit 1
    echo "FAKE-CERT"
    ;;
  x509) grep -q FAKE-CERT && echo "notAfter=$(cat "$d/fake/cert-end")" ;;
esac
EOF

# The clock: "now" is fake/now; dates given with -d are converted for real.
cat >"$T/bin/date" <<EOF
#!/usr/bin/env bash
for a in "\$@"; do [[ \$a == -d ]] && exec $real_date "\$@"; done
exec $real_date -d "@\$(cat "\$FAKE_DIR/fake/now")" "\$@"
EOF

# flock: a held lock gives the -E exit code (default 1), as util-linux does.
cat >"$T/bin/flock" <<'EOF'
#!/usr/bin/env bash
{ printf 'flock'; printf ' %q' "$@"; echo; } >>"$FAKE_DIR/argv.log"
code=1 prev=''
for a in "$@"; do
  [[ $prev == -E ]] && code=$a
  prev=$a
done
if [[ ${*: -1} == true && "$*" == *lookly-backup.lock* ]]; then # the nightly backup's lock, probed
  [[ -e $FAKE_DIR/fake/backup-lock-unopenable ]] && { echo "flock: cannot open lock file: Read-only file system" >&2; exit 1; }
  [[ -e $FAKE_DIR/fake/backup-running ]] && exit "$code"
elif [[ ${*: -1} == true ]]; then # the deployment lock, probed
  [[ -e $FAKE_DIR/fake/lock-unopenable ]] && { echo "flock: cannot open lock file: Read-only file system" >&2; exit 1; }
  [[ -e $FAKE_DIR/fake/deploy-running ]] && exit "$code"
else # the monitor's own lock
  [[ -e $FAKE_DIR/fake/monitor-running ]] && exit "$code"
fi
exit 0
EOF

# systemctl, as systemd answers for lookly-backup.service (Type=oneshot): while
# it runs, and while it waits behind a deployment, the unit is "activating",
# never "active", so is-active fails. The monitor must not rely on it.
cat >"$T/bin/systemctl" <<'EOF'
#!/usr/bin/env bash
{ printf 'systemctl'; printf ' %q' "$@"; echo; } >>"$FAKE_DIR/argv.log"
[[ "$*" == *is-active* ]] && { [[ "$*" == *--quiet* ]] || echo activating; exit 3; }
exit 0
EOF
chmod +x "$T/bin/"*

# ── Helpers ─────────────────────────────────────────────────────────────────
pass=0 fail=0
check() { # check <description> <command...>
  local what=$1
  shift
  if "$@"; then
    printf 'PASS  %s\n' "$what"
    pass=$((pass + 1))
  else
    printf 'FAIL  %s\n' "$what"
    printf '      output of the last run:\n'
    sed 's/^/      | /' "$T/out"
    printf '      sent: %s\n' "$(cat "$T/sent.log" 2>/dev/null)"
    fail=$((fail + 1))
  fi
}

write_env() { # write_env <LOOKLY_ENV> [extra lines]: deploy/server.env
  # The environment's Compose project (deploy/stack.sh), whose containers the
  # fake docker lists.
  case $1 in production) echo lookly-production ;; *) echo atlas ;; esac >"$T/fake/project"
  {
    printf 'LOOKLY_ENV=%s\nATLAS_DOMAIN=staging.example.com\n' "$1"
    shift
    printf '%s\n' "$@"
  } >"$T/repo/deploy/server.env"
}
telegram_env() { write_env "${1:-staging}" "LOOKLY_ALERT_TELEGRAM_TOKEN=$TOKEN" LOOKLY_ALERT_TELEGRAM_CHAT=-1001234567 "LOOKLY_MONITOR_PING_URL=$PING" LOOKLY_MONITOR_5XX_THRESHOLD=5 "${@:2}"; }

now() { cat "$T/fake/now"; }
set_now() { printf '%s\n' "$1" >"$T/fake/now"; }
backup_at() { # backup_at <epoch> [reason]: a complete local backup
  local id
  id=$("$real_date" -u -d "@$1" +%Y%m%dT%H%M%SZ)-${2:-daily}
  mkdir -p "$T/repo/deploy/backups/$id"
  printf 'format\tlookly-backup-1\nid\t%s\ncreated\t%s\n' "$id" "$("$real_date" -u -d "@$1" +%Y-%m-%dT%H:%M:%SZ)" \
    >"$T/repo/deploy/backups/$id/manifest.txt"
}
cert_ends_in_days() { "$real_date" -u -d "@$(($(now) + $1 * 86400))" '+%b %e %H:%M:%S %Y GMT' >"$T/fake/cert-end"; }
containers() { printf '%s\n' "$@" >"$T/fake/containers"; }
all_running() {
  containers "postgres c-postgres running healthy 0" "api c-api running healthy 0" \
    "worker c-worker running healthy 0" "web c-web running healthy 0" "caddy c-caddy running none 0" \
    "migrate c-migrate exited none 0"
}
healthy() { # every fake reports a healthy server at the current time
  rm -f "$T/fake/"{docker-down,cert-fail,telegram-fail,deploy-running,monitor-running,backup-running,backup-lock-unopenable,docker-slow,restart-fail,logs-fail,docker-mount}
  mkdir -p "$T/dockerroot"
  echo "$T/dockerroot" >"$T/fake/docker-root"
  echo ok >"$T/fake/api"
  echo ok >"$T/fake/worker"
  all_running
  echo "52428800|1|0" >"$T/fake/db"
  echo 41 >"$T/fake/disk"
  : >"$T/fake/api-logs"
  cert_ends_in_days 60
  rm -rf "$T/repo/deploy/backups/"*
  backup_at $(($(now) - 3600))
}

run() { # one monitor run; rc, out, sent.log and pings.log describe it
  : >"$T/sent.log"
  : >"$T/pings.log"
  PATH="$T/bin:$PATH" FAKE_DIR=$T STATE_DIRECTORY=$T/state bash "$T/repo/deploy/monitor/monitor.sh" >"$T/out" 2>&1
  rc=$?
  cat "$T/out" >>"$T/all-out.log"
}
sent() { wc -l <"$T/sent.log" | tr -d ' '; }
sent_has() { grep -qF -- "$1" "$T/sent.log"; }
quiet_ok() { [[ $rc == 0 && $(sent) == 0 ]] && grep -qxF "ping	$PING" "$T/pings.log"; }
fired() { # fired <severity> <text>: exactly one alert, labelled with the environment and host
  [[ $rc == 0 && $(sent) == 1 ]] && sent_has "[Lookly staging | $host] $1: " && sent_has "$2" &&
    grep -qxF "ping	$PING" "$T/pings.log"
}
recovered() { [[ $rc == 0 && $(sent) == 1 ]] && sent_has "[Lookly staging | $host] RECOVERED: $1"; }

# cycle <name> <severity> <text> <break command> <fix command>
cycle() {
  local name=$1 severity=$2 text=$3
  eval "$4"
  run
  check "$name: the alert is sent once" fired "$severity" "$text"
  run
  check "$name: it is not repeated while the problem lasts" quiet_ok
  eval "$5"
  run
  check "$name: a recovery is sent when it clears" recovered ""
  run
  check "$name: then quiet again" quiet_ok
}

# ── Tests ───────────────────────────────────────────────────────────────────
set_now 1798200000
telegram_env
healthy
run
check "a healthy server: no alert, exit 0, the success ping" quiet_ok
check "the run names the environment and the host" grep -qF "Lookly monitor: staging, $host, staging.example.com" "$T/out"

cycle "api health" CRITICAL "https://staging.example.com/api/health does not answer on this server: curl: (7)" \
  'echo fail >"$T/fake/api"' 'echo ok >"$T/fake/api"'
check "api health: asked on this server through the entrance" grep -qF -- "--resolve staging.example.com:443:127.0.0.1 https://staging.example.com/api/health" "$T/argv.log"

cycle "container unhealthy (api)" CRITICAL "The api container runs but fails its health check" \
  'sed -i "s/^api c-api running healthy/api c-api running unhealthy/" "$T/fake/containers"' all_running
cycle "container restarting (web)" CRITICAL "The web container keeps crashing and restarting" \
  'sed -i "s/^web c-web running/web c-web restarting/" "$T/fake/containers"' all_running
cycle "container stopped (caddy)" CRITICAL "The caddy container is not running (state: exited)" \
  'sed -i "s/^caddy c-caddy running/caddy c-caddy exited/" "$T/fake/containers"' all_running
cycle "container missing (postgres)" CRITICAL "The postgres container does not exist" \
  'sed -i "/^postgres /d" "$T/fake/containers"' all_running

sed -i "s/^api c-api running healthy/api c-api running unhealthy/" "$T/fake/containers"
run
sed -i "s/^api c-api running unhealthy/api c-api exited unhealthy/" "$T/fake/containers"
run
check "container from unhealthy to stopped (same severity): the new state is sent once" fired CRITICAL "The api container is not running (state: exited)"
run
check "container still stopped: not repeated" quiet_ok
all_running
run
check "container running again: a recovery" recovered "The api container runs normally again"

# A leftover `compose run` container of a service is never the one checked,
# asked or restarted.
all_running
printf '%s\n' "worker c-run running unhealthy 0 True" >>"$T/fake/containers"
run
check "a one-off container is left out (filter on the ps command line)" bash -c 'grep -qF -- "--filter label=com.docker.compose.oneoff=False" "$0/argv.log"' "$T"
check "a one-off container is not the worker that is checked" bash -c '[[ $0 == 0 && $(wc -l <"$1/sent.log") == 0 ]] && ! grep -q "^docker exec c-run" "$1/argv.log" && ! grep -q "^docker restart c-run" "$1/argv.log" && grep -q "^docker exec c-worker /lookly health --worker" "$1/argv.log"' "$rc" "$T"
all_running

# Docker restarted a crashed container: reported once, recovered at the next
# quiet run; a new container (a deployment) with a lower count is no crash.
sed -i 's/^api c-api running healthy 0/api c-api running healthy 2/' "$T/fake/containers"
run
check "Docker restarted a crashed container: one warning" fired WARNING "The api container crashed and Docker restarted it (2 time(s)"
run
check "no new crash: a recovery" recovered "No new crash of the api container"
sed -i 's/^api c-api running healthy 2/api c-api2 running healthy 0/' "$T/fake/containers"
run
check "a new container after a deployment is not a crash" quiet_ok
all_running
run

# The worker: restarted once, the alert at the next run, no second restart.
echo fail >"$T/fake/worker"
run
check "unhealthy worker, first run: restarted, no alert yet" bash -c '[[ $0 == 0 && $(wc -l <"$1/sent.log") == 0 ]] && [[ $(grep -c "^docker restart c-worker" "$1/argv.log") == 1 ]]' "$rc" "$T"
run
check "still unhealthy at the next run: one alert" fired CRITICAL "still unhealthy after an automatic restart"
check "... and no second restart" bash -c '[[ $(grep -c "^docker restart c-worker" "$0/argv.log") == 1 ]]' "$T"
run
check "still unhealthy: not repeated, not restarted again" bash -c '[[ $0 == 0 && $(wc -l <"$1/sent.log") == 0 && $(grep -c "^docker restart c-worker" "$1/argv.log") == 1 ]]' "$rc" "$T"
echo ok >"$T/fake/worker"
run
check "the worker's heartbeat fresh again: a recovery" recovered "The worker's heartbeat is fresh again"
sed -i 's/^worker c-worker running healthy/worker c-worker running unhealthy/' "$T/fake/containers"
run
check "an unhealthy worker container counts as an unhealthy worker (restart within 6 h: alert)" fired CRITICAL "The worker (background jobs) is still unhealthy"
check "... and the reason is Docker's health check, not the heartbeat's own answer" bash -c 'grep -qF "still unhealthy after an automatic restart" "$0/sent.log" && grep -qF "Docker reports its health check as failing" "$0/out" && ! grep -qF "(healthy:" "$0/out" && ! grep -qF ": healthy:" "$0/out"' "$T"
all_running
run
check "the worker container healthy again: a recovery" recovered "The worker's heartbeat is fresh again"

# A restart Docker refuses: the alert at once (a fresh state: no earlier restart).
rm -f "$T/state/worker-restarted"
echo fail >"$T/fake/worker"
touch "$T/fake/restart-fail"
run
check "the worker cannot be restarted: one alert at once" fired CRITICAL "and could not be restarted: Error response from daemon: Cannot restart container"
run
check "the worker cannot be restarted: not repeated" quiet_ok
rm -f "$T/fake/restart-fail"
echo ok >"$T/fake/worker"
run
check "the worker fine again: a recovery" recovered "The worker's heartbeat is fresh again"

cycle "job queue without a leader" CRITICAL "The job queue has no leader" \
  'echo "52428800|0|0" >"$T/fake/db"' 'echo "52428800|1|0" >"$T/fake/db"'
cycle "jobs waiting too long" CRITICAL "3 job(s) have waited more than 15 minutes" \
  'echo "52428800|1|3" >"$T/fake/db"' 'echo "52428800|1|0" >"$T/fake/db"'
echo "52428800|0|0" >"$T/fake/db"
run
echo "52428800|1|4" >"$T/fake/db"
run
check "jobs from no leader to waiting jobs (same severity): the new state is sent once" fired CRITICAL "4 job(s) have waited more than 15 minutes"
echo "52428800|1|5" >"$T/fake/db"
run
check "more jobs waiting, the same state: not repeated" quiet_ok
echo "52428800|1|0" >"$T/fake/db"
run
check "jobs run again: a recovery" recovered "The job queue runs again"
cycle "database unreadable" WARNING "The database's size and job queue could not be read: psql: error" \
  'echo "psql: error: connection to server failed" >"$T/fake/db"' 'echo "52428800|1|0" >"$T/fake/db"'

errors_5xx() { # errors_5xx <count>: the API's log of the last 5 minutes
  local i
  for ((i = 1; i <= $1; i++)); do
    echo "{\"time\":\"t\",\"level\":\"INFO\",\"msg\":\"request\",\"requestId\":\"r$i\",\"method\":\"GET\",\"route\":\"/api/v1/me\",\"status\":503,\"bytes\":10}"
  done >"$T/fake/api-logs"
  echo "{\"msg\":\"request\",\"status\":200,\"bytes\":1}" >>"$T/fake/api-logs"
}
errors_5xx 6
run
check "5xx over the threshold: the alert is sent once" fired WARNING "6 server errors (HTTP 5xx) in the last 5 minutes (the limit is 5)"
errors_5xx 9
run
check "5xx still over: not repeated" quiet_ok
errors_5xx 1
run
check "5xx under the limit once: no recovery yet (no flapping)" quiet_ok
errors_5xx 7
run
check "5xx over again before the recovery: still not repeated" quiet_ok
errors_5xx 1
run
check "5xx under the limit once more: no recovery yet" quiet_ok
run
check "5xx under the limit for two runs: a recovery" recovered "Server errors are back under 5 in 5 minutes"
run
check "5xx: then quiet again" quiet_ok
cycle "the API's log unreadable" WARNING "The API's log could not be read" \
  'touch "$T/fake/logs-fail"' 'rm -f "$T/fake/logs-fail"; : >"$T/fake/api-logs"'

cycle "disk at 80 %" WARNING "The disk / is 83% full" 'echo 83 >"$T/fake/disk"' 'echo 60 >"$T/fake/disk"'
echo 85 >"$T/fake/disk"
run
check "disk at 85 %: a warning" fired WARNING "The disk / is 85% full"
echo 92 >"$T/fake/disk"
run
check "disk from 85 % to 92 %: the critical alert is sent (a new severity)" fired CRITICAL "The disk / is 92% full"
run
check "disk still at 92 %: not repeated" quiet_ok
echo 85 >"$T/fake/disk"
run
check "disk from 92 % down to 85 %: the warning is sent (a new severity)" fired WARNING "The disk / is 85% full"
echo 40 >"$T/fake/disk"
run
check "disk back under 80 %: a recovery" recovered "The disk / is 40% full, under 77% again"
echo 81 >"$T/fake/disk"
run
check "disk at 81 %: a warning" fired WARNING "The disk / is 81% full"
echo 79 >"$T/fake/disk"
run
check "disk at 79 %: no recovery yet (it clears under 77 %)" quiet_ok
echo 81 >"$T/fake/disk"
run
check "disk back at 81 %: not repeated" quiet_ok
echo 76 >"$T/fake/disk"
run
check "disk at 76 %: a recovery" recovered "The disk / is 76% full, under 77% again"
echo 41 >"$T/fake/disk"
cycle "Docker's own disk (a separate mount)" CRITICAL "The disk /var/lib/docker is 91% full" \
  'echo 91 >"$T/fake/docker-mount"' 'echo 30 >"$T/fake/docker-mount"'
rm -f "$T/fake/docker-mount"

cycle "backup older than 26 h" CRITICAL "The last good backup (" \
  'rm -rf "$T/repo/deploy/backups/"*; backup_at $(($(now) - 27 * 3600)); mkdir "$T/repo/deploy/backups/.partial-x"; mkdir "$T/repo/deploy/backups/29991231T000000Z-daily"' \
  'backup_at $(($(now) - 600)) pre-deploy'
check "the backup alert names the age" grep -qF "is 27 hours old (the limit is 26)" "$T/all-out.log"
cycle "no backup at all" CRITICAL "No complete backup is on this server" \
  'rm -rf "$T/repo/deploy/backups/"*' 'backup_at $(($(now) - 600))'
rm -rf "$T/repo/deploy/backups/"*
backup_at $(($(now) - 30 * 3600))
run
rm -rf "$T/repo/deploy/backups/"*
run
check "backup from too old to none (same severity): the new state is sent once" fired CRITICAL "No complete backup is on this server"
backup_at $(($(now) - 600))
run
check "a backup again: a recovery" recovered "Backups are current again"
rm -rf "$T/repo/deploy/backups/"*
cp "$T/repo/deploy/server.env" "$T/env-before"
echo LOOKLY_BACKUPS=off >>"$T/repo/deploy/server.env"
run
check "no backup on a staging server with LOOKLY_BACKUPS=off: no alert" quiet_ok
sed 's/^LOOKLY_ENV=.*/LOOKLY_ENV=production/' "$T/repo/deploy/server.env" >"$T/env-production"
cp "$T/env-production" "$T/repo/deploy/server.env"
echo lookly-production >"$T/fake/project"
run
production_alert() { [[ $rc == 0 && $(sent) == 1 ]] && sent_has "[Lookly production | $host] CRITICAL: " && sent_has "No complete backup is on this server"; }
check "... on production the setting changes nothing: the alert is sent" production_alert
echo atlas >"$T/fake/project"
{ cat "$T/env-before"; echo LOOKLY_BACKUPS=off; } >"$T/repo/deploy/server.env"
run
check "... switched off while the alert is active: it is closed" recovered "Backups are switched off on this staging server"
cp "$T/env-before" "$T/repo/deploy/server.env"
run
check "... switched on again: the alert is sent" fired CRITICAL "No complete backup is on this server"
backup_at $(($(now) - 600))
run

cycle "certificate expiring within 14 days" WARNING "The HTTPS certificate of staging.example.com expires in 10 days" \
  'cert_ends_in_days 10' 'cert_ends_in_days 80'
cycle "certificate unreadable" WARNING "The HTTPS certificate of staging.example.com cannot be read" \
  'touch "$T/fake/cert-fail"' 'rm -f "$T/fake/cert-fail"'

cycle "Docker does not answer" CRITICAL "Docker does not answer: Cannot connect to the Docker daemon" \
  'touch "$T/fake/docker-down"' 'rm -f "$T/fake/docker-down"'

# Database growth over 24 h, with the clock moved.
start=$(now)
echo "1048576000|1|0" >"$T/fake/db"
run
check "database growth: no reference from 24 h ago yet, no alert" quiet_ok
set_now $((start + 86401))
healthy
echo "2202009600|1|0" >"$T/fake/db" # +1100 MB
run
check "database grew 1100 MB in 24 h: one warning" fired WARNING "The database grew by 1100 MB in 24 hours (now 2100 MB; the limit is 1024 MB a day)"
set_now $((start + 86701))
run
check "database growth: not repeated" quiet_ok
set_now $((start + 2 * 86400 + 2))
healthy
echo "2202009600|1|0" >"$T/fake/db"
run
check "database stable for 24 h: a recovery" recovered "The database's growth is normal again (now 2100 MB)"

# A failed send: logged, the run fails (ping /fail), the alert is sent at the next run.
healthy
echo fail >"$T/fake/api"
touch "$T/fake/telegram-fail"
run
check "Telegram refuses: exit 1, logged, no alert recorded" bash -c '[[ $0 == 1 ]] && grep -qF "WARNING: Telegram did not accept the message: curl: (22)" "$1/out" && grep -qF "the alert api reached no channel; it is tried again at the next run" "$1/out"' "$rc" "$T"
check "Telegram refuses: the failure ping, not the success ping" bash -c 'grep -qxF "ping	$0/fail" "$1/pings.log" && ! grep -qxF "ping	$0" "$1/pings.log"' "$PING" "$T"
rm -f "$T/fake/telegram-fail"
run
check "Telegram back: the alert is sent at the next run" fired CRITICAL "https://staging.example.com/api/health does not answer"
echo ok >"$T/fake/api"
run
check "and its recovery" recovered "https://staging.example.com/api/health answers again"

# A recovery that reaches no channel is kept and sent at the next run.
echo fail >"$T/fake/api"
run
echo ok >"$T/fake/api"
touch "$T/fake/telegram-fail"
run
check "a recovery Telegram refuses: exit 1, logged" bash -c '[[ $0 == 1 ]] && grep -qF "the recovery of api reached no channel; it is tried again at the next run" "$1/out"' "$rc" "$T"
rm -f "$T/fake/telegram-fail"
run
check "the recovery is sent at the next run" recovered "https://staging.example.com/api/health answers again"
run
check "then quiet" quiet_ok

# Docker answers, but too slowly: the checks of the server itself run first,
# the Docker checks stop when the time budget is spent, the alert says so
# once and the run reports a failure to healthchecks.io.
telegram_env staging LOOKLY_MONITOR_TIME_BUDGET=8
echo 30 >"$T/fake/docker-slow"
before=$(wc -l <"$T/argv.log")
started=$SECONDS
run
took=$((SECONDS - started))
check "a slow Docker: the run ends within its time budget (took ${took} s)" bash -c '(($0 <= 14))' "$took"
first_call() { tail -n +$((before + 1)) "$T/argv.log" | grep -n -m 1 -E "$1" | cut -d: -f1; }
host_checks_first() {
  local docker_line line pattern
  docker_line=$(first_call '^docker exec')
  [[ -n $docker_line ]] || return 1
  for pattern in '^curl .*api/health' '^df ' '^openssl s_client'; do
    line=$(first_call "$pattern")
    [[ -n $line ]] && ((line < docker_line)) || return 1
  done
}
check "a slow Docker: the API, disk and certificate were checked before Docker was asked" host_checks_first
check "a slow Docker: one alert that the monitor ran out of time, naming what was skipped" bash -c '[[ $0 == 1 && $(wc -l <"$1/sent.log") == 1 ]] && grep -qF "WARNING: The monitor ran out of time" "$1/sent.log" && grep -qF "worker heartbeat" "$1/sent.log"' "$rc" "$T"
check "a slow Docker: no worker restart for a check that only timed out" bash -c '! tail -n +$(($1 + 1)) "$0/argv.log" | grep -q "^docker restart"' "$T" "$before"
check "a slow Docker: the failure ping" bash -c 'grep -qxF "ping	$0/fail" "$1/pings.log"' "$PING" "$T"
run
check "a slow Docker again: not repeated (still the failure ping)" bash -c '[[ $0 == 1 && $(wc -l <"$1/sent.log") == 0 ]] && grep -qxF "ping	$2/fail" "$1/pings.log"' "$rc" "$T" "$PING"
rm -f "$T/fake/docker-slow"
run
check "Docker fast again: a recovery" recovered "The monitor finishes its checks in time again"
telegram_env
run

# The nightly backup holds the deployment lock for its whole run, and its own
# lock inside it: the checks run as usual (a backup replaces no container).
touch "$T/fake/deploy-running" "$T/fake/backup-running"
echo fail >"$T/fake/api"
run
check "the lock held by the nightly backup: checks run, the alert is sent" fired CRITICAL "https://staging.example.com/api/health does not answer"
check "... and the log says why" grep -qF "The nightly backup holds the deployment lock; checking anyway" "$T/out"
rm -f "$T/fake/backup-running"
echo ok >"$T/fake/api"
run
rm -f "$T/fake/deploy-running"
run
check "after the backup: the recovery" recovered "https://staging.example.com/api/health answers again"

# The lock file cannot be opened (the unit's read-only file system before the
# first deployment after a reboot): nobody holds it, the checks run.
touch "$T/fake/lock-unopenable"
echo fail >"$T/fake/api"
run
check "the deployment lock cannot be opened: the checks run" fired CRITICAL "https://staging.example.com/api/health does not answer"
rm -f "$T/fake/lock-unopenable"
echo ok >"$T/fake/api"
run

# The deployment lock held and the backup's lock file not there yet (no backup
# since the reboot): a deployment, skipped.
touch "$T/fake/deploy-running" "$T/fake/backup-lock-unopenable"
echo fail >"$T/fake/api"
run
check "deployment lock held, backup lock unopenable: skipped as a deployment" bash -c '[[ $0 == 0 ]] && grep -qF "A deployment is running; this run is skipped" "$1/out" && [[ $(wc -l <"$1/sent.log") == 0 ]]' "$rc" "$T"
rm -f "$T/fake/deploy-running" "$T/fake/backup-lock-unopenable"
healthy
run

# A deployment holds the lock (a backup started meanwhile waits behind it
# without its own lock): the run is skipped without a check or a ping.
touch "$T/fake/deploy-running"
echo fail >"$T/fake/api"
before=$(wc -l <"$T/argv.log")
run
check "during a deployment: skipped, exit 0, no check, no ping" bash -c '[[ $0 == 0 ]] && grep -qF "A deployment is running; this run is skipped" "$1/out" && [[ $(wc -l <"$1/pings.log") == 0 && $(wc -l <"$1/sent.log") == 0 ]] && [[ $(tail -n +$(($2 + 1)) "$1/argv.log" | grep -Evc "^(flock|systemctl)") == 0 ]]' "$rc" "$T" "$before"
healthy
run

# Another run in progress: this one stops without a check or a message.
touch "$T/fake/monitor-running"
echo fail >"$T/fake/api"
before=$(wc -l <"$T/argv.log")
run
check "another run in progress: stops, exit 0, no check, no message" bash -c '[[ $0 == 0 ]] && grep -qF "Another run of the monitor is in progress" "$1/out" && [[ $(wc -l <"$1/sent.log") == 0 && $(tail -n +$(($2 + 1)) "$1/argv.log" | grep -vc "^flock") == 0 ]]' "$rc" "$T" "$before"
healthy
run

# --test: one message to every channel, no check, no state.
run_test() {
  : >"$T/sent.log"
  : >"$T/pings.log"
  PATH="$T/bin:$PATH" FAKE_DIR=$T STATE_DIRECTORY=$T/state bash "$T/repo/deploy/monitor/monitor.sh" "$@" >"$T/out" 2>&1
  rc=$?
  cat "$T/out" >>"$T/all-out.log"
}
before=$(wc -l <"$T/argv.log")
run_test --test
check "--test: one test message, no check, no ping" bash -c '[[ $0 == 0 && $(wc -l <"$1/sent.log") == 1 && $(wc -l <"$1/pings.log") == 0 ]] && grep -qF "TEST: the monitor can reach you" "$1/sent.log" && [[ $(tail -n +$(($2 + 1)) "$1/argv.log" | grep -c "^curl") == 1 && $(tail -n +$(($2 + 1)) "$1/argv.log" | grep -Evc "^(curl|flock)") == 0 ]]' "$rc" "$T" "$before"
touch "$T/fake/telegram-fail"
run_test --test
check "--test with Telegram refusing: exit 1, said so" bash -c '[[ $0 == 1 ]] && grep -qF "ERROR: the test message reached no channel" "$1/out"' "$rc" "$T"
rm -f "$T/fake/telegram-fail"
run_test --bogus
check "an unknown option: usage, exit 2" bash -c '[[ $0 == 2 ]] && grep -qF "usage: monitor.sh [--test]" "$1/out"' "$rc" "$T"

# Settings: no channel, a malformed token, the production label, e-mail.
write_env staging "LOOKLY_MONITOR_PING_URL=$PING"
run
check "no alert channel: exit 1, said so, the failure ping" bash -c '[[ $0 == 1 ]] && grep -qF "ERROR: no alert channel is set" "$1/out" && grep -qxF "ping	$2/fail" "$1/pings.log"' "$rc" "$T" "$PING"
write_env staging "LOOKLY_ALERT_TELEGRAM_TOKEN=bad token SECRET4" LOOKLY_ALERT_TELEGRAM_CHAT=-100 "LOOKLY_MONITOR_PING_URL=$PING"
run
check "a malformed token: refused by name, its value never shown" bash -c '[[ $0 == 1 ]] && grep -qF "ERROR: LOOKLY_ALERT_TELEGRAM_TOKEN is not a bot token" "$1/out" && ! grep -qF SECRET4 "$1/out"' "$rc" "$T"
rm -rf "$T/state"
write_env staging "LOOKLY_ALERT_TELEGRAM_TOKEN=$TOKEN" LOOKLY_ALERT_TELEGRAM_CHAT=-100 "LOOKLY_MONITOR_PING_URL=http://insecure.example/x"
run
check "a ping address that is not https: refused, no ping, one settings alert (Telegram works)" bash -c '[[ $0 == 0 && $(wc -l <"$1/pings.log") == 0 ]] && grep -qF "ERROR: LOOKLY_MONITOR_PING_URL is not an https:// address" "$1/out" && grep -qF "WARNING: The monitor'"'"'s settings need a fix: LOOKLY_MONITOR_PING_URL is not an https:// address" "$1/sent.log"' "$rc" "$T"
rm -rf "$T/state"
write_env staging "LOOKLY_ALERT_TELEGRAM_TOKEN=$TOKEN" LOOKLY_ALERT_TELEGRAM_CHAT=-100 "LOOKLY_MONITOR_PING_URL=$PING" LOOKLY_ALERT_EMAIL_TO=owner@example.uz
run
check "e-mail without SMTP_HOST, Telegram works: one settings alert, a good run" fired WARNING "The monitor's settings need a fix: LOOKLY_ALERT_EMAIL_TO is set but SMTP_HOST is empty"
run
check "e-mail without SMTP_HOST: not repeated" quiet_ok
write_env staging "LOOKLY_ALERT_TELEGRAM_TOKEN=$TOKEN" LOOKLY_ALERT_TELEGRAM_CHAT=-100 "LOOKLY_MONITOR_PING_URL=$PING"
run
check "the settings fixed: a recovery" recovered "The monitor's settings are valid again"
rm -rf "$T/state"
write_env staging "LOOKLY_ALERT_TELEGRAM_TOKEN=\"$TOKEN\"" "LOOKLY_ALERT_TELEGRAM_CHAT='-100'" "LOOKLY_MONITOR_PING_URL=\"$PING\""
echo fail >"$T/fake/api"
run
check "values in quotes, as Compose reads them: accepted" fired CRITICAL "https://staging.example.com/api/health does not answer"
check "... the token without its quotes reached curl" grep -qF "url = \"https://api.telegram.org/bot$TOKEN/sendMessage\"" "$T/curl-config.log"
echo ok >"$T/fake/api"
run
write_env neither
run
check "LOOKLY_ENV other than staging or production: refused" bash -c '[[ $0 == 1 ]] && grep -qF "is '"'"'neither'"'"', not staging or production" "$1/out"' "$rc" "$T"

rm -rf "$T/state"
telegram_env production
echo fail >"$T/fake/api"
run
check "production: the alert says production and the host" bash -c 'grep -qF "[Lookly production | $0] CRITICAL: " "$1/sent.log"' "$host" "$T"
echo ok >"$T/fake/api"
run
run
check "production: the containers checked are those of the project lookly-production" bash -c '[[ $0 == 0 && $(wc -l <"$1/sent.log") == 0 ]] && grep -qF -- "--filter label=com.docker.compose.project=lookly-production" "$1/argv.log"' "$rc" "$T"

rm -rf "$T/state"
write_env staging LOOKLY_ALERT_EMAIL_TO=owner@example.uz SMTP_HOST=smtp.example.uz SMTP_PORT=587 SMTP_SECURE=0 \
  SMTP_USER=alerts@example.uz "SMTP_PASSWORD=$SMTP_PASS" "MAIL_FROM=Lookly <alerts@example.uz>" "LOOKLY_MONITOR_PING_URL=$PING"
echo fail >"$T/fake/api"
run
check "e-mail: one alert with the environment in the subject" bash -c '[[ $0 == 0 && $(wc -l <"$1/sent.log") == 1 ]] && grep -qF "email	[Lookly staging | $2] CRITICAL: https://staging.example.com/api/health" "$1/sent.log"' "$rc" "$T" "$host"
check "e-mail: sender, recipient and STARTTLS on the command line, the password in curl's configuration" bash -c 'grep -qF -- "--ssl-reqd -K - --url smtp://smtp.example.uz:587 --mail-from alerts@example.uz --mail-rcpt owner@example.uz" "$0/argv.log" && grep -qF "user = \"alerts@example.uz:$1\"" "$0/curl-config.log"' "$T" "$SMTP_PASS"
check "e-mail: the message names the server and the guide" bash -c 'grep -qF "Server: $1 (staging.example.com)" "$0/last-mail" && grep -qF "docs/deploy/monitoring.md" "$0/last-mail" && grep -qF "To: owner@example.uz" "$0/last-mail"' "$T" "$host"
check "e-mail: a Message-ID header" grep -qE "^Message-ID: <[0-9]+\.[0-9]+@staging\.example\.com>$" "$T/last-mail"
echo ok >"$T/fake/api"
run
check "e-mail: the recovery" bash -c '[[ $(wc -l <"$0/sent.log") == 1 ]] && grep -qF "RECOVERED: https://staging.example.com/api/health answers again" "$0/sent.log"' "$T"

# deploy/new-server-env.sh asks for the alert e-mail only when the template
# has an SMTP server, so a new server never starts with e-mail alerts that
# cannot be sent.
mkdir -p "$T/nse/deploy"
cp "$(dirname "$src")/../new-server-env.sh" "$(dirname "$src")/../server.env.example" "$T/nse/deploy/"
openai_key=sk-$(printf 'x%.0s' $(seq 1 30))
nse_out=$(printf '%s\n' "$openai_key" "" "https://hc-ping.example/new-server" | "$T/nse/deploy/new-server-env.sh" staging.example.com 2>&1)
nse_rc=$?
check "new-server-env without SMTP_HOST: no e-mail question, said why, the ping address written" bash -c '[[ $0 == 0 ]] && grep -qF "E-mail alerts need the SMTP settings" <<<"$1" && grep -qx "LOOKLY_ALERT_EMAIL_TO=" "$2/nse/deploy/server.env" && grep -qx "LOOKLY_MONITOR_PING_URL=https://hc-ping.example/new-server" "$2/nse/deploy/server.env"' "$nse_rc" "$nse_out" "$T"
rm -f "$T/nse/deploy/server.env"
sed -i 's/^SMTP_HOST=$/SMTP_HOST=smtp.example.uz/' "$T/nse/deploy/server.env.example"
nse_out=$(printf '%s\n' "$openai_key" "" "owner@example.uz" "" | "$T/nse/deploy/new-server-env.sh" staging.example.com 2>&1)
nse_rc=$?
check "new-server-env with SMTP_HOST in the template: the e-mail is asked and written" bash -c '[[ $0 == 0 ]] && grep -qx "LOOKLY_ALERT_EMAIL_TO=owner@example.uz" "$1/nse/deploy/server.env"' "$nse_rc" "$T"

# No secret on any command line or in any log; each went through curl -K -.
no_secret() { ! grep -qF -- "$1" "$T/argv.log" && ! grep -qF -- "$1" "$T/all-out.log"; }
check "the bot token is on no command line and in no log" no_secret "$TOKEN"
check "the ping address is on no command line and in no log" no_secret "$PING"
check "the SMTP password is on no command line and in no log" no_secret "$SMTP_PASS"
check "the bot token reached curl through its configuration (stdin)" grep -qF "url = \"https://api.telegram.org/bot$TOKEN/sendMessage\"" "$T/curl-config.log"
check "the state directory is readable by its owner only" bash -c '[[ $(stat -c %a "$0/state") == 700 ]]' "$T"

printf '\n%s passed, %s failed\n' "$pass" "$fail"
((fail == 0))
