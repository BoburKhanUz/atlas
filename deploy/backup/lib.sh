# shellcheck shell=bash
# Shared by backup.sh, prune.sh and restore.sh (sourced, never run on its own).
# docs/deploy/backups.md describes the backups; ADR 0021 the decisions.

# Used by the scripts that source this file:
# shellcheck disable=SC2034
# A backup's folder name: its UTC start time and why it was made.
BACKUP_ID_RE='^[0-9]{8}T[0-9]{6}Z-(daily|pre-deploy|pre-restore)$'
MANIFEST=manifest.txt
DB_FILE=db.dump.age
UPLOADS_FILE=uploads.tar.gz.age
# The end marker: a folder is a complete backup only with it. It is stored
# last, once every other file's stored copy is checked, and holds the
# manifest's sha256. Nothing in a folder is ever renamed, overwritten or
# deleted before prune.sh: the bucket's lock rule refuses all three
# (docs/deploy/backups.md, "The bucket lock").
COMPLETE=complete.txt
# age public keys: the post-quantum hybrid (ML-KEM-768 + X25519) kind that
# age-keygen 1.4 makes by default ("age1pq1", 1959 characters), and the classic
# X25519 kind (age-keygen -pq=false, "age1", 62 characters). age refuses to mix
# the two in one file. (musl's regular expressions repeat at most 255 times,
# so the long kind is checked by its length.)
AGE_X25519_RECIPIENT_RE='^age1[02-9ac-hj-np-z]{58}$'
is_pq_recipient() { [[ $1 == age1pq1* && ${#1} -eq 1959 && ${1:7} =~ ^[02-9ac-hj-np-z]+$ ]]; }

# log <message>: to standard error (the journal on a server) and, when
# SCRIPT_LOG names a file, to that file too: the script's own lines only, which
# is all the failure ping may carry. A tool's output (an error from PostgreSQL
# can quote a row: an e-mail address, a name) goes to standard error alone.
SCRIPT_LOG=''
log() {
  local line
  line="$(date -u +%Y-%m-%dT%H:%M:%SZ) $*"
  printf '%s\n' "$line" >&2
  [[ -z $SCRIPT_LOG ]] || printf '%s\n' "$line" >>"$SCRIPT_LOG"
}
die() {
  log "ERROR: $*"
  exit 1
}
# show_tail <file>: the end of a tool's output, to standard error only.
show_tail() { tail -n 5 "$1" >&2 2>/dev/null || true; }

# id_epoch <id>: the id's start time in seconds since 1970 (UTC); fails for a
# date that does not exist (BACKUP_ID_RE looks at the digits' places only).
id_epoch() {
  local s=${1%%-*} epoch
  epoch=$(date -u -d "${s:0:4}-${s:4:2}-${s:6:2} ${s:9:2}:${s:11:2}:${s:13:2}" +%s 2>/dev/null) || return 1
  [[ $(date -u -d "@$epoch" +%Y%m%dT%H%M%SZ) == "$s" ]] || return 1
  printf '%s\n' "$epoch"
}

# parse_now <'YYYY-MM-DD HH:MM:SS'>: that UTC time in seconds since 1970.
parse_now() {
  [[ $1 =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}\ [0-9]{2}:[0-9]{2}:[0-9]{2}$ ]] ||
    die "--now takes 'YYYY-MM-DD HH:MM:SS' (UTC), not '$1'"
  date -u -d "$1" +%s
}

# require_remote: LOOKLY_BACKUP_REMOTE is an rclone destination: the off-site
# bucket as offsite:<bucket>/<path> (the remote "offsite" is built from the
# LOOKLY_BACKUP_S3_* settings), or a local directory (tests, a USB disk).
require_remote() {
  local remote=${LOOKLY_BACKUP_REMOTE:-}
  [[ -n $remote ]] || die "LOOKLY_BACKUP_REMOTE is empty: set it in deploy/server.env (docs/deploy/backups.md)"
  [[ $remote =~ ^[A-Za-z0-9._/:-]+$ ]] || die "LOOKLY_BACKUP_REMOTE holds characters other than letters, digits and . _ / : -"
  if [[ $remote == offsite:* ]]; then
    local name
    for name in LOOKLY_BACKUP_S3_ENDPOINT LOOKLY_BACKUP_S3_ACCESS_KEY_ID LOOKLY_BACKUP_S3_SECRET_ACCESS_KEY; do
      [[ -n ${!name:-} ]] || die "LOOKLY_BACKUP_REMOTE uses the bucket (offsite:) but $name is empty"
    done
    [[ $LOOKLY_BACKUP_S3_ENDPOINT =~ ^https://[A-Za-z0-9.-]+(:[0-9]+)?/?$ ]] ||
      die "LOOKLY_BACKUP_S3_ENDPOINT must be https://<host> (the bucket's S3 address, without the bucket name)"
  elif [[ $remote == *:* ]]; then
    die "LOOKLY_BACKUP_REMOTE must start with offsite: (the bucket) or be a local directory"
  fi
  REMOTE=${remote%/}
  # Each environment has its own bucket, token and path (docs/deploy/backups.md):
  # a staging server pointed at production's backups must not prune them.
  require_env
  [[ $REMOTE == */"$LOOKLY_ENV" ]] ||
    die "LOOKLY_BACKUP_REMOTE must end in /$LOOKLY_ENV (this server's environment), not '$REMOTE': each environment keeps its backups in its own bucket and path (docs/deploy/backups.md)"
  # The bucket's secret reaches rclone only (rcl below), not pg_dump, age or curl.
  export -n LOOKLY_BACKUP_S3_SECRET_ACCESS_KEY 2>/dev/null || true
}

# require_env: LOOKLY_ENV names this server's environment (staging, production).
ENV_RE='^[a-z][a-z0-9-]{0,31}$'
require_env() {
  [[ -n ${LOOKLY_ENV:-} ]] || die "LOOKLY_ENV is not set: it names this server's environment (staging or production, deploy/server.env)"
  [[ $LOOKLY_ENV =~ $ENV_RE && $LOOKLY_ENV != unknown ]] || die "LOOKLY_ENV must be a lowercase name such as staging or production, not '$LOOKLY_ENV'"
}

# hide_db_password: the database password stays in this shell (not exported),
# so that rclone, age and curl never see it; with_db gives it to the
# PostgreSQL programs only.
DB_PASSWORD='' DB_PASSWORD_SET=''
hide_db_password() {
  if [[ -n ${PGPASSWORD+set} ]]; then
    DB_PASSWORD=$PGPASSWORD
    DB_PASSWORD_SET=1
  fi
  unset PGPASSWORD
}
with_db() {
  if [[ -n $DB_PASSWORD_SET ]]; then
    PGPASSWORD=$DB_PASSWORD "$@"
  else
    "$@"
  fi
}

# rcl <rclone arguments>: rclone with no configuration file and, for the
# bucket, the remote "offsite" defined in its environment (never on its
# command line, where other users of the machine could read it).
rcl() {
  (
    RCLONE_CONFIG=$(mktemp "${TMPDIR:-/tmp}/lookly-rclone.XXXXXX")
    trap 'rm -f "$RCLONE_CONFIG"' EXIT
    export RCLONE_CONFIG
    if [[ $REMOTE == offsite:* ]]; then
      export RCLONE_CONFIG_OFFSITE_TYPE=s3
      export RCLONE_CONFIG_OFFSITE_PROVIDER=Cloudflare # R2, owner decision D1
      export RCLONE_CONFIG_OFFSITE_ENDPOINT=$LOOKLY_BACKUP_S3_ENDPOINT
      export RCLONE_CONFIG_OFFSITE_REGION=${LOOKLY_BACKUP_S3_REGION:-auto}
      export RCLONE_CONFIG_OFFSITE_ACCESS_KEY_ID=$LOOKLY_BACKUP_S3_ACCESS_KEY_ID
      export RCLONE_CONFIG_OFFSITE_SECRET_ACCESS_KEY=$LOOKLY_BACKUP_S3_SECRET_ACCESS_KEY
      # rclone's default for S3 also decodes "‛64" in a name into "d", so a planted
      # "‛64b.dump.age" would be listed as db.dump.age.
      export RCLONE_CONFIG_OFFSITE_ENCODING=Slash,Dot
      # A token limited to one bucket may not list or create buckets.
      export RCLONE_CONFIG_OFFSITE_NO_CHECK_BUCKET=true
    fi
    rclone --retries 3 --low-level-retries 10 --stats 0 "$@"
  )
}

# remote_sha256 <path on the remote>: the sha256 of the copy as stored,
# downloaded and hashed here (S3 offers MD5 at most, and not for every upload).
remote_sha256() {
  local sum
  sum=$(rcl cat "$REMOTE/$1" | sha256sum) || return 1
  printf '%s\n' "${sum%% *}"
}

# ── Which folders on the remote are whole backups (prune.sh, restore.sh) ────
# list_stored: every file on the remote into STORED_SIZE (bytes) and STORED_AT
# (when the bucket stored it: its own clock, not a time the uploader chose).
# The separator is a control character, which rclone never prints in a name: a
# file named "db.dump.age|" could otherwise pass for db.dump.age.
declare -A STORED_SIZE=() STORED_AT=()
list_stored() {
  local listing at size path sep=$'\x1f'
  listing=$(TZ=UTC rcl lsf -R --files-only --use-server-modtime --format tsp --separator "$sep" "$REMOTE") || return 1
  while IFS=$sep read -r at size path; do
    [[ -n $path ]] || continue
    STORED_AT[$path]=$at
    STORED_SIZE[$path]=$size
  done <<<"$listing"
}

# newest_first: ids from standard input, the newest first (an id starts with its
# UTC time).
newest_first() { sed '/^$/d' | sort -r; }

# date_problem <id> <now>: why no backup of ours can have this name, or nothing.
# A folder stored before its own date was planted ahead of time (an hour is
# allowed between the server's clock and the bucket's).
date_problem() {
  local epoch at=${STORED_AT[$1/$COMPLETE]:-}
  if ! epoch=$(id_epoch "$1"); then
    echo no-such-date
  elif ((epoch > $2)); then
    echo dated-in-the-future
  elif [[ -n $at ]]; then
    at=$(date -u -d "$at" +%s) || return 1
    ((at + 3600 >= epoch)) || echo stored-before-its-date
  fi
}

# fetch_marks <directory> <id>...: the folders' manifests and end markers into
# <directory>/<id>/, in one run of rclone; fails when the remote cannot be read.
# A file over 1 MB is neither and is left out.
fetch_marks() {
  local dir=$1 id f size
  shift
  for id in "$@"; do
    for f in "$MANIFEST" "$COMPLETE"; do
      size=${STORED_SIZE[$id/$f]:-}
      if [[ -n $size ]] && ((size <= 1000000)); then printf '%s\n' "$id/$f"; fi
    done
  done >"$dir/wanted"
  [[ ! -s $dir/wanted ]] || rcl copy --files-from-raw "$dir/wanted" "$REMOTE" "$dir"
}

# damage <id> <directory>: why a folder with an end marker is no whole backup
# all the same, or nothing. It asks what a restore will: every file there, in
# the size the manifest gives; the manifest the one the marker names, and of
# this folder and environment (a copy under another name is refused later on).
damage() {
  local id=$1 dir=$2/$1 f sum want got
  for f in "$MANIFEST" "$DB_FILE" "$UPLOADS_FILE"; do
    if [[ -z ${STORED_SIZE[$id/$f]:-} ]]; then
      echo "it has a $COMPLETE but no $f"
      return 0
    fi
  done
  if [[ -f $dir/$MANIFEST && -f $dir/$COMPLETE ]]; then
    sum=$(sha256sum <"$dir/$MANIFEST") || return 1
    [[ $(tr -d '\0' <"$dir/$COMPLETE") == "${sum%% *}" ]] || sum=''
  else
    sum=''
  fi
  if [[ -z $sum ]]; then
    echo "its $COMPLETE does not name its manifest"
    return 0
  fi
  got=$(awk -F '\t' '$1 == "format" || $1 == "id" || $1 == "env" { print $1 "=" $2 }' "$dir/$MANIFEST") || return 1
  want=$(printf 'format=lookly-backup-1\nid=%s\nenv=%s' "$id" "$LOOKLY_ENV")
  if [[ $got != "$want" ]]; then
    echo "its manifest belongs to another backup"
    return 0
  fi
  for f in "$DB_FILE" "$UPLOADS_FILE"; do
    got=$(awk -F '\t' -v f="$f" '$1 == "file" && $4 == f { print $3 }' "$dir/$MANIFEST") || return 1
    if [[ $got != "${STORED_SIZE[$id/$f]}" ]]; then
      echo "its $f is not the size the manifest gives"
      return 0
    fi
  done
}

# The exact row count of every table, as "schema.table<TAB>count" sorted by
# name; the same query runs on the source (in the dump's snapshot) and on the
# restored copy (byte order, whatever the database's collation).
ROW_COUNTS_QUERY="SELECT format('%I.%I', n.nspname, c.relname) AS name,
  (xpath('/row/c/text()', query_to_xml(format('SELECT count(*) AS c FROM %I.%I', n.nspname, c.relname), false, true, '')))[1]::text AS n
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind IN ('r', 'p') AND n.nspname <> 'information_schema' AND n.nspname !~ '^pg_'"
ROW_COUNT_SQL="SELECT name, n FROM ($ROW_COUNTS_QUERY) r ORDER BY name COLLATE \"C\""

# ── A throwaway PostgreSQL server, private to this run ─────────────────────
# Restores are checked in a server started here on a Unix socket in a fresh
# directory (no TCP port), never in the live database server.

pg_bindir() {
  if [[ -n ${LOOKLY_BACKUP_PG_BINDIR:-} ]]; then
    printf '%s\n' "$LOOKLY_BACKUP_PG_BINDIR"
  elif command -v initdb >/dev/null 2>&1; then
    dirname "$(command -v initdb)"
  elif [[ -x /usr/lib/postgresql/16/bin/initdb ]]; then
    printf '%s\n' /usr/lib/postgresql/16/bin
  else
    die "no PostgreSQL server programs (initdb) found: run this in the backup image (docs/deploy/backups.md)"
  fi
}

# as_pg_owner <command...>: PostgreSQL refuses to run as root.
as_pg_owner() {
  if ((EUID != 0)); then
    "$@"
  elif command -v su-exec >/dev/null 2>&1; then
    su-exec postgres "$@"
  elif command -v runuser >/dev/null 2>&1; then
    runuser -u postgres -- "$@"
  else
    die "running as root without su-exec or runuser: cannot start the throwaway PostgreSQL server"
  fi
}

SCRATCH_DIR=''
scratch_start() {
  local bindir
  bindir=$(pg_bindir)
  SCRATCH_DIR=$(mktemp -d /tmp/lookly-scratch.XXXXXX)
  mkdir "$SCRATCH_DIR/data" "$SCRATCH_DIR/socket"
  if ((EUID == 0)); then
    id postgres >/dev/null 2>&1 || die "running as root and there is no user postgres for the throwaway server"
    chown -R postgres:postgres "$SCRATCH_DIR"
  fi
  as_pg_owner "$bindir/initdb" -D "$SCRATCH_DIR/data" -U postgres -A trust -E UTF8 --locale=C --no-sync >"$SCRATCH_DIR/initdb.log" 2>&1 ||
    { show_tail "$SCRATCH_DIR/initdb.log"; die "the throwaway PostgreSQL server could not be created (initdb's output is above)"; }
  as_pg_owner "$bindir/pg_ctl" -D "$SCRATCH_DIR/data" -l "$SCRATCH_DIR/server.log" -w -t 60 \
    -o "-k $SCRATCH_DIR/socket -c listen_addresses= -p 5432 -c fsync=off -c full_page_writes=off -c synchronous_commit=off" \
    start >/dev/null || { show_tail "$SCRATCH_DIR/server.log"; die "the throwaway PostgreSQL server did not start (its log is above)"; }
}

# scratch <command...>: a PostgreSQL client command against the throwaway server.
scratch() {
  PGHOST=$SCRATCH_DIR/socket PGPORT=5432 PGUSER=postgres PGPASSWORD='' PGDATABASE=postgres "$@"
}

scratch_stop() {
  [[ -n $SCRATCH_DIR ]] || return 0
  if [[ -f $SCRATCH_DIR/data/postmaster.pid ]]; then
    as_pg_owner "$(pg_bindir)/pg_ctl" -D "$SCRATCH_DIR/data" -m immediate -w stop >/dev/null 2>&1 || true
  fi
  rm -rf "$SCRATCH_DIR"
  SCRATCH_DIR=''
}

# scratch_restore <plain dump> <database>: a full restore into a new database
# of the throwaway server, then its row counts on standard output.
# Returns non-zero when any step fails (the tool's error is on standard error).
scratch_restore() {
  scratch createdb "$2" || return 1
  scratch pg_restore --exit-on-error --no-owner --no-acl -d "$2" "$1" || return 1
  scratch psql -X -q -A -t -F $'\t' -v ON_ERROR_STOP=1 -d "$2" -c "$ROW_COUNT_SQL"
}

# read_identity <file|->: an age private key (either kind) into IDENTITY, from a file or
# (with -) from the terminal without echo or from standard input. It stays in
# memory: never on a command line or on disk.
IDENTITY=''
read_identity() {
  local line key=''
  if [[ $1 == - ]]; then
    if [[ -t 0 ]]; then
      printf 'age private key (AGE-SECRET-KEY-1..., typing is hidden; paste it and press Enter): ' >&2
      IFS= read -rs line || line=''
      printf '\n' >&2
      key=$line
    else
      while IFS= read -r line; do
        [[ $line != AGE-SECRET-KEY-* ]] || key=$line
      done
    fi
  else
    [[ -r $1 ]] || die "cannot read the key file $1"
    while IFS= read -r line; do
      [[ $line != AGE-SECRET-KEY-* ]] || key=$line
    done <"$1"
  fi
  key=${key//[[:space:]]/}
  [[ $key =~ ^AGE-SECRET-KEY-(PQ-)?1[0-9A-Z]{58}$ ]] ||
    die "that is not an age private key (AGE-SECRET-KEY-PQ-1 or AGE-SECRET-KEY-1 followed by 58 letters and digits)"
  IDENTITY=$key
}

# decrypt <encrypted file> <output file>: with the key read by read_identity.
decrypt() {
  age -d -i - -o "$2" "$1" <<<"$IDENTITY"
}
