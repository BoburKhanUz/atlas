#!/bin/sh
# Checks the shared entrance's configuration (/opt/edge/Caddyfile and every
# sites/*.caddy) and applies it without stopping any site. A mistake is
# reported and nothing changes; fix the file and run this again. Run as root:
#   sudo /opt/edge/reload.sh
set -eu
cd "$(dirname "$0")"
docker compose up -d caddy >/dev/null 2>&1 || docker compose up -d caddy
if ! out=$(docker compose exec -T caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile 2>&1); then
  printf '%s\n' "$out" | grep -v '"level":"info"' >&2
  echo "edge: the configuration has a mistake (above); nothing was changed" >&2
  exit 1
fi
docker compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile
echo "edge: configuration applied"
