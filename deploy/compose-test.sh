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

# Only the listed variables reach docker (compose.sh clears the rest with unset,
# so no value is passed as a command-line argument of `env`).
shim=$(mktemp -d)
printf '#!/bin/sh\nenv | cut -d= -f1 | sort\n' > "$shim/docker"
chmod +x "$shim/docker"
names=$(PATH="$shim:$PATH" SOME_SECRET=x ADMIN_PASSWORD=secret-pass DEMO_EMAIL='' deploy/compose.sh config)
rm -rf "$shim"
check "only docker's own variables, the version and the passwords reach docker" sh -c '! printf "%s\n" "$1" | grep -vxE "PATH|HOME|PWD|OLDPWD|SHLVL|_|LOOKLY_VERSION|ADMIN_PASSWORD|DOCKER_[A-Z_]+"' sh "$names"
check "an empty credential is dropped" sh -c '! printf "%s\n" "$1" | grep -qx DEMO_EMAIL && printf "%s\n" "$1" | grep -qx ADMIN_PASSWORD' sh "$names"

# deploy/new-server-env.sh (called by deploy/setup-server.sh) writes a settings
# file the stack accepts, readable by its owner only, and never overwrites one.
rm -f deploy/server.env
fake_key=sk-test-$(openssl rand -hex 16)
check "new-server-env refuses a value that is not an OpenAI key" sh -c '! echo not-a-key | deploy/new-server-env.sh staging.example.com 2>/dev/null && [ ! -e deploy/server.env ]'
check "new-server-env refuses a domain with a scheme" sh -c '! echo "$1" | deploy/new-server-env.sh https://staging.example.com 2>/dev/null' sh "$fake_key"
check "new-server-env writes the settings" sh -c 'echo "$1" | deploy/new-server-env.sh staging.example.com >/dev/null' sh "$fake_key"
check "the written settings are accepted" deploy/compose.sh config --quiet
check "the written settings are readable by their owner only" test "$(stat -c %a deploy/server.env)" = 600
check "the written settings carry the domain, staging and the key" sh -c 'grep -qx "ATLAS_DOMAIN=staging.example.com" deploy/server.env && grep -qx "LOOKLY_ENV=staging" deploy/server.env && grep -qx "OPENAI_API_KEY=$1" deploy/server.env' sh "$fake_key"
check "each generated secret is set and different" sh -c 'n=$(grep -E "^(POSTGRES_PASSWORD|JWT_SECRET|MEDIA_SIGNING_SECRET|SESSION_ENC_KEY)=.+" deploy/server.env | cut -d= -f2- | sort -u | wc -l); [ "$n" -eq 4 ]'
check "the session key is exactly 32 bytes" test "$(sed -n 's/^SESSION_ENC_KEY=//p' deploy/server.env | base64 -d | wc -c)" -eq 32
check "the template's other settings are kept" sh -c 'grep -qx "AI_APPROVED_PROVIDERS=openai" deploy/server.env && grep -qx "MAIL_TRANSPORT=disabled" deploy/server.env'
check "no temporary settings file is left" sh -c '! ls deploy/server.env.?????? >/dev/null 2>&1'
check "new-server-env never overwrites the settings" sh -c 'before=$(cat deploy/server.env); ! echo "$1" | deploy/new-server-env.sh other.example.com 2>/dev/null && [ "$(cat deploy/server.env)" = "$before" ]' sh "$fake_key"

# A failing openssl writes nothing (no settings file with empty secrets).
rm -f deploy/server.env
shim=$(mktemp -d)
printf '#!/bin/sh\nexit 1\n' > "$shim/openssl"
chmod +x "$shim/openssl"
check "new-server-env writes nothing when openssl fails" sh -c '! echo "$1" | PATH="$2:$PATH" deploy/new-server-env.sh staging.example.com 2>/dev/null && [ ! -e deploy/server.env ] && ! ls deploy/server.env.?????? >/dev/null 2>&1' sh "$fake_key" "$shim"
rm -rf "$shim"

if [ "$failures" -gt 0 ]; then
  echo "compose-test: $failures failed" >&2
  exit 1
fi
echo "compose-test passed"
