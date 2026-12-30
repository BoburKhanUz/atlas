#!/bin/sh
# Checks a server's settings file before deploy/setup-server.sh starts the stack
# (P0-E, docs/deploy/production.md). It reads the file, never sources it, and
# prints the names of what is missing or malformed, never a value.
#   Every server: every setting is a plain NAME=value line, with one LOOKLY_ENV
#   line and no COMPOSE_* setting (deploy/stack.sh); LOOKLY_ENV is staging or
#   production; a backup destination that is set ends in /<LOOKLY_ENV> (each
#   environment its own bucket and path); a backup lock period that is set is
#   at least 7 days (owner decision, 2026-12-25); a daily SMS ceiling
#   that is set is 1 to 1000000; a memory limit that is set (LOOKLY_MEM_*) is
#   a size.
#   Production also needs its backups and alerts: the two age public keys, the
#   backup bucket's address and token, the backup's ping address, the Telegram
#   bot and chat (owner decision D4) and the monitor's ping address.
# Usage: deploy/server-env-check.sh <settings file>    (exit 0: accepted)
set -eu

file=${1:-}
if [ "$#" -ne 1 ] || [ ! -r "$file" ]; then
  echo "usage: deploy/server-env-check.sh <settings file>   (a readable file, such as deploy/server.env)" >&2
  exit 2
fi
# setting NAME: its last value, without one pair of surrounding quotes (as
# Compose and deploy/monitor/monitor.sh read it).
setting() {
  awk -v n="$1" 'index($0, n "=") == 1 { v = substr($0, length(n) + 2) }
    END {
      sub(/\r$/, "", v)
      if (length(v) >= 2 && (v ~ /^".*"$/ || v ~ /^\047.*\047$/)) v = substr(v, 2, length(v) - 2)
      print v
    }' "$file"
}
matches() { printf '%s\n' "$1" | grep -Eqx -e "$2"; }

problems=''
problem() { problems="$problems
  $1"; }

# Every line as Compose reads it: plain NAME=value lines, one LOOKLY_ENV line,
# no COMPOSE_* setting (deploy/stack.sh).
# shellcheck source=deploy/stack.sh
. "$(dirname "$0")/stack.sh"
env=$(stack_env "$file") || exit 1
case "$env" in
  staging | production) ;;
  *)
    echo "$file: LOOKLY_ENV must be staging or production" >&2
    exit 1
    ;;
esac
# The containers' memory limits (deploy/stack.sh), each named when malformed.
stack_memory "$file" >/dev/null || exit 1
case "$env:$(sed -n 's/^LOOKLY_BACKUPS=//p' "$file" | tail -n 1)" in
  staging: | production: | staging:off) ;;
  production:off) problem "LOOKLY_BACKUPS=off is for staging only: production is never deployed without a backup (docs/deploy/backups.md)" ;;
  *) problem "LOOKLY_BACKUPS must be empty, or off on staging (docs/deploy/backups.md)" ;;
esac
remote=$(setting LOOKLY_BACKUP_REMOTE)
if [ -n "$remote" ]; then
  case "${remote%/}" in
    */"$env") ;;
    *) problem "LOOKLY_BACKUP_REMOTE must end in /$env: each environment keeps its backups in its own bucket and path (docs/deploy/backups.md)" ;;
  esac
fi
lock_days=$(setting LOOKLY_BACKUP_LOCK_DAYS)
if [ -n "$lock_days" ]; then
  matches "$lock_days" '[7-9]|[1-9][0-9]{1,2}' ||
    problem "LOOKLY_BACKUP_LOCK_DAYS must be the days of the backup bucket's lock rule, from 7 to 999 (docs/deploy/backups.md)"
fi
sms_per_day=$(setting LOOKLY_SMS_PER_DAY)
if [ -n "$sms_per_day" ]; then
  matches "$sms_per_day" '[1-9][0-9]{0,5}|1000000' ||
    problem "LOOKLY_SMS_PER_DAY must be a whole number from 1 to 1000000 (docs/deploy/staging.md)"
fi

if [ "$env" = production ]; then
  https='https://[A-Za-z0-9._~:/?=&%-]+'
  age='age1pq1[02-9ac-hj-np-z]{1952}|age1[02-9ac-hj-np-z]{58}'
  recipients=$(setting LOOKLY_BACKUP_AGE_RECIPIENTS)
  owner_key=${recipients%%,*}
  escrow_key=${recipients#*,}
  if ! matches "$owner_key" "$age" || ! matches "$escrow_key" "$age" || [ "$owner_key" = "$escrow_key" ]; then
    problem "LOOKLY_BACKUP_AGE_RECIPIENTS must be the owner's and the escrow age public keys, two different ones, separated by a comma (docs/deploy/backup-keys.md)"
  fi
  matches "$remote" 'offsite:[a-z0-9][a-z0-9.-]{1,62}/production/?' ||
    problem "LOOKLY_BACKUP_REMOTE must be production's own bucket, offsite:<bucket>/production"
  matches "$(setting LOOKLY_BACKUP_S3_ENDPOINT)" 'https://[A-Za-z0-9.-]+(:[0-9]+)?/?' ||
    problem "LOOKLY_BACKUP_S3_ENDPOINT must be the bucket's https:// address"
  [ -n "$(setting LOOKLY_BACKUP_S3_ACCESS_KEY_ID)" ] || problem "LOOKLY_BACKUP_S3_ACCESS_KEY_ID is empty"
  [ -n "$(setting LOOKLY_BACKUP_S3_SECRET_ACCESS_KEY)" ] || problem "LOOKLY_BACKUP_S3_SECRET_ACCESS_KEY is empty"
  matches "$(setting LOOKLY_BACKUP_PING_URL)" "$https" ||
    problem "LOOKLY_BACKUP_PING_URL must be the backup check's https:// ping address (a missing backup is noticed off the server)"
  matches "$(setting LOOKLY_ALERT_TELEGRAM_TOKEN)" '[0-9]+:[A-Za-z0-9_-]+' ||
    problem "LOOKLY_ALERT_TELEGRAM_TOKEN must be the alert bot's token (docs/deploy/monitoring.md)"
  matches "$(setting LOOKLY_ALERT_TELEGRAM_CHAT)" '-?[0-9]+|@[A-Za-z0-9_]{5,}' ||
    problem "LOOKLY_ALERT_TELEGRAM_CHAT must be the alert chat's id"
  matches "$(setting LOOKLY_MONITOR_PING_URL)" "$https" ||
    problem "LOOKLY_MONITOR_PING_URL must be the monitor's https:// ping address (a dead server is noticed from outside)"
fi

if [ -n "$problems" ]; then
  printf '%s: %s settings refused (docs/deploy/production.md):%s\n' "$file" "$env" "$problems" >&2
  exit 1
fi
echo "$file: the $env settings are complete"
