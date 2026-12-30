#!/bin/sh
# Checks what Lookly's two Caddy servers (deploy/caddy, deploy/edge) write into
# their logs about a request they could not pass on: the path stays, so a fault
# can be found, and the values that open something (a one-time link's token, a
# photo link's signature, the Telegram webhook's secret) do not. Each real
# Caddyfile runs in the image the server runs, against an upstream that does
# not answer. Needs Docker; publishes no port.
# Usage: deploy/caddy-log-test.sh
# shellcheck disable=SC2016,SC2317 # sh -c expands them; check calls has and lacks
set -eu

cd "$(dirname "$0")/.."
image=caddy:2.11-alpine
name="lookly-caddy-log-test-$$"
work=$(mktemp -d)
trap 'docker rm -f "$name" >/dev/null 2>&1 || true; rm -rf "$work"' EXIT
failed=0
check() { # check <what> <command...>
  what=$1
  shift
  if "$@"; then echo "ok    $what"; else echo "FAIL  $what"; failed=1; fi
}
has() { grep -qF -e "$1" "$work/log"; }
lacks() { ! has "$1"; }

mkdir -p "$work/caddy" "$work/edge/sites"
cp deploy/caddy/Caddyfile "$work/caddy/"
cp deploy/edge/Caddyfile "$work/edge/"
printf ':80 {\n\treverse_proxy 127.0.0.1:9\n}\n' >"$work/edge/sites/lookly.caddy"
chmod -R a+rX "$work"

for config in caddy edge; do
  docker run -d --name "$name" --add-host api:127.0.0.1 --add-host web:127.0.0.1 -e SITE_ADDRESS=:80 \
    -v "$work/$config:/etc/caddy:ro" "$image" >/dev/null
  # ask <path and query>: the request, which must fail in Caddy itself (502).
  ask() {
    docker exec "$name" wget -q -T 5 -O /dev/null --header 'X-Telegram-Bot-Api-Secret-Token: hook-value-1' \
      "http://127.0.0.1$1" 2>&1 | grep -q ' 502 '
  }
  tries=0
  until ask /api/ready; do
    tries=$((tries + 1))
    [ "$tries" -lt 30 ] || { echo "FAIL  $config: Caddy does not answer 502"; docker logs "$name" 2>&1 | tail -n 20; exit 1; }
    sleep 1
  done
  ask '/reset-password?token=reset-value-1&lang=uz' || failed=1
  ask '/api/media/photo-1?exp=1799999999&sig=sig-value-1' || failed=1
  ask '/api/v1/other?sig=sig-value-2&token=reset-value-2&token=reset-value-3' || failed=1
  docker logs "$name" >"$work/log" 2>&1
  docker rm -f "$name" >/dev/null
  check "$config: a failed request is logged with its path and its other parameters" sh -c \
    'grep -F /reset-password "$1" | grep -qF lang=uz && grep -F /api/media/photo-1 "$1" | grep -qF exp=1799999999' sh "$work/log"
  check "$config: no link's token is logged" lacks reset-value
  check "$config: no photo link's signature is logged" lacks sig-value
  check "$config: the Telegram webhook's secret is not logged" lacks hook-value
done
exit "$failed"
