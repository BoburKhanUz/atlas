#!/usr/bin/env bash
# Restores a Lookly backup made by backup.sh. Two modes:
#
#   restore.sh --drill --identity <key file|-> [--id <backup id>]
#       The restore drill (MR1): fetches the backup (the newest complete one
#       unless --id), checks each file's sha256 against the manifest, decrypts
#       it with the private key, restores the database into a throwaway
#       PostgreSQL server and unpacks the images into a scratch directory, and
#       compares the row counts and the number of images with the manifest.
#       Nothing live is touched. The result is appended to drills.log in
#       LOOKLY_BACKUP_DIR (on a server: deploy/backups/drills.log).
#
#   restore.sh --live --i-have-owner-approval --identity <key file|-> --id <backup id>
#       Replaces the live database and images with the backup (CLAUDE.md rule
#       8: only with the owner's go-ahead). Refuses without the flag. Stops the
#       api and the worker, takes a fresh backup (reason pre-restore) and only
#       then restores; the database in one transaction (all or nothing).
#
# --identity - reads the key from the terminal without echo (or from standard
# input); a file is read and left alone. The key stays in memory: never on a
# command line, never written to disk.
#
# On the server (run from /opt/lookly with sudo) the script drives Docker
# Compose itself: the steps that need the tools run in the backup image. With
# --local it does those steps here, where age, rclone and the PostgreSQL 16
# programs are installed (inside the backup image, and in deploy/backup/test.sh);
# --source <folder> then reads the backup from a folder instead of the remote.
# docs/deploy/backups.md; ADR 0021.
set -euo pipefail
umask 077

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source-path=SCRIPTDIR source=lib.sh
. "$here/lib.sh"

usage() {
  cat >&2 <<'EOF'
usage: restore.sh --drill --identity <key file|-> [--id <backup id>]
       restore.sh --live --i-have-owner-approval --identity <key file|-> --id <backup id>
       (with --local: run the steps here; --source <folder> reads the backup from a folder)
EOF
}
mode='' approved='' identity='' id='' local_run='' source_dir='' uploads_target=''
while (($#)); do
  case $1 in
    --drill | --live)
      [[ -z $mode ]] || { usage; exit 2; }
      mode=${1#--}
      shift
      ;;
    --i-have-owner-approval) approved=1; shift ;;
    --identity | --id | --source | --uploads-dir)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      case $1 in
        --identity) identity=$2 ;;
        --id) id=$2 ;;
        --source) source_dir=$2 ;;
        --uploads-dir) uploads_target=$2 ;;
      esac
      shift 2
      ;;
    --local) local_run=1; shift ;;
    -h | --help) usage; exit 0 ;;
    *) usage; exit 2 ;;
  esac
done
[[ -n $mode ]] || { usage; exit 2; }
if [[ $mode == live && -z $approved ]]; then
  echo "REFUSED: a restore into the live database replaces every account's data. It runs only with the owner's go-ahead, given as --i-have-owner-approval (CLAUDE.md rule 8). Nothing was changed. To check a backup without touching anything, use --drill." >&2
  exit 2
fi
[[ -n $identity ]] || { echo "restore.sh: --identity <key file|-> is required (the private key, docs/deploy/backup-keys.md)" >&2; exit 2; }
[[ -z $id || $id =~ $BACKUP_ID_RE ]] || die "--id '$id' is not a backup id (such as 20261225T221500Z-daily)"
[[ $mode == drill || -n $id ]] || die "a live restore needs --id <backup id>: name the backup to go back to (deploy/backup/prune.sh --dry-run lists them)"

read_identity "$identity"

# ── On the server: Docker Compose around the steps in the backup image ──────
if [[ -z $local_run ]]; then
  [[ -z $source_dir && -z $uploads_target ]] || die "--source and --uploads-dir go with --local"
  repo=$(cd "$here/../.." && pwd)
  compose=${LOOKLY_COMPOSE:-$repo/deploy/compose.sh}
  pass=(--identity -)
  [[ -z $id ]] || pass+=(--id "$id")
  if [[ $mode == drill ]]; then
    printf '%s\n' "$IDENTITY" | "$compose" run --rm -T --build backup restore.sh --local --drill "${pass[@]}"
    exit
  fi
  log "Live restore of $id: stopping the api and the worker"
  "$compose" stop api worker
  log "A fresh backup of the current data first (reason pre-restore)"
  if ! "$compose" run --rm -T --build backup backup.sh --reason pre-restore; then
    "$compose" up -d api worker || true
    die "the fresh backup failed, so nothing was restored; the api and the worker are started again"
  fi
  # The uploads volume of the stack (project atlas), writable for this run only.
  if ! printf '%s\n' "$IDENTITY" | "$compose" run --rm -T --build -v atlas_uploads:/restore-uploads backup \
    restore.sh --local --live --i-have-owner-approval --uploads-dir /restore-uploads "${pass[@]}"; then
    die "the restore failed (above). The api and the worker stay stopped. The data from before is in the pre-restore backup made just now (its id is above); restore it the same way, or ask for help before starting the stack"
  fi
  "$compose" up -d api worker
  log "Live restore of $id done; the api and the worker are started again"
  exit 0
fi

# ── The steps (in the backup image, or with --local) ────────────────────────
out_dir=${LOOKLY_BACKUP_DIR:-/backups}
work=$(mktemp -d /tmp/lookly-restore.XXXXXX)
finish() {
  local rc=$?
  trap - EXIT
  scratch_stop
  rm -rf "$work"
  exit "$rc"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if [[ -n $source_dir ]]; then
  [[ -f $source_dir/$MANIFEST ]] || die "$source_dir has no $MANIFEST: is it a backup folder?"
  for f in "$MANIFEST" "$DB_FILE" "$UPLOADS_FILE"; do
    cp "$source_dir/$f" "$work/$f" || die "cannot read $source_dir/$f"
  done
  [[ -n $id ]] || id=$(basename "$(cd "$source_dir" && pwd)")
  where=$source_dir
else
  require_remote
  if [[ -z $id ]]; then
    id=$(rcl lsf -R --files-only "$REMOTE" | sed -n "s|^\([^/]*\)/$MANIFEST\$|\1|p" |
      grep -E "$BACKUP_ID_RE" | sort | tail -n 1) || true
    [[ -n $id ]] || die "no complete backup on $REMOTE"
  fi
  for f in "$MANIFEST" "$DB_FILE" "$UPLOADS_FILE"; do
    rcl copyto "$REMOTE/$id/$f" "$work/$f" || die "cannot fetch $f of $id from $REMOTE"
  done
  where=$REMOTE/$id
fi
manifest=$work/$MANIFEST
field() { awk -F '\t' -v k="$1" '$1 == k { print $2; exit }' "$manifest"; }
[[ $(field format) == lookly-backup-1 ]] || die "$where: the manifest is not a Lookly backup manifest"
[[ $(field id) == "$id" ]] || die "$where: the manifest belongs to another backup"
log "Backup $id from $where (made $(field created), env $(field env))"

# ── Checksums, then decryption ──────────────────────────────────────────────
for f in "$DB_FILE" "$UPLOADS_FILE"; do
  want=$(awk -F '\t' -v f="$f" '$1 == "file" && $4 == f { print $2 }' "$manifest")
  [[ $want =~ ^[0-9a-f]{64}$ ]] || die "the manifest has no checksum for $f"
  got=$(sha256sum "$work/$f")
  [[ ${got%% *} == "$want" ]] || die "CHECKSUM MISMATCH: $f of $id is not the file that was backed up (damaged or changed); do not use it"
done
log "sha256 of both files matches the manifest"
decrypt "$work/$DB_FILE" "$work/db.dump" 2>"$work/age.err" ||
  die "this key cannot open the backup ($(head -n 1 "$work/age.err")): use the owner's or the escrow key the backup was made for (docs/deploy/backup-keys.md)"
decrypt "$work/$UPLOADS_FILE" "$work/uploads.tar.gz" 2>"$work/age.err" ||
  die "this key cannot open the images archive ($(head -n 1 "$work/age.err"))"
rm -f "$work/$DB_FILE" "$work/$UPLOADS_FILE"
key_pub=$(age-keygen -y <<<"$IDENTITY")
log "decrypted with the key whose public key is $key_pub"

awk -F '\t' '$1 == "rows" { print $2 "\t" $3 }' "$manifest" >"$work/rows.manifest"
want_files=$(field uploads_files)
tables=$(wc -l <"$work/rows.manifest")

if [[ $mode == drill ]]; then
  record() { printf '%s\tdrill\t%s\t%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$id" "$1" "$key_pub" >>"$out_dir/drills.log" 2>/dev/null || true; }
  scratch_start
  scratch_restore "$work/db.dump" drill >"$work/rows.restored"
  scratch_stop
  if ! cmp -s "$work/rows.manifest" "$work/rows.restored"; then
    diff "$work/rows.manifest" "$work/rows.restored" | head -n 20 >&2 || true
    record FAIL
    die "DRILL FAILED: the restored row counts differ from the manifest (above)"
  fi
  mkdir "$work/uploads"
  tar -xzf "$work/uploads.tar.gz" -C "$work/uploads"
  got_files=$(find "$work/uploads" -type f | wc -l)
  if [[ $got_files != "$want_files" ]]; then
    record FAIL
    die "DRILL FAILED: $got_files images unpacked, the manifest says $want_files"
  fi
  record PASS
  log "DRILL PASSED: $id restored into a throwaway server; row counts of all $tables tables and $got_files images match the manifest"
  exit 0
fi

# ── Live restore (approved; the api and the worker are stopped) ─────────────
backup_env=$(field env)
[[ -z ${LOOKLY_ENV:-} || $backup_env == "$LOOKLY_ENV" ]] ||
  die "this backup is from '$backup_env', this server is '$LOOKLY_ENV': restoring one environment's data into another is refused"
uploads_target=${uploads_target:-${LOOKLY_BACKUP_UPLOADS_DIR:-}}
[[ -n $uploads_target && -d $uploads_target && -w $uploads_target ]] ||
  die "the images directory to restore into (--uploads-dir) is missing or not writable"
log "Restoring the database ${PGDATABASE:-?} (one transaction: all or nothing)"
pg_restore --clean --if-exists --no-owner --single-transaction --exit-on-error -d "${PGDATABASE:?PGDATABASE is not set}" "$work/db.dump"
psql -X -q -A -t -F $'\t' -v ON_ERROR_STOP=1 -c "$ROW_COUNT_SQL" >"$work/rows.live"
missing=$(comm -23 <(sort "$work/rows.manifest") <(sort "$work/rows.live"))
[[ -z $missing ]] || die "after the restore these tables differ from the manifest: $(printf '%s' "$missing" | head -n 10 | tr '\n' ' ')"
log "Database restored; row counts of all $tables tables match the manifest"
find "$uploads_target" -mindepth 1 -delete
tar -xzf "$work/uploads.tar.gz" -C "$uploads_target"
got_files=$(find "$uploads_target" -type f | wc -l)
[[ $got_files == "$want_files" ]] || die "$got_files images restored, the manifest says $want_files"
log "Images restored: $got_files files. Live restore of $id done"
