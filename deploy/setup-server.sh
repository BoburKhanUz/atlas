#!/bin/sh
# First-time setup of a Lookly staging server on Ubuntu 24.04, from a checkout of
# this repository, as root:
#   sudo deploy/setup-server.sh <domain>
# It installs Docker, opens only SSH, HTTP and HTTPS in the firewall, writes
# deploy/server.env (deploy/new-server-env.sh: generated secrets and the OpenAI key,
# asked without echo), checks that the domain points here, starts the stack, waits
# for HTTPS and creates the first Super Admin (password asked without echo).
# Safe to run again: an existing deploy/server.env is kept and each step that is
# already done is skipped. Runbook: docs/deploy/staging.md.
set -eu
cd "$(dirname "$0")/.."

step() { printf '\n==> %s\n' "$*"; }
fail() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }
ask() { # ask <prompt> <variable>: one line from the terminal
  printf '%s' "$1" >&2
  IFS= read -r "$2" || fail "no answer"
}
ask_secret() { # ask_secret <prompt> <variable>: one line, not echoed
  printf '%s' "$1" >&2
  stty -echo
  IFS= read -r "$2" || { stty echo; fail "no answer"; }
  stty echo
  printf '\n' >&2
}

domain=${1:-}
[ -n "$domain" ] || fail "usage: sudo deploy/setup-server.sh <domain>   (e.g. test.lookly.uz)"
[ "$(id -u)" -eq 0 ] || fail "run it with sudo: sudo deploy/setup-server.sh $domain"
[ -t 0 ] || fail "run it in a terminal: it asks for the OpenAI key and the admin password"
# shellcheck disable=SC1091
. /etc/os-release
[ "${ID:-}" = ubuntu ] || fail "this script is for Ubuntu (found ${PRETTY_NAME:-an unknown system})"

step "1/6 System updates"
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get -y -q -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold upgrade
apt-get -y -q install ca-certificates curl git openssl ufw

step "2/6 Docker"
if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
  echo "Docker is installed: $(docker --version)"
else
  # Docker's own installer (https://docs.docker.com/engine/install/ubuntu/):
  # Docker Engine and the Compose plugin from Docker's apt repository.
  installer=$(mktemp)
  curl -fsSL https://get.docker.com -o "$installer"
  sh "$installer"
  rm -f "$installer"
fi
systemctl enable --now docker >/dev/null

step "3/6 Firewall: SSH, HTTP and HTTPS only"
ufw allow OpenSSH >/dev/null
ufw allow 80/tcp >/dev/null
ufw allow 443/tcp >/dev/null
ufw allow 443/udp >/dev/null
ufw --force enable >/dev/null
ufw status | sed -n '1,12p'

step "4/6 Settings (deploy/server.env)"
if [ -e deploy/server.env ]; then
  configured=$(sed -n 's/^ATLAS_DOMAIN=//p' deploy/server.env | tail -n 1)
  [ "$configured" = "$domain" ] ||
    fail "deploy/server.env is for '$configured', not '$domain'; fix ATLAS_DOMAIN there or pass that domain"
  echo "deploy/server.env exists for $domain; kept"
else
  deploy/new-server-env.sh "$domain"
fi
chmod 600 deploy/server.env

step "5/6 The domain must point to this server"
here=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{ for (i = 1; i < NF; i++) if ($i == "src") print $(i + 1) }')
echo "This server's address: ${here:-unknown}"
tries=0
while :; do
  points=$(getent ahostsv4 "$domain" 2>/dev/null | awk '{ print $1 }' | sort -u | tr '\n' ' ')
  case " $points " in *" $here "*) echo "$domain points here"; break ;; esac
  tries=$((tries + 1))
  if [ "$tries" -gt 30 ]; then
    fail "$domain points to '${points:-nothing}', not to $here, after 15 minutes. Add the DNS A record ($domain -> $here) and run this script again"
  fi
  echo "$domain points to '${points:-nothing}', not yet to $here: waiting for the DNS A record (checked every 30 s, up to 15 minutes; Ctrl+C to stop)"
  sleep 30
done

step "6/6 Starting Lookly (the first build takes 5 to 15 minutes)"
LOOKLY_VERSION=$(git -c safe.directory="$PWD" rev-parse --short HEAD)
export LOOKLY_VERSION
deploy/compose.sh up -d --build
deploy/compose.sh up -d --wait api web caddy
health=
tries=0
while [ "$tries" -lt 30 ]; do
  if health=$(curl -fsS --max-time 10 "https://$domain/api/health" 2>/dev/null); then break; fi
  health=
  tries=$((tries + 1))
  sleep 10
done
if [ -z "$health" ]; then
  fail "https://$domain/api/health does not answer yet (the certificate may still be on its way). See: sudo deploy/compose.sh logs caddy"
fi
echo "https://$domain/api/health: $health"

printf '\nCreate the first Super Admin of the admin panel now? [Y/n] ' >&2
IFS= read -r answer || answer=n
case "$answer" in
  n | N | no | No) echo "Skipped. docs/deploy/staging.md, \"The first Super Admin\", shows the command." ;;
  *)
    admin_email='' admin_name='' again='' # set by ask and ask_secret
    ask "Admin e-mail: " admin_email
    ask "Admin name: " admin_name
    while :; do
      ask_secret "Admin password (at least 12 characters with a letter and a digit; hidden): " ADMIN_PASSWORD
      ask_secret "The same password again: " again
      [ "$ADMIN_PASSWORD" = "$again" ] && break
      echo "The two passwords differ; try again." >&2
    done
    unset again
    export ADMIN_PASSWORD
    # The password reaches the command through the environment only, never its
    # command line (deploy/compose.sh passes ADMIN_PASSWORD on by name).
    if deploy/compose.sh run --rm --no-deps -e ADMIN_PASSWORD api admin create --email "$admin_email" --name "$admin_name"; then
      echo "Admin created: sign in at https://$domain/admin/login and connect an authenticator app (the page shows a QR code)."
    else
      echo "The admin was not created (the reason is above). Run this script again to retry; the other steps are skipped." >&2
    fi
    unset ADMIN_PASSWORD
    ;;
esac

cat <<EOF

Done. Lookly runs at:
  Website:      https://$domain
  Admin panel:  https://$domain/admin/login
  Health:       https://$domain/api/health
Later commands (from this directory): sudo deploy/compose.sh ps | logs -f api | up -d --build
EOF
