#!/bin/sh
# First-time setup of a Lookly server (staging, the default, or production) on
# Ubuntu 24.04, as root, from any checkout of this repository:
#   sudo deploy/setup-server.sh [--env staging|production] <domain>
# Each environment has its own server (owner decision D5), its own settings,
# secrets, database, backup bucket and alert pings, and its own Compose project
# (deploy/stack.sh). A production setup refuses to start Lookly until the backup
# and alert settings are complete (deploy/server-env-check.sh;
# docs/deploy/production.md).
# Layout (docs/deploy/server-layout.md): /opt/edge is the server's shared entrance
# (Caddy on ports 80 and 443, HTTPS for every project on the server); /opt/lookly
# is root's own clone of this repository's branch, which runs Lookly with no port
# of its own. The script makes that clone first and continues from it, so the
# checkout it was started from is not needed afterwards.
# Then it installs Docker, opens only SSH, HTTP and HTTPS in the firewall,
# starts the entrance, writes deploy/server.env (deploy/new-server-env.sh:
# generated secrets and the OpenAI key, asked without echo), checks that the
# domain points here, adds Lookly's site to the entrance, installs the backup and
# monitor timers and prepares the Deploy workflow: the user lookly-deploy with a
# key that can only run deploy/remote-deploy.sh, whose two GitHub secrets it
# shows once.
# A server builds nothing (ADR 0022): it runs the images CI tested, which only the
# Deploy workflow brings. So a new server starts Lookly with its first Deploy
# from GitHub, and then this checks HTTPS and creates the first Super Admin
# (password asked without echo), from /opt/lookly:
#   sudo deploy/setup-server.sh --env <staging|production> --first-admin <domain>
# On a NAT network: sudo LOOKLY_PUBLIC_IP=<public IPv4> deploy/setup-server.sh <domain>.
# SSH reachable from outside on another port than sshd's first: LOOKLY_SSH_PORT=<port>.
# Run again, it keeps deploy/server.env, Docker and the entrance and repeats the
# other steps, which are safe to repeat; it also installs the current
# deploy/remote-deploy.sh (not while an older release runs after a rollback).
# Started from a checkout of another branch, it asks whether Deploy takes that
# branch from now on. It refuses a server.env of another environment than
# --env; on production a run again can restart the live stack, so it asks for the
# domain to be typed first (CLAUDE.md rule 8).
# A new GitHub deployment key alone, with nothing else installed, changed or
# restarted (staging and production), from /opt/lookly:
#   sudo deploy/setup-server.sh --env <staging|production> --rotate-deploy-key <domain>
# Runbooks: docs/deploy/staging.md, docs/deploy/production.md.
set -eu
cd "$(dirname "$0")/.."

target=/opt/lookly
command=/usr/local/sbin/lookly-deploy
deployer=lookly-deploy
deployer_home=/var/lib/lookly-deploy
work=''
step() { printf '\n==> %s\n' "$*"; }
fail() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }
cleanup() {
  stty echo 2>/dev/null || true # typing is hidden only inside ask_secret
  if [ -n "$work" ]; then rm -rf "$work"; fi # the deployment key's private half
}
trap cleanup EXIT
trap 'cleanup; exit 130' HUP INT TERM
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
is_branch() { printf '%s\n' "$1" | grep -Eqx '[A-Za-z0-9][A-Za-z0-9._/-]*'; }
is_github() { printf '%s\n' "$1" | grep -Eqx 'https://github\.com/[A-Za-z0-9._-]+/[A-Za-z0-9._-]+\.git'; }
apt_get() { apt-get -y -q -o DPkg::Lock::Timeout=600 "$@"; } # waits for cloud-init's apt

usage="usage: sudo deploy/setup-server.sh [--env staging|production] [--rotate-deploy-key | --first-admin] <domain>   (host name only, lower case, e.g. lookly.uz)"
env=staging
rotate=''
first_admin=''
while [ "$#" -gt 1 ]; do
  case "$1" in
    --env)
      env=$2
      shift 2
      ;;
    --rotate-deploy-key)
      rotate=y
      shift
      ;;
    --first-admin)
      first_admin=y
      shift
      ;;
    *) fail "$usage" ;;
  esac
done
case "$env" in staging | production) ;; *) fail "$usage" ;; esac
[ -z "$rotate" ] || [ -z "$first_admin" ] || fail "$usage"
domain=${1:-}
case "$domain" in *"
"*) domain= ;; esac
printf '%s\n' "$domain" | grep -Eqx '([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}' || fail "$usage"
options="--env $env"
[ -z "$rotate" ] || options="$options --rotate-deploy-key"
[ -z "$first_admin" ] || options="$options --first-admin"
[ "$(id -u)" -eq 0 ] || fail "run it with sudo: sudo deploy/setup-server.sh $options $domain"
# Both ends must be the terminal: it asks for secrets, and at the end it shows
# the deployment key, which must not land in a pipe or a log file.
{ [ -t 0 ] && [ -t 1 ]; } || fail "run it in a terminal, without a pipe or a redirection: it asks for secrets and shows a key once"
# The GitHub environment whose two secrets reach this server: each server its
# own, so a production key never replaces staging's (.github/workflows/deploy.yml).
gh_environment=server
[ "$env" = staging ] || gh_environment=production
# shellcheck disable=SC1091
. /etc/os-release
[ "${ID:-}" = ubuntu ] || fail "this script is for Ubuntu (found ${PRETTY_NAME:-an unknown system})"

# Not at the same time as a deployment from GitHub (deploy/remote-deploy.sh),
# from before /opt/lookly is touched. The copy started below from /opt/lookly
# inherits the lock through descriptor 9 (sudo clears LOOKLY_SETUP_LOCKED, so
# only that copy can claim it).
if [ "${LOOKLY_SETUP_LOCKED:-}" != 1 ] || ! flock -n 9 2>/dev/null; then
  exec 9>/run/lookly-deploy.lock
  flock -n 9 || fail "a deployment is running; run this again when it has finished"
fi
# git never keeps the lock: no background maintenance, and descriptor 9 closed.
git() { command git -c maintenance.auto=false -c gc.auto=0 "$@" 9>&-; }

# Root's own clone: a deployment builds and runs as root, so only root may
# change the files it uses (deploy/remote-deploy.sh refuses anything else).
here=$(pwd -P)
# $target as the kernel sees it (the same path when /opt is a link).
target_real=$target
if [ -d "$target" ]; then target_real=$(cd "$target" && pwd -P); fi
# A new deployment key changes nothing else: not even the code in $target.
if [ -n "$rotate" ] && [ "$here" != "$target_real" ]; then
  fail "a new deployment key is made from $target: cd $target && sudo deploy/setup-server.sh $options $domain"
fi
if [ -n "$first_admin" ] && [ "$here" != "$target_real" ]; then
  fail "the first admin is made from $target: cd $target && sudo deploy/setup-server.sh $options $domain"
fi
# has_release: whether a release has been deployed here (deploy/remote-deploy.sh).
# From then on only deployments and rollbacks move $target: its checkout is the
# release that serves.
has_release() { grep -Eq '^[^	]+	(deployed|rolled-back)	' /var/lib/lookly/releases 2>/dev/null; }
# gone_back: whether the release that runs is an older one, after a rollback.
gone_back() {
  [ -f /var/lib/lookly/releases ] && awk -F '\t' '$2 == "deployed" { newest = now = $3 } $2 == "rolled-back" { now = $3 }
    END { exit now == newest }' /var/lib/lookly/releases
}
if [ "$here" != "$target_real" ]; then
  command -v git >/dev/null 2>&1 || { apt_get update && apt_get install git; }
  in_here() { git -c safe.directory="$here" -C "$here" "$@"; }
  url=$(in_here remote get-url origin) || fail "this checkout has no origin remote"
  case "$url" in *.git) ;; *) url=$url.git ;; esac
  is_github "$url" || fail "the origin of this checkout ($url) is not a GitHub https address"
  branch=$(in_here rev-parse --abbrev-ref HEAD)
  { is_branch "$branch" && [ "$branch" != HEAD ]; } ||
    fail "this checkout is not on a branch ('$branch'); check out the branch to deploy and run again"
  commit=$(in_here rev-parse HEAD)
  if [ -e "$target" ]; then
    [ -d "$target/.git" ] || fail "$target exists and is not a clone of this repository; move it away and run again"
    [ "$(git -C "$target" remote get-url origin)" = "$url" ] ||
      fail "$target is a clone of $(git -C "$target" remote get-url origin), not of $url"
    git -C "$target" fetch --quiet origin "+refs/heads/$branch:refs/remotes/origin/$branch"
  else
    echo "Cloning $branch of $url into $target"
    git clone --quiet --branch "$branch" "$url" "$target"
  fi
  git -C "$target" cat-file -e "$commit^{commit}" 2>/dev/null ||
    fail "this checkout's commit $commit is not on GitHub; run git pull here (or push it) and run again"
  [ -z "$(git -C "$target" status --porcelain)" ] ||
    fail "$target has local changes (sudo git -C $target status); remove them and run again"
  # Forward only: a deployment from GitHub may have moved $target past this
  # checkout, and an older version must not run against a newer database.
  if has_release; then
    echo "$target stays at the release that runs ($(git -C "$target" rev-parse --short HEAD)); only a deployment moves it."
    # The branch Deploy takes new versions from (BRANCH in /etc/lookly-deploy.conf,
    # written at the end) is the one $target is on.
    branch_now=$(git -C "$target" rev-parse --abbrev-ref HEAD)
    if [ "$branch" != "$branch_now" ]; then
      git -C "$target" merge-base --is-ancestor HEAD "refs/remotes/origin/$branch" ||
        fail "this checkout is on $branch, which does not contain the release that runs here (from $branch_now), so Deploy would refuse it. Merge that release into $branch first, or run this from a checkout of $branch_now"
      printf 'This server takes new versions from the branch %s, and this checkout is on %s.\nType %s to take them from it from now on (the release that runs stays), or press Enter to keep %s: ' \
        "$branch_now" "$branch" "$branch" "$branch_now" >&2
      IFS= read -r answer || answer=
      if [ "$answer" = "$branch" ]; then
        git -C "$target" checkout --quiet -B "$branch"
        echo "New versions come from $branch from now on. Select it in GitHub too: Settings > Environments > $gh_environment > Deployment branches."
      else
        echo "The branch stays $branch_now."
      fi
    fi
  elif git -C "$target" merge-base --is-ancestor HEAD "$commit"; then
    git -C "$target" checkout --quiet -B "$branch" "$commit"
  else
    echo "$target already has a newer version ($(git -C "$target" rev-parse --short HEAD)) than this checkout; it is kept."
  fi
  echo "Continuing from $target (this checkout, $here, is not used any more; next time: cd $target)."
  # shellcheck disable=SC2086 # options are words without spaces
  LOOKLY_SETUP_LOCKED=1 exec "$target/deploy/setup-server.sh" $options "$domain"
fi
branch=$(git rev-parse --abbrev-ref HEAD)
{ is_branch "$branch" && [ "$branch" != HEAD ]; } ||
  fail "$target is not on a branch ('$branch'): sudo git -C $target checkout <branch>, then run again"
url=$(git remote get-url origin)
is_github "$url" || fail "the origin of $target ($url) is not a GitHub https address"

rerun=''
if [ -e deploy/server.env ]; then
  rerun=y
  # A server stays the environment it was set up as: one server per
  # environment (D5), never staging's settings under production or the reverse.
  env_now=$(sed -n 's/^LOOKLY_ENV=//p' deploy/server.env | tail -n 1)
  [ "$env_now" = "$env" ] ||
    fail "deploy/server.env is LOOKLY_ENV='$env_now', not $env; this server is set up as '$env_now' (production needs a server of its own: docs/deploy/production.md)"
  configured=$(sed -n 's/^ATLAS_DOMAIN=//p' deploy/server.env | tail -n 1)
  [ "$configured" = "$domain" ] ||
    fail "deploy/server.env is for '$configured', not '$domain'; fix ATLAS_DOMAIN there or pass that domain"
  # Production's backups and alerts are complete before anything changes.
  deploy/server-env-check.sh deploy/server.env || fail "fill in deploy/server.env (above), then run this again"
elif [ -n "$rotate$first_admin" ]; then
  fail "deploy/server.env is missing: --rotate-deploy-key and --first-admin are for a server set up already"
fi

# wait_for_https: until the API answers over HTTPS through the entrance.
wait_for_https() {
  health=
  tries=0
  while [ "$tries" -lt 30 ]; do
    if health=$(curl -fsS --max-time 10 "https://$domain/api/health" 2>/dev/null); then break; fi
    health=
    tries=$((tries + 1))
    sleep 10
  done
  if [ -z "$health" ]; then
    fail "https://$domain/api/health does not answer after 5 minutes. Check that the provider's firewall allows TCP 80, TCP 443 and UDP 443, and see why the certificate failed: sudo docker compose -f /opt/edge/compose.yml logs caddy"
  fi
  echo "https://$domain/api/health: $health"
}
# create_admin: a Super Admin of the admin panel, in the running API image.
create_admin() {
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
}

if [ -n "$first_admin" ]; then
  has_release || fail "no release runs here yet: start it from GitHub first (Actions > Deploy > Run workflow, target $env), then run this again"
  wait_for_https
  create_admin
  exit 0
fi
if [ -n "$rotate" ]; then
  # A new key deploys the branch the server deploys now, whatever $target has
  # checked out.
  branch=$(sed -n 's/^BRANCH=//p' /etc/lookly-deploy.conf 2>/dev/null | tail -n 1)
  is_branch "$branch" ||
    fail "/etc/lookly-deploy.conf names no branch: this server has no GitHub deployment set up yet; run sudo deploy/setup-server.sh --env $env $domain"
  { [ -x "$command" ] && [ -s /etc/sudoers.d/lookly-deploy ] && id -u "$deployer" >/dev/null 2>&1; } ||
    fail "$command, its user or its sudo rule is missing: this server has no GitHub deployment set up yet; run sudo deploy/setup-server.sh --env $env $domain"
fi
if [ "$env" = production ] && [ -n "$rerun" ] && [ -z "$rotate" ]; then
  # Run again, this updates the system and applies changed settings to the live
  # stack, which can restart it: the owner's go-ahead first (CLAUDE.md rule 8).
  printf 'This updates the server and can restart production at %s (the owner'"'"'s go-ahead first: CLAUDE.md rule 8).\nType the domain to go on: ' "$domain" >&2
  IFS= read -r confirm || confirm=
  [ "$confirm" = "$domain" ] || fail "not confirmed; nothing was changed"
fi
# GitHub's key logs in as lookly-deploy: refuse now rather than at the end.
sshd_settings=$(sshd -T 2>/dev/null || true)
[ -n "$sshd_settings" ] ||
  echo "WARNING: could not read sshd's settings (sshd -T); the SSH checks are skipped, the key is still tested at the end" >&2
limits=$(printf '%s\n' "$sshd_settings" | awk '$1 == "allowusers" || $1 == "allowgroups" { print }')
[ -z "$limits" ] ||
  fail "SSH lets only some users in ($limits); add lookly-deploy to AllowUsers in /etc/ssh/sshd_config, or remove the limit, then run again"
if printf '%s\n' "$sshd_settings" | grep -qx 'pubkeyauthentication no'; then
  fail "SSH refuses keys (PubkeyAuthentication no); GitHub deploys with a key"
fi
[ -r /etc/ssh/ssh_host_ed25519_key.pub ] ||
  fail "this server has no SSH host key (/etc/ssh/ssh_host_ed25519_key.pub); is openssh-server installed?"
# sshd's own port (the key test from this server), and the port GitHub uses
# (different only behind NAT with port forwarding).
local_ssh_port=$(printf '%s\n' "$sshd_settings" | awk '$1 == "port" { print $2; exit }')
local_ssh_port=${local_ssh_port:-22}
ssh_port=${LOOKLY_SSH_PORT:-$local_ssh_port}
case "$ssh_port" in '' | *[!0-9]*) fail "LOOKLY_SSH_PORT is not a port number: $ssh_port" ;; esac
# The containers' memory limits together (deploy/stack.sh) are made for 4 GB of
# memory; the images of 5 releases, the photos and the backups need the disk.
mem_mb=$(awk '/^MemTotal:/ { print int($2 / 1024) }' /proc/meminfo)
disk_gb=$(df -Pk . | awk 'NR == 2 { print int($4 / 1048576) }')
[ "$mem_mb" -ge 3500 ] || echo "WARNING: ${mem_mb} MB of memory; the default memory limits are made for 4 GB (LOOKLY_MEM_* in deploy/server.env, docs/deploy/server-layout.md)" >&2
[ "$disk_gb" -ge 20 ] || echo "WARNING: ${disk_gb} GB of free disk; the images and photos need 20 GB or more" >&2

# find_public_ip: sets public_ip, this server's public IPv4 (asked behind NAT).
find_public_ip() {
  public_ip=${LOOKLY_PUBLIC_IP:-}
  if [ -z "$public_ip" ]; then
    public_ip=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{ for (i = 1; i < NF; i++) if ($i == "src") print $(i + 1) }')
    case "$public_ip" in
      10.* | 192.168.* | 172.1[6-9].* | 172.2[0-9].* | 172.3[01].* | 100.6[4-9].* | 100.[7-9][0-9].* | 100.1[01][0-9].* | 100.12[0-7].*)
        echo "This server's own address $public_ip is private (the provider uses NAT)."
        ask "Type the server's public IPv4 address from the provider's panel: " public_ip
        ;;
    esac
  fi
  is_ipv4 "$public_ip" || fail "could not tell this server's public IPv4 ('$public_ip'); run again as: sudo LOOKLY_PUBLIC_IP=<address> deploy/setup-server.sh $options $domain"
  echo "This server's public address: $public_ip"
}

# ask_settings: writes deploy/server.env (asking for each value) unless it exists,
# then checks it; Lookly starts only with complete settings (production:
# backups and alerts).
ask_settings() {
  if [ -e deploy/server.env ]; then
    echo "deploy/server.env exists for $domain; kept"
  else
    echo "Set a monthly spending limit in your OpenAI account first: everyone who signs up here uses its AI."
    if [ "$env" = production ]; then
      echo "Production needs its own backup bucket and token, both age public keys, the alert bot and both ping addresses now (docs/deploy/production.md)."
    fi
    deploy/new-server-env.sh --env "$env" "$domain"
  fi
  chmod 600 deploy/server.env
  deploy/server-env-check.sh deploy/server.env || fail "fill in deploy/server.env (above), then run this again"
}

if [ "$env" = production ] && [ -z "$rerun" ]; then
  # Production's settings come first, so a missing backup or alert value stops
  # the setup before the system update, Docker, the firewall and the entrance
  # change anything (staging asks for its settings at step 5).
  step "Production settings first (deploy/server.env)"
  command -v openssl >/dev/null 2>&1 || { apt_get update && apt_get install openssl; }
  ask_settings
fi

if [ -n "$rotate" ]; then
  # Only the key: nothing else is installed or changed.
  step "A new GitHub deployment key for $env ($domain)"
  find_public_ip
else

step "1/8 System updates"
export DEBIAN_FRONTEND=noninteractive
apt_get update
apt_get -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold --with-new-pkgs upgrade
apt_get install ca-certificates curl git openssh-client openssl python3 ufw

step "2/8 Docker"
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
if [ ! -e /etc/docker/daemon.json ]; then
  # Bounded logs for every container of every project, so logs never fill the disk.
  printf '{\n  "log-driver": "json-file",\n  "log-opts": { "max-size": "10m", "max-file": "5" }\n}\n' >/etc/docker/daemon.json
  if [ -z "$(docker ps -q)" ]; then
    systemctl restart docker
  else
    echo "Log limits written to /etc/docker/daemon.json; they apply after the next Docker restart."
  fi
fi

step "3/8 Firewall: SSH, HTTP and HTTPS only"
ufw allow OpenSSH >/dev/null
# SSH on another port than 22 stays reachable too.
for port in $(printf '%s\n' "$sshd_settings" | awk '$1 == "port" { print $2 }'); do
  ufw allow "$port/tcp" >/dev/null
done
ufw allow 80/tcp >/dev/null
ufw allow 443/tcp >/dev/null
ufw allow 443/udp >/dev/null
ufw --force enable >/dev/null
ufw status | sed -n '1,14p'
echo "If the provider's panel has its own firewall, it must allow TCP 22, TCP 80, TCP 443 and UDP 443 too."
echo "Docker publishes ports past this firewall: only the shared entrance publishes any (80 and 443)."

step "4/8 The shared entrance (/opt/edge: ports 80 and 443 for every project)"
if [ -f /opt/edge/compose.yml ]; then
  echo "/opt/edge exists; its configuration is kept (it is shared by the projects on this server)"
else
  busy=$(ss -Hltnp '( sport = :80 or sport = :443 )' 2>/dev/null || true)
  [ -z "$busy" ] || fail "ports 80 or 443 are already in use: $busy
Stop that program (for example: sudo systemctl disable --now nginx apache2) and run this again"
  install -d -o root -g root -m 755 /opt/edge /opt/edge/sites
  install -o root -g root -m 644 deploy/edge/compose.yml deploy/edge/Caddyfile /opt/edge/
fi
# The tool is always the current one; the configuration above is the server's.
install -o root -g root -m 755 deploy/edge/reload.sh /opt/edge/reload.sh
# Starts the entrance (or recreates it after a change to its compose.yml) and
# connects it to every project's network again.
/opt/edge/reload.sh

step "5/8 Settings (deploy/server.env)"
ask_settings

step "6/8 The domain must point to this server"
find_public_ip
tries=0
while :; do
  resolvectl flush-caches 2>/dev/null || true
  points=$(getent ahostsv4 "$domain" 2>/dev/null | awk '{ print $1 }' | sort -u | tr '\n' ' ' | sed 's/ $//')
  case " $points " in *" $public_ip "*) echo "$domain points here"; break ;; esac
  tries=$((tries + 1))
  if [ "$tries" -gt 30 ]; then
    fail "$domain points to '${points:-nothing}', not to $public_ip, after 15 minutes. Add the DNS A record ($domain -> $public_ip) and run this script again"
  fi
  echo "$domain points to '${points:-nothing}', not yet to $public_ip: waiting for the DNS A record (checked every 30 s, up to 15 minutes; Ctrl+C to stop)"
  sleep 30
done
v6=$(getent ahostsv6 "$domain" 2>/dev/null | awk '$1 !~ /^::ffff:/ { print $1 }' | sort -u | tr '\n' ' ')
# Over IPv6, Docker hands every visitor to the entrance from one internal
# address, so all IPv6 visitors would share one rate limit (and the certificate
# is checked over IPv6 too). Without an AAAA record browsers and apps use IPv4;
# a client that connects to the server's IPv6 address directly still gets in,
# and shares that one limit with every other such client.
[ -z "$v6" ] || fail "$domain has an IPv6 (AAAA) record ($v6); delete it in the DNS (this server is reached over IPv4 only) and run this again"

step "7/8 Lookly's site, backups and monitoring"
running=''
# A version started before this server had a release: the one built on the server
# itself (before ADR 0022), or one started by hand.
earlier=''
if has_release; then
  # The release that runs, with the settings as they are now; nothing is built.
  running=y
  deploy/compose.sh up -d --no-build
  deploy/compose.sh up -d --no-build --wait api web caddy
else
  # shellcheck source=deploy/stack.sh
  . deploy/stack.sh
  earlier=$(docker ps -q --filter "label=com.docker.compose.project=$(stack_project "$env")" --filter label=com.docker.compose.service=api)
  if [ -n "$earlier" ]; then
    echo "The version that runs from before is left as it is; the next Deploy from GitHub replaces it."
  else
    echo "No release has been deployed here yet: the first Deploy from GitHub starts Lookly."
  fi
fi
# Lookly's site at the entrance: the domain goes to Lookly's Caddy
# (lookly-caddy, on Lookly's network edge-lookly, which reload.sh connects the
# entrance to). A file that does not validate is taken back.
site_dir=$(mktemp -d)
printf '# Lookly, written by %s/deploy/setup-server.sh\n%s {\n\treverse_proxy lookly-caddy:80\n}\n' "$target" "$domain" >"$site_dir/lookly.caddy"
if ! /opt/edge/reload.sh "$site_dir/lookly.caddy"; then
  rm -rf "$site_dir"
  fail "the entrance refused Lookly's site (above; for example another file in /opt/edge/sites already uses $domain)"
fi
rm -rf "$site_dir"
[ -z "$running" ] || wait_for_https
# The daily backup at 03:15 Tashkent time (docs/deploy/backups.md). Until the
# LOOKLY_BACKUP_* settings are filled in, each run fails and says what is missing.
install -o root -g root -m 644 deploy/systemd/lookly-backup.service deploy/systemd/lookly-backup.timer /etc/systemd/system/
systemctl daemon-reload
# A staging server with LOOKLY_BACKUPS=off runs none.
# shellcheck source=deploy/stack.sh
. deploy/stack.sh
if stack_backups_off deploy/server.env; then
  systemctl disable --now lookly-backup.timer >/dev/null
  echo "WARNING: this staging server makes no backups (LOOKLY_BACKUPS=off in deploy/server.env): lost data cannot be brought back" >&2
elif grep -q '^LOOKLY_BACKUP_AGE_RECIPIENTS=.' deploy/server.env && grep -q '^LOOKLY_BACKUP_REMOTE=.' deploy/server.env; then
  systemctl enable --now lookly-backup.timer >/dev/null
  echo "Daily backup timer installed (03:15 Tashkent). Check it now: sudo deploy/backup.sh"
else
  systemctl enable --now lookly-backup.timer >/dev/null
  echo "WARNING: daily backup timer installed, but the backup settings in deploy/server.env are empty; fill them in (docs/deploy/backups.md), then run: sudo deploy/backup.sh" >&2
fi
# The monitor (docs/deploy/monitoring.md): checks every 5 minutes, alerts to
# the LOOKLY_ALERT_* channels in deploy/server.env.
install -o root -g root -m 644 deploy/systemd/lookly-monitor.service deploy/systemd/lookly-monitor.timer /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now lookly-monitor.timer >/dev/null
grep -Eq '^LOOKLY_ALERT_(TELEGRAM_TOKEN|EMAIL_TO)=.' deploy/server.env ||
  echo "WARNING: no alert channel in deploy/server.env: the monitor runs but can tell nobody (docs/deploy/monitoring.md)" >&2

if [ -n "$running" ]; then
  printf '\nCreate a Super Admin now (the first one was probably made before)? [y/N] ' >&2
  IFS= read -r answer || answer=n
  case "$answer" in [Yy]*) create_admin ;; esac
fi

step "8/8 GitHub deployment access"
# The Deploy workflow (.github/workflows/deploy.yml) logs in as lookly-deploy,
# a user with no password and no other use, whose one key can only run
# /usr/local/sbin/lookly-deploy (deploy/remote-deploy.sh): the images of a commit
# loaded, the branch's latest commit deployed, a release that ran here gone back
# to, nothing else. Its authorized_keys is root's, so the key cannot be changed
# from that account. The command and its two helpers are copies outside
# $target: a rollback, which moves $target back, leaves them current, and so does
# this script while $target is at a release gone back to.
printf 'DIR=%s\nBRANCH=%s\nREPO=%s\n' "$target" "$branch" "$url" >/etc/lookly-deploy.conf
chmod 644 /etc/lookly-deploy.conf
if ! id -u "$deployer" >/dev/null 2>&1; then
  useradd --system --user-group --home-dir "$deployer_home" --no-create-home --shell /bin/sh "$deployer"
fi
# No password, but not a locked account either (sshd refuses locked accounts
# when PAM is off).
usermod -p '*' "$deployer"
install -d -o root -g root -m 755 "$deployer_home" "$deployer_home/.ssh"
if [ -x "$command" ] && gone_back; then
  echo "$command and its sudo rule are kept: $target is at a release this server went back to, whose own copy is older. Run this again after the next deployment."
else
  install -d -o root -g root -m 755 /usr/local/lib/lookly-deploy
  install -o root -g root -m 644 deploy/stack.sh deploy/check-images.py /usr/local/lib/lookly-deploy/
  install -o root -g root -m 755 deploy/remote-deploy.sh "$command"
  rule=$(mktemp)
  deploy/deploy-sudoers.sh "$deployer" >"$rule"
  visudo -cqf "$rule" || { rm -f "$rule"; fail "could not write the sudo rule for $deployer"; }
  install -o root -g root -m 440 "$rule" /etc/sudoers.d/lookly-deploy
  rm -f "$rule"
fi
fi # the steps a new deployment key skips

keys=$deployer_home/.ssh/authorized_keys
host_key=$(cut -d' ' -f1,2 /etc/ssh/ssh_host_ed25519_key.pub)
make_key=y
if [ -s "$keys" ] && [ -z "$rotate" ]; then
  printf 'GitHub already has a deployment key for this server. Make a new one (the old one stops working)? [y/N] ' >&2
  IFS= read -r make_key || make_key=n
fi
case "$make_key" in
  [Yy]*)
    work=$(mktemp -d)
    ssh-keygen -q -t ed25519 -N '' -C lookly-github-deploy -f "$work/key"
    printf 'restrict,command="/usr/local/sbin/lookly-deploy" %s\n' "$(cat "$work/key.pub")" >"$work/authorized_keys"
    install -o root -g root -m 644 "$work/authorized_keys" "$keys"
    # Log in with the new key the way GitHub will, before it is shown.
    printf 'lookly-check %s\n' "$host_key" >"$work/known_hosts"
    checked=''
    for try in "127.0.0.1 $local_ssh_port" "$public_ip $ssh_port"; do
      address=${try% *}
      port=${try#* }
      if ssh -i "$work/key" -p "$port" -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=10 \
        -o StrictHostKeyChecking=yes -o HostKeyAlias=lookly-check -o UserKnownHostsFile="$work/known_hosts" \
        -o GlobalKnownHostsFile=/dev/null -- "$deployer@$address" check; then
        checked=y
        break
      fi
    done
    if [ -z "$checked" ]; then
      rm -f "$keys"
      fail "SSH refused the new deployment key (above), so it was removed; the earlier key had already been replaced, and GitHub cannot deploy here until a new key works. Fix SSH, then run again: sudo deploy/setup-server.sh $options $domain (it only makes a new key: --rotate-deploy-key). sshd's settings: $(printf '%s\n' "$sshd_settings" | grep -E '^(pubkeyauthentication|authorizedkeysfile|strictmodes|usepam) ' | tr '\n' ' ')"
    fi
    owner_repo=${url#https://github.com/}
    owner_repo=${owner_repo%.git}
    # SSH goes to the address, not the domain: with Cloudflare's proxy on, the
    # domain would lead to Cloudflare, which carries no SSH.
    server=$deployer@$public_ip
    [ "$ssh_port" = 22 ] || server=$server:$ssh_port
    {
      printf '\nIn GitHub, open https://github.com/%s/settings/environments\n' "$owner_repo"
      printf '1) The environment for %s (new, or open it if it exists), name: %s\n' "$env" "$gh_environment"
      if [ "$env" = production ]; then
        printf '   Make it now, before Deploy first runs with target production: a run for an\n   environment that does not exist makes one with no protection.\n'
      fi
      printf '2) Required reviewers: tick it, add yourself (%s), leave "Prevent self-review" off\n   (you start and approve each deployment yourself; turn it on only once a second\n   reviewer is added), then Save protection rules: each deployment waits for approval.\n' "${owner_repo%%/*}"
      printf '3) Deployment branches and tags: Selected branches and tags > Add rule: %s\n' "$branch"
      if [ "$env" = production ]; then
        printf '   Production: the protected main branch only, never claude/* or another working branch.\n'
      fi
      printf '4) Environment secrets > Add environment secret, twice. Copy each value exactly.\n'
      printf '   Do not send them to anyone and do not paste them into a chat.\n\n'
      printf '   Name: DEPLOY_SSH_KEY\n   Value: all the lines between the two dashed lines, BEGIN and END included:\n'
      printf -- '--------------------------------------------------------------------------\n'
      cat "$work/key"
      printf -- '--------------------------------------------------------------------------\n\n'
      printf '   Name: DEPLOY_SERVER\n   Value (one line):\n%s %s %s\n\n' "$server" "$domain" "$host_key"
      printf '5) Settings > Secrets and variables > Actions > Repository secrets: no DEPLOY_SSH_KEY\n   or DEPLOY_SERVER there (a repository secret stands in for a missing environment one).\n\n'
    } >/dev/tty
    rm -rf "$work"
    work=''
    printf 'Press Enter once both secrets are saved in GitHub (the screen and its scrollback are then cleared)... ' >/dev/tty
    IFS= read -r _ || true
    printf '\033[H\033[2J\033[3J' >/dev/tty
    echo "Deployment key installed; its private half is no longer on this server."
    echo "Close this terminal window when you are done, and clear the clipboard history if you use one."
    echo "(tmux, screen or a provider's web console keep their own history: clear or close it as well.)"
    ;;
  *) echo "The existing deployment key is kept." ;;
esac

if [ -z "$rotate" ] && [ -n "$earlier" ]; then
  # What the first Deploy leaves to go back to: said as it is.
  if stack_backups_off deploy/server.env; then
    finds_no_images="deploy/compose.sh finds no images and fails"
    before_migrating="makes NO backup before it migrates (LOOKLY_BACKUPS=off), and"
  else
    finds_no_images="deploy/compose.sh and the nightly backup find no images and fail"
    before_migrating="makes a backup before it migrates, but"
  fi
  cat <<EOF

The new deployment command is installed. The version from before still runs at
https://$domain, unchanged, with its data and its admins.
Now, today: GitHub > Actions > Deploy > Run workflow: branch $branch, action deploy, target $env;
then approve it. (Its CI must be green: Deploy sends the images CI tested.)
Until it has run, $finds_no_images.
That first Deploy $before_migrating it has no release to roll
back to: the version from before is not one (its images were never tested in CI).
EOF
elif [ -z "$rotate" ] && [ -z "$running" ]; then
  cat <<EOF

The server is ready; Lookly is not deployed on it yet. Now, in this order:
1) GitHub > Actions > Deploy > Run workflow: branch $branch, action deploy, target $env; then approve it.
   (Its CI must be green: Deploy sends the images CI tested.)
2) Here: cd $target && sudo deploy/setup-server.sh --env $env --first-admin $domain
   (checks https://$domain and creates the first Super Admin of the admin panel)
Until step 1 is done, the monitor reports that Lookly does not run, and a backup fails.
EOF
else
  cat <<EOF

Done. Lookly runs at:
  Website:      https://$domain
  Admin panel:  https://$domain/admin/login
  Health:       https://$domain/api/health
New version: GitHub > Actions > Deploy > Run workflow with target $env (then approve it)
Commands here: cd $target, then sudo deploy/compose.sh ps | sudo deploy/compose.sh logs -f api
EOF
fi
if [ -e /var/run/reboot-required ]; then
  echo "The system updates need a restart: sudo reboot (Lookly starts again by itself)."
fi
