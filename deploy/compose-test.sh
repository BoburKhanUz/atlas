#!/bin/sh
# Tests deploy/compose.sh's guards (CI's docker job runs it): a server runs as
# staging or production only, and nothing in the calling shell reaches the
# containers. It writes a throwaway deploy/server.env and refuses to run when
# one exists (a real server's settings are never touched).
set -eu
cd "$(dirname "$0")/.."
if [ -e deploy/server.env ]; then
  echo "compose-test: deploy/server.env exists; run this in a checkout without server settings" >&2
  exit 1
fi
trap 'rm -f deploy/server.env' EXIT
failures=0
check() { # check <what> <command...>: the command must succeed
  what=$1
  shift
  if "$@"; then echo "ok  $what"; else echo "FAIL $what" >&2; failures=$((failures + 1)); fi
}
settings() { # settings <LOOKLY_ENV value>: a complete throwaway server.env
  {
    echo "POSTGRES_PASSWORD=$(openssl rand -hex 16)"
    echo "JWT_SECRET=$(openssl rand -base64 48)"
    echo "MEDIA_SIGNING_SECRET=$(openssl rand -base64 48)"
    echo "SESSION_ENC_KEY=$(openssl rand -base64 32)"
    echo "ATLAS_DOMAIN=staging.example.com"
    echo "LOOKLY_ENV=$1"
  } > deploy/server.env
}
refused() { ! deploy/compose.sh config --quiet 2>/dev/null; }

for env in development test "" "staging " Staging; do
  settings "$env"
  check "LOOKLY_ENV='$env' is refused" refused
done
for env in staging production; do
  settings "$env"
  check "LOOKLY_ENV=$env is accepted" deploy/compose.sh config --quiet
done

settings staging
rendered=$(LOOKLY_ENV=development COOKIE_SECURE=0 AI_ALLOW_MOCK_IN_PRODUCTION=1 OPENAI_API_KEY=from-shell deploy/compose.sh config)
service_values() { printf '%s\n' "$rendered" | grep -E "^ {6}$1:" | sort -u; }
check "the shell's LOOKLY_ENV does not win over server.env" test "$(service_values LOOKLY_ENV)" = "      LOOKLY_ENV: staging"
check "the shell's COOKIE_SECURE does not reach the services" test "$(service_values COOKIE_SECURE)" = '      COOKIE_SECURE: ""'
check "the mock AI stays off whatever the shell says" test "$(service_values AI_ALLOW_MOCK_IN_PRODUCTION)" = '      AI_ALLOW_MOCK_IN_PRODUCTION: ""'
check "the shell's AI key does not reach the services" test "$(service_values OPENAI_API_KEY)" = '      OPENAI_API_KEY: ""'

if [ "$failures" -gt 0 ]; then
  echo "compose-test: $failures failed" >&2
  exit 1
fi
echo "compose-test passed"
