#!/bin/sh
# The server side of the Deploy workflow (.github/workflows/deploy.yml; ADR 0022).
# deploy/setup-server.sh installs it as /usr/local/sbin/lookly-deploy, with
# deploy/stack.sh and deploy/check-images.py in /usr/local/lib/lookly-deploy, all
# root's, and writes /etc/lookly-deploy.conf: DIR (root's own clone, /opt/lookly),
# BRANCH and REPO (the GitHub address). It creates the user lookly-deploy, whose
# only key (in a root-owned authorized_keys) has
# command="/usr/local/sbin/lookly-deploy", and lets that user run this script as
# root without a password, with the arguments of the requests below only
# (deploy/deploy-sudoers.sh).
# Requests, as the SSH command (each names "production" last on a production
# server, and nothing on a staging one):
#   check                     the key and the settings work; nothing changes
#   load <commit> <sha256>    reads that commit's three images (docker save,
#                             gzip) from standard input; nothing running changes
#   deploy <commit>           switches to that commit, if it is still the latest
#                             of BRANCH on GitHub and its images are loaded
#   rollback <commit>         switches back (or forward again) to a release this
#                             server has run, without touching the database
# And one for root on the server only, never through GitHub's key:
#   sudo lookly-deploy retire <commit>...   after a security fix: these releases
#                             can never be loaded, deployed or gone back to again
# The server compares the request's target with LOOKLY_ENV in DIR's
# deploy/server.env and refuses a request meant for the other server, so a
# GitHub environment holding the other server's key and address cannot deploy
# there (deploy/stack.sh, docs/deploy/production.md).
# A server builds nothing: the images are the ones CI tested.
# A deployment, each step stopping the ones after it: the images are here, a
# backup (deploy/backup.sh --reason pre-deploy), the database migrations alone,
# the switch, the health wait, the record in /var/lib/lookly/releases. DIR's
# checkout (compose files, Caddyfile, backup scripts) is always the release that
# serves: it moves with a deployment and with a rollback, and goes back when a
# deployment stops before the switch. This script and its two helpers are the
# installed copies, so a rollback never brings back older checks.
# A deployment and a rollback run in their own session with their output in
# /var/lib/lookly/deploy.log, so a dropped connection or a cancelled run does not
# stop them half-way; the SSH connection follows that log. GitHub shows it to
# everyone, so what the backup and the migrations print themselves (a PostgreSQL
# error can quote a user's row) goes to deploy-details.log beside it instead.
set -eu
# Character classes such as [a-f] mean ASCII, whatever the caller's locale.
LC_ALL=C
export LC_ALL

self=/usr/local/sbin/lookly-deploy
lib=/usr/local/lib/lookly-deploy
conf=/etc/lookly-deploy.conf
lock=/run/lookly-deploy.lock
edge=/opt/edge/reload.sh
# In a directory only root can change (not /var/log, where the syslog group may
# replace entries with links to other files).
log_dir=/var/lib/lookly

log=$log_dir/deploy.log
details=$log_dir/deploy-details.log
# One line per event, tab-separated: time (UTC); event (migrating: a deployment
# is about to migrate; deployed; rolled-back; retired, with "-" in the fields
# after the commit); commit; the database's newest
# migration at that moment, the application's and the job queue's (River's), so
# that a deployed line holds the newest ones of its release; the ids of the api,
# web and backup images; the backup made before (- for none).
releases=$log_dir/releases
keep_releases=5
# The three images together are about 300 MB sent; max_images is that archive and
# its layers unpacked, about 1.1 GB.
max_archive=1073741824
max_images=3221225472
receive_seconds=1800
check_seconds=300
lock_seconds=900
# Free before anything is received, and what must stay free after docker load
# (PostgreSQL and the backup before the deployment write to the same disk).
free_mb_needed=5000
free_mb_left=2000

fail() { echo "lookly-deploy: $*" >&2; exit 1; }
warn() { echo "lookly-deploy: warning: $*" >&2; }
# is_hex <value> <length>: lower-case hex digits only: no newline, option or
# anything else.
is_hex() {
  case "$1" in *[!0-9a-f]*) return 1 ;; esac
  [ "${#1}" -eq "$2" ]
}
is_number() { case "$1" in '' | *[!0-9]*) return 1 ;; esac; }

# valid_request <word>...: exactly one of the requests above.
valid_request() {
  case "${1:-}" in
    check)
      [ "$#" -eq 1 ]
      return
      ;;
    load)
      [ "$#" -ge 3 ] && is_hex "$2" 40 && is_hex "$3" 64 || return 1
      shift 3
      ;;
    deploy | rollback)
      [ "$#" -ge 2 ] && is_hex "$2" 40 || return 1
      shift 2
      ;;
    *) return 1 ;;
  esac
  [ "$#" -eq 0 ] || { [ "$#" -eq 1 ] && [ "$1" = production ]; }
}
requests='the requests are: check | load <full commit id> <sha256> [production] | deploy <full commit id> [production] | rollback <full commit id> [production]'

if [ "$(id -u)" -ne 0 ]; then
  # Called through SSH by GitHub's key: check the request, then become root.
  request=${SSH_ORIGINAL_COMMAND:-}
  case "$request" in '' | *[!a-z0-9\ ]*) fail "$requests" ;; esac
  # Lower-case letters, digits and spaces only, so splitting expands nothing.
  # shellcheck disable=SC2086
  set -- $request
  # One space between two words, none around them.
  [ "$*" = "$request" ] || fail "$requests"
  valid_request "$@" || fail "$requests"
  exec sudo -n "$self" "$@"
fi

# "run" is this script's own second half (below); sudo allows it to nobody.
background=''
if [ "${1:-}" = run ]; then
  background=y
  shift
fi
if [ "${1:-}" = retire ]; then
  # Not one of the requests: neither GitHub's key nor sudo's rule allows it.
  [ "$#" -ge 2 ] || fail "usage: sudo lookly-deploy retire <full commit id>..."
  for word in "$@"; do
    [ "$word" = retire ] || is_hex "$word" 40 || fail "usage: sudo lookly-deploy retire <full commit id>..."
  done
else
  valid_request "$@" || fail "$requests"
fi
action=$1
commit=${2:-}
sum=''
target=''
case "$action" in
  load) sum=$3 target=${4:-} ;;
  deploy | rollback) target=${3:-} ;;
esac

[ -f "$conf" ] || fail "$conf is missing; run deploy/setup-server.sh"
setting() { sed -n "s/^$1=//p" "$conf" | tail -n 1; }
dir=$(setting DIR)
branch=$(setting BRANCH)
repo=$(setting REPO)
case "$dir" in /*) ;; *) fail "DIR in $conf is not an absolute path" ;; esac
printf '%s\n' "$branch" | grep -Eqx '[A-Za-z0-9][A-Za-z0-9._/-]*' || fail "BRANCH in $conf is not a branch name"
printf '%s\n' "$repo" | grep -Eqx 'https://github\.com/[A-Za-z0-9._-]+/[A-Za-z0-9._-]+\.git' ||
  fail "REPO in $conf is not a GitHub https address"
[ -x "$dir/deploy/compose.sh" ] || fail "$dir is not a Lookly checkout"
# Root runs what is in DIR, so only root may change any of it.
foreign=$(find "$dir" -xdev \( ! -user root -o \( -perm -0002 ! -type l \) \) -print -quit)
[ -z "$foreign" ] || fail "$foreign is not root's alone; $dir must be root's own clone (deploy/setup-server.sh)"

# The server's own environment, as deploy/compose.sh reads it.
for helper in stack.sh check-images.py; do
  [ -r "$lib/$helper" ] || fail "$lib/$helper is missing; run deploy/setup-server.sh"
done
# shellcheck source=deploy/stack.sh
. "$lib/stack.sh"
[ -r "$dir/deploy/server.env" ] || fail "$dir/deploy/server.env is missing"
server_env=$(stack_env "$dir/deploy/server.env") || fail "$dir/deploy/server.env is refused (above)"
stack_project "$server_env" >/dev/null || fail "LOOKLY_ENV in $dir/deploy/server.env is not staging or production"

# recorded <commit>: the last record of a release that has run here, if any.
recorded() {
  [ -f "$releases" ] || return 0
  awk -F '\t' -v c="$1" '($2 == "deployed" || $2 == "rolled-back") && $3 == c { r = $0 } END { if (r) print r }' "$releases"
}
# is_retired <commit>
is_retired() {
  [ -f "$releases" ] && awk -F '\t' -v c="$1" '$2 == "retired" && $3 == c { found = 1 } END { exit !found }' "$releases"
}
# recent: the commits of the last releases that ran here and are not retired,
# newest first.
recent() {
  [ -f "$releases" ] || return 0
  awk -F '\t' '$2 == "deployed" || $2 == "rolled-back" { last[$3] = NR } $2 == "retired" { gone[$3] = 1 }
    END { for (c in last) if (!(c in gone)) print last[c], c }' "$releases" |
    sort -rn | awk -v n="$keep_releases" 'NR <= n { print $2 }'
}
field() { printf '%s\n' "$1" | cut -f "$2"; }
list_releases() {
  for release in $(recent); do
    echo "  $release  (last started $(field "$(recorded "$release")" 1))"
  done
}

if [ "$action" = check ]; then
  echo "lookly-deploy: ready to deploy $branch of $repo in $dir, a $server_env server"
  if [ -n "$(recent)" ]; then
    echo "Releases a rollback can go to, newest first:"
    list_releases
  fi
  exit 0
fi
if [ "$action" != retire ] && ! stack_target_matches "$server_env" "$target"; then
  fail "this is the ${server_env} server, and the request was for ${target:-staging}: nothing was changed. The GitHub environment of that target holds this server's key and address; put the right server's in it (docs/deploy/production.md)"
fi

busy="another deployment, a backup, a restore or deploy/setup-server.sh is running; try again when it has finished"
[ ! -L "$log_dir" ] || fail "$log_dir is a link"
install -d -o root -g root -m 750 "$log_dir"
case "$action" in
  load | deploy | rollback)
    if is_retired "$commit"; then
      fail "$commit was retired on this server (after a security fix, docs/deploy/staging.md): it never runs here again; nothing was changed. Deploy a newer commit"
    fi
    ;;
esac
if [ "$action" = load ]; then
  # Receiving can take long, so it holds a lock of its own (one at a time) and
  # the daily backup is not kept waiting; the common one is taken for docker load.
  exec 8>"$log_dir/receive.lock"
  flock -n 8 || fail "the images of another request are being received; try again when that has finished"
  # Asked now as well, so that nothing is sent in vain.
  flock -n "$lock" true || fail "$busy"
elif [ -z "$background" ]; then
  # One change at a time; the background run inherits the lock.
  exec 9>"$lock"
  flock -n 9 || fail "$busy"
elif ! flock -n 9 2>/dev/null; then
  # The lock is held through the inherited descriptor; run by hand, it is taken.
  exec 9>"$lock"
  flock -n 9 || fail "$busy"
fi

if [ "$action" != load ] && [ "$action" != retire ] && [ -z "$background" ]; then
  rm -f "$log" "$details"
  (umask 077 && : >"$log")
  setsid -w nohup "$self" run "$@" >"$log" 2>&1 </dev/null &
  pid=$!
  tail -n +1 -f --pid="$pid" "$log"
  status=0
  wait "$pid" || status=$?
  exit "$status"
fi

cd "$dir"
# git and docker never keep a lock: descriptors 8 and 9 closed, no background
# maintenance.
git() { command git -c maintenance.auto=false -c gc.auto=0 "$@" 8>&- 9>&-; }
docker() { command docker "$@" 8>&- 9>&-; }
# The version compose.sh runs (LOOKLY_VERSION, the images' tag).
version=$(git rev-parse HEAD)
compose() { LOOKLY_VERSION=$version deploy/compose.sh "$@" 9>&-; }

# image_ids <commit>: the ids of its api, web and backup images, tab-separated;
# fails when one is not on this server.
image_ids() {
  api_id=$(docker image inspect -f '{{.Id}}' "lookly-api:$1" 2>/dev/null) &&
    web_id=$(docker image inspect -f '{{.Id}}' "lookly-web:$1" 2>/dev/null) &&
    backup_id=$(docker image inspect -f '{{.Id}}' "lookly-backup:$1" 2>/dev/null) || return 1
  printf '%s\t%s\t%s\n' "$api_id" "$web_id" "$backup_id"
}

# clean_up: removes Lookly's own images, by their exact names, except those of
# the last releases, of the checkout and of any container. Everything else on
# the server belongs to other projects (docs/deploy/server-layout.md).
clean_up() {
  keep=" $(recent | tr '\n' ' ')$(git rev-parse HEAD) "
  used=$(docker ps -a --format '{{.Image}}') || return 1
  ours=$(docker image ls --format '{{.Repository}}:{{.Tag}}') || return 1
  for image in $(printf '%s\n' "$ours" | grep -Ex 'lookly-(api|web|backup):[0-9a-f]{40}'); do
    case "$keep" in *" ${image#*:} "*) continue ;; esac
    if printf '%s\n' "$used" | grep -qxF "$image"; then continue; fi
    docker image rm "$image" >/dev/null || return 1
  done
  for ref in $(git for-each-ref --format='%(refname)' refs/lookly/releases/); do
    case "$keep" in *" ${ref##*/} "*) ;; *) git update-ref -d "$ref" ;; esac
  done
}

# record <event> <schema> <river> <image ids> <backup>
record() {
  (umask 077 && printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" "$commit" "$2" "$3" "$4" "$5" >>"$releases")
}

if [ "$action" = retire ]; then
  shift
  running=$(git rev-parse HEAD)
  for commit in "$@"; do
    [ "$commit" != "$running" ] || fail "$commit is what runs here: deploy the fix first, then retire it; nothing was retired"
    git cat-file -e "$commit^{commit}" 2>/dev/null || fail "$commit is not a commit this server knows; nothing was retired"
  done
  for commit in "$@"; do
    is_retired "$commit" || record retired - - "-	-	-" -
    echo "lookly-deploy: $commit is retired: it cannot be loaded, deployed or gone back to here"
  done
  clean_up || warn "the retired images were not removed (above); the releases are refused all the same"
  echo "Releases a rollback can still go to, newest first (retire each that has the hole too):"
  list_releases
  exit 0
fi

if [ "$action" = load ]; then
  keep_what_ran() {
    known=$(recorded "$commit")
    if [ -n "$known" ] && [ "$(image_ids "$commit")" = "$(field "$known" 6-8)" ]; then
      # A release that has run keeps the images it ran with.
      echo "lookly-deploy: the images of $commit are on this server already; they are kept as they are"
      exit 0
    fi
  }
  # room <directory> <MB>: that much is free on its disk.
  room() {
    free=$(df -Pm "$1" | awk 'NR == 2 { print $4 }')
    [ "$free" -ge "$2" ] ||
      fail "only $free MB are free on the disk of $1, and $2 MB are needed: nothing was loaded (docs/deploy/monitoring.md, \"disk\")"
  }
  keep_what_ran
  docker_dir=$(docker info -f '{{.DockerRootDir}}') || fail "Docker does not answer"
  room "$log_dir" "$free_mb_needed"
  room "$docker_dir" "$free_mb_needed"
  incoming=$log_dir/incoming
  rm -rf "$incoming" # what a killed run left
  trap 'rm -rf "$incoming"' EXIT
  trap 'exit 1' HUP INT TERM
  install -d -o root -g root -m 700 "$incoming"
  echo "Receiving the images of $commit"
  # At most one byte over the limit is read, and nothing looks into the file
  # before its size and its digest are right.
  timeout "$receive_seconds" head -c "$((max_archive + 1))" >"$incoming/archive" 8>&- ||
    fail "the images did not arrive in full within $((receive_seconds / 60)) minutes; nothing was loaded"
  size=$(stat -c %s "$incoming/archive")
  [ "$size" -le "$max_archive" ] || fail "more than $max_archive bytes were sent; nothing was loaded"
  got=$(sha256sum <"$incoming/archive")
  [ "${got%% *}" = "$sum" ] || fail "the sha256 of the $size bytes received is not the request's; nothing was loaded"
  # What Docker is given is the unpacked file that was checked, byte for byte.
  # The check reads untrusted data, so it runs as nobody and not for ever.
  checked=0
  timeout "$check_seconds" setpriv --reuid=65534 --regid=65534 --clear-groups --no-new-privs \
    python3 -I -B "$lib/check-images.py" "$commit" "$max_images" \
    <"$incoming/archive" >"$incoming/images.tar" 2>"$incoming/checked" 8>&- || checked=$?
  cat "$incoming/checked" >&2
  [ "$checked" -ne 124 ] || fail "the check of the images took over $check_seconds seconds; nothing was loaded"
  [ "$checked" -eq 0 ] || fail "the images were refused (above); nothing was loaded"
  total=$(sed -n 's/^check-images: total //p' "$incoming/checked")
  is_number "$total" || fail "the check gave no size of the images; nothing was loaded"
  rm -f "$incoming/archive"

  exec 9>"$lock"
  if ! flock -n 9; then
    echo "Another change or a backup is running; waiting up to $((lock_seconds / 60)) minutes for it"
    flock -w "$lock_seconds" 9 || fail "$busy"
  fi
  # Another request may have changed both while this one received.
  if is_retired "$commit"; then fail "$commit was retired meanwhile; nothing was loaded"; fi
  keep_what_ran
  # Images loaded before and never deployed go first, so they cannot pile up.
  clean_up || warn "old Lookly images were not removed (above)"
  # Docker keeps a copy of the archive and unpacks its layers.
  room "$docker_dir" "$((total / 1048576 + 1 + free_mb_left))"
  docker load -i "$incoming/images.tar" || fail "docker load failed (above); what runs was not changed. Start Deploy again"
  image_ids "$commit" >/dev/null || fail "Docker loaded the archive, but the three images of $commit are not there; what runs was not changed"
  echo "lookly-deploy: the images of $commit are loaded; nothing was switched"
  exit 0
fi

# ── deploy and rollback, in the background run ──────────────────────────────

# newest_migration <commit>: the number of its newest migration file.
newest_migration() {
  git ls-tree --name-only "$1" apps/api/migrations/ |
    sed -n 's#^apps/api/migrations/0*\([1-9][0-9]*\)_.*\.sql$#\1#p' | sort -n | tail -n 1
}
# query <SQL>: one value from the live database.
query() {
  # Expanded inside the postgres container.
  # shellcheck disable=SC2016
  compose exec -T postgres sh -c 'exec psql -X -q -A -t -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "$1"' sh "$1" </dev/null
}
# read_database: db_tables, and the newest migration applied to it, the
# application's (goose's version table) in db_schema and the job queue's
# (River's) in db_river; 0 without any.
read_database() {
  db_schema=0
  db_river=0
  tables=$(query "SELECT to_regclass('public.goose_db_version') IS NOT NULL, to_regclass('river.river_migration') IS NOT NULL,
    (SELECT count(*) FROM pg_tables WHERE schemaname NOT IN ('pg_catalog', 'information_schema'))") || return 1
  db_tables=${tables##*|}
  case "$tables" in t\|*)
    db_schema=$(query 'SELECT coalesce(max(version_id), 0) FROM public.goose_db_version WHERE is_applied') || return 1
    ;;
  esac
  case "$tables" in ?\|t\|*)
    db_river=$(query 'SELECT coalesce(max(version), 0) FROM river.river_migration') || return 1
    ;;
  esac
  is_number "$db_tables" && is_number "$db_schema" && is_number "$db_river"
}
start_database() {
  # As it is: a changed setting is applied with the switch, not before.
  compose up -d --no-build --no-recreate --wait --wait-timeout 180 postgres || fail "PostgreSQL did not start (above); nothing was changed"
  read_database || fail "the database's version could not be read (above); nothing was changed"
}
use_checkout() {
  git checkout --quiet -B "$branch" "$1" && [ "$(git rev-parse HEAD)" = "$1" ]
}
# switch_to_images <services...>: the containers of $version, healthy.
switch_to_images() {
  compose up -d --no-build --no-deps --wait --wait-timeout 300 "$@"
}
finish_switch() {
  # A changed deploy/caddy/Caddyfile does not recreate Lookly's Caddy: load it.
  compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile </dev/null
  # The entrance keeps its connection to edge-lookly; reload.sh restores it if
  # Lookly's network was made anew.
  if [ -x "$edge" ] && ! "$edge" 9>&-; then
    warn "the shared entrance did not reload (above); Lookly itself is updated"
  fi
}
record_release() { # record_release <event> <schema> <river> <image ids> <backup>
  # The commit stays in the clone while its release is kept, whatever happens
  # to the branch.
  git update-ref "refs/lookly/releases/$commit" "$commit"
  record "$@"
  clean_up || warn "old Lookly images were not removed (above)"
}

# ended: what a run that stopped half-way leaves, in words, and the checkout of
# what serves. Nothing is rolled back by itself: whether the version before may
# run depends on the database, which the rollback request checks.
(umask 077 && : >"$details")
see_details="Why: on the server, sudo cat $details (its text can quote users' data, so it is not shown here)."
stage=checks
previous=$version
back_up=''
no_backup='none, the database was empty'
ended() {
  status=$?
  trap - EXIT
  [ "$status" -ne 0 ] || exit 0
  set +e
  case "$stage" in
    before-switch | migrating)
      use_checkout "$previous" || warn "$dir could not go back to $previous; run: sudo git -C $dir checkout -B $branch $previous"
      echo "lookly-deploy: STOPPED before the switch: what ran before ($previous) is unchanged." >&2
      ;;
  esac
  case "$stage" in
    migrating)
      version=$previous
      if read_database; then
        echo "The database is at migration $db_schema (this release's newest is $schema): a migration that failed changed nothing, the ones before it stay." >&2
      fi
      echo "The backup made before the migrations: ${back_up:-$no_backup}. Fix the cause in a new commit and deploy that." >&2
      ;;
    switching)
      {
        echo "lookly-deploy: FAILED during the switch to $commit. Nothing was undone by itself. What runs now:"
        compose ps -a --format 'table {{.Service}}\t{{.Image}}\t{{.Status}}'
        echo "See why: cd $dir && sudo deploy/compose.sh logs --tail 100 api worker web caddy"
        echo "Then either start the same request again (after a passing cause, such as a full disk), deploy a fix, or go back:"
        if [ -n "$(recent)" ]; then
          echo "GitHub > Actions > Deploy, action rollback, with one of these commits (it is refused, changing nothing, when the database does not fit it):"
          list_releases
        else
          echo "no release is recorded on this server yet, so there is none to go back to."
        fi
        if [ -n "$back_up" ]; then echo "The backup made before this deployment: $back_up"; fi
      } >&2
      ;;
  esac
  exit "$status"
}
trap ended EXIT
trap 'exit 1' HUP INT TERM

[ -z "$(git status --porcelain)" ] ||
  fail "$dir has local changes (git status); a server runs only what is on GitHub; nothing was changed"

if [ "$action" = rollback ]; then
  known=$(recorded "$commit")
  if [ -z "$known" ]; then
    list_releases
    fail "$commit is not a release this server has run (those it can go back to are above); nothing was changed"
  fi
  schema=$(field "$known" 4)
  river=$(field "$known" 5)
  { is_number "$schema" && is_number "$river"; } || fail "the record of $commit in $releases is damaged; nothing was changed"
  images=$(image_ids "$commit") || fail "the images of $commit are not on this server any more; nothing was changed"
  [ "$images" = "$(field "$known" 6-8)" ] || fail "the images named $commit are not the ones that ran here; nothing was changed"
  git cat-file -e "$commit^{commit}" || fail "$commit is not in $dir; nothing was changed"
  start_database
  if [ "$db_schema" -gt "$schema" ] || [ "$db_river" -gt "$river" ]; then
    # The backup of the newest deployment that found the database at this
    # release's own schema (a rollback runs no migration); - when it made none.
    restore_id=$(awk -F '\t' -v s="$schema" -v r="$river" '
      $2 == "migrating" && $4 == s && $5 == r { id = $9 } END { print id }' "$releases")
    if [ "$restore_id" = - ]; then
      fail "the database is at migration $db_schema (job queue $db_river), and $commit knows only up to $schema (job queue $river). Its code would run on a schema it does not know. Nothing was changed: $previous still runs. NO BACKUP was made before the newer release (LOOKLY_BACKUPS=off at that time), so the database cannot go back: the way out is a fix in a new commit, deployed as always"
    fi
    cat >&2 <<EOM
lookly-deploy: REFUSED: the database is at migration $db_schema (job queue $db_river), and $commit knows only up to $schema (job queue $river). Its code would run on a schema it does not know. Nothing was changed: $previous still runs.
The better way is usually forward: a fix in a new commit, deployed as always.
Going back means that the database goes back too, to the backup below (if it still exists: they are deleted after 30 days by default), and everything users did since is lost. Only with the owner's approval (CLAUDE.md rule 8), on the server:
  cd $dir
  sudo deploy/backup/restore.sh --live --i-have-owner-approval --identity - --leave-stopped --id ${restore_id:-<the pre-deploy backup made before the newer release>}
Then start this rollback again: the app stays stopped until it has run (docs/deploy/backups.md).
EOM
    exit 1
  fi
  # After a restore the database can be older than a release that ran before it.
  if [ "$db_schema" -lt "$schema" ] || [ "$db_river" -lt "$river" ]; then
    fail "the database is at migration $db_schema (job queue $db_river), and $commit needs $schema (job queue $river): a rollback runs no migration, so its code would miss tables. Nothing was changed. To go forward again, start Deploy with action deploy: it makes a backup (unless LOOKLY_BACKUPS=off on this staging server) and migrates. (After a restore, a rollback goes only to the release the backup was made under.)"
  fi
  echo "Going from $previous to $commit; the database stays as it is (migration $db_schema)"
  stage=before-switch
  use_checkout "$commit" || fail "the checkout did not move to $commit"
  version=$commit
  compose --profile ops config --quiet
  stage=switching
  switch_to_images api worker web caddy
  finish_switch
  record_release rolled-back "$schema" "$river" "$images" -
  echo "lookly-deploy: $commit is running again"
  exit 0
fi

images=$(image_ids "$commit") ||
  fail "the images of $commit are not on this server; nothing was changed. Start Deploy again on GitHub: it sends them first"
echo "Fetching $branch from $repo"
# With an end, so that a connection that hangs does not hold the lock for ever.
timeout -k 10 300 git -c maintenance.auto=false -c gc.auto=0 fetch --quiet "$repo" "+refs/heads/$branch:refs/remotes/origin/$branch" 8>&- 9>&- ||
  fail "$branch could not be fetched from GitHub; nothing was changed"
latest=$(git rev-parse --verify --quiet "refs/remotes/origin/$branch^{commit}") ||
  fail "$branch is not on GitHub"
[ "$commit" = "$latest" ] ||
  fail "$commit is not the latest commit of $branch (that is $latest); start Deploy again"
# Forward only: after a force-push the branch's latest commit can lack what
# runs, or what last migrated the database; it must hold both.
last_migrated=''
if [ -f "$releases" ]; then last_migrated=$(awk -F '\t' '$2 == "migrating" { c = $3 } END { print c }' "$releases"); fi
for past in "$previous" "${last_migrated:-$previous}"; do
  git merge-base --is-ancestor "$past" "$commit" ||
    fail "$commit does not contain $past, which ran here (was the branch force-pushed?); it is not deployed"
done
schema=$(newest_migration "$commit")
is_number "$schema" || fail "no migration was found in $commit; nothing was changed"

stage=before-switch
use_checkout "$commit" || fail "the checkout did not move to $commit"
version=$commit
deploy/server-env-check.sh deploy/server.env
compose --profile ops config --quiet
start_database
[ "$db_schema" -le "$schema" ] ||
  fail "the database is at migration $db_schema, newer than the newest of $commit ($schema); it is not deployed"
if [ "$db_tables" -eq 0 ] && [ -z "$(recent)" ]; then
  echo "The database is empty and no release has run here: a first deployment, with nothing to back up"
elif stack_backups_off deploy/server.env; then
  no_backup='none, LOOKLY_BACKUPS=off on this staging server'
  echo "NO BACKUP is made before this deployment: LOOKLY_BACKUPS=off on this staging server. If a migration damages the data, it cannot be brought back"
else
  echo "Backing up before the deployment"
  back_up=$(LOOKLY_VERSION=$version deploy/backup.sh --reason pre-deploy </dev/null 2>>"$details" 9>&-) ||
    fail "the backup failed (exit $?), so nothing was migrated or switched. $see_details Fix it (docs/deploy/backups.md), then start Deploy again"
  back_up=$(printf '%s\n' "$back_up" | tail -n 1)
  printf '%s\n' "$back_up" | grep -Eqx '[0-9]{8}T[0-9]{6}Z-pre-deploy' ||
    fail "the backup named no backup id, so nothing was migrated or switched"
fi
stage=migrating
record migrating "$db_schema" "$db_river" "$images" "${back_up:--}"
echo "Migrating the database from $db_schema to $schema"
compose run --rm --no-deps -T migrate </dev/null >>"$details" 2>&1 ||
  fail "the migrations failed (exit $?). $see_details"
read_database || fail "the database's version could not be read after the migrations (above)"
[ "$db_schema" -eq "$schema" ] ||
  fail "after its migrations the database is at $db_schema, not $schema: the image is not this commit's"
stage=switching
echo "Switching to $commit"
switch_to_images postgres
switch_to_images api worker web caddy
finish_switch
record_release deployed "$schema" "$db_river" "$images" "${back_up:--}"
echo "lookly-deploy: $commit is running"
echo "Releases a rollback can go to, newest first:"
list_releases
