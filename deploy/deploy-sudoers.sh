#!/bin/sh
# Prints the sudo rule of the deployment user (deploy/setup-server.sh installs it
# as /etc/sudoers.d/lookly-deploy): root's deploy/remote-deploy.sh without a
# password, with the exact arguments of its requests and nothing else. Each hex
# digit is spelled out as a character class, which every version of sudo matches
# one for one: no `*`, which would also match spaces and more arguments.
# Usage: deploy/deploy-sudoers.sh <user>
set -eu
user=${1:-}
case "$user" in '' | *[!a-z0-9-]*) echo "usage: deploy/deploy-sudoers.sh <user>" >&2; exit 2 ;; esac
command=/usr/local/sbin/lookly-deploy
digits() { # digits <n>: a pattern of n lower-case hex digits
  n=$1
  while [ "$n" -gt 0 ]; do
    printf '[0-9a-f]'
    n=$((n - 1))
  done
}
commit=$(digits 40)
sum=$(digits 64)
printf '%s ALL=(root) NOPASSWD: %s check' "$user" "$command"
for request in "load $commit $sum" "deploy $commit" "rollback $commit"; do
  printf ', \\\n  %s %s, \\\n  %s %s production' "$command" "$request" "$command" "$request"
done
printf '\n'
