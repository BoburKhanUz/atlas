#!/usr/bin/env bash
# The server of the device journeys (integration_test/, docs/plan/M6.md):
# the Go API and its worker on a fresh PostgreSQL database, with the mock AI,
# mock weather, local storage and mail written to an outbox, as the browser
# suite runs them. It migrates the database, starts both, waits until the API
# answers, then stays in the foreground until it is stopped (or one of them
# exits). Beside them mail_codes.py answers, on the next port, which code was
# mailed to an address: the journeys sign in with it, and a device cannot read
# this computer's files. Never deployed; no key is read or needed.
#
#   LOOKLY_BINARY=<built lookly> DATABASE_URL=<empty PostgreSQL 16 database> \
#     tool/device_journeys/server.sh [port]          # default port 8080
#
# The app reaches it at http://10.0.2.2:<port> from the Android emulator and
# at http://127.0.0.1:<port> from the iPhone simulator or a desktop build.
set -euo pipefail

: "${LOOKLY_BINARY:?LOOKLY_BINARY is not set (cd apps/api && go build -tags nodynamic -o <path> ./cmd/lookly)}"
: "${DATABASE_URL:?DATABASE_URL is not set (an empty PostgreSQL 16 database)}"
port="${1:-8080}"
[[ "$port" =~ ^[0-9]+$ ]] || { echo "port must be a number" >&2; exit 2; }

work="$(mktemp -d "${TMPDIR:-/tmp}/lookly-journeys.XXXXXX")"
export LOOKLY_ENV=test LOOKLY_LOG_LEVEL="${LOOKLY_LOG_LEVEL:-warn}" DATABASE_URL
# Loopback only: the emulator's 10.0.2.2 is the host's loopback, and the
# simulator and a desktop build share it.
export LOOKLY_HTTP_ADDR="127.0.0.1:$port"
JWT_SECRET="$(openssl rand -hex 32)"
MEDIA_SIGNING_SECRET="$(openssl rand -hex 32)"
SESSION_ENC_KEY="$(openssl rand -base64 32)"
export JWT_SECRET MEDIA_SIGNING_SECRET SESSION_ENC_KEY
# Local storage whatever the shell holds: test photos never reach a bucket.
export STORAGE_DRIVER=local STORAGE_LOCAL_DIR="$work/storage" MAIL_TRANSPORT=outbox MAIL_OUTBOX_DIR="$work/mail"
unset R2_ENDPOINT R2_BUCKET R2_REGION R2_ACCESS_KEY_ID R2_SECRET_ACCESS_KEY
export COOKIE_SECURE=0 WEATHER_PROVIDER=mock
# The mock AI whatever the shell holds: no provider is routed, no key is seen.
export AI_LLM_PROVIDER=mock AI_VISION_PROVIDER=mock
unset AI_LLM_MODEL AI_VISION_MODEL AI_STYLIST_PROVIDER AI_STYLIST_MODEL AI_OUTFIT_PROVIDER AI_OUTFIT_MODEL \
  AI_APPROVED_PROVIDERS GEMINI_API_KEY OPENAI_API_KEY
mkdir -p "$STORAGE_LOCAL_DIR" "$MAIL_OUTBOX_DIR"

pids=()
stop() {
  for pid in ${pids[@]+"${pids[@]}"}; do kill "$pid" 2>/dev/null || true; done
  wait 2>/dev/null || true
  rm -rf "$work"
}
trap stop EXIT
trap 'exit 0' INT TERM

"$LOOKLY_BINARY" migrate
"$LOOKLY_BINARY" migrate river

"$LOOKLY_BINARY" serve & pids+=("$!")
"$LOOKLY_BINARY" worker & pids+=("$!")
python3 "$(dirname "$0")/mail_codes.py" "$MAIL_OUTBOX_DIR" "$((port + 1))" & pids+=("$!")

for _ in $(seq 1 60); do
  if curl -fsS "http://127.0.0.1:$port/api/health" >/dev/null 2>&1; then
    echo "journey server ready on port $port"
    # Any of them ending ends the run: a journey without its worker would wait
    # for an analysis that never comes, one without the codes cannot sign in.
    # (A loop, not `wait -n`: macOS ships bash 3.2.)
    while kill -0 "${pids[0]}" 2>/dev/null && kill -0 "${pids[1]}" 2>/dev/null &&
      kill -0 "${pids[2]}" 2>/dev/null; do sleep 2; done
    echo "the journey server's API, worker or mail_codes.py exited" >&2
    exit 1
  fi
  sleep 1
done
echo "the journey server did not answer on port $port within 60 s" >&2
exit 1
