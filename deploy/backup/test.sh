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
# needs age, age-keygen, rclone and the PostgreSQL 16 client and server programs.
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
cleanup() {
  for db in "$src" "${prefix}_k2" "${prefix}_live"; do dropdb --if-exists "$db" >/dev/null 2>&1 || true; done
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

# ── Fixtures ────────────────────────────────────────────────────────────────
mkdir -p "$tmp/keys" "$tmp/fake" "$tmp/local" "$tmp/uploads/a" "$tmp/uploads/b/c"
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
SQL
# The row counts the manifest must carry, by name in byte order.
printf '%s\t%s\n' 'public."User"' 57 'public."WardrobeItem"' 311 'public."Weird name ""quoted"""' 2 \
  public.cache 5 public.empty_table 0 river.river_job 23 >"$tmp/rows.expected"

head -c 3000 /dev/urandom >"$tmp/uploads/a/1.webp"
head -c 2000 /dev/urandom >"$tmp/uploads/a/2.webp"
head -c 1000 /dev/urandom >"$tmp/uploads/b/c/3.webp"
echo note >"$tmp/uploads/top.txt"

# The fake curl records its arguments, the configuration it reads from
# standard input (where backup.sh puts the address) and the body it posts.
cat >"$tmp/fake/curl" <<'EOF'
#!/bin/sh
{
  printf 'ARGS:'
  printf ' %s' "$@"
  printf '\n'
  cat
  for a in "$@"; do case $a in @*) printf 'BODY: '; tr '\n' ' ' <"${a#@}"; printf '\n' ;; esac; done
} >>"$PING_LOG"
EOF
chmod 755 "$tmp/fake/curl"

# A local copy older than 2 days (removed by the next backup), and a folder of
# the former plain backups (deploy/backup.sh before ADR 0021), never touched.
mkdir -p "$tmp/local/20261101T221500Z-daily" "$tmp/local/20261207T101010Z"

run_backup() { # run_backup <log> [VAR=value...] -- [backup.sh arguments]
  local log=$1
  shift
  local vars=()
  while [[ $1 != -- ]]; do vars+=("$1"); shift; done
  shift
  env PATH="$tmp/fake:$PATH" PING_LOG="$tmp/ping.log" PGDATABASE="$src" LOOKLY_ENV=test \
    LOOKLY_BACKUP_AGE_RECIPIENTS="$pub1 $pub2" LOOKLY_BACKUP_REMOTE="$tmp/remote" \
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
  env LOOKLY_BACKUP_REMOTE="$tmp/remote" LOOKLY_BACKUP_DIR="$tmp/local" LOOKLY_ENV=test "${vars[@]}" \
    "$here/restore.sh" --local "$@" 2>"$log"
}
ping_urls() { grep '^url = ' "$tmp/ping.log" >"$tmp/ping.urls" || : >"$tmp/ping.urls"; }

echo "== backup"
: >"$tmp/ping.log"
rc=0
id=$(run_backup "$tmp/b1.log" -- --reason daily) || rc=$?
ping_urls
check "backup exits 0 and prints its id" test "$rc" = 0 -a -n "$id"
[[ $id =~ ^[0-9]{8}T[0-9]{6}Z-daily$ ]] || id=20000101T000000Z-daily
check "the id is <UTC time>-daily" grep -Eqx '[0-9]{8}T[0-9]{6}Z-daily' <<<"$id"
for f in db.dump.age uploads.tar.gz.age manifest.txt; do
  check "the remote holds $f" test -s "$tmp/remote/$id/$f"
  check "the local copy holds $f" test -s "$tmp/local/$id/$f"
done
check "restore before encryption ran: a full restore into a throwaway server" has "$tmp/b1.log" "a full restore into a throwaway server, row counts of all 6 tables match"
check "pg_restore --list read the dump first" has "$tmp/b1.log" "dump entries"
awk -F '\t' '$1 == "rows" { print $2 "\t" $3 }' "$tmp/remote/$id/manifest.txt" >"$tmp/rows.manifest" || true
check "the manifest's row counts are the source's (57, 311, 2, 5, 0, 23)" same "$tmp/rows.expected" "$tmp/rows.manifest"
check "the manifest counts 4 images and 2 recipients" sh -c "grep -qx 'uploads_files	4' '$tmp/remote/$id/manifest.txt' && grep -qx 'recipients	2' '$tmp/remote/$id/manifest.txt'"
check "both files are age-encrypted" sh -c "for f in '$tmp/remote/$id/db.dump.age' '$tmp/remote/$id/uploads.tar.gz.age'; do [ \"\$(head -c 21 \"\$f\")\" = age-encryption.org/v1 ] || exit 1; done"
check "no plain dump or archive is left anywhere" test -z "$(find "$tmp/remote" "$tmp/local" -type f \( -name '*.dump' -o -name '*.tar.gz' \))"
check "the remote copy's checksum was compared" has "$tmp/b1.log" "each stored file's sha256 matches"
check "the local copy is readable by its owner only" sh -c "[ \"\$(stat -c %a '$tmp/local/$id')\" = 700 ] && [ \"\$(stat -c %a '$tmp/local/$id/db.dump.age')\" = 600 ]"
check "a local copy older than 2 days is removed" test ! -e "$tmp/local/20261101T221500Z-daily"
check "a folder that is not a backup id is kept" test -d "$tmp/local/20261207T101010Z"
check "prune ran after the backup" has "$tmp/b1.log" "prune: 1 backups on"
check "the success ping was sent once, to the address" sh -c "[ \"\$(cat '$tmp/ping.urls')\" = 'url = \"https://ping.invalid/abc\"' ]"
check "the ping address is not in any argument" sh -c "! grep '^ARGS:' '$tmp/ping.log' | grep -q 'ping.invalid'"

# The check has teeth: a restore that loses one row must stop the backup
# before anything is encrypted or uploaded.
mkdir -p "$tmp/fault"
real_pg_restore=$(command -v pg_restore)
cat >"$tmp/fault/pg_restore" <<EOF
#!/bin/sh
# The real pg_restore, then one row lost in the throwaway server's copy.
$real_pg_restore "\$@" || exit \$?
case " \$* " in *" -d verify "*) psql -X -q -d verify -c 'DELETE FROM river.river_job WHERE id = 7' ;; esac
EOF
chmod 755 "$tmp/fault/pg_restore"
: >"$tmp/ping.log"
remote_before=$(find "$tmp/remote" -mindepth 1 -maxdepth 1 | wc -l)
run_backup "$tmp/b0.log" PATH="$tmp/fault:$tmp/fake:$PATH" -- >/dev/null && rc=0 || rc=$?
ping_urls
check "a restore that loses a row fails the backup" sh -c "[ $rc != 0 ] && grep -qF 'row counts differ from the source' '$tmp/b0.log' && grep -qF 'river.river_job	22' '$tmp/b0.log'"
check "... before anything is uploaded, and pings /fail" sh -c "[ \"\$(find '$tmp/remote' -mindepth 1 -maxdepth 1 | wc -l)\" = $remote_before ] && [ \"\$(tail -n 1 '$tmp/ping.urls')\" = 'url = \"https://ping.invalid/abc/fail\"' ]"

echo "== decrypt and restore with either key"
restore_local "$tmp/d1.log" -- --drill --identity "$tmp/keys/k1" && rc=0 || rc=$?
check "drill with key 1 (owner) passes: rows and images match" sh -c "[ $rc = 0 ] && grep -qF 'DRILL PASSED: $id' '$tmp/d1.log'"
restore_local "$tmp/d2.log" -- --drill --identity - <"$tmp/keys/k2" && rc=0 || rc=$?
check "drill with key 2 (escrow), read from standard input, passes" sh -c "[ $rc = 0 ] && grep -qF 'DRILL PASSED: $id' '$tmp/d2.log'"
check "drills.log records both drills with each key's public key" sh -c "grep -c 'drill	$id	PASS' '$tmp/local/drills.log' | grep -qx 2 && grep -qF '$pub1' '$tmp/local/drills.log' && grep -qF '$pub2' '$tmp/local/drills.log'"
# Independently of restore.sh: key 2, age and pg_restore by hand.
createdb "${prefix}_k2"
age -d -i "$tmp/keys/k2" -o "$tmp/k2.dump" "$tmp/remote/$id/db.dump.age" && rc=0 || rc=$?
check "age decrypts the dump with key 2" test "$rc" = 0
pg_restore --no-owner --no-acl --exit-on-error -d "${prefix}_k2" "$tmp/k2.dump" 2>"$tmp/k2.log" || true
for t in '"User"' '"WardrobeItem"' 'river.river_job' 'cache'; do
  want=$(psql -X -A -t -d "$src" -c "SELECT count(*) FROM $t")
  got=$(psql -X -A -t -d "${prefix}_k2" -c "SELECT count(*) FROM $t" 2>/dev/null || echo none)
  check "key 2 restore by hand: $t has $want rows" test "$want" = "$got"
done
mkdir "$tmp/k2-uploads"
check "the images decrypted with key 2 are the originals, byte for byte" sh -c \
  "age -d -i '$tmp/keys/k2' '$tmp/remote/$id/uploads.tar.gz.age' | tar -xzf - -C '$tmp/k2-uploads' && diff -r '$tmp/uploads' '$tmp/k2-uploads'"

echo "== a wrong key, a changed file"
check "age refuses a key that is not a recipient" fails age -d -i "$tmp/keys/k3" -o /dev/null "$tmp/remote/$id/db.dump.age"
restore_local "$tmp/d3.log" -- --drill --identity "$tmp/keys/k3" && rc=0 || rc=$?
check "the drill refuses the wrong key" sh -c "[ $rc != 0 ] && grep -qF 'this key cannot open the backup' '$tmp/d3.log'"
cp -R "$tmp/remote" "$tmp/remote-tampered" || true
size=$(stat -c %s "$tmp/remote-tampered/$id/db.dump.age" 2>/dev/null || echo 2)
printf 'X' | dd of="$tmp/remote-tampered/$id/db.dump.age" bs=1 seek=$((size / 2)) conv=notrunc 2>/dev/null || true
restore_local "$tmp/d4.log" LOOKLY_BACKUP_REMOTE="$tmp/remote-tampered" -- --drill --identity "$tmp/keys/k1" && rc=0 || rc=$?
check "a changed byte fails the checksum, before decryption" sh -c "[ $rc != 0 ] && grep -qF 'CHECKSUM MISMATCH: db.dump.age' '$tmp/d4.log'"
check "refused drills are not recorded as passed" test "$(grep -c '	PASS	' "$tmp/local/drills.log")" = 2
cp -R "$tmp/remote" "$tmp/remote-manifest" || true
awk -F '\t' -v OFS='\t' '$1 == "rows" && $2 == "public.cache" { $3 = 6 } { print }' "$tmp/remote/$id/manifest.txt" \
  >"$tmp/remote-manifest/$id/manifest.txt" || true
restore_local "$tmp/d6.log" LOOKLY_BACKUP_REMOTE="$tmp/remote-manifest" -- --drill --identity "$tmp/keys/k1" && rc=0 || rc=$?
check "the drill compares row counts: a manifest saying 6 rows for 5 fails it" sh -c "[ $rc != 0 ] && grep -qF 'DRILL FAILED: the restored row counts differ' '$tmp/d6.log'"
restore_local "$tmp/d5.log" -- --drill --identity "$tmp/keys/k1" --source "$tmp/local/$id" && rc=0 || rc=$?
check "a drill from a folder (--source) passes" sh -c "[ $rc = 0 ] && grep -qF 'DRILL PASSED' '$tmp/d5.log'"

echo "== failures refuse and ping /fail"
: >"$tmp/ping.log"
touch "$tmp/blocker" # a file where the remote's parent directory should be
local_list() { find "$tmp/local" -mindepth 1 -maxdepth 1 | sed 's|.*/||' | sort; }
before=$(local_list)
run_backup "$tmp/b2.log" LOOKLY_BACKUP_REMOTE="$tmp/blocker/remote" -- >/dev/null && rc=0 || rc=$?
ping_urls
check "a failed upload exits non-zero" test "$rc" != 0
check "a failed upload says so" has "$tmp/b2.log" "the upload of db.dump.age"
check "a failed upload sends the failure ping" sh -c "[ \"\$(cat '$tmp/ping.urls')\" = 'url = \"https://ping.invalid/abc/fail\"' ]"
check "the failure ping carries the end of the log" has "$tmp/ping.log" "Backup FAILED"
check "a failed upload leaves no local backup folder" test "$(local_list)" = "$before"

: >"$tmp/ping.log"
run_backup "$tmp/b3.log" LOOKLY_BACKUP_AGE_RECIPIENTS= -- >/dev/null && rc=0 || rc=$?
ping_urls
check "no recipients: refused" sh -c "[ $rc != 0 ] && grep -qF 'needs two different age public keys' '$tmp/b3.log'"
check "no recipients: the failure ping is sent" sh -c "[ \"\$(tail -n 1 '$tmp/ping.urls')\" = 'url = \"https://ping.invalid/abc/fail\"' ]"
check "no recipients: no backup folder" test "$(local_list)" = "$before"
run_backup "$tmp/b4.log" LOOKLY_BACKUP_AGE_RECIPIENTS="$pub1" -- >/dev/null && rc=0 || rc=$?
check "one recipient: refused (two keys, D3)" sh -c "[ $rc != 0 ] && grep -qF 'found 1' '$tmp/b4.log'"
run_backup "$tmp/b5.log" LOOKLY_BACKUP_AGE_RECIPIENTS="$pub1 $secret1" -- >/dev/null && rc=0 || rc=$?
check "a private key among the recipients: refused" sh -c "[ $rc != 0 ] && grep -qF 'holds a PRIVATE key' '$tmp/b5.log'"
check "the private key is not in the log" lacks "$tmp/b5.log" "$secret1"
check "the private key is not in the failure ping" lacks "$tmp/ping.log" "$secret1"
run_backup "$tmp/b9.log" LOOKLY_BACKUP_AGE_RECIPIENTS="$pub1 $classic1" -- >/dev/null && rc=0 || rc=$?
check "a post-quantum and a classic key together: refused" sh -c "[ $rc != 0 ] && grep -qF 'mixes post-quantum' '$tmp/b9.log'"
run_backup "$tmp/b6.log" LOOKLY_BACKUP_REMOTE= -- >/dev/null && rc=0 || rc=$?
check "no remote: refused" sh -c "[ $rc != 0 ] && grep -qF 'LOOKLY_BACKUP_REMOTE is empty' '$tmp/b6.log'"
run_backup "$tmp/b7.log" LOOKLY_BACKUP_REMOTE=offsite:bucket/test -- >/dev/null && rc=0 || rc=$?
check "the bucket without its S3 settings: refused" sh -c "[ $rc != 0 ] && grep -qF 'LOOKLY_BACKUP_S3_ENDPOINT is empty' '$tmp/b7.log'"
check "an unknown reason: refused" fails run_backup "$tmp/b8.log" -- --reason weekly
rc=0
cid=$(run_backup "$tmp/b10.log" LOOKLY_BACKUP_AGE_RECIPIENTS="$classic1,$classic2" LOOKLY_BACKUP_REMOTE="$tmp/remote-classic" -- --reason pre-deploy) || rc=$?
check "two classic keys work too: a pre-deploy backup decrypts with the second" sh -c \
  "[ $rc = 0 ] && age -d -i '$tmp/keys/c2' -o /dev/null '$tmp/remote-classic/$cid/db.dump.age' && ! age -d -i '$tmp/keys/k1' -o /dev/null '$tmp/remote-classic/$cid/db.dump.age'"

echo "== prune (fixed dates)"
mk() { # mk <remote> <id> [unfinished]
  mkdir -p "$1/$2"
  echo data >"$1/$2/db.dump.age"
  [[ ${3:-} == unfinished ]] || echo manifest >"$1/$2/manifest.txt"
}
pr=$tmp/prune-remote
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
LOOKLY_BACKUP_REMOTE=$pr "$here/prune.sh" --dry-run --now '2026-12-25 12:00:00' >"$tmp/prune.out" 2>"$tmp/prune.log" && rc=0 || rc=$?
awk '$1 == "keep" { print $2 }' "$tmp/prune.out" | sort >"$tmp/keep.got"
check "prune --dry-run exits 0" test "$rc" = 0
check "prune keeps exactly 7 daily + 4 weekly + 6 monthly, pre-deploy 30 days, the unfinished recent" same "$tmp/keep.expected" "$tmp/keep.got"
check "prune deletes every other backup ($((total - 17)))" test "$(grep -c '^delete ' "$tmp/prune.out")" = $((total - 17))
check "the newest complete backup is kept as newest" grep -qx 'keep 20261224T221500Z-daily newest,daily,weekly,monthly' "$tmp/prune.out"
check "a pre-deploy backup exactly 30 days old is kept, 35 days is deleted" sh -c "grep -q '^keep 20261125T120000Z-pre-deploy' '$tmp/prune.out' && grep -qx 'delete 20261120T100000Z-pre-deploy' '$tmp/prune.out'"
check "a second backup on the same day is deleted" grep -qx 'delete 20261224T100000Z-daily' "$tmp/prune.out"
check "the 7th month back is deleted" grep -qx 'delete 20260630T221500Z-daily' "$tmp/prune.out"
check "an unfinished folder older than 2 days is deleted" grep -qx 'delete 20261220T101010Z-daily' "$tmp/prune.out"
check "the dry run deleted nothing" test "$(find "$pr" -mindepth 1 -maxdepth 1 -name '2026*' | wc -l)" = "$total"
LOOKLY_BACKUP_REMOTE=$pr "$here/prune.sh" --now '2026-12-25 12:00:00' >/dev/null 2>"$tmp/prune2.log" && rc=0 || rc=$?
find "$pr" -mindepth 1 -maxdepth 1 -name '2026*' | sed 's|.*/||' | sort >"$tmp/left.got"
check "prune deletes them for real: exactly the kept set is left" sh -c "[ $rc = 0 ] && diff '$tmp/keep.expected' '$tmp/left.got'"
check "prune leaves folders that are not backups alone" test -f "$pr/notes/README"
pr2=$tmp/prune-remote-2
mk "$pr2" 20261001T100000Z-pre-deploy
mk "$pr2" 20260901T100000Z-pre-deploy
mk "$pr2" 20261002T100000Z-daily unfinished
LOOKLY_BACKUP_REMOTE=$pr2 "$here/prune.sh" --now '2026-12-25 12:00:00' >"$tmp/prune3.out" 2>/dev/null && rc=0 || rc=$?
check "never deletes the newest complete backup, even an expired pre-deploy one" sh -c "[ $rc = 0 ] && [ -f '$pr2/20261001T100000Z-pre-deploy/manifest.txt' ] && [ ! -e '$pr2/20260901T100000Z-pre-deploy' ] && [ ! -e '$pr2/20261002T100000Z-daily' ]"
check "prune refuses a bad retention setting" fails env LOOKLY_BACKUP_REMOTE="$pr2" LOOKLY_BACKUP_KEEP_DAILY=0 "$here/prune.sh" --dry-run

echo "== live restore"
cat >"$tmp/fake/compose" <<'EOF'
#!/bin/sh
# Records each call; the standard input of a run is kept to check the key's path.
n=$(($(wc -l <"$COMPOSE_LOG" 2>/dev/null || echo 0) + 1))
printf '%s\n' "$*" >>"$COMPOSE_LOG"
case "$*" in
  run*) cat >"$COMPOSE_LOG.stdin.$n" ;;
esac
case "$*" in
  *backup.sh*) [ -z "$COMPOSE_FAIL_BACKUP" ] || exit 1 ;;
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
  env LOOKLY_COMPOSE="$tmp/fake/compose" COMPOSE_LOG="$tmp/compose.log" COMPOSE_FAIL_BACKUP= "${vars[@]}" \
    "$here/restore.sh" "$@" 2>"$log" </dev/null
}
rm -f "$tmp/compose.log"*
host_restore "$tmp/l1.log" -- --live --identity "$tmp/keys/k1" --id "$id" && rc=0 || rc=$?
check "live restore without --i-have-owner-approval: refused (exit 2)" sh -c "[ $rc = 2 ] && grep -qF 'REFUSED' '$tmp/l1.log'"
check "the refusal changed nothing: no service stopped, no Compose call" test ! -e "$tmp/compose.log"
restore_local "$tmp/l2.log" -- --live --identity "$tmp/keys/k1" --id "$id" && rc=0 || rc=$?
check "the same refusal with --local" sh -c "[ $rc = 2 ] && grep -qF 'REFUSED' '$tmp/l2.log'"
host_restore "$tmp/l3.log" -- --live --i-have-owner-approval --identity "$tmp/keys/k1" && rc=0 || rc=$?
check "a live restore needs --id (never 'the newest', which is the fresh backup)" sh -c "[ $rc != 0 ] && [ ! -e '$tmp/compose.log' ]"
host_restore "$tmp/l4.log" -- --live --i-have-owner-approval --identity "$tmp/keys/k1" --id "$id" && rc=0 || rc=$?
printf '%s\n' "stop api worker" "run --rm -T --build backup backup.sh --reason pre-restore" \
  "run --rm -T --build -v atlas_uploads:/restore-uploads backup restore.sh --local --live --i-have-owner-approval --uploads-dir /restore-uploads --identity - --id $id" \
  "up -d api worker" >"$tmp/compose.expected"
check "approved: stop api and worker, fresh backup, restore, start again, in this order" sh -c "[ $rc = 0 ] && diff '$tmp/compose.expected' '$tmp/compose.log'"
check "the key reaches the restore through standard input, not its arguments" sh -c "[ \"\$(cat '$tmp/compose.log.stdin.3')\" = '$secret1' ] && ! grep -qF '$secret1' '$tmp/compose.log'"
rm -f "$tmp/compose.log"*
host_restore "$tmp/l5.log" COMPOSE_FAIL_BACKUP=1 -- --live --i-have-owner-approval --identity "$tmp/keys/k1" --id "$id" && rc=0 || rc=$?
printf '%s\n' "stop api worker" "run --rm -T --build backup backup.sh --reason pre-restore" "up -d api worker" >"$tmp/compose.expected"
check "approved but the fresh backup fails: nothing restored, services started again" sh -c "[ $rc != 0 ] && diff '$tmp/compose.expected' '$tmp/compose.log'"

createdb "${prefix}_live"
psql -X -q -v ON_ERROR_STOP=1 -d "${prefix}_live" <<'SQL'
CREATE TABLE "User" (id bigserial PRIMARY KEY, email text NOT NULL UNIQUE, created timestamptz DEFAULT now());
INSERT INTO "User" (email) VALUES ('changed@example.com');
CREATE TABLE newer_table (id int);
SQL
mkdir -p "$tmp/live-uploads"
echo junk >"$tmp/live-uploads/junk.webp"
restore_local "$tmp/l6.log" PGDATABASE="${prefix}_live" LOOKLY_ENV=production -- \
  --live --i-have-owner-approval --identity "$tmp/keys/k2" --id "$id" --uploads-dir "$tmp/live-uploads" && rc=0 || rc=$?
check "a backup of another environment is refused" sh -c "[ $rc != 0 ] && grep -qF \"this backup is from 'test'\" '$tmp/l6.log'"
check "the refused restore changed nothing" test "$(psql -X -A -t -d "${prefix}_live" -c 'SELECT count(*) FROM "User"')" = 1
restore_local "$tmp/l7.log" PGDATABASE="${prefix}_live" -- \
  --live --i-have-owner-approval --identity "$tmp/keys/k2" --id "$id" --uploads-dir "$tmp/live-uploads" && rc=0 || rc=$?
check "approved live restore (in the image's steps) succeeds" sh -c "[ $rc = 0 ] && grep -qF 'Live restore of $id done' '$tmp/l7.log'"
psql -X -A -t -F $'\t' -d "${prefix}_live" -c "SELECT 'public.\"User\"', count(*) FROM \"User\" UNION ALL SELECT 'public.\"WardrobeItem\"', count(*) FROM \"WardrobeItem\" UNION ALL SELECT 'river.river_job', count(*) FROM river.river_job" >"$tmp/live.rows" 2>&1 || true
check "the live database has the backup's rows" sh -c "printf 'public.\"User\"\t57\npublic.\"WardrobeItem\"\t311\nriver.river_job\t23\n' | diff - '$tmp/live.rows'"
check "the live images are the backup's, the stray file is gone" diff -r "$tmp/uploads" "$tmp/live-uploads"

echo
echo "backup tests: $passed passed, $failed failed"
((failed == 0))
