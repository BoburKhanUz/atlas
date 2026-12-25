#!/usr/bin/env bash
# Tests of backup.sh, restore.sh and prune.sh against a real PostgreSQL 16 and
# a local directory as the off-site remote. No network: the ping goes to a fake
# curl that records what it was given. Test keys are made here with age-keygen
# and deleted with the rest of the run's files.
#
#   PGHOST=... PGPORT=... PGUSER=... [PGPASSWORD=...] deploy/backup/test.sh
#
# The user needs CREATEDB; the databases are named lookly_bt_<random>_* and
# dropped at the end. CI's ops job runs it inside the backup image; locally it
# needs age 1.4 or newer, rclone and the PostgreSQL 16 client and server programs.
set -euo pipefail
umask 077

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export PGHOST=${PGHOST:-localhost} PGPORT=${PGPORT:-5432} PGUSER=${PGUSER:-postgres}
for tool in age age-keygen rclone pg_dump pg_restore psql createdb dropdb tar sha256sum; do
  command -v "$tool" >/dev/null 2>&1 || { echo "test.sh: $tool is missing" >&2; exit 1; }
done

tmp=$(mktemp -d /tmp/lookly-backup-test.XXXXXX)
prefix=lookly_bt_$(od -An -N4 -tx1 /dev/urandom | tr -d ' \n')
src=${prefix}_src
live=${prefix}_live
cleanup() {
  for db in "$src" "${prefix}_k2" "$live"; do dropdb --if-exists "$db" >/dev/null 2>&1 || true; done
  rm -rf "$tmp"
}
trap cleanup EXIT

passed=0 failed=0
check() { # check <name> <command...>: the command's success is the check's result
  local name=$1
  shift
  if "$@" >"$tmp/check.out" 2>&1; then
    passed=$((passed + 1))
    printf 'PASS  %s\n' "$name"
  else
    failed=$((failed + 1))
    printf 'FAIL  %s\n' "$name"
    sed 's/^/      /' "$tmp/check.out" | tail -n 20
  fi
}
has() { grep -qF -- "$2" "$1" || { echo "'$2' not in $1:"; tail -n 15 "$1"; return 1; }; }
lacks() { ! grep -qF -- "$2" "$1" || { echo "'$2' found in $1"; return 1; }; }
same() { diff "$1" "$2"; }
fails() { ! "$@"; }
refused() { # refused <rc> <log> <message>: a non-zero exit that says <message>
  [[ $1 != 0 ]] || { echo "exit code 0"; return 1; }
  has "$2" "$3"
}
sql() { psql -X -A -t -d "$1" -c "$2" 2>&1; }

# ── Fixtures ────────────────────────────────────────────────────────────────
mkdir -p "$tmp/keys" "$tmp/fake" "$tmp/fault" "$tmp/local" "$tmp/uploads/a" "$tmp/uploads/b/c"
# Keys 1 and 2 are the owner's and the escrow key, key 3 a stranger's: the
# post-quantum kind age-keygen makes by default. c1 and c2: the classic kind.
age-keygen --help 2>&1 | grep -q -- '-pq' || { echo "test.sh: age-keygen 1.4 or newer is needed (post-quantum keys)" >&2; exit 1; }
for k in 1 2 3; do age-keygen -o "$tmp/keys/k$k" 2>/dev/null; done
for k in 1 2; do age-keygen -pq=false -o "$tmp/keys/c$k" 2>/dev/null; done
pub1=$(age-keygen -y "$tmp/keys/k1")
pub2=$(age-keygen -y "$tmp/keys/k2")
classic1=$(age-keygen -y "$tmp/keys/c1")
classic2=$(age-keygen -y "$tmp/keys/c2")
secret1=$(grep '^AGE-SECRET-KEY-' "$tmp/keys/k1")

createdb "$src"
psql -X -q -v ON_ERROR_STOP=1 -d "$src" <<'SQL'
CREATE SCHEMA river;
CREATE TABLE "User" (id bigserial PRIMARY KEY, email text NOT NULL UNIQUE, created timestamptz DEFAULT now());
INSERT INTO "User" (email) SELECT 'user' || g || '@example.com' FROM generate_series(1, 57) g;
CREATE TABLE "WardrobeItem" (id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  "userId" bigint NOT NULL REFERENCES "User" (id), photo bytea, tags text[]);
INSERT INTO "WardrobeItem" ("userId", photo, tags)
  SELECT 1 + g % 57, decode(md5(g::text), 'hex'), ARRAY['tag' || g % 5] FROM generate_series(1, 311) g;
CREATE TABLE river.river_job (id bigserial PRIMARY KEY, kind text NOT NULL, args jsonb);
INSERT INTO river.river_job (kind, args) SELECT 'purge', jsonb_build_object('n', g) FROM generate_series(1, 23) g;
CREATE TABLE empty_table (id int);
CREATE UNLOGGED TABLE cache (k text PRIMARY KEY, v text);
INSERT INTO cache SELECT 'k' || g, 'v' FROM generate_series(1, 5) g;
CREATE TABLE "Weird name ""quoted""" (id int);
INSERT INTO "Weird name ""quoted""" VALUES (1), (2);
CREATE TABLE notes (line text);
INSERT INTO notes SELECT 'note ' || g FROM generate_series(1, 10) g;
-- goose's version table, as lookly migrate keeps it: migrations 1 to 21.
CREATE TABLE goose_db_version (id serial PRIMARY KEY, version_id bigint NOT NULL,
  is_applied boolean NOT NULL, tstamp timestamp DEFAULT now());
INSERT INTO goose_db_version (version_id, is_applied) SELECT g, true FROM generate_series(1, 21) g;
SQL
# The row counts the manifest must carry, by name in byte order.
printf '%s\t%s\n' 'public."User"' 57 'public."WardrobeItem"' 311 'public."Weird name ""quoted"""' 2 \
  public.cache 5 public.empty_table 0 public.goose_db_version 21 public.notes 10 river.river_job 23 >"$tmp/rows.expected"
cut -f 1 "$tmp/rows.expected" >"$tmp/tables.expected"

head -c 3000 /dev/urandom >"$tmp/uploads/a/1.webp"
head -c 2000 /dev/urandom >"$tmp/uploads/a/2.webp"
head -c 1000 /dev/urandom >"$tmp/uploads/b/c/3.webp"
echo note >"$tmp/uploads/top.txt"

# The fake curl records its arguments, the configuration it reads from
# standard input (where backup.sh puts the address), the body it posts, and
# whether the database password reached it.
cat >"$tmp/fake/curl" <<'EOF'
#!/bin/sh
{
  printf 'ARGS:'
  printf ' %s' "$@"
  printf '\n'
  cat
  for a in "$@"; do case $a in @*) printf 'BODY: '; tr '\n' ' ' <"${a#@}"; printf '\n' ;; esac; done
  if [ -n "${PGPASSWORD+set}" ]; then echo 'PGPASSWORD: present'; else echo 'PGPASSWORD: absent'; fi
} >>"$PING_LOG"
EOF
chmod 755 "$tmp/fake/curl"

# A local copy older than 2 days and an unfinished folder left by a killed
# run (both removed by the next backup), and a folder of the former plain
# backups (deploy/backup.sh before ADR 0021), never touched.
mkdir -p "$tmp/local/20261101T221500Z-daily" "$tmp/local/.partial-20261101T221500Z-daily" "$tmp/local/20261207T101010Z"

# The remote of the environment "test": its path ends in /test.
R=$tmp/remote/test
run_backup() { # run_backup <log> [VAR=value...] -- [backup.sh arguments]
  local log=$1
  shift
  local vars=()
  while [[ $1 != -- ]]; do vars+=("$1"); shift; done
  shift
  env PATH="$tmp/fake:$PATH" PING_LOG="$tmp/ping.log" PGDATABASE="$src" LOOKLY_ENV=test \
    PGPASSWORD="${PGPASSWORD:-not-needed-here}" \
    LOOKLY_BACKUP_AGE_RECIPIENTS="$pub1 $pub2" LOOKLY_BACKUP_REMOTE="$R" \
    LOOKLY_BACKUP_DIR="$tmp/local" LOOKLY_BACKUP_UPLOADS_DIR="$tmp/uploads" \
    LOOKLY_BACKUP_PING_URL=https://ping.invalid/abc "${vars[@]}" \
    "$here/backup.sh" "$@" 2>"$log"
}
restore_local() { # restore_local <log> [VAR=value...] -- <restore.sh arguments>
  local log=$1
  shift
  local vars=()
  while [[ $1 != -- ]]; do vars+=("$1"); shift; done
  shift
  env LOOKLY_BACKUP_REMOTE="$R" LOOKLY_BACKUP_DIR="$tmp/local" LOOKLY_ENV=test "${vars[@]}" \
    "$here/restore.sh" --local "$@" 2>"$log"
}
ping_urls() { grep '^url = ' "$tmp/ping.log" >"$tmp/ping.urls" || : >"$tmp/ping.urls"; }
last_ping_is() { [[ $(tail -n 1 "$tmp/ping.urls") == "url = \"https://ping.invalid/abc$1\"" ]] || { cat "$tmp/ping.urls"; return 1; }; }
manifests() { find "$1" -name manifest.txt | wc -l; }

echo "== backup"
: >"$tmp/ping.log"
rc=0
id=$(run_backup "$tmp/b1.log" -- --reason daily) || rc=$?
ping_urls
check "backup exits 0 and prints its id" test "$rc" = 0 -a -n "$id"
[[ $id =~ ^[0-9]{8}T[0-9]{6}Z-daily$ ]] || id=20000101T000000Z-daily
check "the id is <UTC time>-daily" grep -Eqx '[0-9]{8}T[0-9]{6}Z-daily' <<<"$id"
for f in db.dump.age uploads.tar.gz.age manifest.txt; do
  check "the remote holds $f" test -s "$R/$id/$f"
  check "the local copy holds $f" test -s "$tmp/local/$id/$f"
done
check "restore before encryption ran: a full restore into a throwaway server" has "$tmp/b1.log" "a full restore into a throwaway server, row counts of all 8 tables match"
check "pg_restore --list read the dump first" has "$tmp/b1.log" "dump entries"
awk -F '\t' '$1 == "rows" { print $2 "\t" $3 }' "$R/$id/manifest.txt" >"$tmp/rows.manifest" || true
check "the manifest's row counts are the source's (57, 311, 2, 5, 0, 21, 10, 23)" same "$tmp/rows.expected" "$tmp/rows.manifest"
check "the manifest counts 4 images and 2 recipients" sh -c "grep -qx 'uploads_files	4' '$R/$id/manifest.txt' && grep -qx 'recipients	2' '$R/$id/manifest.txt'"
check "both files are age-encrypted" sh -c "for f in '$R/$id/db.dump.age' '$R/$id/uploads.tar.gz.age'; do [ \"\$(head -c 21 \"\$f\")\" = age-encryption.org/v1 ] || exit 1; done"
check "no plain dump or archive is left anywhere" test -z "$(find "$tmp/remote" "$tmp/local" -type f \( -name '*.dump' -o -name '*.tar.gz' \))"
check "the local copy is readable by its owner only" sh -c "[ \"\$(stat -c %a '$tmp/local/$id')\" = 700 ] && [ \"\$(stat -c %a '$tmp/local/$id/db.dump.age')\" = 600 ]"
check "a local copy older than 2 days is removed" test ! -e "$tmp/local/20261101T221500Z-daily"
check "an unfinished local folder left by a killed run is removed" test ! -e "$tmp/local/.partial-20261101T221500Z-daily"
check "a folder that is not a backup id is kept" test -d "$tmp/local/20261207T101010Z"
check "prune ran after the backup" has "$tmp/b1.log" "prune: 1 backups on"
check "the success ping was sent once, to the address" sh -c "[ \"\$(cat '$tmp/ping.urls')\" = 'url = \"https://ping.invalid/abc\"' ]"
check "the ping address is not in any argument" sh -c "! grep '^ARGS:' '$tmp/ping.log' | grep -q 'ping.invalid'"
msum=$(sha256sum "$R/$id/manifest.txt" | cut -d ' ' -f 1)
check "the manifest's sha256 is in the journal and the success ping" sh -c "grep -qF 'manifest sha256 $msum' '$tmp/b1.log' && grep '^BODY:' '$tmp/ping.log' | grep -qF 'manifest sha256 $msum'"
check "the database password does not reach curl" sh -c "grep -qx 'PGPASSWORD: absent' '$tmp/ping.log' && ! grep -q 'PGPASSWORD: present' '$tmp/ping.log'"

# The restore check has teeth: a restore that loses one row must stop the
# backup before anything is encrypted or uploaded.
real_pg_restore=$(command -v pg_restore)
cat >"$tmp/fault/pg_restore" <<EOF
#!/bin/sh
# The real pg_restore, then one row lost in the throwaway server's copy.
$real_pg_restore "\$@" || exit \$?
case " \$* " in *" -d verify "*) psql -X -q -d verify -c 'DELETE FROM river.river_job WHERE id = 7' ;; esac
EOF
chmod 755 "$tmp/fault/pg_restore"
: >"$tmp/ping.log"
remote_before=$(find "$R" -mindepth 1 -maxdepth 1 | wc -l)
run_backup "$tmp/b0.log" PATH="$tmp/fault:$tmp/fake:$PATH" -- >/dev/null && rc=0 || rc=$?
ping_urls
check "a restore that loses a row fails the backup" sh -c "[ $rc != 0 ] && grep -qF 'row counts differ from the source' '$tmp/b0.log' && grep -qF 'river.river_job	22' '$tmp/b0.log'"
check "... before anything is uploaded, and pings /fail" sh -c "[ \"\$(find '$R' -mindepth 1 -maxdepth 1 | wc -l)\" = $remote_before ] && [ \"\$(tail -n 1 '$tmp/ping.urls')\" = 'url = \"https://ping.invalid/abc/fail\"' ]"

# No personal data in the failure ping: a restore error whose detail carries a
# row's value (a real PostgreSQL error, from a duplicate key) stays in the
# journal and is not sent.
mkdir -p "$tmp/fault-pii"
cat >"$tmp/fault-pii/pg_restore" <<EOF
#!/bin/sh
$real_pg_restore "\$@" || exit \$?
case " \$* " in *" -d verify "*) psql -X -q -v ON_ERROR_STOP=1 -d verify -c "INSERT INTO \"User\" (email) VALUES ('user1@example.com')" || exit 1 ;; esac
EOF
chmod 755 "$tmp/fault-pii/pg_restore"
: >"$tmp/ping.log"
run_backup "$tmp/b11.log" PATH="$tmp/fault-pii:$tmp/fake:$PATH" -- >/dev/null && rc=0 || rc=$?
ping_urls
check "a restore error with a row's value fails the backup, the value is in the journal" sh -c "[ $rc != 0 ] && grep -qF 'user1@example.com' '$tmp/b11.log' && grep -qF 'Backup FAILED' '$tmp/ping.log'"
check "... and the failure ping does not carry it" lacks "$tmp/ping.log" "user1@example.com"

# The stored copy's checksum is really compared: rclone reading back changed
# bytes fails the backup; a manifest that fails its read-back never stands as
# a complete backup on the remote.
real_rclone=$(command -v rclone)
mkdir -p "$tmp/fault-rclone"
cat >"$tmp/fault-rclone/rclone" <<EOF
#!/bin/sh
# The real rclone, except that "cat" of a path matching \$CORRUPT returns
# its bytes with the first one changed.
last=
for a in "\$@"; do last=\$a; done
case " \$* " in
  *" cat "*)
    case "\$last" in
      \$CORRUPT) printf X; $real_rclone "\$@" | tail -c +2; exit 0 ;;
    esac
    ;;
esac
exec $real_rclone "\$@"
EOF
chmod 755 "$tmp/fault-rclone/rclone"
R2=$tmp/remote-readback/test
run_backup "$tmp/b12.log" PATH="$tmp/fault-rclone:$tmp/fake:$PATH" CORRUPT='*/db.dump.age' LOOKLY_BACKUP_REMOTE="$R2" -- >/dev/null && rc=0 || rc=$?
check "a stored file that reads back changed fails the backup" refused "$rc" "$tmp/b12.log" "the uploaded db.dump.age differs from the local file"
run_backup "$tmp/b13.log" PATH="$tmp/fault-rclone:$tmp/fake:$PATH" CORRUPT='*/manifest.txt*' LOOKLY_BACKUP_REMOTE="$R2" -- >/dev/null && rc=0 || rc=$?
check "a manifest that reads back changed fails the backup" refused "$rc" "$tmp/b13.log" "differs from the local file"
check "... and leaves no manifest.txt: prune sees an unfinished folder" test "$(manifests "$tmp/remote-readback")" = 0

# The bucket's secret reaches rclone only: pg_dump (here a fake that records
# its environment, then stops the run) never sees it.
mkdir -p "$tmp/fault-env"
cat >"$tmp/fault-env/pg_dump" <<'EOF'
#!/bin/sh
if [ -n "${LOOKLY_BACKUP_S3_SECRET_ACCESS_KEY+set}" ]; then echo present; else echo absent; fi >"$ENV_LOG"
exit 1
EOF
chmod 755 "$tmp/fault-env/pg_dump"
run_backup "$tmp/b16.log" PATH="$tmp/fault-env:$tmp/fake:$PATH" ENV_LOG="$tmp/env.log" LOOKLY_BACKUP_REMOTE=offsite:bucket-test/test \
  LOOKLY_BACKUP_S3_ENDPOINT=https://127.0.0.1:9 LOOKLY_BACKUP_S3_ACCESS_KEY_ID=test-id LOOKLY_BACKUP_S3_SECRET_ACCESS_KEY=test-secret-value -- >/dev/null && rc=0 || rc=$?
check "the bucket's secret is not in the PostgreSQL programs' environment" sh -c "[ $rc != 0 ] && [ \"\$(cat '$tmp/env.log')\" = absent ]"

echo "== decrypt and restore with either key"
restore_local "$tmp/d1.log" -- --drill --identity "$tmp/keys/k1" && rc=0 || rc=$?
check "drill with key 1 (owner) passes: rows and images match" sh -c "[ $rc = 0 ] && grep -qF 'DRILL PASSED: $id' '$tmp/d1.log'"
check "the drill shows the manifest's sha256 for comparison" has "$tmp/d1.log" "manifest sha256 $msum"
restore_local "$tmp/d2.log" -- --drill --identity - <"$tmp/keys/k2" && rc=0 || rc=$?
check "drill with key 2 (escrow), read from standard input, passes" sh -c "[ $rc = 0 ] && grep -qF 'DRILL PASSED: $id' '$tmp/d2.log'"
check "drills.log records both drills with each key's public key" sh -c "grep -c 'drill	$id	PASS' '$tmp/local/drills.log' | grep -qx 2 && grep -qF '$pub1' '$tmp/local/drills.log' && grep -qF '$pub2' '$tmp/local/drills.log'"
# Independently of restore.sh: key 2, age and pg_restore by hand.
createdb "${prefix}_k2"
age -d -i "$tmp/keys/k2" -o "$tmp/k2.dump" "$R/$id/db.dump.age" && rc=0 || rc=$?
check "age decrypts the dump with key 2" test "$rc" = 0
pg_restore --no-owner --no-acl --exit-on-error -d "${prefix}_k2" "$tmp/k2.dump" 2>"$tmp/k2.log" || true
for t in '"User"' '"WardrobeItem"' 'river.river_job' 'cache'; do
  want=$(sql "$src" "SELECT count(*) FROM $t")
  got=$(sql "${prefix}_k2" "SELECT count(*) FROM $t" || echo none)
  check "key 2 restore by hand: $t has $want rows" test "$want" = "$got"
done
mkdir "$tmp/k2-uploads"
check "the images decrypted with key 2 are the originals, byte for byte" sh -c \
  "age -d -i '$tmp/keys/k2' '$R/$id/uploads.tar.gz.age' | tar -xzf - -C '$tmp/k2-uploads' && diff -r '$tmp/uploads' '$tmp/k2-uploads'"
# The drill on the owner's own computer, exactly as docs/deploy/backups.md
# shows it: the downloaded folder mounted at /backup, the key on standard input.
mkdir -p "$tmp/mnt"
cp -R "$tmp/local/$id" "$tmp/mnt/backup"
restore_local "$tmp/d7.log" -- --drill --identity - --source "$tmp/mnt/backup" <"$tmp/keys/k1" && rc=0 || rc=$?
check "the own-computer drill (folder mounted as /backup) passes, the id read from the manifest" sh -c "[ $rc = 0 ] && grep -qF 'DRILL PASSED: $id' '$tmp/d7.log'"
restore_local "$tmp/d8.log" -- --drill --identity "$tmp/keys/k1" --source "$tmp/mnt/backup" --id 20200101T000000Z-daily && rc=0 || rc=$?
check "--id that differs from the folder's manifest is refused" refused "$rc" "$tmp/d8.log" "the manifest belongs to another backup"

echo "== a wrong key, a changed file"
check "age refuses a key that is not a recipient" fails age -d -i "$tmp/keys/k3" -o /dev/null "$R/$id/db.dump.age"
restore_local "$tmp/d3.log" -- --drill --identity "$tmp/keys/k3" && rc=0 || rc=$?
check "the drill refuses the wrong key" refused "$rc" "$tmp/d3.log" "this key cannot open the backup"
cp -R "$tmp/remote" "$tmp/remote-tampered"
f=$tmp/remote-tampered/test/$id/db.dump.age
off=$(($(stat -c %s "$f") / 2))
byte=$(od -An -tu1 -j "$off" -N 1 "$f" | tr -d ' ')
# shellcheck disable=SC2059 # the format is the octal escape of the new byte
printf "$(printf '\\%03o' $(((byte + 1) % 256)))" | dd of="$f" bs=1 seek="$off" conv=notrunc 2>/dev/null
check "the tampered copy differs from the original in one byte" sh -c "[ \"\$(cmp -l '$R/$id/db.dump.age' '$f' | wc -l)\" = 1 ]"
restore_local "$tmp/d4.log" LOOKLY_BACKUP_REMOTE="$tmp/remote-tampered/test" -- --drill --identity "$tmp/keys/k1" && rc=0 || rc=$?
check "a changed byte fails the checksum, before decryption" refused "$rc" "$tmp/d4.log" "CHECKSUM MISMATCH: db.dump.age"
check "refused drills are not recorded as passed" test "$(grep -c '	PASS	' "$tmp/local/drills.log")" = 3
cp -R "$tmp/remote" "$tmp/remote-manifest"
awk -F '\t' -v OFS='\t' '$1 == "rows" && $2 == "public.cache" { $3 = 6 } { print }' "$R/$id/manifest.txt" \
  >"$tmp/remote-manifest/test/$id/manifest.txt"
restore_local "$tmp/d6.log" LOOKLY_BACKUP_REMOTE="$tmp/remote-manifest/test" -- --drill --identity "$tmp/keys/k1" && rc=0 || rc=$?
check "the drill compares row counts: a manifest saying 6 rows for 5 fails it" refused "$rc" "$tmp/d6.log" "DRILL FAILED: the restored row counts differ"
restore_local "$tmp/d5.log" -- --drill --identity "$tmp/keys/k1" --source "$tmp/local/$id" && rc=0 || rc=$?
check "a drill from a folder (--source) passes" sh -c "[ $rc = 0 ] && grep -qF 'DRILL PASSED' '$tmp/d5.log'"
cp -R "$tmp/remote" "$tmp/remote-future"
mkdir -p "$tmp/remote-future/test/20270301T221500Z-daily"
echo junk >"$tmp/remote-future/test/20270301T221500Z-daily/manifest.txt"
restore_local "$tmp/d11.log" LOOKLY_BACKUP_REMOTE="$tmp/remote-future/test" -- --drill --identity "$tmp/keys/k1" && rc=0 || rc=$?
check "the drill's 'newest' skips a folder dated in the future" sh -c "[ $rc = 0 ] && grep -qF 'DRILL PASSED: $id' '$tmp/d11.log' && grep -qF 'skipping 20270301T221500Z-daily' '$tmp/d11.log'"
restore_local "$tmp/d9.log" LOOKLY_BACKUP_REMOTE="$tmp/nowhere/test" -- --drill --identity "$tmp/keys/k1" && rc=0 || rc=$?
check "a remote that cannot be listed is an error, not 'no backup'" refused "$rc" "$tmp/d9.log" "cannot list $tmp/nowhere/test"

echo "== failures refuse and ping /fail"
: >"$tmp/ping.log"
touch "$tmp/blocker" # a file where the remote's parent directory should be
local_list() { find "$tmp/local" -mindepth 1 -maxdepth 1 | sed 's|.*/||' | sort; }
before=$(local_list)
run_backup "$tmp/b2.log" LOOKLY_BACKUP_REMOTE="$tmp/blocker/test" -- >/dev/null && rc=0 || rc=$?
ping_urls
check "a failed upload exits non-zero and says so" refused "$rc" "$tmp/b2.log" "the upload of db.dump.age"
check "a failed upload sends the failure ping" last_ping_is /fail
check "the failure ping carries the script's log" has "$tmp/ping.log" "Backup FAILED"
check "a failed upload leaves no local backup folder" test "$(local_list)" = "$before"

: >"$tmp/ping.log"
run_backup "$tmp/b3.log" LOOKLY_BACKUP_AGE_RECIPIENTS= -- >/dev/null && rc=0 || rc=$?
ping_urls
check "no recipients: refused" refused "$rc" "$tmp/b3.log" "needs two different age public keys"
check "no recipients: the failure ping is sent" last_ping_is /fail
check "no recipients: no backup folder" test "$(local_list)" = "$before"
run_backup "$tmp/b4.log" LOOKLY_BACKUP_AGE_RECIPIENTS="$pub1" -- >/dev/null && rc=0 || rc=$?
check "one recipient: refused (two keys, D3)" refused "$rc" "$tmp/b4.log" "found 1"
run_backup "$tmp/b5.log" LOOKLY_BACKUP_AGE_RECIPIENTS="$pub1 $secret1" -- >/dev/null && rc=0 || rc=$?
check "a private key among the recipients: refused" refused "$rc" "$tmp/b5.log" "holds a PRIVATE key"
check "the private key is not in the log" lacks "$tmp/b5.log" "$secret1"
check "the private key is not in the failure ping" lacks "$tmp/ping.log" "$secret1"
run_backup "$tmp/b9.log" LOOKLY_BACKUP_AGE_RECIPIENTS="$pub1 $classic1" -- >/dev/null && rc=0 || rc=$?
check "a post-quantum and a classic key together: refused" refused "$rc" "$tmp/b9.log" "mixes post-quantum"
run_backup "$tmp/b6.log" LOOKLY_BACKUP_REMOTE= -- >/dev/null && rc=0 || rc=$?
check "no remote: refused" refused "$rc" "$tmp/b6.log" "LOOKLY_BACKUP_REMOTE is empty"
run_backup "$tmp/b7.log" LOOKLY_BACKUP_REMOTE=offsite:bucket/test -- >/dev/null && rc=0 || rc=$?
check "the bucket without its S3 settings: refused" refused "$rc" "$tmp/b7.log" "LOOKLY_BACKUP_S3_ENDPOINT is empty"
run_backup "$tmp/b14.log" LOOKLY_BACKUP_REMOTE="$tmp/remote/production" -- >/dev/null && rc=0 || rc=$?
check "a remote path of another environment: refused (backup)" refused "$rc" "$tmp/b14.log" "must end in /test"
run_backup "$tmp/b17.log" LOOKLY_BACKUP_REMOTE="$tmp/remote/xtest" -- >/dev/null && rc=0 || rc=$?
check "a remote path that only ends in the environment's letters (/xtest): refused" refused "$rc" "$tmp/b17.log" "must end in /test"
run_backup "$tmp/b15.log" LOOKLY_ENV= -- >/dev/null && rc=0 || rc=$?
check "no LOOKLY_ENV: refused (backup)" refused "$rc" "$tmp/b15.log" "LOOKLY_ENV"
run_backup "$tmp/b8.log" -- --reason weekly >/dev/null && rc=0 || rc=$?
check "an unknown reason: refused with the usage (exit 2)" sh -c "[ $rc = 2 ] && grep -qF 'usage: backup.sh' '$tmp/b8.log'"
rc=0
cid=$(run_backup "$tmp/b10.log" LOOKLY_BACKUP_AGE_RECIPIENTS="$classic1,$classic2" LOOKLY_BACKUP_REMOTE="$tmp/remote-classic/test" -- --reason pre-deploy) || rc=$?
check "two classic keys work too: a pre-deploy backup decrypts with the second" sh -c \
  "[ $rc = 0 ] && age -d -i '$tmp/keys/c2' -o /dev/null '$tmp/remote-classic/test/$cid/db.dump.age' && ! age -d -i '$tmp/keys/k1' -o /dev/null '$tmp/remote-classic/test/$cid/db.dump.age'"

echo "== prune (fixed dates)"
mk() { # mk <remote> <id> [unfinished]
  mkdir -p "$1/$2"
  echo data >"$1/$2/db.dump.age"
  [[ ${3:-} == unfinished ]] || echo manifest >"$1/$2/manifest.txt"
}
prune() { env LOOKLY_ENV=test "$here/prune.sh" "$@"; }
pr=$tmp/prune-remote/test
d=$(date -u -d '2026-06-15 22:15:00' +%s)
end=$(date -u -d '2026-12-24 22:15:00' +%s)
while ((d <= end)); do
  mk "$pr" "$(date -u -d "@$d" +%Y%m%dT%H%M%SZ)-daily"
  d=$((d + 86400))
done
mk "$pr" 20261224T100000Z-daily
mk "$pr" 20261201T100000Z-pre-deploy
mk "$pr" 20261125T120000Z-pre-deploy
mk "$pr" 20261120T100000Z-pre-deploy
mk "$pr" 20261225T080000Z-daily unfinished
mk "$pr" 20261220T101010Z-daily unfinished
mk "$pr" 20270301T221500Z-daily # dated in the future: a wrong clock or a planted folder
mkdir -p "$pr/notes" && echo keep >"$pr/notes/README"
cat >"$tmp/keep.expected" <<'EOF'
20260731T221500Z-daily
20260831T221500Z-daily
20260930T221500Z-daily
20261031T221500Z-daily
20261125T120000Z-pre-deploy
20261130T221500Z-daily
20261201T100000Z-pre-deploy
20261206T221500Z-daily
20261213T221500Z-daily
20261218T221500Z-daily
20261219T221500Z-daily
20261220T221500Z-daily
20261221T221500Z-daily
20261222T221500Z-daily
20261223T221500Z-daily
20261224T221500Z-daily
20261225T080000Z-daily
EOF
total=$(find "$pr" -mindepth 1 -maxdepth 1 -name '2026*' | wc -l)
LOOKLY_BACKUP_REMOTE=$pr prune --dry-run --now '2026-12-25 12:00:00' >"$tmp/prune.out" 2>"$tmp/prune.log" && rc=0 || rc=$?
awk '$1 == "keep" { print $2 }' "$tmp/prune.out" | sort >"$tmp/keep.got"
check "prune --dry-run exits 0" test "$rc" = 0
check "prune keeps exactly 7 daily + 4 weekly + 6 monthly, pre-deploy 30 days, the unfinished recent" same "$tmp/keep.expected" "$tmp/keep.got"
check "prune deletes every other backup ($((total - 17)))" test "$(grep -c '^delete ' "$tmp/prune.out")" = $((total - 17))
check "the newest complete backup is kept as newest" grep -qx 'keep 20261224T221500Z-daily newest,daily,weekly,monthly' "$tmp/prune.out"
check "a folder dated in the future is ignored: neither counted, kept nor deleted" sh -c \
  "grep -qx 'ignore 20270301T221500Z-daily dated-in-the-future' '$tmp/prune.out' && [ \"\$(grep -c 20270301 '$tmp/prune.out')\" = 1 ]"
check "a pre-deploy backup exactly 30 days old is kept, 35 days is deleted" sh -c "grep -q '^keep 20261125T120000Z-pre-deploy' '$tmp/prune.out' && grep -qx 'delete 20261120T100000Z-pre-deploy' '$tmp/prune.out'"
check "a second backup on the same day is deleted" grep -qx 'delete 20261224T100000Z-daily' "$tmp/prune.out"
check "the 7th month back is deleted" grep -qx 'delete 20260630T221500Z-daily' "$tmp/prune.out"
check "an unfinished folder older than 2 days is deleted" grep -qx 'delete 20261220T101010Z-daily' "$tmp/prune.out"
check "the dry run deleted nothing" test "$(find "$pr" -mindepth 1 -maxdepth 1 -name '2026*' | wc -l)" = "$total"
LOOKLY_BACKUP_REMOTE=$pr prune --now '2026-12-25 12:00:00' >/dev/null 2>"$tmp/prune2.log" && rc=0 || rc=$?
find "$pr" -mindepth 1 -maxdepth 1 -name '2026*' | sed 's|.*/||' | sort >"$tmp/left.got"
check "prune deletes them for real: exactly the kept set is left" sh -c "[ $rc = 0 ] && diff '$tmp/keep.expected' '$tmp/left.got'"
check "prune leaves folders that are not backups, and future ones, alone" sh -c "[ -f '$pr/notes/README' ] && [ -f '$pr/20270301T221500Z-daily/manifest.txt' ]"
pr2=$tmp/prune-remote-2/test
mk "$pr2" 20261001T100000Z-pre-deploy
mk "$pr2" 20260901T100000Z-pre-deploy
mk "$pr2" 20261002T100000Z-daily unfinished
LOOKLY_BACKUP_REMOTE=$pr2 prune --now '2026-12-25 12:00:00' >"$tmp/prune3.out" 2>/dev/null && rc=0 || rc=$?
check "never deletes the newest complete backup, even an expired pre-deploy one" sh -c "[ $rc = 0 ] && [ -f '$pr2/20261001T100000Z-pre-deploy/manifest.txt' ] && [ ! -e '$pr2/20260901T100000Z-pre-deploy' ] && [ ! -e '$pr2/20261002T100000Z-daily' ]"
LOOKLY_BACKUP_REMOTE=$pr2 LOOKLY_BACKUP_KEEP_DAILY=0 prune --dry-run >/dev/null 2>"$tmp/prune4.log" && rc=0 || rc=$?
check "prune refuses a bad retention setting" refused "$rc" "$tmp/prune4.log" "LOOKLY_BACKUP_KEEP_DAILY must be a whole number"
env LOOKLY_ENV=production LOOKLY_BACKUP_REMOTE="$pr2" "$here/prune.sh" --dry-run >/dev/null 2>"$tmp/prune5.log" && rc=0 || rc=$?
check "a remote path of another environment: refused (prune)" refused "$rc" "$tmp/prune5.log" "must end in /production"
restore_local "$tmp/d10.log" LOOKLY_ENV=production -- --drill --identity "$tmp/keys/k1" && rc=0 || rc=$?
check "a remote path of another environment: refused (restore)" refused "$rc" "$tmp/d10.log" "must end in /production"

echo "== live restore: the steps on the server"
cat >"$tmp/fake/compose" <<'EOF'
#!/bin/sh
# Records each call; the standard input of a run is kept to check the key's path.
n=$(($(wc -l <"$COMPOSE_LOG" 2>/dev/null || echo 0) + 1))
printf '%s\n' "$*" >>"$COMPOSE_LOG"
case "$*" in
  run*) cat >"$COMPOSE_LOG.stdin.$n" ;;
esac
case "$*" in
  *--check*) [ -z "$COMPOSE_FAIL_CHECK" ] || exit 1 ;;
  *backup.sh*) [ -z "$COMPOSE_FAIL_BACKUP" ] || exit 1 ;;
  *--live*) [ -z "$COMPOSE_FAIL_RESTORE" ] || exit 1 ;;
esac
exit 0
EOF
chmod 755 "$tmp/fake/compose"
host_restore() { # host_restore <log> [VAR=value...] -- <restore.sh arguments>
  local log=$1
  shift
  local vars=()
  while [[ $1 != -- ]]; do vars+=("$1"); shift; done
  shift
  rm -f "$tmp/compose.log"*
  env LOOKLY_COMPOSE="$tmp/fake/compose" COMPOSE_LOG="$tmp/compose.log" COMPOSE_FAIL_CHECK= COMPOSE_FAIL_BACKUP= \
    COMPOSE_FAIL_RESTORE= LOOKLY_SERVER_ENV="$tmp/server-staging.env" "${vars[@]}" "$here/restore.sh" "$@" 2>"$log" </dev/null
}
# The server's settings name the environment, whose Compose project names the
# uploads volume (deploy/stack.sh): atlas on staging, lookly-production in production.
printf 'ATLAS_DOMAIN=staging.example.com\nLOOKLY_ENV=staging\n' >"$tmp/server-staging.env"
printf 'ATLAS_DOMAIN=lookly.example.com\nLOOKLY_ENV=production\n' >"$tmp/server-production.env"
printf 'LOOKLY_ENV=development\n' >"$tmp/server-development.env"
check_run="run --rm -T --build backup restore.sh --local --live --i-have-owner-approval --check --identity - --id $id"
host_restore "$tmp/l1.log" -- --live --identity "$tmp/keys/k1" --id "$id" && rc=0 || rc=$?
check "live restore without --i-have-owner-approval: refused (exit 2)" sh -c "[ $rc = 2 ] && grep -qF 'REFUSED' '$tmp/l1.log'"
check "the refusal changed nothing: no service stopped, no Compose call" test ! -e "$tmp/compose.log"
restore_local "$tmp/l2.log" -- --live --identity "$tmp/keys/k1" --id "$id" && rc=0 || rc=$?
check "the same refusal with --local" sh -c "[ $rc = 2 ] && grep -qF 'REFUSED' '$tmp/l2.log'"
host_restore "$tmp/l3.log" -- --live --i-have-owner-approval --identity "$tmp/keys/k1" && rc=0 || rc=$?
check "a live restore needs --id (never 'the newest', which is the fresh backup)" sh -c "[ $rc != 0 ] && grep -qF 'needs --id' '$tmp/l3.log' && [ ! -e '$tmp/compose.log' ]"
host_restore "$tmp/l4.log" -- --live --i-have-owner-approval --identity "$tmp/keys/k1" --id "$id" && rc=0 || rc=$?
printf '%s\n' "$check_run" "stop api worker" "run --rm -T --build backup backup.sh --reason pre-restore" \
  "run --rm -T --build -v atlas_uploads:/restore-uploads backup restore.sh --local --live --i-have-owner-approval --uploads-dir /restore-uploads --identity - --id $id" \
  "up -d api worker" >"$tmp/compose.expected"
check "approved: check, stop api and worker, fresh backup, restore, start again, in this order" sh -c "[ $rc = 0 ] && diff '$tmp/compose.expected' '$tmp/compose.log'"
check "the key reaches the check and the restore through standard input only" sh -c \
  "[ \"\$(cat '$tmp/compose.log.stdin.1')\" = '$secret1' ] && [ \"\$(cat '$tmp/compose.log.stdin.4')\" = '$secret1' ] && ! grep -qF '$secret1' '$tmp/compose.log'"
host_restore "$tmp/l8.log" COMPOSE_FAIL_CHECK=1 -- --live --i-have-owner-approval --identity "$tmp/keys/k1" --id "$id" && rc=0 || rc=$?
check "a refused check (wrong environment, key, checksum) stops nothing" sh -c "[ $rc != 0 ] && [ \"\$(cat '$tmp/compose.log')\" = '$check_run' ]"
host_restore "$tmp/l5.log" COMPOSE_FAIL_BACKUP=1 -- --live --i-have-owner-approval --identity "$tmp/keys/k1" --id "$id" && rc=0 || rc=$?
printf '%s\n' "$check_run" "stop api worker" "run --rm -T --build backup backup.sh --reason pre-restore" "up -d api worker" >"$tmp/compose.expected"
check "approved but the fresh backup fails: nothing restored, services started again" sh -c "[ $rc != 0 ] && diff '$tmp/compose.expected' '$tmp/compose.log'"
host_restore "$tmp/l9.log" COMPOSE_FAIL_RESTORE=1 -- --live --i-have-owner-approval --identity "$tmp/keys/k1" --id "$id" && rc=0 || rc=$?
check "a failed restore says the app is down and how to start it" sh -c \
  "[ $rc != 0 ] && grep -qF 'STOPPED' '$tmp/l9.log' && grep -qF 'sudo deploy/compose.sh up -d api worker' '$tmp/l9.log' && ! grep -qx 'up -d api worker' '$tmp/compose.log'"
host_restore "$tmp/l10.log" LOOKLY_SERVER_ENV="$tmp/server-production.env" -- --live --i-have-owner-approval --identity "$tmp/keys/k1" --id "$id" && rc=0 || rc=$?
check "in production the images go back into production's uploads volume" sh -c \
  "[ $rc = 0 ] && grep -qxF 'run --rm -T --build -v lookly-production_uploads:/restore-uploads backup restore.sh --local --live --i-have-owner-approval --uploads-dir /restore-uploads --identity - --id $id' '$tmp/compose.log' && ! grep -qF atlas_uploads '$tmp/compose.log'"
for bad in development missing; do
  host_restore "$tmp/l11.log" LOOKLY_SERVER_ENV="$tmp/server-$bad.env" -- --live --i-have-owner-approval --identity "$tmp/keys/k1" --id "$id" && rc=0 || rc=$?
  check "server settings that name no server environment ($bad): refused, nothing stopped" sh -c "[ $rc != 0 ] && [ ! -e '$tmp/compose.log' ]"
done

# One thing at a time: a deployment or a backup holds the deploy lock.
exec 8>"$tmp/deploy.lock"
flock -n 8
host_restore "$tmp/l15.log" LOOKLY_DEPLOY_LOCK="$tmp/deploy.lock" -- --live --i-have-owner-approval --identity "$tmp/keys/k1" --id "$id" && rc=0 || rc=$?
check "the deploy lock held by a deployment or a backup: refused, nothing stopped" sh -c \
  "[ $rc != 0 ] && grep -qF 'a deployment or a backup is running' '$tmp/l15.log' && [ ! -e '$tmp/compose.log' ]"
exec 8>&-
host_restore "$tmp/l16.log" LOOKLY_DEPLOY_LOCK="$tmp/deploy.lock" -- --live --i-have-owner-approval --identity "$tmp/keys/k1" --id "$id" && rc=0 || rc=$?
check "the lock free again: the restore runs" sh -c "[ $rc = 0 ] && [ \"\$(wc -l <'$tmp/compose.log')\" = 5 ]"

echo "== live restore: the database"
createdb "$live"
psql -X -q -v ON_ERROR_STOP=1 -d "$live" <<'SQL'
CREATE TABLE "User" (id bigserial PRIMARY KEY, email text NOT NULL UNIQUE, created timestamptz DEFAULT now());
INSERT INTO "User" (email) VALUES ('changed@example.com');
-- Newer than the backup: migration 22's tables, one of them pointing at "User".
CREATE TABLE newer_with_fk (id int PRIMARY KEY, "userId" bigint REFERENCES "User" (id));
INSERT INTO newer_with_fk VALUES (1, 1);
CREATE TABLE newer_plain (id int);
CREATE SCHEMA newer_schema;
CREATE TABLE newer_schema.t (id int);
CREATE TABLE goose_db_version (id serial PRIMARY KEY, version_id bigint NOT NULL,
  is_applied boolean NOT NULL, tstamp timestamp DEFAULT now());
INSERT INTO goose_db_version (version_id, is_applied) SELECT g, true FROM generate_series(1, 22) g;
SQL
mkdir -p "$tmp/live-uploads"
echo junk >"$tmp/live-uploads/junk.webp"
unchanged() { [[ $(sql "$live" "SELECT email FROM \"User\"") == changed@example.com && $(sql "$live" "SELECT max(version_id) FROM goose_db_version") == 22 ]]; }
live_restore() { # live_restore <log> [VAR=value...] -- [more restore.sh arguments]
  local log=$1
  shift
  local vars=()
  while [[ $1 != -- ]]; do vars+=("$1"); shift; done
  shift
  restore_local "$log" PGDATABASE="$live" PGPASSWORD="${PGPASSWORD:-not-needed-here}" "${vars[@]}" -- \
    --live --i-have-owner-approval --identity "$tmp/keys/k2" --id "$id" --uploads-dir "$tmp/live-uploads" "$@"
}
live_restore "$tmp/l6.log" LOOKLY_ENV=production LOOKLY_BACKUP_REMOTE="$tmp/remote/production" -- --source "$tmp/local/$id" && rc=0 || rc=$?
check "a backup of another environment is refused" refused "$rc" "$tmp/l6.log" "this backup is from 'test'"
check "... and changed nothing" unchanged
live_restore "$tmp/l10.log" LOOKLY_ENV= -- --source "$tmp/local/$id" && rc=0 || rc=$?
check "a live restore without LOOKLY_ENV is refused" refused "$rc" "$tmp/l10.log" "LOOKLY_ENV is not set"
mkdir -p "$tmp/unknown-env"
cp "$tmp/local/$id/"* "$tmp/unknown-env/"
awk -F '\t' -v OFS='\t' '$1 == "env" { $2 = "unknown" } { print }' "$tmp/local/$id/manifest.txt" >"$tmp/unknown-env/manifest.txt"
live_restore "$tmp/l11.log" -- --source "$tmp/unknown-env" && rc=0 || rc=$?
check "a backup whose environment is unknown is refused" refused "$rc" "$tmp/l11.log" "this backup is from 'unknown'"
live_restore "$tmp/l12.log" -- --check && rc=0 || rc=$?
check "--check passes the checks and changes nothing" sh -c "[ $rc = 0 ] && grep -qF 'checks passed' '$tmp/l12.log'"
check "... nothing changed" unchanged
# pg_restore fakes for the live restore: the real one writes the backup's SQL
# to the file after -f, then the fake changes that file.
fake_pg_restore() { # fake_pg_restore <dir> <shell lines run on "$out" after the real pg_restore>
  mkdir -p "$1"
  cat >"$1/pg_restore" <<EOF
#!/bin/sh
out=; prev=
for a in "\$@"; do [ "\$prev" = -f ] && out=\$a; prev=\$a; done
$real_pg_restore "\$@" || exit \$?
[ -n "\$out" ] || exit 0
$2
EOF
  chmod 755 "$1/pg_restore"
}
# cut_after <COPY line start> <exit code>: the file ends 3 rows into that
# table's COPY block, as when pg_restore dies there.
cut_after() { printf '%s\n' "awk -v pat='^COPY $1 ' '{ print } \$0 ~ pat { n = 1 } n && ++m > 3 { exit }' \"\$out\" >\"\$out.cut\" && mv \"\$out.cut\" \"\$out\"" "exit $2"; }
fake_pg_restore "$tmp/fault-extra" "echo 'CREATE TABLE public.sneaky_extra (id int);' >>\"\$out\""
live_restore "$tmp/l13.log" PATH="$tmp/fault-extra:$PATH" -- && rc=0 || rc=$?
check "an extra table after the restore fails it" refused "$rc" "$tmp/l13.log" "sneaky_extra"
check "... and rolls it all back: the data from before is still there" unchanged
fake_pg_restore "$tmp/fault-cut1" "$(cut_after public.notes 1)"
live_restore "$tmp/l17.log" PATH="$tmp/fault-cut1:$PATH" -- && rc=0 || rc=$?
check "pg_restore dying inside the COPY of a one-column table: refused" refused "$rc" "$tmp/l17.log" "pg_restore could not write out the backup"
check "... the data from before is intact" unchanged
fake_pg_restore "$tmp/fault-cut2" "$(cut_after 'public."User"' 1)"
live_restore "$tmp/l18.log" PATH="$tmp/fault-cut2:$PATH" -- && rc=0 || rc=$?
check "pg_restore dying inside the COPY of a multi-column table: refused" refused "$rc" "$tmp/l18.log" "pg_restore could not write out the backup"
check "... the data from before is intact" unchanged
# Should pg_restore end inside a COPY block yet report success, the check
# still runs as SQL (its own file) and rolls the restore back.
fake_pg_restore "$tmp/fault-cut0" "$(cut_after public.notes 0 | sed '$d')
printf '%s\\n' '-- PostgreSQL database dump complete' >>\"\$out\""
live_restore "$tmp/l19.log" PATH="$tmp/fault-cut0:$PATH" -- && rc=0 || rc=$?
check "a backup's SQL that ends inside a COPY block, reported as fine: rolled back by the check" sh -c \
  "[ $rc != 0 ] && grep -qF 'the restored database differs from the backup' '$tmp/l19.log' && grep -qF 'rolled back' '$tmp/l19.log'"
check "... the data from before is intact, no SQL lines stored as rows" unchanged
# A file cut short after the data (the constraints and indexes lost), yet
# reported as fine: refused before psql runs, as its tables and row counts
# alone would pass the check.
fake_pg_restore "$tmp/fault-nopost" "awk '/; Type: CONSTRAINT;/ { exit } { print }' \"\$out\" >\"\$out.cut\" && mv \"\$out.cut\" \"\$out\""
live_restore "$tmp/l21.log" PATH="$tmp/fault-nopost:$PATH" -- && rc=0 || rc=$?
check "a backup's SQL cut short after the data, reported as fine: refused" refused "$rc" "$tmp/l21.log" "the backup's SQL is incomplete"
check "... the data from before is intact" unchanged
# A session left idle in a transaction, holding a table: the restore gives up
# after its lock timeout instead of hanging, and changes nothing.
mkfifo "$tmp/holder.sql"
psql -X -q -d "$live" -f "$tmp/holder.sql" >"$tmp/holder.log" 2>&1 &
holder=$!
exec 7>"$tmp/holder.sql"
printf '%s\n' 'BEGIN;' 'LOCK TABLE "User" IN ACCESS SHARE MODE;' >&7
for _ in $(seq 1 50); do
  [[ $(sql "$live" "SELECT count(*) FROM pg_stat_activity WHERE datname = '$live' AND state = 'idle in transaction'") == 1 ]] && break
  sleep 0.2
done
start=$(date +%s)
live_restore "$tmp/l20.log" LOOKLY_RESTORE_LOCK_TIMEOUT=1s -- && rc=0 || rc=$?
took=$(($(date +%s) - start))
check "a table held by an idle transaction: the restore stops at its lock timeout" sh -c \
  "[ $rc != 0 ] && grep -qF 'lock timeout' '$tmp/l20.log' && [ $took -lt 30 ]"
check "... the data from before is intact" unchanged
printf '%s\n' 'COMMIT;' >&7
exec 7>&-
wait "$holder" || true
live_restore "$tmp/l7.log" -- && rc=0 || rc=$?
check "approved live restore over newer tables (one with a foreign key) succeeds" sh -c "[ $rc = 0 ] && grep -qF 'Live restore of $id done' '$tmp/l7.log'"
check "the newer tables and schema are gone" test "$(sql "$live" "SELECT to_regclass('newer_with_fk') IS NULL AND to_regclass('newer_plain') IS NULL AND to_regnamespace('newer_schema') IS NULL")" = t
check "goose's version is the backup's (21), so the next migrate runs 22 again" test "$(sql "$live" "SELECT max(version_id) || '/' || count(*) FROM goose_db_version")" = 21/21
psql -X -A -t -d "$live" -c "SELECT t FROM (SELECT format('%I.%I', schemaname, tablename) AS t FROM pg_tables WHERE schemaname NOT IN ('pg_catalog', 'information_schema')) r ORDER BY t COLLATE \"C\"" >"$tmp/live.tables" 2>&1 || true
check "the live tables are exactly the backup's" same "$tmp/tables.expected" "$tmp/live.tables"
psql -X -A -t -F $'\t' -d "$live" -c "SELECT 'public.\"User\"', count(*) FROM \"User\" UNION ALL SELECT 'public.\"WardrobeItem\"', count(*) FROM \"WardrobeItem\" UNION ALL SELECT 'river.river_job', count(*) FROM river.river_job" >"$tmp/live.rows" 2>&1 || true
check "the live database has the backup's rows" sh -c "printf 'public.\"User\"\t57\npublic.\"WardrobeItem\"\t311\nriver.river_job\t23\n' | diff - '$tmp/live.rows'"
check "the live images are the backup's, the stray file is gone" diff -r "$tmp/uploads" "$tmp/live-uploads"

echo
echo "backup tests: $passed passed, $failed failed"
((failed == 0))
