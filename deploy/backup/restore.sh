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
#   restore.sh --live --i-have-owner-approval --identity <key file|-> --id <backup id> [--leave-stopped]
#       Replaces the live database and images with the backup (CLAUDE.md rule
#       8: only with the owner's go-ahead). Refuses without the flag. First
#       runs every check that can refuse (the backup's environment against
#       LOOKLY_ENV, the checksums, the key, the database connection) with
#       nothing stopped; then stops the api and the worker, takes a fresh backup
#       (reason pre-restore) and only then restores. The whole run holds the
#       deployment lock (/run/lookly-deploy.lock; refused at once when a
#       deployment or a backup holds it). The database is emptied (every schema
#       dropped) and restored in one transaction; emptying it waits at most
#       LOOKLY_RESTORE_LOCK_TIMEOUT (60s) for another session's locks (the
#       backup's own SQL then sets no limit), and it ends with a check that its
#       tables and row counts are exactly the backup's: all or nothing, and no
#       table newer than the backup survives it. Then the api and the worker
#       start again, after the migrations of the version that ran. For a way
#       back to an older release --leave-stopped leaves them stopped: the
#       Deploy workflow's rollback starts that release on the restored database
#       (docs/deploy/backups.md, ADR 0022).
#
# --identity - reads the key from the terminal without echo (or from standard
# input); a file is read and left alone. The key stays in memory: never on a
# command line, never written to disk.
#
# On the server (run from /opt/lookly with sudo) the script drives Docker
# Compose itself: the steps that need the tools run in the backup image. With
# --local it does those steps here, where age, rclone and the PostgreSQL 16
# programs are installed (inside the backup image, and in deploy/backup/test.sh);
# --source <folder> then reads the backup from a folder instead of the remote
# (the id comes from the folder's manifest unless --id is given), and --check
# runs a live restore's checks and stops before changing anything.
# docs/deploy/backups.md; ADR 0021.
set -euo pipefail
umask 077

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source-path=SCRIPTDIR source=lib.sh
. "$here/lib.sh"

usage() {
  cat >&2 <<'EOF'
usage: restore.sh --drill --identity <key file|-> [--id <backup id>]
       restore.sh --live --i-have-owner-approval --identity <key file|-> --id <backup id> [--leave-stopped]
       (with --local: run the steps here; --source <folder> reads the backup from a folder;
        --check: a live restore's checks only, nothing changed)
EOF
}
mode='' approved='' identity='' id='' local_run='' source_dir='' uploads_target='' check_only='' leave_stopped=''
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
    --check) check_only=1; shift ;;
    --leave-stopped) leave_stopped=1; shift ;;
    -h | --help) usage; exit 0 ;;
    *) usage; exit 2 ;;
  esac
done
[[ -n $mode ]] || { usage; exit 2; }
[[ -z $check_only || ($mode == live && -n $local_run) ]] || { usage; exit 2; }
[[ -z $leave_stopped || ($mode == live && -z $local_run) ]] || { usage; exit 2; }
if [[ $mode == live && -z $approved ]]; then
  echo "REFUSED: a restore into the live database replaces every account's data. It runs only with the owner's go-ahead, given as --i-have-owner-approval (CLAUDE.md rule 8). Nothing was changed. To check a backup without touching anything, use --drill." >&2
  exit 2
fi
[[ -n $identity ]] || { echo "restore.sh: --identity <key file|-> is required (the private key, docs/deploy/backup-keys.md)" >&2; exit 2; }
[[ -z $id || $id =~ $BACKUP_ID_RE ]] || die "--id '$id' is not a backup id (such as 20261225T221500Z-daily)"
[[ $mode == drill || -n $id ]] || die "a live restore needs --id <backup id>: name the backup to go back to (deploy/backup/prune.sh --dry-run lists them)"

read_identity "$identity"
hide_db_password

# ── On the server: Docker Compose around the steps in the backup image ──────
if [[ -z $local_run ]]; then
  [[ -z $source_dir && -z $uploads_target ]] || die "--source and --uploads-dir go with --local"
  repo=$(cd "$here/../.." && pwd)
  compose=${LOOKLY_COMPOSE:-$repo/deploy/compose.sh}
  # The stack's Compose project, for its uploads volume: the environment's in
  # deploy/server.env (LOOKLY_SERVER_ENV names another file in the tests).
  # shellcheck source=deploy/stack.sh
  . "$repo/deploy/stack.sh"
  server_env=${LOOKLY_SERVER_ENV:-$repo/deploy/server.env}
  [[ -r $server_env ]] || die "$server_env is missing or not readable (run this with sudo)"
  project=$(stack_project "$(stack_env "$server_env")") ||
    die "LOOKLY_ENV in $server_env is not staging or production"
  pass=(--identity -)
  [[ -z $id ]] || pass+=(--id "$id")
  if [[ $mode == drill ]]; then
    printf '%s\n' "$IDENTITY" | "$compose" run --rm --no-deps -T backup restore.sh --local --drill "${pass[@]}"
    exit
  fi
  # Not while a deployment or a backup runs, and none starts during the
  # restore: the same lock as deploy/remote-deploy.sh and the backup timer,
  # held (descriptor 9) until this script ends. It does not wait: a backup
  # may hold it for hours.
  lock=${LOOKLY_DEPLOY_LOCK:-/run/lookly-deploy.lock}
  exec 9>"$lock" || die "cannot open the lock $lock (run this with sudo)"
  flock -n 9 || die "a deployment or a backup is running (it holds $lock); nothing was stopped or changed. Run this again when it has finished"
  # As it is: with --no-deps in the runs below, Compose never recreates the live
  # database for a changed setting.
  "$compose" up -d --no-build --no-recreate --wait --wait-timeout 180 postgres ||
    die "PostgreSQL is not running and did not start (above); nothing was stopped or changed"
  log "Live restore of $id: the checks first, with nothing stopped"
  if ! printf '%s\n' "$IDENTITY" | "$compose" run --rm --no-deps -T backup \
    restore.sh --local --live --i-have-owner-approval --check "${pass[@]}"; then
    die "the checks refused this restore (the reason is above); nothing was stopped or changed"
  fi
  log "Stopping the api and the worker"
  "$compose" stop api worker
  log "A fresh backup of the current data first (reason pre-restore)"
  if ! "$compose" run --rm --no-deps -T backup backup.sh --reason pre-restore; then
    "$compose" up -d api worker || true
    die "the fresh backup failed, so nothing was restored; the api and the worker are started again"
  fi
  # The uploads volume of this environment's stack (deploy/stack.sh names its
  # project), writable for this run only.
  if ! printf '%s\n' "$IDENTITY" | "$compose" run --rm --no-deps -T -v "${project}_uploads:/restore-uploads" backup \
    restore.sh --local --live --i-have-owner-approval --uploads-dir /restore-uploads "${pass[@]}"; then
    log "ERROR: THE RESTORE FAILED (the reason is above). The app is STOPPED: the api and the worker are not running."
    log "If the lines above end before 'Database restored', the database is unchanged (the restore is one transaction); after it, the database is the backup's and the images may be incomplete."
    log "The data from before is also in the pre-restore backup made just now (its id is above)."
    log "To start the app again: sudo deploy/compose.sh up -d api worker (from /opt/lookly), or ask for help first."
    exit 1
  fi
  if [[ -n $leave_stopped ]]; then
    log "Live restore of $id done. The app is STOPPED, as asked: start the older release now with GitHub > Actions > Deploy, action rollback (docs/deploy/backups.md)"
    exit 0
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

# A live restore never crosses environments: this server's name is required.
[[ $mode == drill ]] || require_env

field() { awk -F '\t' -v k="$1" '$1 == k { print $2; exit }' "$work/$MANIFEST"; }
if [[ -n $source_dir ]]; then
  [[ -f $source_dir/$MANIFEST ]] || die "$source_dir has no $MANIFEST: is it a backup folder?"
  for f in "$MANIFEST" "$DB_FILE" "$UPLOADS_FILE"; do
    cp "$source_dir/$f" "$work/$f" || die "cannot read $source_dir/$f"
  done
  if [[ -e $source_dir/$COMPLETE ]]; then
    cp "$source_dir/$COMPLETE" "$work/$COMPLETE" || die "cannot read $source_dir/$COMPLETE"
  else
    log "WARNING: $source_dir has no $COMPLETE: in the bucket, a folder without it is an unfinished backup"
  fi
  # The folder's name may be anything (a mount point such as /backup): the
  # manifest names its backup.
  if [[ -z $id ]]; then
    id=$(field id)
    [[ $id =~ $BACKUP_ID_RE ]] || die "$source_dir: the manifest names no backup id"
  fi
  where=$source_dir
else
  require_remote
  if [[ -z $id ]]; then
    list_stored || die "cannot list $REMOTE (rclone's error is above); no backup was read"
    # The newest whole backup; the same checks as prune.sh.
    now=$(date -u +%s)
    mkdir "$work/marks"
    marked=()
    for path in "${!STORED_SIZE[@]}"; do
      name=${path%/"$COMPLETE"}
      if [[ $name != "$path" && $name =~ $BACKUP_ID_RE ]]; then marked+=("$name"); fi
    done
    sorted=$(printf '%s\n' "${marked[@]}" | newest_first) || die "cannot sort the folders on $REMOTE"
    candidates=()
    [[ -z $sorted ]] || mapfile -t candidates <<<"$sorted"
    for candidate in "${candidates[@]}"; do
      problem=$(date_problem "$candidate" "$now") || die "cannot check $candidate"
      if [[ -z $problem ]]; then
        fetch_marks "$work/marks" "$candidate" || die "cannot read $candidate on $REMOTE (rclone's error is above)"
        problem=$(damage "$candidate" "$work/marks") || die "cannot check $candidate"
      fi
      if [[ -n $problem ]]; then
        log "skipping $candidate: $problem (damaged or planted: docs/deploy/backups.md)"
        continue
      fi
      id=$candidate
      break
    done
    [[ -n $id ]] || die "no complete backup on $REMOTE"
  fi
  # The bucket answers a missing object with success and no file.
  if ! rcl copyto "$REMOTE/$id/$COMPLETE" "$work/$COMPLETE" || [[ ! -f $work/$COMPLETE ]]; then
    die "cannot fetch $COMPLETE of $id from $REMOTE (rclone's error, if any, is above): an unfinished backup has none"
  fi
  for f in "$MANIFEST" "$DB_FILE" "$UPLOADS_FILE"; do
    if ! rcl copyto "$REMOTE/$id/$f" "$work/$f" || [[ ! -f $work/$f ]]; then
      die "cannot fetch $f of $id from $REMOTE"
    fi
  done
  where=$REMOTE/$id
fi
manifest=$work/$MANIFEST
[[ $(field format) == lookly-backup-1 ]] || die "$where: the manifest is not a Lookly backup manifest"
[[ $(field id) == "$id" ]] || die "$where: the manifest belongs to another backup"
manifest_sum=$(sha256sum "$manifest")
# Only a folder given with --source can lack it (warned above).
[[ ! -f $work/$COMPLETE || $(cat "$work/$COMPLETE") == "${manifest_sum%% *}" ]] ||
  die "$where: the manifest is not the one the backup ended with ($COMPLETE names another sha256): damaged or changed, do not use it"
log "Backup $id from $where (made $(field created), env $(field env)); manifest sha256 ${manifest_sum%% *} (compare it with the one in the backup's success ping or journal)"
backup_env=$(field env)
if [[ $mode == live ]]; then
  [[ $backup_env =~ $ENV_RE && $backup_env != unknown && $backup_env == "$LOOKLY_ENV" ]] ||
    die "this backup is from '$backup_env', this server is '$LOOKLY_ENV': restoring one environment's data into another, or from an unknown one, is refused; nothing was changed"
fi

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

# ── Live restore (approved; on a server the api and the worker are stopped) ─
[[ -n ${PGDATABASE:-} ]] || die "PGDATABASE is not set: which database to restore into?"
lock_timeout=${LOOKLY_RESTORE_LOCK_TIMEOUT:-60s}
[[ $lock_timeout =~ ^[1-9][0-9]{0,5}(ms|s|min)$ ]] || die "LOOKLY_RESTORE_LOCK_TIMEOUT must be such as 60s, not '$lock_timeout'"
if [[ -z $check_only ]]; then
  uploads_target=${uploads_target:-${LOOKLY_BACKUP_UPLOADS_DIR:-}}
  [[ -n $uploads_target && -d $uploads_target && -w $uploads_target ]] ||
    die "the images directory to restore into (--uploads-dir) is missing or not writable"
fi
with_db psql -X -q -v ON_ERROR_STOP=1 -c 'SELECT 1' >/dev/null || die "cannot connect to the database $PGDATABASE (psql's error is above)"
if [[ -n $check_only ]]; then
  log "checks passed: backup $id of '$backup_env' opens with this key, its checksums match, and the database $PGDATABASE is reachable; nothing was changed"
  exit 0
fi

log "Restoring the database $PGDATABASE: every schema dropped, the backup restored, its tables and row counts checked, in one transaction (all or nothing)"
# pg_restore writes the backup out as SQL first; only when that succeeded does
# psql start. psql then runs three files in one transaction, each read on its
# own, so the final check runs as SQL whatever state the backup's file ends in
# (even inside a COPY block): empty the database, the backup, then the check
# that rolls everything back on any difference from the manifest (a table
# newer than the backup, a missing row).
pg_restore --no-owner --exit-on-error -f "$work/restore.sql" "$work/db.dump" ||
  die "pg_restore could not write out the backup (its error is above); the database was not touched"
# pg_restore ends a complete file with this line (only \unrestrict and blank
# lines follow it). The check below compares tables and row counts, not
# constraints or indexes, so a file cut short after the data must not reach
# psql even if pg_restore reported success.
tail -n 10 "$work/restore.sql" | grep -qx -- '-- PostgreSQL database dump complete' ||
  die "the backup's SQL is incomplete (no end marker); the database was not touched"
cat >"$work/prelude.sql" <<'SQL'
-- Another session holding a table (one left idle in a transaction, say) makes
-- the restore fail after this long instead of waiting for ever.
SET lock_timeout = :'lock_timeout';
DO $empty$
DECLARE s name;
BEGIN
  FOR s IN SELECT nspname FROM pg_namespace WHERE nspname !~ '^pg_' AND nspname <> 'information_schema' LOOP
    EXECUTE format('DROP SCHEMA %I CASCADE', s);
  END LOOP;
END $empty$;
CREATE SCHEMA public AUTHORIZATION pg_database_owner;
GRANT USAGE ON SCHEMA public TO PUBLIC;
COMMENT ON SCHEMA public IS 'standard public schema';
SELECT set_config('lookly.restore_expected', :'expected', true);
SQL
cat >"$work/check.sql" <<SQL
DO \$check\$
DECLARE
  want text := current_setting('lookly.restore_expected');
  got text;
  extra text;
  missing text;
BEGIN
  SELECT coalesce(string_agg(name || E'\\t' || n, E'\\n' ORDER BY name COLLATE "C"), '') INTO got FROM ($ROW_COUNTS_QUERY) r;
  IF got IS DISTINCT FROM want THEN
    SELECT string_agg(l, ', ') INTO extra FROM (SELECT unnest(string_to_array(got, E'\\n')) EXCEPT SELECT unnest(string_to_array(want, E'\\n'))) d (l);
    SELECT string_agg(l, ', ') INTO missing FROM (SELECT unnest(string_to_array(want, E'\\n')) EXCEPT SELECT unnest(string_to_array(got, E'\\n'))) d (l);
    RAISE EXCEPTION 'the restored database differs from the backup, so the restore is rolled back. Tables (with row counts) not as in the backup: %. Expected from the backup: %', coalesce(extra, 'none'), coalesce(missing, 'none');
  END IF;
END \$check\$;
SQL
with_db psql -X -q -v ON_ERROR_STOP=1 --single-transaction -v expected="$(cat "$work/rows.manifest")" \
  -v lock_timeout="$lock_timeout" -f "$work/prelude.sql" -f "$work/restore.sql" -f "$work/check.sql" </dev/null ||
  die "the database restore failed and was rolled back: the database is as it was before (the error is above; 'lock timeout' means another session holds a table: end it and try again)"
rm -f "$work/restore.sql"
log "Database restored; its tables are exactly the backup's $tables, with the same row counts"
find "$uploads_target" -mindepth 1 -delete
tar -xzf "$work/uploads.tar.gz" -C "$uploads_target"
got_files=$(find "$uploads_target" -type f | wc -l)
[[ $got_files == "$want_files" ]] || die "$got_files images restored, the manifest says $want_files"
log "Images restored: $got_files files. Live restore of $id done"
