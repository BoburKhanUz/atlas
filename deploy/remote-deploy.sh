#!/bin/sh
# The server side of the Deploy workflow (.github/workflows/deploy.yml).
# deploy/setup-server.sh installs it as /usr/local/sbin/lookly-deploy (root's)
# and writes /etc/lookly-deploy.conf: DIR (root's own clone, /opt/lookly), BRANCH
# and REPO (the GitHub address). It creates the user lookly-deploy, whose only
# key (in a root-owned authorized_keys) has command="/usr/local/sbin/lookly-deploy",
# and lets that user run this script as root without a password, nothing else.
# Requests, as the SSH command:
#   check                 the key and the settings work; nothing changes
#   deploy <commit id>    deploys that commit if it is still the latest commit
#                         of BRANCH on GitHub (no older commit: no downgrade)
# The deployment runs in its own session with its output in
# /var/log/lookly-deploy.log, so a dropped connection or a cancelled run does not
# stop it half-way; the SSH connection follows that log.
set -eu

self=/usr/local/sbin/lookly-deploy
conf=/etc/lookly-deploy.conf
lock=/run/lookly-deploy.lock
log=/var/log/lookly-deploy.log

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
      is_commit "$commit" || fail "not a full commit id"
      exec sudo -n "$self" deploy "$commit"
      ;;
    *) fail "the requests are: check | deploy <full commit id>" ;;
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
# Root builds and runs what is in DIR, so only root may change it.
[ "$(stat -c %u "$dir")" -eq 0 ] && [ "$(stat -c %u "$dir/.git")" -eq 0 ] ||
  fail "$dir is not root's own clone; run deploy/setup-server.sh"

action=${1:-}
commit=${2:-}
case "$action" in
  check)
    echo "lookly-deploy: ready to deploy $branch of $repo in $dir"
    exit 0
    ;;
  deploy | run) is_commit "$commit" || fail "not a full commit id" ;;
  *) fail "usage: $self check | deploy <full commit id>" ;;
esac

if [ "$action" = deploy ]; then
  # One deployment at a time; the background run inherits the lock.
  exec 9>"$lock"
  flock -n 9 || fail "another deployment (or deploy/setup-server.sh) is running"
  : >"$log"
  chmod 640 "$log"
  setsid nohup "$self" run "$commit" >"$log" 2>&1 </dev/null &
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
echo "Fetching $branch from $repo"
git fetch --quiet "$repo" "+refs/heads/$branch:refs/remotes/origin/$branch"
latest=$(git rev-parse --verify --quiet "refs/remotes/origin/$branch^{commit}") ||
  fail "$branch is not on GitHub"
[ "$commit" = "$latest" ] ||
  fail "$commit is not the latest commit of $branch (that is $latest); start Deploy again"
[ -z "$(git status --porcelain)" ] ||
  fail "$dir has local changes (git status); a deployment builds only what is on GitHub"
git checkout --quiet -B "$branch" "$commit"
[ "$(git rev-parse HEAD)" = "$commit" ] || fail "the checkout did not move to $commit"
LOOKLY_VERSION=$(git rev-parse --short HEAD)
export LOOKLY_VERSION
echo "Building and starting $LOOKLY_VERSION (the database migrations run first)"
deploy/compose.sh up -d --build
deploy/compose.sh up -d --wait api web caddy
# The images of earlier versions are left without a name, and the build cache
# grows with every build; drop both so the disk does not fill up.
docker image prune -f >/dev/null ||
  echo "lookly-deploy: warning: old images were not pruned (docker image prune failed)" >&2
docker builder prune -f --filter until=168h >/dev/null ||
  echo "lookly-deploy: warning: the build cache was not pruned (docker builder prune failed)" >&2
echo "lookly-deploy: $LOOKLY_VERSION is running"
