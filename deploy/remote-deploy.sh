#!/bin/sh
# The server side of the Deploy workflow (.github/workflows/deploy.yml).
# deploy/setup-server.sh installs it as /usr/local/sbin/lookly-deploy (root's)
# and writes /etc/lookly-deploy.conf: DIR (root's own clone, /opt/lookly), BRANCH
# and REPO (the GitHub address). It creates the user lookly-deploy, whose only
# key (in a root-owned authorized_keys) has command="/usr/local/sbin/lookly-deploy",
# and lets that user run this script as root without a password, with the
# arguments "check" or "deploy ..." only.
# Requests, as the SSH command:
#   check                 the key and the settings work; nothing changes
#   deploy <commit id>    deploys that commit if it is still the latest commit
#                         of BRANCH on GitHub (no older commit: no downgrade);
#                         a staging server's request
#   deploy <commit id> production
#                         the same, on a production server
# The server compares the request's target with LOOKLY_ENV in DIR's
# deploy/server.env and refuses a request meant for the other server, so a
# GitHub environment holding the other server's key and address cannot deploy
# there (deploy/stack.sh, docs/deploy/production.md). Staging's request keeps
# the form it had before production existed, which the staging server's script
# takes whether or not it was installed before targets.
# The deployment runs in its own session with its output in
# /var/lib/lookly/deploy.log, so a dropped connection or a cancelled run does not
# stop it half-way; the SSH connection follows that log.
set -eu

self=/usr/local/sbin/lookly-deploy
conf=/etc/lookly-deploy.conf
lock=/run/lookly-deploy.lock
# In a directory only root can change (not /var/log, where the syslog group may
# replace entries with links to other files).
log_dir=/var/lib/lookly
log=$log_dir/deploy.log

fail() { echo "lookly-deploy: $*" >&2; exit 1; }
# Exactly 40 lower-case hex digits: no newline, option or anything else.
is_commit() {
  case "$1" in *[!0-9a-f]*) return 1 ;; esac
  [ "${#1}" -eq 40 ]
}

if [ "$(id -u)" -ne 0 ]; then
  # Called through SSH by GitHub's key: check the request, then become root.
  request=${SSH_ORIGINAL_COMMAND:-}
  case "$request" in
    check) exec sudo -n "$self" check ;;
    "deploy "*)
      commit=${request#deploy }
      case "$commit" in
        *" "*)
          target=${commit#* }
          commit=${commit%% *}
          [ "$target" = production ] || fail "the only target named in a request is production"
          ;;
        *) target='' ;;
      esac
      is_commit "$commit" || fail "not a full commit id"
      if [ -n "$target" ]; then exec sudo -n "$self" deploy "$commit" "$target"; fi
      exec sudo -n "$self" deploy "$commit"
      ;;
    *) fail "the requests are: check | deploy <full commit id> [production]" ;;
  esac
fi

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
# Root builds and runs what is in DIR, so only root may change any of it.
foreign=$(find "$dir" -xdev \( ! -user root -o \( -perm -0002 ! -type l \) \) -print -quit)
[ -z "$foreign" ] || fail "$foreign is not root's alone; $dir must be root's own clone (deploy/setup-server.sh)"

# The server's own environment, as deploy/compose.sh reads it.
# shellcheck source=deploy/stack.sh
. "$dir/deploy/stack.sh"
[ -r "$dir/deploy/server.env" ] || fail "$dir/deploy/server.env is missing"
server_env=$(stack_env "$dir/deploy/server.env") || fail "$dir/deploy/server.env is refused (above)"
stack_project "$server_env" >/dev/null || fail "LOOKLY_ENV in $dir/deploy/server.env is not staging or production"

action=${1:-}
commit=${2:-}
target=${3:-}
[ "$#" -le 3 ] || fail "usage: $self check | deploy <full commit id> [production]"
case "$action" in
  check)
    echo "lookly-deploy: ready to deploy $branch of $repo in $dir, a $server_env server"
    exit 0
    ;;
  deploy | run) is_commit "$commit" || fail "not a full commit id" ;;
  *) fail "usage: $self check | deploy <full commit id> [production]" ;;
esac
if ! stack_target_matches "$server_env" "$target"; then
  fail "this is the ${server_env} server, and the request was for ${target:-staging}: nothing was deployed. The GitHub environment of that target holds this server's key and address; put the right server's in it (docs/deploy/production.md)"
fi

if [ "$action" = deploy ]; then
  # One deployment at a time; the background run inherits the lock.
  exec 9>"$lock"
  flock -n 9 || fail "another deployment (or deploy/setup-server.sh) is running"
  [ ! -L "$log_dir" ] || fail "$log_dir is a link"
  install -d -o root -g root -m 750 "$log_dir"
  rm -f "$log"
  (umask 077 && : >"$log")
  setsid -w nohup "$self" run "$commit" ${target:+"$target"} >"$log" 2>&1 </dev/null &
  pid=$!
  tail -n +1 -f --pid="$pid" "$log"
  status=0
  wait "$pid" || status=$?
  exit "$status"
fi

# run: the deployment itself. Called by "deploy" above, the lock is already
# held through the inherited descriptor; called directly, it takes the lock.
if ! flock -n 9 2>/dev/null; then
  exec 9>"$lock"
  flock -n 9 || fail "another deployment (or deploy/setup-server.sh) is running"
fi
cd "$dir"
# git never keeps the lock: no background maintenance, and descriptor 9 closed.
git() { command git -c maintenance.auto=false -c gc.auto=0 "$@" 9>&-; }
echo "Fetching $branch from $repo"
git fetch --quiet "$repo" "+refs/heads/$branch:refs/remotes/origin/$branch"
latest=$(git rev-parse --verify --quiet "refs/remotes/origin/$branch^{commit}") ||
  fail "$branch is not on GitHub"
[ "$commit" = "$latest" ] ||
  fail "$commit is not the latest commit of $branch (that is $latest); start Deploy again"
[ -z "$(git status --porcelain)" ] ||
  fail "$dir has local changes (git status); a deployment builds only what is on GitHub"
# Forward only: after a force-push the branch's latest commit can be older than
# what runs, and an older version must not run against a newer database.
git merge-base --is-ancestor HEAD "$commit" ||
  fail "$commit does not contain the running version $(git rev-parse --short HEAD) (was the branch force-pushed?); an older version is not deployed"
git checkout --quiet -B "$branch" "$commit"
[ "$(git rev-parse HEAD)" = "$commit" ] || fail "the checkout did not move to $commit"
LOOKLY_VERSION=$(git rev-parse --short HEAD)
export LOOKLY_VERSION
echo "Building and starting $LOOKLY_VERSION (the database migrations run first)"
deploy/compose.sh up -d --build
deploy/compose.sh up -d --wait api web caddy
# A changed deploy/caddy/Caddyfile does not recreate Lookly's Caddy: load it.
deploy/compose.sh exec -T caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile
# The entrance keeps its connection to edge-lookly; reload.sh restores it if
# Lookly's network was made anew.
if [ -x /opt/edge/reload.sh ] && ! /opt/edge/reload.sh; then
  echo "lookly-deploy: warning: the shared entrance did not reload (above); Lookly itself is updated" >&2
fi
# The images of earlier versions are left without a name, and the build cache
# grows with every build; drop both so the disk does not fill up.
docker image prune -f >/dev/null ||
  echo "lookly-deploy: warning: old images were not pruned (docker image prune failed)" >&2
docker builder prune -f --filter until=168h >/dev/null ||
  echo "lookly-deploy: warning: the build cache was not pruned (docker builder prune failed)" >&2
echo "lookly-deploy: $LOOKLY_VERSION is running"
