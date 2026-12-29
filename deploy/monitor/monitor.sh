#!/usr/bin/env bash
# Lookly's server monitor (docs/deploy/monitoring.md). Run every 5 minutes as
# root by deploy/systemd/lookly-monitor.timer; it can also be run by hand:
#   sudo /opt/lookly/deploy/monitor/monitor.sh          (one run of every check)
#   sudo /opt/lookly/deploy/monitor/monitor.sh --test   (one test message to
#                                                        every alert channel)
# Checks, each with its own alert key. The server's own first, so a Docker
# that hangs cannot hide them:
#   api             https://<domain>/api/health, asked on this server (the
#                   shared entrance, Lookly's Caddy, the API and its database)
#   disk-<mount>    80 % full (warning), 90 % (critical); clears under 77 %
#   backup          the newest complete backup is older than 26 hours
#   tls             the domain's certificate expires within 14 days
# then Docker's:
#   docker          Docker does not answer
#   container-<svc> postgres, api, worker, web, caddy: missing, stopped,
#                   restarting, or unhealthy (the worker's health: see worker)
#   restarts-<svc>  Docker restarted a crashed container since the last run
#   worker          the worker's heartbeat (lookly health --worker); an
#                   unhealthy worker is restarted once, and the alert comes
#                   when it is still unhealthy at the next run
#   jobs            River (the job queue) has no leader, or a job has waited
#                   more than 15 minutes to start (deploy/monitor/jobs.sql)
#   db-read         the database's size and queue cannot be read
#   db-growth       the database grew more than LOOKLY_MONITOR_DB_GROWTH_MB
#                   (default 1024) in 24 hours
#   http-5xx        more than LOOKLY_MONITOR_5XX_THRESHOLD (default 20) server
#                   errors in the API's request log in the last 5 minutes;
#                   clears after two runs under the limit
# and the monitor's own:
#   settings        a setting in deploy/server.env is malformed
#   monitor-time    the Docker checks did not finish within the time budget
#                   (LOOKLY_MONITOR_TIME_BUDGET seconds, default 150)
# An alert is sent once (Telegram and/or e-mail, settings in deploy/server.env)
# and not repeated while the problem lasts; a change of severity or of the
# kind of problem is sent again; a recovery message is sent when it clears.
# What was sent is kept in the state directory (root only). A message that no
# channel accepted is tried again at the next run. A run in which every check
# ran and every message reached every channel pings LOOKLY_MONITOR_PING_URL
# (healthchecks.io); any other run pings LOOKLY_MONITOR_PING_URL/fail, so a dead
# server or a broken monitor is noticed from outside.
# Secrets (the bot token, the SMTP password, the ping address) are never
# printed, never exported and never on a command line: curl reads them from
# its configuration on standard input (-K -).
set -uo pipefail # no -e: one failing check must not stop the others
umask 077

test_only=0
case ${1:-} in
  '') ;;
  --test) test_only=1 ;;
  *)
    echo "usage: monitor.sh [--test]" >&2
    exit 2
    ;;
esac

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
env_file=$root/deploy/server.env
# Written by deploy/backup.sh (task P0-B, docs/deploy/backups.md): one folder
# per backup, named by its UTC start time and reason, renamed from
# .partial-<id> only after the off-site copy was checked, holding
# manifest.txt with a "created<TAB><UTC time>" line.
backup_dir=$root/deploy/backups
backup_id_re='^[0-9]{8}T[0-9]{6}Z-(daily|pre-deploy|pre-restore)$'
# systemd sets STATE_DIRECTORY (StateDirectory= in lookly-monitor.service).
state=${STATE_DIRECTORY:-/var/lib/lookly-monitor}
deploy_lock=/run/lookly-deploy.lock
backup_lock=/run/lookly-backup.lock # held by the nightly backup once it holds deploy_lock (lookly-backup.service)
services=(postgres api worker web caddy)
worker_restart_gap=$((6 * 3600)) # at most one automatic worker restart per 6 h
job_wait_minutes=15              # the same 15 as in jobs.sql
backup_max_age=$((26 * 3600))
tls_min_days=14
disk_clear=77 # a disk alert clears under this (it starts at 80)

log() { printf '%s\n' "$*"; }

[[ -r $env_file ]] || {
  log "ERROR: $env_file is missing or not readable (run as root)"
  exit 1
}
# setting NAME: its last value in deploy/server.env ('' when absent), without
# one pair of surrounding quotes, as Compose reads a simple quoted value. The
# file is read, never sourced, so nothing in it runs and nothing is exported.
setting() {
  awk -v n="$1" 'index($0, n "=") == 1 { v = substr($0, length(n) + 2) }
    END {
      sub(/\r$/, "", v)
      if (length(v) >= 2 && (v ~ /^".*"$/ || v ~ /^\047.*\047$/)) v = substr(v, 2, length(v) - 2)
      print v
    }' "$env_file"
}

problems=0       # faults of the monitor itself: no channel, undelivered messages, no time
settings_bad=()  # malformed settings, reported by the "settings" alert
env_name=$(setting LOOKLY_ENV)
domain=$(setting ATLAS_DOMAIN)
# The environment's Compose project (deploy/stack.sh), whose containers are checked.
# shellcheck source=deploy/stack.sh
. "$root/deploy/stack.sh"
project=$(stack_project "$env_name") || {
  log "ERROR: LOOKLY_ENV in deploy/server.env is '$env_name', not staging or production"
  exit 1
}
[[ $domain =~ ^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$ ]] || {
  log "ERROR: ATLAS_DOMAIN in deploy/server.env is not a host name"
  exit 1
}

# bad_setting <text>: logged, and reported once by the "settings" alert. The
# values of malformed secrets are never shown, only their names.
bad_setting() {
  log "ERROR: $1"
  settings_bad+=("$1")
}
tg_token=$(setting LOOKLY_ALERT_TELEGRAM_TOKEN)
tg_chat=$(setting LOOKLY_ALERT_TELEGRAM_CHAT)
mail_to=$(setting LOOKLY_ALERT_EMAIL_TO)
ping_url=$(setting LOOKLY_MONITOR_PING_URL)
smtp_host=$(setting SMTP_HOST)
smtp_port=$(setting SMTP_PORT)
smtp_secure=$(setting SMTP_SECURE)
smtp_user=$(setting SMTP_USER)
smtp_password=$(setting SMTP_PASSWORD)
mail_from=$(setting MAIL_FROM)
limit_5xx=$(setting LOOKLY_MONITOR_5XX_THRESHOLD)
limit_growth_mb=$(setting LOOKLY_MONITOR_DB_GROWTH_MB)
budget=$(setting LOOKLY_MONITOR_TIME_BUDGET)

if [[ -n $tg_token && ! $tg_token =~ ^[0-9]+:[A-Za-z0-9_-]+$ ]]; then
  bad_setting "LOOKLY_ALERT_TELEGRAM_TOKEN is not a bot token (digits, a colon, letters, digits, - and _); Telegram is not used"
  tg_token=''
fi
if [[ -n $tg_chat && ! $tg_chat =~ ^(-?[0-9]+|@[A-Za-z0-9_]{5,})$ ]]; then
  bad_setting "LOOKLY_ALERT_TELEGRAM_CHAT is not a chat id (a number) or @channel name; Telegram is not used"
  tg_chat=''
fi
if [[ -n $tg_token$tg_chat && (-z $tg_token || -z $tg_chat) ]]; then
  bad_setting "Telegram needs both LOOKLY_ALERT_TELEGRAM_TOKEN and LOOKLY_ALERT_TELEGRAM_CHAT"
  tg_token='' tg_chat=''
fi
if [[ -n $mail_to && ! $mail_to =~ ^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]]; then
  bad_setting "LOOKLY_ALERT_EMAIL_TO is not one e-mail address; e-mail is not used"
  mail_to=''
fi
if [[ -n $mail_to && -z $smtp_host ]]; then
  bad_setting "LOOKLY_ALERT_EMAIL_TO is set but SMTP_HOST is empty; e-mail is not used"
  mail_to=''
fi
mail_from_address=$mail_from
if [[ $mail_from == *"<"*">"* ]]; then
  mail_from_address=${mail_from##*<}
  mail_from_address=${mail_from_address%%>*}
fi
if [[ -n $mail_to && ! $mail_from_address =~ ^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]]; then
  bad_setting "LOOKLY_ALERT_EMAIL_TO is set but MAIL_FROM has no sender address; e-mail is not used"
  mail_to=''
fi
if [[ -n $ping_url && ! $ping_url =~ ^https://[A-Za-z0-9._~:/?=\&%-]+$ ]]; then
  bad_setting "LOOKLY_MONITOR_PING_URL is not an https:// address of letters, digits and . _ ~ : / ? = & % -; no ping is sent"
  ping_url=''
fi
if [[ -z $tg_token && -z $mail_to ]]; then
  log "ERROR: no alert channel is set (LOOKLY_ALERT_TELEGRAM_TOKEN and LOOKLY_ALERT_TELEGRAM_CHAT, or LOOKLY_ALERT_EMAIL_TO with the SMTP_* settings, in deploy/server.env): nobody would hear of a problem"
  problems=$((problems + 1))
fi
[[ $limit_5xx =~ ^[0-9]+$ ]] || limit_5xx=20
[[ $limit_growth_mb =~ ^[0-9]+$ ]] || limit_growth_mb=1024
[[ $smtp_port =~ ^[0-9]+$ ]] || smtp_port=587
# 150 s of checks leaves time for messages within the unit's 4 minutes.
[[ $budget =~ ^[0-9]+$ ]] && ((budget > 0)) || budget=150

# Anything shown from a tool's output passes through redact first.
redact() {
  local s=$1 secret
  for secret in "$tg_token" "$smtp_password" "$ping_url"; do
    [[ -n $secret ]] && s=${s//"$secret"/[redacted]}
  done
  printf '%s' "$s"
}
# oneline <text>: the first 300 characters on one line, secrets removed.
oneline() {
  local s
  s=$(redact "$1" | tr '\r\n\t' '   ')
  printf '%s' "${s:0:300}"
}
# A value inside double quotes in a curl configuration.
curl_quote() {
  local s=${1//\\/\\\\}
  printf '%s' "${s//\"/\\\"}"
}

if ! mkdir -p "$state" || ! chmod 700 "$state"; then
  log "ERROR: cannot create the state directory $state"
  exit 1
fi
[[ -O $state ]] || {
  log "ERROR: the state directory $state belongs to another user"
  exit 1
}

# One run at a time (the timer and a run by hand), so nothing is sent twice.
exec 8>"$state/lock"
flock -n 8 || {
  log "Another run of the monitor is in progress; this one stops"
  exit 0
}

now=$(date -u +%s)
host=$(uname -n)
tashkent() { date -u -d "@$(($1 + 5 * 3600))" '+%Y-%m-%d %H:%M'; } # UTC+5, no daylight saving

# A deployment (deploy/remote-deploy.sh, deploy/setup-server.sh) holds this
# lock while it replaces containers: the run is skipped rather than reporting
# the planned restarts. The nightly backup (lookly-backup.service) holds it
# too, for its whole run, but replaces no container: then the checks run. The
# backup takes its own lock (backup_lock) only once it holds the deployment
# lock, so both held means the backup, not a deployment, holds it. systemd
# cannot tell this: a Type=oneshot unit is "activating" both while it runs and
# while it waits behind a deployment. Each lock is taken and released at once,
# so the monitor never makes a deployment or a backup wait. No ping when
# skipped: a deployment that never ends is then noticed by healthchecks.io.
lock_status=0
((test_only)) || flock -n -E 75 "$deploy_lock" true 2>/dev/null || lock_status=$?
case $lock_status in
  0) ;;
  75)
    backup_status=0
    flock -n -E 75 "$backup_lock" true 2>/dev/null || backup_status=$?
    if ((backup_status == 75)); then
      log "The nightly backup holds the deployment lock; checking anyway (a backup replaces no container)"
    else
      log "A deployment is running; this run is skipped"
      exit 0
    fi
    ;;
  *)
    # Under the unit's read-only file system the lock cannot be created; a
    # lock file that does not exist is held by nobody.
    [[ ! -e $deploy_lock ]] || log "WARNING: the deployment lock $deploy_lock cannot be opened; checking anyway"
    ;;
esac

send_telegram() { # send_telegram <text>
  local text_file err rc
  text_file=$(mktemp "$state/telegram.XXXXXX") || return 1
  printf '%s' "$1" >"$text_file"
  # printf is the shell's own: the token is on no command line.
  err=$(printf 'url = "https://api.telegram.org/bot%s/sendMessage"\ndata-urlencode = "chat_id=%s"\n' "$tg_token" "$tg_chat" |
    curl -fsS --proto =https --max-time 15 -o /dev/null -K - --data-urlencode "text@$text_file" 2>&1)
  rc=$?
  rm -f "$text_file"
  ((rc == 0)) || log "WARNING: Telegram did not accept the message: $(oneline "$err")"
  return "$rc"
}

send_mail() { # send_mail <subject> <text>
  local mail_file err rc url
  if [[ $smtp_secure == 1 ]]; then url="smtps://$smtp_host:$smtp_port"; else url="smtp://$smtp_host:$smtp_port"; fi
  mail_file=$(mktemp "$state/mail.XXXXXX") || return 1
  {
    printf 'From: %s\nTo: %s\nSubject: %s\nDate: %s\nMessage-ID: <%s.%s@%s>\n' \
      "$mail_from" "$mail_to" "$1" "$(date -u -R -d "@$now")" "$now" "$RANDOM$RANDOM" "$domain"
    printf 'MIME-Version: 1.0\nContent-Type: text/plain; charset=utf-8\n\n%s\n' "$2"
  } >"$mail_file"
  err=$( (if [[ -n $smtp_user ]]; then printf 'user = "%s:%s"\n' "$(curl_quote "$smtp_user")" "$(curl_quote "$smtp_password")"; fi) |
    curl -fsS --proto =smtp,smtps --max-time 20 --ssl-reqd -K - --url "$url" --mail-from "$mail_from_address" --mail-rcpt "$mail_to" \
      --upload-file "$mail_file" --crlf 2>&1)
  rc=$?
  rm -f "$mail_file"
  ((rc == 0)) || log "WARNING: the mail server did not accept the alert e-mail: $(oneline "$err")"
  return "$rc"
}

# notify <subject> <text>: 0 when at least one channel accepted the message;
# a channel that refused it counts as a fault of the run either way.
notify() {
  local sent=1
  if [[ -n $tg_token ]]; then
    if send_telegram "$2"; then sent=0; else problems=$((problems + 1)); fi
  fi
  if [[ -n $mail_to ]]; then
    if send_mail "$1" "$2"; then sent=0; else problems=$((problems + 1)); fi
  fi
  return "$sent"
}

message() { # message <key> <headline> <detail>
  printf '[Lookly %s | %s] %s\n\n%s\n\nServer: %s (%s)\nTime: %s Tashkent\nAlert: %s (what to do: docs/deploy/monitoring.md)\n' \
    "$env_name" "$host" "$2" "$3" "$host" "$domain" "$(tashkent "$now")" "$1"
}

# alert <key> <warning|critical> <text> [kind]: the problem exists now. It is
# sent when it is new, or when its severity or kind (no leader / jobs waiting,
# a stopped / an unhealthy container...) changed; numbers in the text that
# change from run to run (a disk's percentage) do not send it again.
alert() {
  local key=$1 severity=$2 text file mark headline
  text=$(oneline "$3")
  mark="$severity ${4:-$severity}"
  file=$state/alert.$key
  rm -f "$state/calm.$key"
  log "PROBLEM $key ($severity): $text"
  if [[ -f $file && $(head -n 1 "$file") == "$mark" ]]; then
    return 0 # already reported
  fi
  headline="${severity^^}: $text"
  if notify "[Lookly $env_name | $host] $headline" "$(message "$key" "$headline" "$text")"; then
    printf '%s\n%s\n' "$mark" "$text" >"$file"
    log "alert $key sent"
  else
    log "WARNING: the alert $key reached no channel; it is tried again at the next run"
    problems=$((problems + 1))
  fi
}

active() { [[ -f $state/alert.$1 ]]; }

# ok <key> <text>: the problem does not exist (any more). The alert's record is
# removed only once the recovery reached a channel.
ok() {
  local key=$1 file=$state/alert.$1 was
  rm -f "$state/calm.$key"
  if [[ ! -f $file ]]; then
    log "ok $key"
    return 0
  fi
  was=$(sed -n 2p "$file")
  log "RECOVERED $key: $2"
  if notify "[Lookly $env_name | $host] RECOVERED: $2" "$(message "$key" "RECOVERED: $2" "It was: $was")"; then
    rm -f "$file"
    log "recovery $key sent"
  else
    log "WARNING: the recovery of $key reached no channel; it is tried again at the next run"
    problems=$((problems + 1))
  fi
}

if ((test_only)); then
  if notify "[Lookly $env_name | $host] TEST: the monitor can reach you" \
    "$(message test "TEST: the monitor can reach you" "This is a test message; nothing is wrong.")"; then
    log "Test message sent"
    exit 0
  fi
  log "ERROR: the test message reached no channel (above)"
  exit 1
fi

if ((${#settings_bad[@]})); then
  joined=$(printf '%s; ' "${settings_bad[@]}")
  alert settings warning "The monitor's settings need a fix: ${joined%; }"
else
  ok settings "The monitor's settings are valid again"
fi

# ── Time budget for the Docker checks ───────────────────────────────────────
# A Docker that answers slowly or not at all must not keep the run from its
# end: every Docker command gets its own limit, cut to what is left of the
# budget; a check with no time left, or whose command ran out of time, is
# listed in "skipped" and reported by the monitor-time alert.
skipped=()
limit() { # limit <seconds>: the time a command may take now
  local left=$((budget - SECONDS))
  if ((left < 1)); then
    printf '1'
  elif ((left < $1)); then
    printf '%s' "$left"
  else
    printf '%s' "$1"
  fi
}
have_time() { # have_time <what>: at least 5 seconds of the budget are left
  ((budget - SECONDS >= 5)) && return 0
  skipped+=("$1")
  return 1
}

declare -A cid=() cstate=() chealth=() crestarts=()
docker_ok=0

# ── The server's own checks ─────────────────────────────────────────────────
check_api() {
  local out
  if out=$(curl -fsS --proto =https --max-time 15 -o /dev/null --resolve "$domain:443:127.0.0.1" "https://$domain/api/health" 2>&1); then
    ok api "https://$domain/api/health answers again"
  else
    alert api critical "https://$domain/api/health does not answer on this server: $out"
  fi
}

check_disk() {
  local paths=(/ "$root") out pct mount seen=' ' key n docker_root
  # Docker's data (images, volumes: the database and uploads) may be on a disk
  # of its own; a Docker that does not answer within 10 s leaves it out.
  docker_root=$(timeout "$(limit 10)" docker info --format '{{.DockerRootDir}}' 2>/dev/null)
  [[ $docker_root == /* && -d $docker_root ]] && paths+=("$docker_root")
  if ! out=$(df -P "${paths[@]}" 2>&1); then
    alert disk-read warning "The disk usage could not be read: $out"
    return
  fi
  ok disk-read "The disk usage can be read again"
  while read -r pct mount; do
    [[ $seen == *" $mount "* ]] && continue
    seen="$seen$mount "
    n=${pct%\%}
    [[ $n =~ ^[0-9]+$ ]] || continue
    key=disk-root
    [[ $mount == / ]] || key=disk-$(printf '%s' "${mount#/}" | tr -c 'A-Za-z0-9' '_')
    if ((n >= 90)); then
      alert "$key" critical "The disk $mount is $n% full: the database and uploads stop at 100%"
    elif ((n >= 80)); then
      alert "$key" warning "The disk $mount is $n% full"
    elif active "$key" && ((n >= disk_clear)); then
      log "PROBLEM $key: the disk $mount is $n% full, under 80% but the alert clears under $disk_clear%"
    else
      ok "$key" "The disk $mount is $n% full, under $disk_clear% again"
    fi
  done < <(printf '%s\n' "$out" | awk 'NR > 1 { print $5, $6 }')
}

check_backup() {
  local dir name newest='' created epoch
  if stack_backups_off "$env_file"; then
    ok backup "Backups are switched off on this staging server (LOOKLY_BACKUPS=off)"
    return
  fi
  for dir in "$backup_dir"/*/; do
    name=$(basename "$dir")
    [[ $name =~ $backup_id_re && -f $dir/manifest.txt ]] || continue
    [[ $name > $newest ]] && newest=$name
  done
  if [[ -z $newest ]]; then
    alert backup critical "No complete backup is on this server (deploy/backups keeps the last 2 days): the daily backup does not work" none
    return
  fi
  created=$(awk -F '\t' '$1 == "created" { print $2; exit }' "$backup_dir/$newest/manifest.txt")
  if ! epoch=$(date -u -d "$created" +%s 2>/dev/null) || [[ -z $created ]]; then
    alert backup critical "The newest backup's manifest ($newest) has no readable creation time" manifest
    return
  fi
  if ((now - epoch > backup_max_age)); then
    alert backup critical "The last good backup ($newest) is $(((now - epoch) / 3600)) hours old (the limit is 26)" old
  else
    ok backup "Backups are current again (the last: $newest)"
  fi
}

check_tls() {
  local end epoch days
  end=$(timeout 20 openssl s_client -connect 127.0.0.1:443 -servername "$domain" </dev/null 2>/dev/null |
    openssl x509 -noout -enddate 2>/dev/null)
  end=${end#notAfter=}
  if [[ -z $end ]] || ! epoch=$(date -u -d "$end" +%s 2>/dev/null); then
    alert tls warning "The HTTPS certificate of $domain cannot be read on this server" unreadable
    return
  fi
  days=$(((epoch - now) / 86400))
  if ((epoch - now < tls_min_days * 86400)); then
    alert tls warning "The HTTPS certificate of $domain expires in $days days ($(tashkent "$epoch") Tashkent); Caddy renews it 30 days ahead, so the renewal fails" expiring
  else
    ok tls "The HTTPS certificate of $domain is valid for $days more days"
  fi
}

# ── Docker's checks ─────────────────────────────────────────────────────────
check_containers() {
  local ids out rc svc id st health restarts
  # Lookly's own containers, not a leftover `compose run` (one-off) one.
  ids=$(timeout "$(limit 30)" docker ps -aq --filter "label=com.docker.compose.project=$project" \
    --filter label=com.docker.compose.oneoff=False 2>&1)
  rc=$?
  if ((rc != 0)); then
    ((rc == 124)) && ids="no answer within $(limit 30) s"
    alert docker critical "Docker does not answer: $ids"
    return
  fi
  ok docker "Docker answers again"
  if [[ -n $ids ]]; then
    # shellcheck disable=SC2086 # one container id per word
    out=$(timeout "$(limit 30)" docker inspect --format '{{index .Config.Labels "com.docker.compose.service"}}|{{.Id}}|{{.State.Status}}|{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}|{{.RestartCount}}' $ids 2>&1)
    rc=$?
    if ((rc == 124)); then
      skipped+=("containers")
      return
    elif ((rc != 0)); then
      alert docker critical "Docker cannot describe Lookly's containers: $out" describe
      return
    fi
    while IFS='|' read -r svc id st health restarts; do
      [[ -n $svc ]] || continue
      cid[$svc]=$id cstate[$svc]=$st chealth[$svc]=$health crestarts[$svc]=$restarts
    done <<<"$out"
  fi
  docker_ok=1
  for svc in "${services[@]}"; do
    st=${cstate[$svc]:-}
    if [[ -z $st ]]; then
      alert "container-$svc" critical "The $svc container does not exist: Lookly is not running (sudo deploy/compose.sh up -d)" missing
    elif [[ $st == restarting ]]; then
      alert "container-$svc" critical "The $svc container keeps crashing and restarting" restarting
    elif [[ $st != running ]]; then
      alert "container-$svc" critical "The $svc container is not running (state: $st)" stopped
    elif [[ $svc != worker && ${chealth[$svc]} == unhealthy ]]; then
      alert "container-$svc" critical "The $svc container runs but fails its health check" unhealthy
    else
      ok "container-$svc" "The $svc container runs normally again"
    fi
    # Docker's own restarts of a crashed container (its restart policy),
    # counted per container: a new container (a deployment) starts afresh.
    if [[ -n $st ]]; then
      local file=$state/restarts.$svc before_id='' before=0
      [[ -f $file ]] && read -r before_id before <"$file"
      restarts=${crestarts[$svc]}
      [[ $restarts =~ ^[0-9]+$ ]] || restarts=0
      if [[ $before_id == "${cid[$svc]}" && $before =~ ^[0-9]+$ ]] && ((restarts > before)); then
        alert "restarts-$svc" warning "The $svc container crashed and Docker restarted it ($((restarts - before)) time(s) in the last 5 minutes)"
      else
        ok "restarts-$svc" "No new crash of the $svc container"
      fi
      printf '%s %s\n' "${cid[$svc]}" "$restarts" >"$file"
    fi
  done
}

check_worker() {
  [[ ${cstate[worker]:-} == running ]] || return 0 # reported by its container check
  have_time "worker heartbeat" || return 0
  local out rc reason marker=$state/worker-restarted last=0
  out=$(timeout "$(limit 60)" docker exec "${cid[worker]}" /lookly health --worker 2>&1)
  rc=$?
  if ((rc == 124)); then
    skipped+=("worker heartbeat")
    return
  fi
  if ((rc == 0)) && [[ ${chealth[worker]} != unhealthy ]]; then
    ok worker "The worker's heartbeat is fresh again"
    return
  fi
  if ((rc == 0)); then
    reason="Docker reports its health check as failing"
  else
    reason=$(oneline "$out")
    [[ -n $reason ]] || reason="its heartbeat check failed"
  fi
  [[ -f $marker ]] && read -r last <"$marker"
  [[ $last =~ ^[0-9]+$ ]] || last=0
  if ((now - last >= worker_restart_gap)); then
    have_time "worker restart" || return 0
    if out=$(timeout "$(limit 120)" docker restart "${cid[worker]}" 2>&1); then
      printf '%s\n' "$now" >"$marker"
      log "The worker is unhealthy ($reason): restarted once; an alert follows if it is still unhealthy at the next run"
    else
      alert worker critical "The worker (background jobs) is unhealthy ($reason) and could not be restarted: $out" restart-failed
    fi
    return
  fi
  alert worker critical "The worker (background jobs) is still unhealthy after an automatic restart at $(tashkent "$last") Tashkent: $reason" unhealthy
}

# deploy/monitor/jobs.sql: the database's size, River's live leaders and the
# jobs waiting too long (tested against the real schema by
# apps/api/migrations/monitor_sql_integration_test.go).
check_database() {
  [[ ${cstate[postgres]:-} == running ]] || return 0 # reported by its container check
  have_time "database and job queue" || return 0
  local sql out rc size leaders waiting
  sql=$(cat "$here/jobs.sql")
  # The user and database come from the container's own environment.
  # shellcheck disable=SC2016
  out=$(timeout "$(limit 30)" docker exec "${cid[postgres]}" sh -c 'psql -X -q -A -t -F "|" -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "$1"' sh "$sql" 2>&1)
  rc=$?
  if ((rc == 124)); then
    skipped+=("database and job queue")
    return
  fi
  IFS='|' read -r size leaders waiting <<<"$out"
  if ! [[ $size =~ ^[0-9]+$ && $leaders =~ ^[0-9]+$ && $waiting =~ ^[0-9]+$ ]]; then
    alert db-read warning "The database's size and job queue could not be read: $out"
    return
  fi
  ok db-read "The database can be read again"

  if ((leaders == 0)); then
    alert jobs critical "The job queue has no leader: scheduled jobs (cleanups, purges of deleted accounts) do not run" no-leader
  elif ((waiting > 0)); then
    alert jobs critical "$waiting job(s) have waited more than $job_wait_minutes minutes to start: the worker is not taking jobs (photo analysis, stylist answers, reset mails)" waiting
  else
    ok jobs "The job queue runs again"
  fi

  # Samples of the last 48 h; the reference is the newest one at least 24 h old.
  local samples=$state/db-sizes base
  base=$(awk -v t=$((now - 86400)) '$1 <= t { b = $2 } END { print b }' "$samples" 2>/dev/null)
  {
    awk -v t=$((now - 2 * 86400)) '$1 > t' "$samples" 2>/dev/null
    printf '%s %s\n' "$now" "$size"
  } >"$samples.new"
  mv "$samples.new" "$samples"
  local mb=$((size / 1048576))
  if [[ ! $base =~ ^[0-9]+$ ]]; then
    log "ok db-growth (now $mb MB; no size from 24 h ago yet)"
    return
  fi
  local grown=$(((size - base) / 1048576))
  if ((grown > limit_growth_mb)); then
    alert db-growth warning "The database grew by $grown MB in 24 hours (now $mb MB; the limit is $limit_growth_mb MB a day)"
  else
    ok db-growth "The database's growth is normal again (now $mb MB)"
  fi
}

# The API logs every request as one JSON line ("msg":"request", "status":N;
# internal/httpapi). Docker keeps that log (10 MB x 5 files per container).
check_5xx() {
  [[ -n ${cid[api]:-} ]] || return 0
  have_time "server errors (HTTP 5xx)" || return 0
  local count rc calm
  # The last line is docker's exit status (a JSON log line never starts so).
  read -r count rc < <({
    timeout "$(limit 60)" docker logs --since 5m "${cid[api]}" 2>&1
    echo "exit=$?"
  } | awk '/"msg":"request"/ && /"status":5[0-9][0-9][,}]/ { n++ } /^exit=/ { e = substr($0, 6) } END { print n + 0, e }')
  if [[ $rc == 124 ]]; then
    skipped+=("server errors (HTTP 5xx)")
    return
  elif [[ $rc != 0 ]]; then
    alert http-5xx warning "The API's log could not be read" unreadable
    return
  fi
  if ((count > limit_5xx)); then
    alert http-5xx warning "$count server errors (HTTP 5xx) in the last 5 minutes (the limit is $limit_5xx)"
  elif active http-5xx && [[ $(head -n 1 "$state/alert.http-5xx") == "warning warning" ]]; then
    # Cleared after two runs under the limit, so a level near it does not flap.
    calm=$(cat "$state/calm.http-5xx" 2>/dev/null)
    calm=$((${calm:-0} + 1))
    if ((calm >= 2)); then
      ok http-5xx "Server errors are back under $limit_5xx in 5 minutes ($count now)"
    else
      printf '%s\n' "$calm" >"$state/calm.http-5xx"
      log "PROBLEM http-5xx: $count server errors, under the limit for the first run; the alert clears after a second one"
    fi
  else
    ok http-5xx "Server errors are back under $limit_5xx in 5 minutes ($count now)"
  fi
}

log "Lookly monitor: $env_name, $host, $domain"
check_api
check_disk
check_backup
check_tls
if have_time "containers"; then
  check_containers
  if ((docker_ok)); then
    check_worker
    check_database
    check_5xx
  fi
fi

if ((${#skipped[@]})); then
  joined=$(printf '%s, ' "${skipped[@]}")
  alert monitor-time warning "The monitor ran out of time ($budget s): Docker answers too slowly. Not checked: ${joined%, }"
  problems=$((problems + 1))
else
  ok monitor-time "The monitor finishes its checks in time again"
fi

if ((problems > 0)); then
  log "Run finished: the monitor itself has $problems problem(s) (above)"
  ping_status=/fail
else
  ping_status=''
  log "Run finished"
fi

# ping <suffix>: '' for a good run, /fail otherwise.
if [[ -n $ping_url ]]; then
  if ! err=$(printf 'url = "%s%s"\n' "$ping_url" "$ping_status" | curl -fsS --proto =https --max-time 15 --retry 2 -o /dev/null -K - 2>&1); then
    log "WARNING: the ping to healthchecks.io failed: $(oneline "$err")"
  fi
fi
[[ -z $ping_status ]]
