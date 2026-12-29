#!/usr/bin/env bash
# Deploys, refuses, rolls back and restores with real Docker, images and a real
# database, through the server's own command (deploy/remote-deploy.sh; ADR 0022).
# What needs no containers (requests, digests, archives, cleanup, each failing
# step) is tested with a fake docker in deploy/remote-deploy-test.sh.
#
# The releases, made from this checkout in a repository of the test's own:
#   A  the images of LOOKLY_VERSION, as CI built them
#   B  the same with one more migration (its API image is built here: the
#      migrations are inside the program)
#   C  B's images again: the same schema
#   E  C with an API that never turns healthy
# Run as root (CI's docker job: sudo). It uses the staging project's name (atlas)
# and Lookly's names on the host, so it refuses to run where either exists.
# ROLLBACK_TEST_BUILD_OPTIONS: more words for B's docker build (such as a build
# context with a proxy's certificate).
# Not in CI, whose machine is new each time: Docker keeps the build record of an image
# it loaded, and adds it to the archive of an image with the same content built later,
# which the server's check then refuses ("index.json does not name exactly ..."). After
# a run here, remove Lookly's images before building them again.
set -euo pipefail
umask 022
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo=$(dirname "$here")
fail() { echo "rollback-test: $*" >&2; exit 1; }
[[ $(id -u) == 0 ]] || fail "run it as root (sudo)"
[[ ! -e /etc/lookly-deploy.conf ]] || fail "this is a Lookly server"
[[ -z $(docker ps -aq --filter label=com.docker.compose.project=atlas) && -z $(docker volume ls -q --filter label=com.docker.compose.project=atlas) ]] ||
  fail "the Compose project atlas exists here"
version=${LOOKLY_VERSION:-$(git -C "$repo" rev-parse HEAD)}
unset LOOKLY_VERSION

tmp=$(mktemp -d /tmp/lookly-rollback-test.XXXXXX)
chmod 755 "$tmp" # the archive check runs as nobody
commits=()
finish() {
  local rc=$?
  trap - EXIT
  if [[ -e $tmp/opt/deploy/server.env ]]; then
    [[ $rc == 0 ]] || "$tmp/opt/deploy/compose.sh" logs --no-color --tail 40 >&2 || true
    "$tmp/opt/deploy/compose.sh" --profile ops down -v --remove-orphans >/dev/null 2>&1 || true
  fi
  for c in "${commits[@]}"; do
    docker image rm -f "lookly-api:$c" "lookly-web:$c" "lookly-backup:$c" >/dev/null 2>&1 || true
  done
  # The images under test, as they were: a deployment's cleanup took them away.
  for name in api web backup; do
    if docker image inspect "rollback-test-$name" >/dev/null 2>&1; then
      docker tag "rollback-test-$name" "lookly-$name:$version" && docker image rm "rollback-test-$name" >/dev/null || rc=1
    fi
  done
  rm -rf "$tmp"
  exit "$rc"
}
trap finish EXIT
trap 'exit 130' INT TERM
# Under names of their own: the server's cleanup removes Lookly's images that no
# release uses.
for name in api web backup; do docker tag "lookly-$name:$version" "rollback-test-$name"; done
passed=0 failed=0
check() {
  local name=$1
  shift
  if "$@" >"$tmp/check.out" 2>&1; then
    passed=$((passed + 1))
    printf 'PASS  %s\n' "$name"
  else
    failed=$((failed + 1))
    printf 'FAIL  %s\n' "$name"
    tail -n 20 "$tmp/check.out" "$tmp/out" | sed 's/^/      /'
  fi
}
says() { grep -qF -- "$1" "$tmp/out"; }

# ── The server ──────────────────────────────────────────────────────────────
mkdir -p "$tmp"/{bin,lib,src,home}
sed -e "s#^self=.*#self=$tmp/bin/lookly-deploy#" -e "s#^lib=.*#lib=$tmp/lib#" -e "s#^conf=.*#conf=$tmp/conf#" \
  -e "s#^lock=.*#lock=$tmp/lock#" -e "s#^edge=.*#edge=$tmp/no-edge#" -e "s#^log_dir=.*#log_dir=$tmp/var#" \
  "$here/remote-deploy.sh" >"$tmp/bin/lookly-deploy"
chmod 755 "$tmp/bin/lookly-deploy"
install -m 644 "$here/stack.sh" "$here/check-images.py" "$tmp/lib/"
url=https://github.com/example/lookly.git
printf 'DIR=%s\nBRANCH=main\nREPO=%s\n' "$tmp/opt" "$url" >"$tmp/conf"
(cd "$repo" && git ls-files -z --cached --others --exclude-standard | tar --null -T - -c) | tar -x --no-same-owner -C "$tmp/src"
export HOME=$tmp/home GIT_CONFIG_NOSYSTEM=1
git config --global user.name test
git config --global user.email test@example.test
git config --global init.defaultBranch main
git config --global "url.$tmp/origin.git.insteadOf" "$url"
git init --quiet --bare "$tmp/origin.git"
git -C "$tmp/src" init --quiet
git -C "$tmp/src" remote add origin "$tmp/origin.git"
commit() { # commit <text>: a new commit on the branch, its id in $new
  echo "$1" >"$tmp/src/release.txt"
  git -C "$tmp/src" add -A
  git -C "$tmp/src" commit --quiet -m "$1"
  git -C "$tmp/src" push --quiet origin HEAD:main
  new=$(git -C "$tmp/src" rev-parse HEAD)
  commits+=("$new")
}
images_of() { # images_of <commit> <api image>
  docker tag "$2" "lookly-api:$1"
  docker tag rollback-test-web "lookly-web:$1"
  docker tag rollback-test-backup "lookly-backup:$1"
}
server() { "$tmp/bin/lookly-deploy" "$@" >"$tmp/out" 2>&1; }
refused() { ! server "$@"; }
send() { # send <commit>: its images, saved as CI saves them, taken away here and loaded
  docker save "lookly-api:$1" "lookly-web:$1" "lookly-backup:$1" | gzip -1 >"$tmp/images"
  docker image rm "lookly-api:$1" "lookly-web:$1" "lookly-backup:$1" >/dev/null
  server load "$1" "$(sha256sum <"$tmp/images" | cut -d' ' -f1)" <"$tmp/images"
}
compose() { "$tmp/opt/deploy/compose.sh" "$@"; }
# shellcheck disable=SC2016 # expanded inside the container
sql() { compose exec -T postgres sh -c 'psql -X -q -A -t -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "$1"' sh "$1" </dev/null; }
schema() { sql 'SELECT max(version_id) FROM goose_db_version WHERE is_applied'; }
# serving <commit>: the api, the worker and the website are healthy containers of
# that commit's images, and the checkout is that commit's.
serving() {
  local service want got
  for service in api worker web; do
    want=lookly-$([[ $service == web ]] && echo web || echo api):$1
    got=$(docker inspect -f '{{.Config.Image}} {{.State.Health.Status}}' "$(compose ps -q "$service")")
    [[ $got == "$want healthy" ]] || { echo "$service: $got, not $want healthy"; return 1; }
  done
  [[ $(git -C "$tmp/opt" rev-parse HEAD) == "$1" ]]
}
state() { docker ps -aq --no-trunc --filter label=com.docker.compose.project=atlas | sort; schema; git -C "$tmp/opt" rev-parse HEAD; cat "$tmp/var/releases"; }
sign_up() { # sign_up <n>: an account, through the API that runs now
  local id address legal
  id=$(compose ps -q api)
  address=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$id")
  legal=$(curl -fsS --noproxy '*' "http://$address:8080/api/v1/legal" | jq -r .version)
  curl -fsS --noproxy '*' -o /dev/null -H 'X-Atlas-Client: mobile' -H 'Content-Type: application/json' "http://$address:8080/api/v1/auth/register" \
    -d "{\"name\":\"Test\",\"email\":\"rollback-$1@example.test\",\"password\":\"rollback-Test-Passw0rd!\",\"acceptedLegalVersion\":\"$legal\",\"ageConfirmed\":true,\"birthDate\":\"1990-05-17\"}"
}
accounts() { sql "SELECT string_agg(email, ' ' ORDER BY email) FROM \"User\""; }

commit A
A=$new
git clone --quiet "$tmp/origin.git" "$tmp/opt"
printf '%s\n' "sk-test-$(openssl rand -hex 16)" "" "" | "$tmp/opt/deploy/new-server-env.sh" rollback.example.com >/dev/null
# Backups to a directory instead of a bucket, for two keys made here.
keygen() { docker run --rm --network none --entrypoint age-keygen rollback-test-backup 2>/dev/null; }
keygen >"$tmp/key"
recipients=$(sed -n 's/^# public key: //p' "$tmp/key"),$(keygen | sed -n 's/^# public key: //p')
mkdir -p "$tmp/opt/deploy/backups/offsite/staging"
remote=/backups/offsite/staging
setting() { sed -i "s#^$1=.*#$1=$2#" "$tmp/opt/deploy/server.env" && grep -qxF "$1=$2" "$tmp/opt/deploy/server.env"; }
setting LOOKLY_BACKUP_AGE_RECIPIENTS "$recipients"
setting LOOKLY_BACKUP_REMOTE "$remote"

echo "== A, then B with a migration"
images_of "$A" rollback-test-api
check "A's images are loaded" send "$A"
check "A is deployed on an empty database" server deploy "$A"
check "... and serves" serving "$A"
newest=$(schema)
sign_up 1
printf '%s\n' '-- +goose Up' 'CREATE TABLE "RollbackTest" (id int PRIMARY KEY);' '-- +goose Down' 'DROP TABLE "RollbackTest";' \
  >"$tmp/src/apps/api/migrations/$(printf %05d $((newest + 1)))_rollback_test.sql"
commit B
B=$new
# shellcheck disable=SC2086 # words
docker build --quiet ${ROLLBACK_TEST_BUILD_OPTIONS:-} --build-arg "VERSION=$B" -t "lookly-api:$B" "$tmp/src/apps/api" >/dev/null
images_of "$B" "lookly-api:$B"
check "B's images are loaded" send "$B"
check "... while A serves" serving "$A"
# A place that passes the settings' check and takes no file.
setting LOOKLY_BACKUP_REMOTE /dev/null/staging
# A setting of the database's container changed too, as with a release that brings
# new limits: Compose would make it anew as soon as a run starts what it depends on.
echo LOOKLY_MEM_POSTGRES=1100m >>"$tmp/opt/deploy/server.env"
postgres=$(compose ps -q postgres)
check "a failed backup stops the deployment" refused deploy "$B"
check "... after it ran" says "the backup failed (exit "
check "... with the database's container as it was, although its memory limit changed" test "$(compose ps -q postgres)" = "$postgres"
check "... with A serving and the database as it was" sh -c "[ $(schema) = $newest ]"
check "... (A)" serving "$A"
setting LOOKLY_BACKUP_REMOTE "$remote"
check "B is deployed" server deploy "$B"
check "... and serves" serving "$B"
check "... with the database's new memory limit" test "$(docker inspect -f '{{.HostConfig.Memory}}' "$(compose ps -q postgres)")" = $((1100 * 1048576))
check "... with its migration" test "$(schema)" = $((newest + 1))
sign_up 2

echo "== rollback"
before=$(state)
check "back to A is refused: the database is newer" refused rollback "$A"
check "... and changes nothing" test "$(state)" = "$before"
restore_id=$(sed -n 's/.*--leave-stopped --id \([0-9TZ]*-pre-deploy\)$/\1/p' "$tmp/out")
check "... naming the backup made before B" test -d "$tmp/opt/deploy/backups/offsite/staging/${restore_id:-none}"
commit C
C=$new
images_of "$C" "lookly-api:$B"
check "C's images are loaded" send "$C"
check "C, with the same schema, is deployed" server deploy "$C"
check "... and serves" serving "$C"
postgres=$(compose ps -q postgres)
check "back to B works" server rollback "$B"
check "... and B serves" serving "$B"
check "... with the same database container and schema" test "$(compose ps -q postgres) $(schema)" = "$postgres $((newest + 1))"
check "forward again to C works" server rollback "$C"
check "... and C serves" serving "$C"

echo "== a release that does not turn healthy"
commit E
E=$new
printf 'FROM lookly-api:%s\nHEALTHCHECK --interval=1s --timeout=1s --retries=2 --start-period=1s CMD ["/missing"]\n' "$C" |
  docker build --quiet -t "lookly-api:$E" - >/dev/null
images_of "$E" "lookly-api:$E"
check "E's images are loaded" send "$E"
check "the deployment of E fails" refused deploy "$E"
check "... saying what runs now" says "FAILED during the switch to $E"
check "... and where to go back to" says "  $C  (last started"
check "back to C works" server rollback "$C"
check "... and C serves" serving "$C"

echo "== the way back over a migration, as the refusal says"
postgres=$(compose ps -q postgres)
sed -i 's/^LOOKLY_MEM_POSTGRES=.*/LOOKLY_MEM_POSTGRES=1000m/' "$tmp/opt/deploy/server.env"
check "the restore of the backup made before B" env LOOKLY_DEPLOY_LOCK="$tmp/lock" \
  "$tmp/opt/deploy/backup/restore.sh" --live --i-have-owner-approval --identity "$tmp/key" --leave-stopped --id "$restore_id"
check "... in the same database container, although its memory limit changed" test "$(compose ps -q postgres)" = "$postgres"
check "... leaves the api and the worker stopped" test -z "$(compose ps -q --status running api worker)"
sessions() { sql 'SELECT (SELECT count(*) FROM "SessionFamily") + (SELECT count(*) FROM "Session") + (SELECT count(*) FROM "AdminSession")'; }
check "... with the sessions of that time" test "$(sessions)" -gt 0
# The runbook's own command (docs/deploy/backups.md, "What comes back with an older backup").
sed -n "/<<'SQL'\$/,/^ *SQL\$/{//!p}" "$repo/docs/deploy/backups.md" >"$tmp/end-sessions.sql"
# shellcheck disable=SC2016 # expanded inside the container
end_sessions() { compose exec -T postgres sh -c 'psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"' <"$tmp/end-sessions.sql" && [[ $(sessions) == 0 ]]; }
check "... which the runbook's command ends, all of them" end_sessions
check "then the rollback to A works" server rollback "$A"
check "... and A serves" serving "$A"
check "... on A's schema" test "$(schema)" = "$newest"
check "... with the accounts of that time" test "$(accounts)" = rollback-1@example.test
before=$(state)
check "forward to C by a rollback is refused: the database is older than C needs" refused rollback "$C"
check "... and changes nothing" test "$(state)" = "$before"
check "... A still serves" serving "$A"

echo
echo "rollback-test: $passed passed, $failed failed"
[[ $failed == 0 ]]
