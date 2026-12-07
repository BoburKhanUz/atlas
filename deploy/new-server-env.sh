#!/bin/sh
# Writes deploy/server.env for a new staging server from deploy/server.env.example:
# the domain, LOOKLY_ENV=staging, freshly generated secrets (never printed) and the
# OpenAI key, read from the terminal without echo (or from standard input when it
# is not a terminal). It refuses to overwrite an existing deploy/server.env.
# Usage: deploy/new-server-env.sh <domain>      (deploy/setup-server.sh calls it)
set -eu
cd "$(dirname "$0")/.."

domain=${1:-}
if ! printf '%s\n' "$domain" | grep -Eqx '([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}'; then
  echo "usage: deploy/new-server-env.sh <domain>   (host name only, e.g. test.lookly.uz)" >&2
  exit 2
fi
if [ -e deploy/server.env ]; then
  echo "deploy/server.env exists already; it is kept (edit it by hand to change a value)" >&2
  exit 1
fi

if [ -t 0 ]; then
  printf 'OpenAI API key (typing is hidden; paste it and press Enter): ' >&2
  stty -echo
  trap 'stty echo' EXIT INT TERM
  IFS= read -r key || key=
  stty echo
  trap - EXIT INT TERM
  printf '\n' >&2
else
  IFS= read -r key || key=
fi
# A key is one word of at least 20 characters starting with "sk-".
case "$key" in
  sk-*) ;;
  *) echo "that does not look like an OpenAI API key (it starts with sk-); nothing was written" >&2; exit 1 ;;
esac
if [ "${#key}" -lt 20 ] || printf '%s' "$key" | grep -q '[[:space:]]'; then
  echo "that does not look like an OpenAI API key (too short or contains spaces); nothing was written" >&2
  exit 1
fi

umask 077
tmp=$(mktemp deploy/server.env.XXXXXX)
trap 'rm -f "$tmp"' EXIT
# awk takes every value from the environment, so no character in a secret is
# interpreted; a line is replaced only when its name is one of these.
LOOKLY_ENV=staging \
ATLAS_DOMAIN=$domain \
POSTGRES_PASSWORD=$(openssl rand -hex 24) \
JWT_SECRET=$(openssl rand -base64 48 | tr -d '\n') \
MEDIA_SIGNING_SECRET=$(openssl rand -base64 48 | tr -d '\n') \
SESSION_ENC_KEY=$(openssl rand -base64 32 | tr -d '\n') \
OPENAI_API_KEY=$key \
awk '
  BEGIN { split("LOOKLY_ENV ATLAS_DOMAIN POSTGRES_PASSWORD JWT_SECRET MEDIA_SIGNING_SECRET SESSION_ENC_KEY OPENAI_API_KEY", names, " ")
          for (i in names) set[names[i]] = 1 }
  {
    eq = index($0, "=")
    name = eq > 1 ? substr($0, 1, eq - 1) : ""
    if (name in set) { print name "=" ENVIRON[name]; done[name] = 1 } else print
  }
  END { for (n in set) if (!(n in done)) { print "missing " n " in the template" > "/dev/stderr"; exit 1 } }
' deploy/server.env.example > "$tmp"
mv "$tmp" deploy/server.env
trap - EXIT
echo "deploy/server.env written for $domain (secrets generated, readable by its owner only)"
