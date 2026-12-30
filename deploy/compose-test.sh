#!/bin/sh
# Tests deploy/compose.sh's guards (CI's docker job runs it): a server runs as
# staging or production only, and nothing in the calling shell reaches the
# containers. It writes a throwaway deploy/server.env and refuses to run when
# one exists (a real server's settings are never touched).
# The checks are code run later (sh -c), so their $ stays unexpanded on purpose:
# shellcheck disable=SC2016
set -eu
cd "$(dirname "$0")/.."
unset LOOKLY_VERSION # CI sets it for its other steps; compose.sh would take it
if [ -e deploy/server.env ]; then
  echo "compose-test: deploy/server.env exists; run this in a checkout without server settings" >&2
  exit 1
fi
shim_dir=$(mktemp -d)
trap 'rm -rf deploy/server.env "$shim_dir"' EXIT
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
check "only docker's own variables, the version, the project and the passwords reach docker" sh -c '! printf "%s\n" "$1" | grep -vxE "PATH|HOME|PWD|OLDPWD|SHLVL|_|LOOKLY_VERSION|LOOKLY_COMPOSE_PROJECT|LOOKLY_(MEM|MEMRES|GOMEMLIMIT)_[A-Z]+|ADMIN_PASSWORD|DOCKER_[A-Z_]+"' sh "$names"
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

# Each environment's own Compose project (deploy/stack.sh), so staging and
# production never share a container, a network or a volume. Staging keeps
# "atlas": its server's volumes are atlas_postgres-data and atlas_uploads.
project_of() { # project_of <LOOKLY_ENV>: the rendered project name and its volumes' names
  settings "$1"
  deploy/compose.sh config --format json | python3 -I -c "
import json, sys
d = json.load(sys.stdin)
print(d['name'], d['volumes']['postgres-data']['name'], d['volumes']['uploads']['name'])"
}
check "staging keeps the project atlas and its volumes" test "$(project_of staging)" = "atlas atlas_postgres-data atlas_uploads"
check "production has its own project and volumes" test "$(project_of production)" = "lookly-production lookly-production_postgres-data lookly-production_uploads"
settings staging
echo "LOOKLY_COMPOSE_PROJECT=lookly-production" >>deploy/server.env
check "server.env cannot choose another environment's project" sh -c 'deploy/compose.sh config | head -n 1 | grep -qx "name: atlas"'
# Compose reads COMPOSE_* (COMPOSE_PROJECT_NAME above the file's name:,
# COMPOSE_PROFILES) and every form of a LOOKLY_ENV line from server.env; the
# environment compose.sh reads must be the one Compose uses, so any second
# LOOKLY_ENV line, in any form, and any COMPOSE_* setting are refused. Compose
# also starts a new setting after a closing quote on the same line, so a
# quoted value is refused too.
for extra in COMPOSE_PROJECT_NAME=atlas COMPOSE_PROFILES=ops "export COMPOSE_PROJECT_NAME=atlas" LOOKLY_ENV=staging \
  "export LOOKLY_ENV=staging" " LOOKLY_ENV=staging" "LOOKLY_ENV =staging" "LOOKLY_ENV: staging" \
  "FOO='x' LOOKLY_ENV=staging" 'BAR="y" COMPOSE_PROFILES=ops' "FOO='x'	LOOKLY_ENV=staging"; do
  settings production
  printf '%s\n' "$extra" >>deploy/server.env
  check "production settings with '$extra' added: refused by compose.sh" refused
done
settings production
sed -i 's/^LOOKLY_ENV=production$/export LOOKLY_ENV=production/' deploy/server.env
check "an exported LOOKLY_ENV alone: refused" refused
# The project is given to Compose on its command line, above anything Compose
# reads from files or the environment.
shim=$(mktemp -d)
printf '#!/bin/sh\nprintf "%%s\\n" "$@"\n' >"$shim/docker"
chmod +x "$shim/docker"
settings production
args=$(PATH="$shim:$PATH" deploy/compose.sh config)
rm -rf "$shim"
check "compose.sh names the project on Compose's command line" sh -c 'printf "%s\n" "$1" | grep -A1 -qx -- "-p" && [ "$(printf "%s\n" "$1" | grep -A1 -x -- "-p" | tail -n 1)" = lookly-production ]' sh "$args"
settings production
check "the overlay without deploy/compose.sh names no project: refused" sh -c '! LOOKLY_COMPOSE_PROJECT= docker compose -f docker-compose.yml -f deploy/compose.server.yml --env-file deploy/server.env config --quiet 2>/dev/null'
check "production: every service of the overlay gets LOOKLY_ENV=production" sh -c 'deploy/compose.sh --profile ops config --format json | python3 -I -c "
import json, sys
s = json.load(sys.stdin)[\"services\"]
assert all(s[n][\"environment\"][\"LOOKLY_ENV\"] == \"production\" for n in (\"migrate\", \"api\", \"worker\", \"web\", \"backup\")), s
assert s[\"api\"][\"environment\"][\"AI_ALLOW_MOCK_IN_PRODUCTION\"] == \"\"
assert s[\"api\"][\"environment\"][\"PUBLIC_BASE_URL\"] == \"https://staging.example.com\"
"'

# deploy/new-server-env.sh --env production: the backup and alert settings are
# required, the backup destination is production's own; deploy/server-env-check.sh
# (deploy/setup-server.sh runs it before it starts Lookly) refuses what is missing.
rm -f deploy/server.env
age_a=age1$(printf 'q%.0s' $(seq 58))
age_b=age1$(printf 'p%.0s' $(seq 58))
production_answers() { # production_answers [<line number> <replacement>]: the answers, one changed
  printf '%s\n' "$fake_key" "$age_a" "$age_b" offsite:lookly-backups-prod/production https://acct.r2.example.com \
    PRODACCESSKEY0123456 prod-secret-0123456789abcdef https://hc-ping.example/prod-backup \
    123456789:prod-bot-token -1001234567890 https://hc-ping.example/prod-monitor |
    awk -v n="${1:-0}" -v r="${2:-}" 'NR == n { print r; next } { print }'
}
nse_production() { production_answers "$@" | deploy/new-server-env.sh --env production lookly.example.com >/dev/null 2>&1; }
refuses_production() { # refuses_production <line> <replacement>: nothing is written
  ! nse_production "$1" "$2" && [ ! -e deploy/server.env ] && ! ls deploy/server.env.?????? >/dev/null 2>&1
}
check "new-server-env refuses an unknown environment" sh -c '! echo "$1" | deploy/new-server-env.sh --env development staging.example.com 2>/dev/null && [ ! -e deploy/server.env ]' sh "$fake_key"
check "production refuses an empty owner key" refuses_production 2 ""
check "production refuses two equal keys" refuses_production 3 "$age_a"
check "production refuses keys of two kinds" refuses_production 3 "age1pq1$(printf 'q%.0s' $(seq 1952))"
check "production refuses staging's backup destination" refuses_production 4 offsite:lookly-backups-staging/staging
# On a terminal, two equal keys or keys of two kinds are asked again (both),
# like any other value, up to three times.
in_terminal() { # in_terminal <command...>: runs it on a terminal, typing a line of standard input at each prompt
  # (new-server-env drops what was typed before its first question); one still
  # waiting after 60 s is killed and fails (exit 124)
  python3 -I -c '
import os, pty, signal, sys
lines = sys.stdin.buffer.read().splitlines(keepends=True)
pid, fd = pty.fork()
if pid == 0:
    os.execvp(sys.argv[1], sys.argv[1:])
def give_up(*_):
    os.killpg(pid, signal.SIGKILL)
    os.waitpid(pid, 0)
    sys.exit(124)
signal.signal(signal.SIGALRM, give_up)
signal.alarm(60)
seen = b""
while True:
    try:
        chunk = os.read(fd, 4096)
    except OSError:
        break
    if not chunk:
        break
    seen += chunk
    if seen.endswith(b": ") and lines:
        os.write(fd, lines.pop(0))
        seen = b""
sys.exit(os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1]))' "$@"
}
age_pq=age1pq1$(printf 'q%.0s' $(seq 1952))
keys_again() { # keys_again <escrow key of a wrong pair>... : those pairs, then the right one, typed on a terminal
  rm -f deploy/server.env
  { echo "$fake_key"; for wrong in "$@"; do printf '%s\n' "$age_a" "$wrong"; done; production_answers | tail -n +2; } |
    in_terminal deploy/new-server-env.sh --env production lookly.example.com >/dev/null 2>&1
}
keys_asked_again() { keys_again "$@" && grep -qx "LOOKLY_BACKUP_AGE_RECIPIENTS=$age_a,$age_b" deploy/server.env; }
check "production on a terminal writes the settings" keys_asked_again
check "production on a terminal asks for both keys again after two equal ones" keys_asked_again "$age_a"
check "production on a terminal asks for both keys again after keys of two kinds" keys_asked_again "$age_pq"
three_wrong_pairs() { ! keys_again "$age_a" "$age_a" "$age_a" && [ ! -e deploy/server.env ]; }
check "production on a terminal stops after three wrong pairs, writing nothing" three_wrong_pairs
rm -f deploy/server.env
# Ctrl+C at a question stops the whole run and writes nothing (it does not go
# on with that value empty).
interrupted() { # interrupted <env>: the OpenAI key typed, then Ctrl+C at the next question
  rm -f deploy/server.env
  code=0
  printf '%s\n' "$fake_key" "$(printf '\003')" |
    in_terminal deploy/new-server-env.sh --env "$1" lookly.example.com >/dev/null 2>&1 || code=$?
  # stopped by Ctrl+C itself (130; 124 would mean still waiting for an answer), writing nothing
  [ "$code" -eq 130 ] && [ ! -e deploy/server.env ]
}
check "staging on a terminal: Ctrl+C at a backup question stops, writing nothing" interrupted staging
check "production on a terminal: Ctrl+C at a backup question stops, writing nothing" interrupted production
rm -f deploy/server.env
check "production refuses an empty bucket secret" refuses_production 7 ""
check "production refuses an empty backup ping address" refuses_production 8 ""
check "production refuses no Telegram bot" refuses_production 9 ""
check "production refuses no Telegram chat" refuses_production 10 ""
check "production refuses no monitor ping address" refuses_production 11 ""
check "new-server-env --env production writes the settings" nse_production
check "production's settings are accepted by the stack" deploy/compose.sh config --quiet
check "production's settings are complete (server-env-check)" sh -c 'deploy/server-env-check.sh deploy/server.env >/dev/null'
check "production's settings carry production, its backups and its alerts" sh -c 'grep -qx LOOKLY_ENV=production deploy/server.env &&
  grep -qx "LOOKLY_BACKUP_AGE_RECIPIENTS=$1,$2" deploy/server.env && grep -qx LOOKLY_BACKUP_REMOTE=offsite:lookly-backups-prod/production deploy/server.env &&
  grep -qx LOOKLY_ALERT_TELEGRAM_CHAT=-1001234567890 deploy/server.env && grep -qx LOOKLY_MONITOR_PING_URL=https://hc-ping.example/prod-monitor deploy/server.env' sh "$age_a" "$age_b"
check "production's settings are readable by their owner only" test "$(stat -c %a deploy/server.env)" = 600
cp deploy/server.env "$shim_dir/production.env"
for name in LOOKLY_BACKUP_AGE_RECIPIENTS LOOKLY_BACKUP_REMOTE LOOKLY_BACKUP_S3_ENDPOINT LOOKLY_BACKUP_S3_ACCESS_KEY_ID \
  LOOKLY_BACKUP_S3_SECRET_ACCESS_KEY LOOKLY_BACKUP_PING_URL LOOKLY_ALERT_TELEGRAM_TOKEN LOOKLY_ALERT_TELEGRAM_CHAT LOOKLY_MONITOR_PING_URL; do
  sed "s/^$name=.*/$name=/" "$shim_dir/production.env" >deploy/server.env
  check "server-env-check refuses production without $name, by name, showing no value" sh -c 'out=$(deploy/server-env-check.sh deploy/server.env 2>&1) && exit 1
    printf "%s" "$out" | grep -qF "$1" && ! printf "%s" "$out" | grep -qF -e prod-secret -e prod-bot-token -e hc-ping.example' sh "$name"
done
for days in 6 0 7d 1000; do
  sed "s/^LOOKLY_BACKUP_LOCK_DAYS=.*/LOOKLY_BACKUP_LOCK_DAYS=$days/" "$shim_dir/production.env" >deploy/server.env
  check "server-env-check refuses a backup lock of '$days' days" sh -c 'out=$(deploy/server-env-check.sh deploy/server.env 2>&1) && exit 1
    printf "%s" "$out" | grep -qF LOOKLY_BACKUP_LOCK_DAYS'
done
for days in 7 14; do
  sed "s/^LOOKLY_BACKUP_LOCK_DAYS=.*/LOOKLY_BACKUP_LOCK_DAYS=$days/" "$shim_dir/production.env" >deploy/server.env
  check "server-env-check takes a backup lock of $days days, and the backup container gets it" sh -c 'deploy/server-env-check.sh deploy/server.env >/dev/null &&
    deploy/compose.sh --profile ops config 2>/dev/null | grep -Eq "LOOKLY_BACKUP_LOCK_DAYS: .?$1.?$"' sh "$days"
done
for ceiling in 0 1000001 many -5; do
  sed "s/^LOOKLY_SMS_PER_DAY=.*/LOOKLY_SMS_PER_DAY=$ceiling/" "$shim_dir/production.env" >deploy/server.env
  check "server-env-check refuses a daily SMS ceiling of '$ceiling'" sh -c 'out=$(deploy/server-env-check.sh deploy/server.env 2>&1) && exit 1
    printf "%s" "$out" | grep -qF LOOKLY_SMS_PER_DAY'
done
for ceiling in 1 250 1000000; do
  sed "s/^LOOKLY_SMS_PER_DAY=.*/LOOKLY_SMS_PER_DAY=$ceiling/" "$shim_dir/production.env" >deploy/server.env
  check "server-env-check takes a daily SMS ceiling of $ceiling, and the API gets it" sh -c 'deploy/server-env-check.sh deploy/server.env >/dev/null &&
    deploy/compose.sh config api 2>/dev/null | grep -Eq "LOOKLY_SMS_PER_DAY: .?$1.?$"' sh "$ceiling"
done
for extra in COMPOSE_PROJECT_NAME=atlas COMPOSE_PROFILES=ops LOOKLY_ENV=staging "export LOOKLY_ENV=staging" "LOOKLY_ENV: staging" \
  "FOO='x' LOOKLY_ENV=staging" 'BAR="y" COMPOSE_PROFILES=ops'; do
  { cat "$shim_dir/production.env"; printf '%s\n' "$extra"; } >deploy/server.env
  check "server-env-check refuses complete production settings with '$extra' added" sh -c '! deploy/server-env-check.sh deploy/server.env 2>/dev/null'
done
sed 's/^LOOKLY_BACKUPS=.*/LOOKLY_BACKUPS=off/' "$shim_dir/production.env" >deploy/server.env
check "server-env-check refuses production without backups (LOOKLY_BACKUPS=off), and stack_backups_off says no" sh -c 'grep -qx LOOKLY_BACKUPS=off deploy/server.env && . deploy/stack.sh &&
  ! stack_backups_off deploy/server.env && ! deploy/server-env-check.sh deploy/server.env 2>/dev/null'
sed 's/^LOOKLY_ENV=production$/LOOKLY_ENV=staging/' "$shim_dir/production.env" >deploy/server.env
check "server-env-check refuses staging settings with production's backup destination" sh -c '! deploy/server-env-check.sh deploy/server.env 2>/dev/null'
rm -f deploy/server.env
check "new-server-env --env staging is the default's settings" sh -c 'echo "$1" | deploy/new-server-env.sh --env staging staging.example.com >/dev/null && grep -qx LOOKLY_ENV=staging deploy/server.env && deploy/server-env-check.sh deploy/server.env >/dev/null' sh "$fake_key"
rm -f deploy/server.env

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

# A server builds nothing (P1-A, ADR 0022): it runs the three images CI tested,
# named after the full commit id, and never asks a registry for them.
version=$(printf 'c%.0s' $(seq 40))
images=$(LOOKLY_VERSION=$version deploy/compose.sh --profile ops config --format json)
check "a server runs Lookly's images of one version, with nothing to build or pull" sh -c 'printf "%s" "$1" | python3 -I -c "
import json, sys
s = json.load(sys.stdin)[\"services\"]
v = sys.argv[1]
want = {\"migrate\": \"api\", \"api\": \"api\", \"worker\": \"api\", \"web\": \"web\", \"backup\": \"backup\"}
assert {n: c[\"image\"] for n, c in s.items() if n in want} == {n: f\"lookly-{i}:{v}\" for n, i in want.items()}
assert not [n for n, c in s.items() if c.get(\"build\")]
assert all(s[n][\"pull_policy\"] == \"never\" for n in want)
assert set(s) == set(want) | {\"postgres\", \"caddy\"}
" "$2"' sh "$images" "$version"
check "without LOOKLY_VERSION the images are the checked-out commit's, by its full id" sh -c \
  'deploy/compose.sh --profile ops config --images | grep "^lookly-" | sort -u | tr "\n" " " | grep -qx "lookly-api:$1 lookly-backup:$1 lookly-web:$1 "' sh "$(git rev-parse HEAD)"
check "local development still builds the images" sh -c 'docker compose --env-file deploy/server.env --profile ops config --format json | python3 -I -c "
import json, sys
s = json.load(sys.stdin)[\"services\"]
assert sorted(n for n, c in s.items() if c.get(\"build\")) == [\"api\", \"backup\", \"migrate\", \"web\", \"worker\"]
assert s[\"api\"][\"image\"] == \"lookly-api:dev\" and s[\"web\"][\"image\"] == \"lookly-web:dev\" and s[\"backup\"][\"image\"] == \"lookly-backup:dev\"
"'
check "no server script asks Docker to build" sh -c '! grep -nE -- "^[^#]*(--build|docker build|compose[^#]* build)" deploy/setup-server.sh deploy/remote-deploy.sh deploy/backup.sh deploy/backup/restore.sh deploy/compose.sh'

# Memory (P1-C): each container has a limit and a reservation, so one that
# grows is stopped alone instead of taking the server with it, and Go starts
# collecting before its limit (GOMEMLIMIT, 85 % of it).
limits() { # limits <rendered json>: service limit reservation GOMEMLIMIT, in MiB
  printf '%s' "$1" | python3 -I -c '
import json, sys
for n, c in sorted(json.load(sys.stdin)["services"].items()):
    print(n, int(c["mem_limit"]) // 2**20, int(c["mem_reservation"]) // 2**20, c.get("environment", {}).get("GOMEMLIMIT", "-"))'
}
settings staging
check "the default memory limits are those of a 4 GB server" test "$(limits "$(deploy/compose.sh --profile ops config --format json)")" = "api 700 350 595MiB
backup 512 256 -
caddy 128 64 -
migrate 256 128 217MiB
postgres 1200 600 -
web 350 175 -
worker 900 450 765MiB"
{
  echo LOOKLY_MEM_POSTGRES=3g
  echo LOOKLY_MEM_API=1000m
  echo LOOKLY_MEM_WORKER=2g
  echo LOOKLY_MEM_WEB=400m
  echo LOOKLY_MEM_CADDY=200m
  echo LOOKLY_MEM_MIGRATE=300m
  echo LOOKLY_MEM_BACKUP=
} >>deploy/server.env
check "server.env sets each limit, and an empty value is the default" test "$(limits "$(deploy/compose.sh --profile ops config --format json)")" = "api 1000 500 850MiB
backup 512 256 -
caddy 200 100 -
migrate 300 150 255MiB
postgres 3072 1536 -
web 400 200 -
worker 2048 1024 1740MiB"
check "server-env-check takes those sizes" sh -c 'deploy/server-env-check.sh deploy/server.env >/dev/null'
settings staging
check "the shell's memory limit does not win over server.env" test "$(limits "$(LOOKLY_MEM_API=9g LOOKLY_GOMEMLIMIT_API=1 deploy/compose.sh config --format json)" | grep '^api ')" = "api 700 350 595MiB"
for size in 700 700mb 0.5g 0m -1g 63m 1000000m "700 m" lots '$(id)' 1t; do
  settings staging
  printf 'LOOKLY_MEM_WORKER=%s\n' "$size" >>deploy/server.env
  check "a memory limit of '$size': the setup check refuses it, naming the setting" sh -c 'out=$(deploy/server-env-check.sh deploy/server.env 2>&1) && exit 1
    printf "%s" "$out" | grep -qF LOOKLY_MEM_WORKER'
  check "a memory limit of '$size': refused by compose.sh" refused
done
settings staging
printf 'LOOKLY_MEM_WORKER=900m\nLOOKLY_MEM_WORKER=2g\n' >>deploy/server.env
check "of two lines of one limit the last wins, as in Compose" test "$(limits "$(deploy/compose.sh config --format json)" | grep '^worker ')" = "worker 2048 1024 1740MiB"
settings staging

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
check "remote-deploy: deploy <commit> production goes to sudo" forwards "deploy $sha production" "deploy $sha production"
check "remote-deploy: check goes to sudo" forwards check check
for bad in "" "deploy" "deploy " "deploy ${sha%?}" "deploy ${sha}0" "deploy $(printf '%s' "$sha" | tr a-f A-F)" \
  "deploy $sha
--all" "deploy --all
$sha" "deploy $sha;id" "deploy  $sha" "check now" "sh" "scp -t /tmp" "deploy $sha staging" "deploy $sha development" "deploy $sha Production" \
  "deploy $sha production staging" "deploy $sha  production" "deploy $sha production;id" "deploy production $sha"; do
  check "remote-deploy refuses: $(printf '%s' "$bad" | tr '\n' '|')" refuses "$bad"
done
rm -rf "$shim"
# The server deploys only the target it is (deploy/stack.sh, called by the
# root part of remote-deploy.sh): the request without a target, the form the
# staging server's script took before targets, is staging's only.
target_ok() { sh -c '. deploy/stack.sh && stack_target_matches "$1" "$2"' sh "$1" "$2"; }
check "a staging server deploys the request without a target" target_ok staging ""
check "a production server deploys target production" target_ok production production
for pair in "production staging" "production " "staging production" "staging staging" "production Production"; do
  check "the server '${pair% *}' refuses the target '${pair#* }'" sh -c '! sh -c ". deploy/stack.sh && stack_target_matches \"\$1\" \"\$2\"" sh "$1" "$2"' sh "${pair% *}" "${pair#* }"
done

if [ "$failures" -gt 0 ]; then
  echo "compose-test: $failures failed" >&2
  exit 1
fi
echo "compose-test passed"
