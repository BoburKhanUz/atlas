#!/bin/sh
# docker compose with the base file, the server overlay and deploy/server.env.
# Usage (from any directory): deploy/compose.sh up -d --build | up -d --wait api web caddy | ps | logs -f api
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
env=$(sed -n 's/^LOOKLY_ENV=//p' deploy/server.env | tail -n 1)
case "$env" in
  staging | production) ;;
  *)
    echo "deploy/server.env: LOOKLY_ENV must be staging or production, not '$env'" >&2
    exit 1
    ;;
esac
# The build's version, shown by GET /api/health: the checked-out commit.
LOOKLY_VERSION="${LOOKLY_VERSION:-$(git rev-parse --short HEAD 2>/dev/null || echo unknown)}"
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
exec docker compose -f docker-compose.yml -f deploy/compose.server.yml --env-file deploy/server.env "$@"
