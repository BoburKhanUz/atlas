#!/bin/sh
# docker compose with the base file, the server overlay and deploy/server.env.
# Usage (from any directory): deploy/compose.sh up -d --no-build | up -d --no-build --wait api web caddy | ps | logs -f api
# It builds nothing (ADR 0022): the images are the ones CI tested, which the
# Deploy workflow loads (deploy/remote-deploy.sh).
# The Compose project is the environment's (deploy/stack.sh).
set -eu
cd "$(dirname "$0")/.."
if [ ! -f deploy/server.env ]; then
  echo "deploy/server.env is missing: copy deploy/server.env.example and fill it in (docs/deploy/staging.md)" >&2
  exit 1
fi
if [ ! -r deploy/server.env ]; then
  echo "deploy/server.env is not readable by this user: run it with sudo (sudo deploy/compose.sh ...)" >&2
  exit 1
fi
# A server runs as staging or production only: development would allow the mock
# AI, mail written to files and cookies without Secure on a public address.
# shellcheck source=deploy/stack.sh
. deploy/stack.sh
env=$(stack_env deploy/server.env) || exit 1
project=$(stack_project "$env") || {
  echo "deploy/server.env: LOOKLY_ENV must be staging or production, not '$env'" >&2
  exit 1
}
memory=$(stack_memory deploy/server.env) || exit 1
# The images' tag and the version GET /api/health shows: the checked-out
# commit, by its full id (the checkout is the release that runs, ADR 0022).
LOOKLY_VERSION="${LOOKLY_VERSION:-$(git rev-parse HEAD 2>/dev/null || echo unknown)}"
export LOOKLY_VERSION
# Compose lets a variable of the calling shell win over --env-file, so a stray
# `export LOOKLY_ENV=development` (or COOKIE_SECURE=0, an AI key...) would reach
# the server. Every variable is therefore cleared except what docker itself
# needs, the version, the demo seed's two credentials (deploy/demo/README.md),
# which `run -e DEMO_EMAIL -e DEMO_PASSWORD` passes on by name, and the admin
# command's password (docs/deploy/staging.md), passed on by `run -e ADMIN_PASSWORD`.
# They are cleared with unset rather than `env -i NAME=value`, so no value (a
# password above all) is ever on a command line, where other users could read it.
keep=" PATH HOME LOOKLY_VERSION DOCKER_HOST DOCKER_CONTEXT DOCKER_CONFIG DOCKER_CERT_PATH DOCKER_TLS_VERIFY DEMO_EMAIL DEMO_PASSWORD ADMIN_PASSWORD "
HOME=${HOME:-/root}
export HOME
set -f
# shellcheck disable=SC2013 # names hold no spaces (checked below)
for name in $(awk 'BEGIN { for (k in ENVIRON) print k }'); do
  case "$name" in
    *[!A-Za-z0-9_]* | [0-9]*)
      echo "deploy/compose.sh: the environment holds '$name', which cannot be cleared; run it from a clean shell" >&2
      exit 1
      ;;
  esac
  case "$keep" in
    *" $name "*) eval "[ -n \"\${$name:-}\" ]" || unset "$name" ;; # an empty one is dropped
    *) unset "$name" ;;
  esac
done
set +f
# Each environment's own Compose project (deploy/stack.sh): staging "atlas",
# production "lookly-production". It is given with -p, which stands above
# COMPOSE_PROJECT_NAME and the overlay's name: (stack_env refuses a COMPOSE_*
# line in deploy/server.env as well); the overlay's name: takes it from
# LOOKLY_COMPOSE_PROJECT, so the overlay used without this script is refused.
LOOKLY_COMPOSE_PROJECT=$project
export LOOKLY_COMPOSE_PROJECT
# Each container's memory limit (deploy/stack.sh), half of it as its
# reservation (what the kernel leaves it when the server runs short), and
# GOMEMLIMIT at 85 %: Go collects harder before the container is stopped.
while read -r name mib; do
  export "LOOKLY_MEM_$name=${mib}m" "LOOKLY_MEMRES_$name=$((mib / 2))m" "LOOKLY_GOMEMLIMIT_$name=$((mib * 85 / 100))MiB"
done <<EOF
$memory
EOF
exec docker compose -p "$project" -f docker-compose.yml -f deploy/compose.server.yml --env-file deploy/server.env "$@"
