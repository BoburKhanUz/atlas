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
  # The website learns its environment too: in production it refuses draft
  # legal texts (docs/release/legal-update.md).
  check "the website gets LOOKLY_ENV=$env" sh -c 'deploy/compose.sh config --format json | python3 -I -c "
import json, sys
assert json.load(sys.stdin)[\"services\"][\"web\"][\"environment\"][\"LOOKLY_ENV\"] == sys.argv[1]
" "$1"' sh "$env"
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

# The server overlay publishes no port at all: the shared entrance (deploy/edge)
# owns 80 and 443 and reaches Lookly's Caddy (lookly-caddy) over Lookly's own
# network edge-lookly, whose X-Forwarded-For it believes.
settings staging
server_config=$(deploy/compose.sh config --format json)
check "no service publishes a port on a server" sh -c '! printf "%s" "$1" | grep -q "\"published\""' sh "$server_config"
check "only Lookly's Caddy is on edge-lookly, labelled for the entrance" sh -c 'printf "%s" "$1" | python3 -I -c "
import json, sys
d = json.load(sys.stdin)
c = d[\"services\"][\"caddy\"]
assert c[\"container_name\"] == \"lookly-caddy\"
assert set(c[\"networks\"]) == {\"default\", \"entrance\"}
assert d[\"networks\"][\"entrance\"][\"name\"] == \"edge-lookly\"
assert d[\"networks\"][\"entrance\"][\"labels\"] == {\"edge.entrance\": \"true\"}
assert not d[\"networks\"][\"entrance\"].get(\"external\")
assert [n for n, s in d[\"services\"].items() if \"entrance\" in (s.get(\"networks\") or {})] == [\"caddy\"]
assert c[\"environment\"][\"TRUSTED_PROXIES\"] == \"private_ranges\"
assert c[\"environment\"][\"SITE_ADDRESS\"] == \":80\"
assert any(v[\"target\"] == \"/etc/caddy\" and v[\"type\"] == \"bind\" for v in c[\"volumes\"])
"' sh "$server_config"
check "the entrance's compose file is valid" docker compose -f deploy/edge/compose.yml config --quiet

# deploy/remote-deploy.sh as GitHub's key reaches it (not root): only "check"
# and "deploy <40 hex digits>" go on to sudo, with nothing else attached.
shim=$(mktemp -d)
chmod 755 "$shim"
printf '#!/bin/sh\necho "sudo $*"\n' > "$shim/sudo"
chmod 755 "$shim/sudo"
not_root() { # the request path runs only for a user that is not root
  if [ "$(id -u)" -eq 0 ]; then setpriv --reuid=65534 --regid=65534 --clear-groups -- "$@"; else "$@"; fi
}
request() { not_root env PATH="$shim:$PATH" SSH_ORIGINAL_COMMAND="$1" sh deploy/remote-deploy.sh 2>/dev/null; }
forwards() { [ "$(request "$1")" = "sudo -n /usr/local/sbin/lookly-deploy $2" ]; }
refuses() { ! out=$(request "$1") && [ -z "$out" ]; }
sha=0123456789abcdef0123456789abcdef01234567
check "remote-deploy: deploy <commit> goes to sudo" forwards "deploy $sha" "deploy $sha"
check "remote-deploy: check goes to sudo" forwards check check
for bad in "" "deploy" "deploy " "deploy ${sha%?}" "deploy ${sha}0" "deploy $(printf '%s' "$sha" | tr a-f A-F)" \
  "deploy $sha
--all" "deploy --all
$sha" "deploy $sha;id" "deploy  $sha" "check now" "sh" "scp -t /tmp"; do
  check "remote-deploy refuses: $(printf '%s' "$bad" | tr '\n' '|')" refuses "$bad"
done
rm -rf "$shim"

if [ "$failures" -gt 0 ]; then
  echo "compose-test: $failures failed" >&2
  exit 1
fi
echo "compose-test passed"
