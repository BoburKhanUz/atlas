#!/usr/bin/env bash
# One backup of Lookly: the database and the uploaded images, checked, encrypted
# and copied off the server. Runs in the backup image (deploy/backup/Dockerfile,
# Compose service "backup", profile ops); on a server through deploy/backup.sh.
#
#   backup.sh [--reason daily|pre-deploy|pre-restore]
#
# Steps, each of which stops the run with a non-zero exit when it fails:
#  1. pg_dump (custom format) in one snapshot, with the exact row count of every
#     table taken in the same snapshot;
#  2. pg_restore --list, then a full restore into a throwaway PostgreSQL server
#     started here, and its row counts compared with the source's;
#  3. a tar of the uploads directory, read back;
#  4. both files encrypted with age to every key in LOOKLY_BACKUP_AGE_RECIPIENTS
#     (public keys; at least two, owner decision D3); the plain copies deleted;
#  5. a manifest (sha256 and size of each file, the row counts);
#  6. rclone copy to LOOKLY_BACKUP_REMOTE (which must end in /$LOOKLY_ENV), and
#     each stored copy downloaded and its sha256 compared; complete.txt goes
#     last, once the others are checked, so a folder without it is an
#     unfinished backup. Nothing stored is renamed, overwritten or deleted
#     here: the bucket's lock rule refuses it (docs/deploy/backups.md);
#  7. the local copy kept in LOOKLY_BACKUP_DIR for 2 days; prune.sh on the remote
#     after a daily backup only;
#  8. a ping to LOOKLY_BACKUP_PING_URL, or to LOOKLY_BACKUP_PING_URL/fail when
#     anything failed. The ping carries this script's own log lines (the steps,
#     the manifest's sha256, the error), never a tool's output, which can
#     quote personal data and stays in the journal.
# Prints the backup's id (its folder name) on standard output; the log goes to
# standard error. No secret is ever printed or passed on a command line, and
# the database password reaches the PostgreSQL programs only.
# docs/deploy/backups.md; ADR 0021.
set -euo pipefail
umask 077
trap '' PIPE # a dead reader gives an error (and the failure ping), not a silent kill

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source-path=SCRIPTDIR source=lib.sh
. "$here/lib.sh"

usage() { echo "usage: backup.sh [--reason daily|pre-deploy|pre-restore]" >&2; }
reason=daily
while (($#)); do
  case $1 in
    --reason)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      reason=$2
      shift 2
      ;;
    -h | --help) usage; exit 0 ;;
    *) usage; exit 2 ;;
  esac
done
case $reason in
  daily | pre-deploy | pre-restore) ;;
  *) usage; exit 2 ;;
esac

out_dir=${LOOKLY_BACKUP_DIR:-/backups}
uploads_dir=${LOOKLY_BACKUP_UPLOADS_DIR:-/uploads}
ping_url=${LOOKLY_BACKUP_PING_URL:-}
export -n LOOKLY_BACKUP_PING_URL 2>/dev/null || true
hide_db_password
if [[ -n $ping_url && ! $ping_url =~ ^https://[A-Za-z0-9._~:/?=\&%-]+$ ]]; then
  # The value is not shown: a ping address is a secret of sorts.
  log "ERROR: LOOKLY_BACKUP_PING_URL is not an https:// address of letters, digits and . _ ~ : / ? = & % -; no ping is sent"
  ping_url=''
  bad_ping=1
fi

work=$(mktemp -d /tmp/lookly-backup.XXXXXX)
SCRIPT_LOG=$work/log
: >"$SCRIPT_LOG"
partial=''

# send_ping <suffix> <body file>: the address goes to curl in its standard
# input (-K -), so it never shows in the process list.
send_ping() {
  [[ -n $ping_url ]] || return 0
  curl -fsS -m 15 --retry 3 -o /dev/null --data-binary "@$2" -K - <<<"url = \"$ping_url$1\""
}

finish() {
  local rc=$?
  trap - EXIT
  scratch_stop
  if [[ -n $partial ]]; then rm -rf "$partial"; fi
  if ((rc != 0)); then
    log "Backup FAILED (exit $rc); the tools' output is in this run's own log (for the timer: journalctl -u lookly-backup)"
    tail -c 10000 "$SCRIPT_LOG" >"$work/ping-body" 2>/dev/null || : >"$work/ping-body"
    send_ping /fail "$work/ping-body" || log "the failure ping could not be sent"
  fi
  rm -rf "$work"
  exit "$rc"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

[[ -z ${bad_ping:-} ]] || die "LOOKLY_BACKUP_PING_URL is malformed (see above)"

# ── Settings ────────────────────────────────────────────────────────────────
# Values are never shown in messages: a private key pasted here by mistake
# must not reach the log or the failure ping.
recipients=()
kinds=''
list=${LOOKLY_BACKUP_AGE_RECIPIENTS:-}
read -r -a words <<<"${list//,/ }"
n=0
for r in "${words[@]}"; do
  n=$((n + 1))
  [[ ${r^^} != AGE-SECRET-KEY-* ]] ||
    die "LOOKLY_BACKUP_AGE_RECIPIENTS holds a PRIVATE key (entry $n): remove it from deploy/server.env now; the server keeps public keys (age1...) only (docs/deploy/backup-keys.md)"
  if is_pq_recipient "$r"; then
    kinds+=' post-quantum'
  elif [[ $r =~ $AGE_X25519_RECIPIENT_RE ]]; then
    kinds+=' classic'
  else
    die "LOOKLY_BACKUP_AGE_RECIPIENTS entry $n is not an age public key (age1pq1... or age1...)"
  fi
  recipients+=("$r")
done
mapfile -t unique < <(printf '%s\n' "${recipients[@]}" | sort -u | sed '/^$/d')
((${#unique[@]} >= 2)) ||
  die "LOOKLY_BACKUP_AGE_RECIPIENTS needs two different age public keys (the owner's and the escrow key, docs/deploy/backup-keys.md); found ${#unique[@]}; nothing was backed up"
[[ $kinds != *post-quantum* || $kinds != *classic* ]] ||
  die "LOOKLY_BACKUP_AGE_RECIPIENTS mixes post-quantum (age1pq1...) and classic (age1...) keys, which age refuses: make both keys of one kind (docs/deploy/backup-keys.md)"
require_remote
[[ -d $uploads_dir && -r $uploads_dir ]] || die "the uploads directory $uploads_dir is missing or unreadable"
mkdir -p "$out_dir"
[[ -w $out_dir ]] || die "cannot write to $out_dir"
for tool in pg_dump pg_restore psql age rclone sha256sum tar; do
  command -v "$tool" >/dev/null 2>&1 || die "$tool is missing: run this in the backup image"
done
[[ -z $ping_url ]] || command -v curl >/dev/null 2>&1 || die "curl is missing: run this in the backup image"

id=$(date -u +%Y%m%dT%H%M%SZ)-$reason
created=$(date -u +%Y-%m-%dT%H:%M:%SZ)
log "Backup $id starts (database ${PGDATABASE:-?} on ${PGHOST:-local socket}, uploads $uploads_dir, to $REMOTE)"

# ── 1. Dump and row counts in one snapshot ──────────────────────────────────
# A read-only repeatable-read transaction exports its snapshot; pg_dump uses
# it, and the row counts are taken in the same transaction afterwards, so a
# busy database gives the same numbers in both.
mkfifo "$work/sql"
with_db psql -X -q -A -t -F $'\t' -v ON_ERROR_STOP=1 -f "$work/sql" >"$work/psql.out" 2>&1 &
psql_pid=$!
# Read-write, so opening never blocks when psql has died before reading.
exec 3<>"$work/sql"
printf '%s\n' 'BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;' \
  "SELECT pg_export_snapshot() \\g $work/snapshot" >&3
snapshot=''
for _ in $(seq 1 60); do
  if [[ -s $work/snapshot ]]; then
    snapshot=$(head -n 1 "$work/snapshot")
    break
  fi
  kill -0 "$psql_pid" 2>/dev/null || break
  sleep 1
done
[[ $snapshot =~ ^[0-9A-F]+-[0-9A-F]+(-[0-9]+)?$ ]] ||
  { show_tail "$work/psql.out"; die "could not open a snapshot of the database (psql's output is above)"; }
with_db pg_dump --format=custom --snapshot="$snapshot" --file="$work/db.dump"
printf '%s\n' "$ROW_COUNT_SQL \\g $work/rows.source" 'COMMIT;' '\q' >&3
exec 3>&-
wait "$psql_pid" || { show_tail "$work/psql.out"; die "the row count of the source failed (psql's output is above)"; }
tables=$(wc -l <"$work/rows.source")
((tables > 0)) || die "the database ${PGDATABASE:-?} has no tables: is it the right database?"
server_version=$(with_db psql -X -A -t -c 'SHOW server_version')
log "1/8 dump: $(stat -c %s "$work/db.dump") bytes, $tables tables (PostgreSQL $server_version)"

# ── 2. Restore before encrypting ────────────────────────────────────────────
entries=$(pg_restore --list "$work/db.dump" | grep -c -v '^;') ||
  die "pg_restore --list cannot read the dump"
((entries > 0)) || die "the dump's table of contents is empty"
scratch_start
scratch_restore "$work/db.dump" verify >"$work/rows.restored" ||
  die "the restore into the throwaway server failed (pg_restore's error is in the journal)"
scratch_stop
if ! cmp -s "$work/rows.source" "$work/rows.restored"; then
  diff "$work/rows.source" "$work/rows.restored" | head -n 20 >&2 || true
  die "the restored copy's row counts differ from the source's (the tables are listed in the journal)"
fi
log "2/8 restore check: $entries dump entries, a full restore into a throwaway server, row counts of all $tables tables match"

# ── 3. Uploaded images ──────────────────────────────────────────────────────
tar -C "$uploads_dir" -czf "$work/uploads.tar.gz" .
tar -tvzf "$work/uploads.tar.gz" >"$work/uploads.list" || die "the uploads archive cannot be read back"
uploads_files=$(grep -c '^-' "$work/uploads.list") || uploads_files=0
log "3/8 uploads: $uploads_files files, $(stat -c %s "$work/uploads.tar.gz") bytes, archive read back"

# ── 4. Encryption ───────────────────────────────────────────────────────────
printf '%s\n' "${unique[@]}" >"$work/recipients"
partial=$out_dir/.partial-$id
mkdir "$partial"
age -R "$work/recipients" -o "$partial/$DB_FILE" "$work/db.dump"
age -R "$work/recipients" -o "$partial/$UPLOADS_FILE" "$work/uploads.tar.gz"
rm -f "$work/db.dump" "$work/uploads.tar.gz"
log "4/8 encrypted to ${#unique[@]} age keys; the plain copies are deleted"

# ── 5. Manifest ─────────────────────────────────────────────────────────────
{
  printf 'format\tlookly-backup-1\n'
  printf 'id\t%s\n' "$id"
  printf 'reason\t%s\n' "$reason"
  printf 'env\t%s\n' "$LOOKLY_ENV"
  printf 'created\t%s\n' "$created"
  printf 'postgres\t%s\n' "$server_version"
  printf 'recipients\t%s\n' "${#unique[@]}"
  printf 'uploads_files\t%s\n' "$uploads_files"
  for f in "$DB_FILE" "$UPLOADS_FILE"; do
    sum=$(sha256sum "$partial/$f")
    printf 'file\t%s\t%s\t%s\n' "${sum%% *}" "$(stat -c %s "$partial/$f")" "$f"
  done
  awk '{ print "rows\t" $0 }' "$work/rows.source"
} >"$partial/$MANIFEST"
manifest_sum=$(sha256sum "$partial/$MANIFEST")
manifest_sum=${manifest_sum%% *}
log "5/8 manifest written: manifest sha256 $manifest_sum (a restore shows it again, to compare)"

# ── 6. Off-site copy, checked ───────────────────────────────────────────────
# upload <file>: copied, then read back and compared.
upload() {
  local want got
  rcl copyto "$partial/$1" "$REMOTE/$id/$1" || die "the upload of $1 to $REMOTE failed"
  want=$(sha256sum "$partial/$1")
  got=$(remote_sha256 "$id/$1") || die "the uploaded $1 could not be read back from $REMOTE"
  [[ $got == "${want%% *}" ]] || die "the uploaded $1 differs from the local file (sha256 $got, expected ${want%% *})"
}
upload "$DB_FILE"
upload "$UPLOADS_FILE"
upload "$MANIFEST"
# Last, with the other three checked: from here the folder is a complete backup.
printf '%s\n' "$manifest_sum" >"$partial/$COMPLETE"
upload "$COMPLETE"
log "6/8 copied to $REMOTE/$id and each stored file's sha256 matches"

# ── 7. Local copy and retention ─────────────────────────────────────────────
mv "$partial" "$out_dir/$id"
partial=''
now=$(date -u +%s)
# Old local copies, and unfinished folders (.partial-<id>) that a killed run left.
for dir in "$out_dir"/*/ "$out_dir"/.partial-*/; do
  [[ -d $dir ]] || continue
  name=$(basename "$dir")
  [[ ${name#.partial-} =~ $BACKUP_ID_RE ]] || continue
  if (($(id_epoch "${name#.partial-}") < now - 2 * 86400)); then
    rm -rf "${out_dir:?}/$name"
    log "local copy $name removed (older than 2 days)"
  fi
done
if [[ $reason != daily ]]; then
  # A restore or a deployment waits for this backup: a deletion the bucket
  # refuses must not stop it, and no old backup is deleted now, not the one to
  # be restored either.
  log "7/8 local copy in $out_dir/$id (kept 2 days); old backups are left to the next daily one"
else
  # The bucket's secret is passed in the environment of prune.sh only.
  LOOKLY_BACKUP_S3_SECRET_ACCESS_KEY=${LOOKLY_BACKUP_S3_SECRET_ACCESS_KEY:-} "$here/prune.sh" >&2 || die "the backup is stored, but pruning old backups on $REMOTE failed: the reason is in the journal (journalctl -u lookly-backup.service), the cases in docs/deploy/backups.md"
  log "7/8 local copy in $out_dir/$id (kept 2 days); old backups pruned"
fi

# ── 8. Done ─────────────────────────────────────────────────────────────────
log "8/8 Backup $id done (manifest sha256 $manifest_sum)"
tail -c 10000 "$SCRIPT_LOG" >"$work/ping-body"
send_ping '' "$work/ping-body" || log "WARNING: the success ping could not be sent (the backup itself is fine)"
printf '%s\n' "$id"
