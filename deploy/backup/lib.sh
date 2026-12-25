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
# age public keys: the post-quantum hybrid (ML-KEM-768 + X25519) kind that
# age-keygen 1.4 makes by default ("age1pq1", 1959 characters), and the classic
# X25519 kind (age-keygen -pq=false, "age1", 62 characters). age refuses to mix
# the two in one file. (musl's regular expressions repeat at most 255 times,
# so the long kind is checked by its length.)
AGE_X25519_RECIPIENT_RE='^age1[02-9ac-hj-np-z]{58}$'
is_pq_recipient() { [[ $1 == age1pq1* && ${#1} -eq 1959 && ${1:7} =~ ^[02-9ac-hj-np-z]+$ ]]; }

log() { printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >&2; }
die() {
  log "ERROR: $*"
  exit 1
}

# id_epoch <id>: the id's start time in seconds since 1970 (UTC).
id_epoch() {
  local s=${1%%-*}
  date -u -d "${s:0:4}-${s:4:2}-${s:6:2} ${s:9:2}:${s:11:2}:${s:13:2}" +%s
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
  # The bucket's secret reaches rclone only (rcl below), not pg_dump, age or curl.
  export -n LOOKLY_BACKUP_S3_SECRET_ACCESS_KEY 2>/dev/null || true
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

# The exact row count of every table, as "schema.table<TAB>count" sorted by
# name; the same query runs on the source (in the dump's snapshot) and on the
# restored copy (byte order, whatever the database's collation).
ROW_COUNT_SQL="SELECT format('%I.%I', n.nspname, c.relname),
  (xpath('/row/c/text()', query_to_xml(format('SELECT count(*) AS c FROM %I.%I', n.nspname, c.relname), false, true, '')))[1]::text
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind IN ('r', 'p') AND n.nspname <> 'information_schema' AND n.nspname !~ '^pg_'
ORDER BY format('%I.%I', n.nspname, c.relname) COLLATE \"C\""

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
    die "the throwaway PostgreSQL server could not be created: $(tail -n 5 "$SCRATCH_DIR/initdb.log")"
  as_pg_owner "$bindir/pg_ctl" -D "$SCRATCH_DIR/data" -l "$SCRATCH_DIR/server.log" -w -t 60 \
    -o "-k $SCRATCH_DIR/socket -c listen_addresses= -p 5432 -c fsync=off -c full_page_writes=off -c synchronous_commit=off" \
    start >/dev/null || die "the throwaway PostgreSQL server did not start: $(tail -n 5 "$SCRATCH_DIR/server.log")"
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
scratch_restore() {
  scratch createdb "$2"
  scratch pg_restore --exit-on-error --no-owner --no-acl -d "$2" "$1"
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
