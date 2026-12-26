#!/bin/sh
# Boots a server stack as deploy/compose.sh runs it, from the API image built
# before (CI's docker job builds it; nothing is built here), with throwaway
# settings written by deploy/new-server-env.sh (P0-E, docs/deploy/production.md):
#   staging     PostgreSQL, lookly migrate, the API and the worker start and turn
#               healthy, with the fake SMS sender (a staging-only setting) on.
#               Then each setting that takes real money, one at a time, stops
#               serve and worker with exit 2 and its own message: Apple's
#               Production, Payme's live checkout, Click.
#   production  PostgreSQL and lookly migrate run in production mode. The API
#               and the worker stop at start-up with exit 2 and the one message
#               of the draft legal texts (D7): the settings' own checks of a clean
#               production configuration passed (the start-up steps after the
#               legal check, such as the database and storage, are not reached).
#               Then each other staging-only
#               setting, one at a time, stops them with exit 2 and its own
#               message instead: the fake SMS sender, Apple's Sandbox and a Payme
#               checkout other than the live one.
# It writes a throwaway deploy/server.env, refuses to run when one exists (a
# real server's settings are never touched) and removes the stack and its
# volumes at the end. No network service is called.
# Usage: deploy/stack-test.sh staging|production
set -eu
cd "$(dirname "$0")/.."
env=${1:-}
case "$env" in staging | production) ;; *) echo "usage: deploy/stack-test.sh staging|production" >&2; exit 2 ;; esac
if [ -e deploy/server.env ]; then
  echo "stack-test: deploy/server.env exists; run this in a checkout without server settings" >&2
  exit 1
fi
cleanup() {
  if [ -e deploy/server.env ]; then deploy/compose.sh down -v --remove-orphans >/dev/null 2>&1 || true; fi
  rm -f deploy/server.env deploy/server.env.?????? # new-server-env's temporary file, if it stopped half-way
}
trap cleanup EXIT
trap 'cleanup; exit 130' HUP INT TERM
failures=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1" >&2; failures=$((failures + 1)); }

# Throwaway answers, in deploy/new-server-env.sh's order. The two age keys have
# the form of public keys and open nothing; the addresses are never called.
key=sk-test-$(openssl rand -hex 16)
if [ "$env" = production ]; then
  age_a=age1$(printf 'q%.0s' $(seq 58))
  age_b=age1$(printf 'p%.0s' $(seq 58))
  printf '%s\n' "$key" "$age_a" "$age_b" offsite:lookly-backups-ci/production https://ci-account.r2.example.com \
    CIACCESSKEY0123456789 ci-secret-0123456789abcdef https://hc-ping.example/ci-backup \
    123456789:ci-bot-token -1001234567890 https://hc-ping.example/ci-monitor |
    deploy/new-server-env.sh --env production lookly.example.com >/dev/null
else
  printf '%s\n' "$key" "" "" | deploy/new-server-env.sh staging.example.com >/dev/null
  # A staging-only setting, which staging takes.
  sed -i 's/^LOOKLY_SMS_PROVIDER=$/LOOKLY_SMS_PROVIDER=fake/' deploy/server.env
  grep -qx LOOKLY_SMS_PROVIDER=fake deploy/server.env
fi
deploy/server-env-check.sh deploy/server.env >/dev/null
compose() { deploy/compose.sh "$@"; }

legal='LOOKLY_ENV=production refuses to start: the legal texts are not final: '
# refuses <what> <first words of the one message> [-e NAME=value ...]: serve
# and worker each exit 2 with that message, and with no other refusal.
refuses() {
  what=$1
  want=$2
  shift 2
  for command in serve worker; do
    code=0
    # A refusal comes within seconds; a command that starts instead (final
    # legal texts) is stopped after 120 s and counted as a failure. No
    # standard input: under timeout the command runs in the background and
    # would stop at a read from a terminal.
    out=$(timeout 120 deploy/compose.sh run --rm --no-deps -T "$@" api "$command" </dev/null 2>&1) || code=$?
    # The settings' refusals follow "invalid configuration:", one a line.
    refusals=$(printf '%s\n' "$out" | grep -Ec -e "^$legal" -e '^[A-Z][A-Z0-9_]+: ') || true
    if [ "$code" -eq 2 ] && printf '%s\n' "$out" | grep -qF -- "$want" && [ "$refusals" -eq 1 ]; then
      ok "$env, $what: $command exits 2 with its message"
    else
      bad "$env, $what: $command exited $code: $out"
    fi
  done
}

if [ "$env" = staging ]; then
  if compose up -d --no-build --wait --wait-timeout 180 api worker; then
    ok "staging: PostgreSQL, migrate, the API and the worker start and turn healthy (fake SMS on)"
  else
    bad "staging: the stack did not turn healthy"
    compose logs --no-color --tail 50 migrate api worker >&2 || true
  fi
  if out=$(compose exec -T api /lookly health 2>&1); then ok "staging: the API answers its health check"; else bad "staging: the API's health check: $out"; fi
  # Staging takes no real money (owner decision, 2026-12-25).
  refuses "Apple's Production" "LOOKLY_APPLE_ENVIRONMENT: Production takes real purchases: not on staging" \
    -e LOOKLY_APPLE_ROOT_CA_FILE=/apple-root.cer -e LOOKLY_APPLE_ENVIRONMENT=Production
  refuses "Payme's live checkout" "LOOKLY_PAYME_CHECKOUT_URL: must be Payme's test checkout on staging" \
    -e LOOKLY_PAYME_CHECKOUT_URL=https://checkout.paycom.uz
  refuses "Click" "LOOKLY_CLICK_SERVICE_ID: Click has no test checkout: not on staging" -e LOOKLY_CLICK_SERVICE_ID=1
else
  compose up -d --no-build --wait --wait-timeout 120 postgres
  if out=$(compose run --rm -T migrate 2>&1); then
    ok "production: lookly migrate runs in production mode"
  else
    bad "production: lookly migrate failed: $out"
  fi
  refuses "clean settings, the draft legal texts" "$legal"
  sed -i 's/^LOOKLY_SMS_PROVIDER=$/LOOKLY_SMS_PROVIDER=fake/' deploy/server.env
  refuses "the fake SMS sender" "LOOKLY_SMS_PROVIDER: fake only writes files"
  sed -i 's/^LOOKLY_SMS_PROVIDER=fake$/LOOKLY_SMS_PROVIDER=/' deploy/server.env
  refuses "Apple's Sandbox" "LOOKLY_APPLE_ENVIRONMENT: Sandbox takes test purchases: not in production" \
    -e LOOKLY_APPLE_ROOT_CA_FILE=/apple-root.cer -e LOOKLY_APPLE_ENVIRONMENT=Sandbox
  refuses "Payme's test checkout" "LOOKLY_PAYME_CHECKOUT_URL: must be https://checkout.paycom.uz (Payme's live checkout) in production" \
    -e LOOKLY_PAYME_CHECKOUT_URL=https://checkout.test.paycom.uz
  # The refusals came from the settings: the same run with none of them is
  # stopped only by the legal texts again.
  refuses "clean settings again" "$legal"
fi

if [ "$failures" -gt 0 ]; then
  echo "stack-test ($env): $failures failed" >&2
  exit 1
fi
echo "stack-test ($env) passed"
