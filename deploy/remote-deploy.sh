#!/bin/sh
# The server side of the Deploy workflow (.github/workflows/deploy.yml).
# deploy/setup-server.sh installs it as /usr/local/sbin/lookly-deploy (root's),
# writes /etc/lookly-deploy.conf (the checkout and its branch), lets the sudo
# user run it as root without a password, and puts GitHub's key in that user's
# authorized_keys with command="/usr/local/sbin/lookly-deploy": the key can run
# this and nothing else. The request is "deploy <full commit id>"; only a commit
# of the configured branch is deployed.
set -eu

fail() { echo "lookly-deploy: $*" >&2; exit 1; }
is_commit() { printf '%s\n' "$1" | grep -Eqx '[0-9a-f]{40}'; }

if [ "$(id -u)" -ne 0 ]; then
  # Called through SSH by GitHub's key: check the request, then become root.
  request=${SSH_ORIGINAL_COMMAND:-}
  case "$request" in
    "deploy "*) commit=${request#deploy } ;;
    *) fail "the only request is: deploy <full commit id>" ;;
  esac
  is_commit "$commit" || fail "not a full commit id"
  exec sudo -n /usr/local/sbin/lookly-deploy "$commit"
fi

commit=${1:-}
is_commit "$commit" || fail "not a full commit id"
conf=/etc/lookly-deploy.conf
[ -f "$conf" ] || fail "$conf is missing; run deploy/setup-server.sh"
dir=$(sed -n 's/^DIR=//p' "$conf" | tail -n 1)
branch=$(sed -n 's/^BRANCH=//p' "$conf" | tail -n 1)
case "$dir" in /*) ;; *) fail "DIR in $conf is not an absolute path" ;; esac
printf '%s\n' "$branch" | grep -Eqx '[A-Za-z0-9._/-]+' || fail "BRANCH in $conf is not a branch name"
cd "$dir"
[ -x deploy/compose.sh ] || fail "$dir is not a Lookly checkout"

# One deployment at a time.
exec 9>/run/lookly-deploy.lock
flock -n 9 || fail "another deployment is running"

# Git runs as the checkout's owner, so the files keep their owner.
owner=$(stat -c %U .)
as_owner() { runuser -u "$owner" -- "$@"; }
echo "Fetching $branch"
as_owner git fetch --quiet origin "$branch"
as_owner git merge-base --is-ancestor "$commit" "origin/$branch" ||
  fail "commit $commit is not on $branch"
as_owner git checkout --quiet --detach "$commit"
LOOKLY_VERSION=$(as_owner git rev-parse --short HEAD)
export LOOKLY_VERSION
echo "Building and starting $LOOKLY_VERSION"
deploy/compose.sh up -d --build
deploy/compose.sh up -d --wait api web caddy
# The images of earlier versions are left without a name; drop them so the
# disk does not fill up deployment after deployment.
docker image prune -f >/dev/null
echo "lookly-deploy: $LOOKLY_VERSION is running"
