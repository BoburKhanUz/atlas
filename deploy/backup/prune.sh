#!/usr/bin/env bash
# Deletes old backups from LOOKLY_BACKUP_REMOTE (owner decision D2). Runs in the
# backup image; backup.sh calls it after each good backup.
#
#   prune.sh [--dry-run] [--now 'YYYY-MM-DD HH:MM:SS']
#
# Kept (each folder is kept when any rule keeps it):
#  - the newest complete backup, whatever its age or reason (never deleted);
#  - daily backups: the newest of each of the last LOOKLY_BACKUP_KEEP_DAILY (7)
#    days, of each of the last LOOKLY_BACKUP_KEEP_WEEKLY (4) ISO weeks and of each
#    of the last LOOKLY_BACKUP_KEEP_MONTHLY (6) months that have a backup (UTC);
#  - pre-deploy and pre-restore backups for LOOKLY_BACKUP_KEEP_PRE_DEPLOY_DAYS (30) days;
#  - every folder, an unfinished one (no complete.txt: an upload that failed or
#    still runs) included, while the bucket's lock rule covers it: for
#    LOOKLY_BACKUP_LOCK_DAYS (7, never fewer) days and one more. The bucket
#    refuses to delete a file younger than its rule says, counted from the
#    file's upload; the folder's name holds the backup's start, and the extra
#    day covers the time between the two.
# LOOKLY_BACKUP_LOCK_DAYS must be the number of days of the bucket's rule. When
# the bucket refuses a deletion all the same (its rule is longer), that backup
# is left whole, the other expired ones are deleted, and prune.sh fails.
# Folders whose names are not backup ids are never touched, nor are folders
# dated in the future (a wrong clock, or a folder planted to look newest): they
# are listed as "ignore" and count for nothing. LOOKLY_BACKUP_REMOTE must end in
# /$LOOKLY_ENV. Prints one line per backup ("keep <id> <rules>", "delete <id>"
# or "ignore <id> dated-in-the-future"). --dry-run deletes nothing;
# --now prunes as at that UTC time (to preview, and for the tests).
# docs/deploy/backups.md; ADR 0021.
set -euo pipefail
umask 077

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source-path=SCRIPTDIR source=lib.sh
. "$here/lib.sh"

usage() { echo "usage: prune.sh [--dry-run] [--now 'YYYY-MM-DD HH:MM:SS']" >&2; }
dry_run=''
now=$(date -u +%s)
while (($#)); do
  case $1 in
    --dry-run) dry_run=1; shift ;;
    --now)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      now=$(parse_now "$2")
      shift 2
      ;;
    -h | --help) usage; exit 0 ;;
    *) usage; exit 2 ;;
  esac
done

count_setting() { # count_setting <name> <default>: a whole number of at least 1
  local value=${!1:-$2}
  [[ $value =~ ^[1-9][0-9]{0,3}$ ]] || die "$1 must be a whole number from 1 to 9999, not '$value'"
  printf '%s\n' "$value"
}
keep_daily=$(count_setting LOOKLY_BACKUP_KEEP_DAILY 7)
keep_weekly=$(count_setting LOOKLY_BACKUP_KEEP_WEEKLY 4)
keep_monthly=$(count_setting LOOKLY_BACKUP_KEEP_MONTHLY 6)
keep_pre_days=$(count_setting LOOKLY_BACKUP_KEEP_PRE_DEPLOY_DAYS 30)
lock_days=${LOOKLY_BACKUP_LOCK_DAYS:-7}
[[ $lock_days =~ ^([7-9]|[1-9][0-9]{1,2})$ ]] ||
  die "LOOKLY_BACKUP_LOCK_DAYS must be a whole number of days from 7 to 999, the bucket's lock rule, not '$lock_days' (docs/deploy/backups.md)"
require_remote

listing=$(rcl lsf -R --files-only "$REMOTE") || die "cannot list $REMOTE"
declare -A complete=() seen=()
while IFS= read -r path; do
  [[ $path == */* ]] || continue
  name=${path%%/*}
  [[ $name =~ $BACKUP_ID_RE ]] || continue
  seen[$name]=1
  [[ $path != "$name/$COMPLETE" ]] || complete[$name]=1
done <<<"$listing"

# Newest first (an id starts with its UTC time).
mapfile -t all < <(printf '%s\n' "${!seen[@]}" | sed '/^$/d' | sort -r)
ids=()
for id in "${all[@]}"; do
  if (($(id_epoch "$id") > now)); then
    printf 'ignore %s dated-in-the-future\n' "$id"
  else
    ids+=("$id")
  fi
done
declare -A why=()
keep() { why[$1]="${why[$1]:+${why[$1]},}$2"; }

newest=''
last_day='' last_week='' last_month=''
days=0 weeks=0 months=0
for id in "${ids[@]}"; do
  epoch=$(id_epoch "$id")
  age=$((now - epoch))
  locked=''
  ((age >= (lock_days + 1) * 86400)) || locked=1
  if [[ -z ${complete[$id]:-} ]]; then
    [[ -z $locked ]] || keep "$id" unfinished
    continue
  fi
  if [[ -z $newest ]]; then
    newest=$id
    keep "$id" newest
  fi
  case $id in
    *-daily)
      day=$(date -u -d "@$epoch" +%Y-%m-%d)
      week=$(date -u -d "@$epoch" +%G-W%V)
      month=$(date -u -d "@$epoch" +%Y-%m)
      if ((days < keep_daily)) && [[ $day != "$last_day" ]]; then
        keep "$id" "daily"
        days=$((days + 1))
        last_day=$day
      fi
      if ((weeks < keep_weekly)) && [[ $week != "$last_week" ]]; then
        keep "$id" "weekly"
        weeks=$((weeks + 1))
        last_week=$week
      fi
      if ((months < keep_monthly)) && [[ $month != "$last_month" ]]; then
        keep "$id" "monthly"
        months=$((months + 1))
        last_month=$month
      fi
      ;;
    *)
      ((age > keep_pre_days * 86400)) || keep "$id" "${id##*Z-}-${keep_pre_days}d"
      ;;
  esac
  [[ -z $locked || -n ${why[$id]:-} ]] || keep "$id" locked
done

# delete_backup <id>: the end marker first. It was stored last, so it is the
# last file the bucket's lock lets go: once it is deleted the others can be too,
# and if anything stops the deletion half-way, what is left counts as
# unfinished, never as a backup.
delete_backup() {
  [[ -z ${complete[$1]:-} ]] || rcl deletefile "$REMOTE/$1/$COMPLETE" || return 1
  rcl purge "$REMOTE/$1"
}
deleted=0 refused=0
for id in "${ids[@]}"; do
  if [[ -n ${why[$id]:-} ]]; then
    printf 'keep %s %s\n' "$id" "${why[$id]}"
    continue
  fi
  printf 'delete %s\n' "$id"
  [[ -n $dry_run ]] && continue
  # The newest complete backup is kept above; this guards it once more.
  [[ $id != "$newest" ]] || die "refusing to delete the newest complete backup $id"
  if delete_backup "$id"; then
    deleted=$((deleted + 1))
  else
    log "could not delete $REMOTE/$id (rclone's error is above)"
    refused=$((refused + 1))
  fi
done
log "prune: ${#ids[@]} backups on $REMOTE, $deleted deleted${dry_run:+ (dry run: none deleted)}"
((refused == 0)) || die "$refused expired backups could not be deleted; if the bucket answered ObjectLockedByBucketPolicy, its lock rule is longer than LOOKLY_BACKUP_LOCK_DAYS ($lock_days): make the two the same (docs/deploy/backups.md)"
