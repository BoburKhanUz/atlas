#!/bin/sh
# First-time setup of a Lookly staging server on Ubuntu 24.04, from a checkout of
# this repository, as root:
#   sudo deploy/setup-server.sh <domain>
# It installs Docker, opens only SSH, HTTP and HTTPS in the firewall, writes
# deploy/server.env (deploy/new-server-env.sh: generated secrets and the OpenAI key,
# asked without echo), checks that the domain points here, starts the stack, waits
# for HTTPS and creates the first Super Admin (password asked without echo).
# On a NAT network: sudo LOOKLY_PUBLIC_IP=<public IPv4> deploy/setup-server.sh <domain>.
# Run again, it keeps deploy/server.env and the Docker installation and repeats the
# other steps, which are safe to repeat. It refuses a server.env that is not staging.
# Runbook: docs/deploy/staging.md.
set -eu
cd "$(dirname "$0")/.."

step() { printf '\n==> %s\n' "$*"; }
fail() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }
# Typing is hidden only inside ask_secret; Ctrl+C there must not leave it hidden.
trap 'stty echo 2>/dev/null || true' EXIT
trap 'stty echo 2>/dev/null || true; exit 130' INT TERM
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
is_ipv4() { printf '%s\n' "$1" | grep -Eqx '([0-9]{1,3}\.){3}[0-9]{1,3}'; }
apt_get() { apt-get -y -q -o DPkg::Lock::Timeout=600 "$@"; } # waits for cloud-init's apt

domain=${1:-}
case "$domain" in *"
"*) domain= ;; esac
printf '%s\n' "$domain" | grep -Eqx '([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}' ||
  fail "usage: sudo deploy/setup-server.sh <domain>   (host name only, lower case, e.g. test.lookly.uz)"
[ "$(id -u)" -eq 0 ] || fail "run it with sudo: sudo deploy/setup-server.sh $domain"
[ -t 0 ] || fail "run it in a terminal: it asks for the OpenAI key and the admin password"
# shellcheck disable=SC1091
. /etc/os-release
[ "${ID:-}" = ubuntu ] || fail "this script is for Ubuntu (found ${PRETTY_NAME:-an unknown system})"
if [ -e deploy/server.env ]; then
  # A server that already runs is changed only as staging: a production server
  # is deployed with the owner's go-ahead, by hand (CLAUDE.md rule 8).
  env_now=$(sed -n 's/^LOOKLY_ENV=//p' deploy/server.env | tail -n 1)
  [ "$env_now" = staging ] || fail "deploy/server.env is LOOKLY_ENV='$env_now'; this script sets up staging servers only"
  configured=$(sed -n 's/^ATLAS_DOMAIN=//p' deploy/server.env | tail -n 1)
  [ "$configured" = "$domain" ] ||
    fail "deploy/server.env is for '$configured', not '$domain'; fix ATLAS_DOMAIN there or pass that domain"
fi
# The images are built here: about 4 GB of memory and 40 GB of disk are needed.
mem_mb=$(awk '/^MemTotal:/ { print int($2 / 1024) }' /proc/meminfo)
disk_gb=$(df -Pk . | awk 'NR == 2 { print int($4 / 1048576) }')
[ "$mem_mb" -ge 3500 ] || echo "WARNING: ${mem_mb} MB of memory; building the images needs about 4 GB" >&2
[ "$disk_gb" -ge 20 ] || echo "WARNING: ${disk_gb} GB of free disk; the images and photos need 20 GB or more" >&2

step "1/6 System updates"
export DEBIAN_FRONTEND=noninteractive
apt_get update
apt_get -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold --with-new-pkgs upgrade
apt_get install ca-certificates curl git openssl ufw

step "2/6 Docker"
if [ -x /snap/bin/docker ] || snap list docker >/dev/null 2>&1; then
  fail "Docker is installed as a snap, which cannot run this stack; remove it (sudo snap remove docker) and run this script again"
fi
if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
  echo "Docker is installed: $(docker --version)"
else
  # Docker's own installer (https://docs.docker.com/engine/install/ubuntu/):
  # Docker Engine and the Compose plugin from Docker's apt repository.
  installer=$(mktemp)
  curl -fsSL https://get.docker.com -o "$installer" || { rm -f "$installer"; fail "could not download Docker's installer"; }
  sh "$installer" || { rm -f "$installer"; fail "Docker's installer failed (see above)"; }
  rm -f "$installer"
fi
systemctl enable --now docker >/dev/null

step "3/6 Firewall: SSH, HTTP and HTTPS only"
ufw allow OpenSSH >/dev/null
# SSH on another port than 22 stays reachable too.
for port in $(sshd -T 2>/dev/null | awk '$1 == "port" { print $2 }'); do
  ufw allow "$port/tcp" >/dev/null
done
ufw allow 80/tcp >/dev/null
ufw allow 443/tcp >/dev/null
ufw allow 443/udp >/dev/null
ufw --force enable >/dev/null
ufw status | sed -n '1,14p'
echo "If the provider's panel has its own firewall, it must allow TCP 22, TCP 80, TCP 443 and UDP 443 too."

step "4/6 Settings (deploy/server.env)"
if [ -e deploy/server.env ]; then
  echo "deploy/server.env exists for $domain; kept"
else
  echo "Set a monthly spending limit in your OpenAI account first: everyone who signs up here uses its AI."
  deploy/new-server-env.sh "$domain"
fi
chmod 600 deploy/server.env

step "5/6 The domain must point to this server"
here=${LOOKLY_PUBLIC_IP:-}
if [ -z "$here" ]; then
  here=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{ for (i = 1; i < NF; i++) if ($i == "src") print $(i + 1) }')
  case "$here" in
    10.* | 192.168.* | 172.1[6-9].* | 172.2[0-9].* | 172.3[01].* | 100.6[4-9].* | 100.[7-9][0-9].* | 100.1[01][0-9].* | 100.12[0-7].*)
      echo "This server's own address $here is private (the provider uses NAT)."
      ask "Type the server's public IPv4 address from the provider's panel: " here
      ;;
  esac
fi
is_ipv4 "$here" || fail "could not tell this server's public IPv4 ('$here'); run again as: sudo LOOKLY_PUBLIC_IP=<address> deploy/setup-server.sh $domain"
echo "This server's public address: $here"
tries=0
while :; do
  resolvectl flush-caches 2>/dev/null || true
  points=$(getent ahostsv4 "$domain" 2>/dev/null | awk '{ print $1 }' | sort -u | tr '\n' ' ' | sed 's/ $//')
  case " $points " in *" $here "*) echo "$domain points here"; break ;; esac
  tries=$((tries + 1))
  if [ "$tries" -gt 30 ]; then
    fail "$domain points to '${points:-nothing}', not to $here, after 15 minutes. Add the DNS A record ($domain -> $here) and run this script again"
  fi
  echo "$domain points to '${points:-nothing}', not yet to $here: waiting for the DNS A record (checked every 30 s, up to 15 minutes; Ctrl+C to stop)"
  sleep 30
done
v6=$(getent ahostsv6 "$domain" 2>/dev/null | awk '$1 !~ /^::ffff:/ { print $1 }' | sort -u | tr '\n' ' ')
[ -z "$v6" ] || echo "WARNING: $domain also has an IPv6 (AAAA) record ($v6). Unless it is this server, delete it: the HTTPS certificate is checked over IPv6 too." >&2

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
  fail "https://$domain/api/health does not answer after 5 minutes. Check that the provider's firewall allows TCP 80, TCP 443 and UDP 443, and see why the certificate failed: sudo deploy/compose.sh logs caddy"
fi
echo "https://$domain/api/health: $health"

printf '\nCreate the first Super Admin of the admin panel now? [Y/n] ' >&2
IFS= read -r answer || answer=n
case "$answer" in
  [Nn]*) echo "Skipped. docs/deploy/staging.md, \"The first Super Admin\", shows the command." ;;
  *)
    admin_email='' admin_name='' again='' # set by ask and ask_secret
    ask "Admin e-mail: " admin_email
    ask "Admin name: " admin_name
    attempt=1
    while :; do
      ask_secret "Admin password (12 to 72 characters with a letter and a digit; hidden): " ADMIN_PASSWORD
      ask_secret "The same password again: " again
      if [ "$ADMIN_PASSWORD" != "$again" ]; then
        echo "The two passwords differ; try again." >&2
        continue
      fi
      export ADMIN_PASSWORD
      # The password reaches the command through the environment only
      # (deploy/compose.sh passes ADMIN_PASSWORD on by name).
      if deploy/compose.sh run --rm --no-deps -e ADMIN_PASSWORD api admin create --email "$admin_email" --name "$admin_name"; then
        echo "Admin created: sign in at https://$domain/admin/login and connect an authenticator app (the page shows a QR code)."
        break
      fi
      attempt=$((attempt + 1))
      if [ "$attempt" -gt 3 ]; then
        echo "The admin was not created (the reason is above). docs/deploy/staging.md, \"The first Super Admin\", shows the command to try again." >&2
        break
      fi
      echo "The admin was not created (the reason is above); try another password." >&2
    done
    unset ADMIN_PASSWORD again
    ;;
esac

cat <<EOF

Done. Lookly runs at:
  Website:      https://$domain
  Admin panel:  https://$domain/admin/login
  Health:       https://$domain/api/health
Later commands, from this directory: sudo deploy/compose.sh ps | sudo deploy/compose.sh logs -f api
New version: git pull (without sudo), then sudo deploy/compose.sh up -d --build
EOF
if [ -e /var/run/reboot-required ]; then
  echo "The system updates need a restart: sudo reboot (Lookly starts again by itself)."
fi
