#!/bin/sh
# Writes deploy/server.env for a new staging server from deploy/server.env.example:
# the domain, LOOKLY_ENV=staging, freshly generated secrets (never printed) and the
# OpenAI key, read from the terminal without echo (or from standard input when it
# is not a terminal). It refuses to overwrite an existing deploy/server.env.
# Usage: deploy/new-server-env.sh <domain>      (deploy/setup-server.sh calls it)
set -eu
cd "$(dirname "$0")/.."

domain=${1:-}
case "$domain" in *"
"*) domain= ;; esac
if ! printf '%s\n' "$domain" | grep -Eqx '([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}'; then
  echo "usage: deploy/new-server-env.sh <domain>   (host name only, lower case, e.g. test.lookly.uz)" >&2
  exit 2
fi
if [ -e deploy/server.env ]; then
  echo "deploy/server.env exists already; it is kept (edit it by hand to change a value)" >&2
  exit 1
fi

# A key is sk- followed by letters, digits, - and _ (nothing that the env file
# would interpret, such as $, # or spaces). Spaces and line ends that come with
# a copied key are dropped first.
clean() { printf '%s' "$1" | tr -d '\r' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'; }
valid() { printf '%s\n' "$1" | grep -Eqx 'sk-[A-Za-z0-9_-]{20,}'; }
refused="that does not look like an OpenAI API key (sk- followed by letters, digits, - and _)"
if [ -t 0 ]; then
  trap 'stty echo' EXIT INT TERM
  tries=0
  while :; do
    # Keys pressed while the earlier steps ran (an arrow key, Enter) wait in the
    # terminal and would land in front of the key: drop them first.
    python3 -c 'import sys, termios; termios.tcflush(sys.stdin, termios.TCIFLUSH)' 2>/dev/null || true
    printf 'OpenAI API key (typing is hidden; paste it, or type it, and press Enter): ' >&2
    stty -echo
    IFS= read -r key || key=
    stty echo
    printf '\n' >&2
    key=$(clean "$key")
    valid "$key" && break
    tries=$((tries + 1))
    case "$key" in sk-*) start="starts with sk-" ;; *) start="does not start with sk-" ;; esac
    if [ "$tries" -ge 3 ]; then
      echo "$refused; nothing was written" >&2
      exit 1
    fi
    echo "$refused: what arrived has ${#key} characters and $start. Copy the key again and paste it (try $((tries + 1)) of 3)." >&2
  done
  trap - EXIT INT TERM
else
  IFS= read -r key || key=
  key=$(clean "$key")
  valid "$key" || { echo "$refused; nothing was written" >&2; exit 1; }
fi
if [ -t 0 ]; then
  echo "Key received: ${#key} characters, ending in ...$(printf '%s' "$key" | tail -c 4). Compare it with the key in your OpenAI account." >&2
fi

# Each secret on its own line, so a failing openssl stops the script.
postgres_password=$(openssl rand -hex 24)
jwt_secret=$(openssl rand -base64 48)
media_signing_secret=$(openssl rand -base64 48)
session_enc_key=$(openssl rand -base64 32)

umask 077
tmp=$(mktemp deploy/server.env.XXXXXX) # git-ignored, like deploy/server.env
trap 'rm -f "$tmp"' EXIT
trap 'rm -f "$tmp"; exit 130' INT TERM
# awk takes every value from the environment, so no character in a secret is
# interpreted; a line is replaced only when its name is one of these, and an
# empty value or a name missing from the template refuses the whole file.
LOOKLY_ENV=staging \
ATLAS_DOMAIN=$domain \
POSTGRES_PASSWORD=$postgres_password \
JWT_SECRET=$jwt_secret \
MEDIA_SIGNING_SECRET=$media_signing_secret \
SESSION_ENC_KEY=$session_enc_key \
OPENAI_API_KEY=$key \
awk '
  BEGIN { split("LOOKLY_ENV ATLAS_DOMAIN POSTGRES_PASSWORD JWT_SECRET MEDIA_SIGNING_SECRET SESSION_ENC_KEY OPENAI_API_KEY", names, " ")
          for (i in names) {
            set[names[i]] = 1
            if (ENVIRON[names[i]] == "") { print "empty " names[i] > "/dev/stderr"; failed = 1; exit 1 }
          } }
  {
    eq = index($0, "=")
    name = eq > 1 ? substr($0, 1, eq - 1) : ""
    if (name in set) { print name "=" ENVIRON[name]; done[name] = 1 } else print
  }
  END { if (failed) exit 1
        for (n in set) if (!(n in done)) { print "missing " n " in the template" > "/dev/stderr"; exit 1 } }
' deploy/server.env.example > "$tmp"
mv "$tmp" deploy/server.env
trap - EXIT INT TERM
echo "deploy/server.env written for $domain (secrets generated, readable by its owner only)"
