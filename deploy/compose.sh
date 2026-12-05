#!/bin/sh
# docker compose with the base file, the server overlay and deploy/server.env.
# Usage (from any directory): deploy/compose.sh up -d --build | up -d --wait api web caddy | ps | logs -f api
set -eu
cd "$(dirname "$0")/.."
if [ ! -f deploy/server.env ]; then
  echo "deploy/server.env is missing: copy deploy/server.env.example and fill it in (docs/deploy/staging.md)" >&2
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
# the server. It runs with an empty environment instead: only what docker itself
# needs, the version, the demo seed's two credentials (deploy/demo/README.md),
# which `run -e DEMO_EMAIL -e DEMO_PASSWORD` passes on by name, and the admin
# command's password (docs/deploy/staging.md), passed on by `run -e ADMIN_PASSWORD`.
set --  -f docker-compose.yml -f deploy/compose.server.yml --env-file deploy/server.env "$@"
exec env -i \
  PATH="$PATH" HOME="${HOME:-/root}" LOOKLY_VERSION="$LOOKLY_VERSION" \
  ${DOCKER_HOST:+DOCKER_HOST="$DOCKER_HOST"} \
  ${DOCKER_CONTEXT:+DOCKER_CONTEXT="$DOCKER_CONTEXT"} \
  ${DOCKER_CONFIG:+DOCKER_CONFIG="$DOCKER_CONFIG"} \
  ${DOCKER_CERT_PATH:+DOCKER_CERT_PATH="$DOCKER_CERT_PATH"} \
  ${DOCKER_TLS_VERIFY:+DOCKER_TLS_VERIFY="$DOCKER_TLS_VERIFY"} \
  ${DEMO_EMAIL:+DEMO_EMAIL="$DEMO_EMAIL"} \
  ${DEMO_PASSWORD:+DEMO_PASSWORD="$DEMO_PASSWORD"} \
  ${ADMIN_PASSWORD:+ADMIN_PASSWORD="$ADMIN_PASSWORD"} \
  docker compose "$@"
