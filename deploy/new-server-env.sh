#!/bin/sh
# Writes deploy/server.env for a new server from deploy/server.env.example: the
# domain, LOOKLY_ENV (staging, the default, or production), freshly generated
# secrets (never printed) and the OpenAI key, read from the terminal without echo
# (or from standard input when it is not a terminal). Then it asks for the backup
# settings (docs/deploy/backups.md): the bucket's secret and the ping address are
# read without echo. Then it asks for the monitor's alert channels and
# healthchecks.io address (docs/deploy/monitoring.md; the e-mail address is asked
# only when the template names an SMTP server): the bot token and the ping
# address without echo too.
#   staging: the backup settings are asked only in a terminal and each may be
#   left empty and filled in later; each alert setting may be skipped.
#   production (docs/deploy/production.md): every backup setting, the Telegram
#   bot and chat and the monitor's ping address are required (asked again, or
#   nothing is written); the backup destination must end in /production.
# Without a terminal the answers are the next lines of standard input, in the
# order asked (staging: no backup lines). It refuses to overwrite an existing
# deploy/server.env.
# Usage: deploy/new-server-env.sh [--env staging|production] <domain>
#        (deploy/setup-server.sh calls it)
set -eu
cd "$(dirname "$0")/.."

usage() {
  echo "usage: deploy/new-server-env.sh [--env staging|production] <domain>   (host name only, lower case, e.g. test.lookly.uz)" >&2
  exit 2
}
env=staging
if [ "${1:-}" = --env ]; then
  [ "$#" -ge 2 ] || usage
  env=$2
  shift 2
fi
case "$env" in staging | production) ;; *) usage ;; esac
[ "$#" -le 1 ] || usage
domain=${1:-}
case "$domain" in *"
"*) domain= ;; esac
printf '%s\n' "$domain" | grep -Eqx '([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}' || usage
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
  trap 'stty echo' EXIT; trap 'stty echo; exit 130' INT; trap 'stty echo; exit 143' TERM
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

# Backups (docs/deploy/backups.md). Staging: asked only in a terminal; Enter
# leaves a value empty (deploy/backup.sh then refuses to run until it is filled
# in). Production: each is required, from the terminal or standard input.
backup_settings="LOOKLY_BACKUP_AGE_RECIPIENTS LOOKLY_BACKUP_REMOTE LOOKLY_BACKUP_S3_ENDPOINT LOOKLY_BACKUP_S3_ACCESS_KEY_ID LOOKLY_BACKUP_S3_SECRET_ACCESS_KEY LOOKLY_BACKUP_PING_URL"
for name in $backup_settings; do eval "$name="; done # nothing from the calling shell
key_1='' key_2=''
ask_backup() { # ask_backup <variable> <prompt> <extended regex> [hidden]
  tries=0
  while :; do
    printf '%s' "$2" >&2
    if [ -t 0 ] && [ -n "${4:-}" ]; then stty -echo; fi
    IFS= read -r value || value=
    if [ -t 0 ] && [ -n "${4:-}" ]; then stty echo; printf '\n' >&2; fi
    value=$(clean "$value")
    if [ -z "$value" ] && [ "$env" = staging ]; then
      echo "  left empty; it can be set in deploy/server.env later" >&2
      return 0
    fi
    if [ -n "$value" ] && printf '%s\n' "$value" | grep -Eqx "$3"; then
      eval "$1=\$value"
      return 0
    fi
    tries=$((tries + 1))
    if [ "$env" = production ]; then
      # A production server never starts without backups (docs/deploy/production.md).
      if [ ! -t 0 ] || [ "$tries" -ge 3 ]; then
        echo "  production needs a valid value here (${#value} characters arrived); nothing was written" >&2
        exit 1
      fi
      echo "  production needs a valid value here (${#value} characters arrived); try again ($((tries + 1)) of 3)" >&2
      continue
    fi
    if [ "$tries" -ge 3 ]; then
      echo "  not valid three times; left empty, it can be set in deploy/server.env later" >&2
      return 0
    fi
    echo "  that is not valid (${#value} characters arrived); try again ($((tries + 1)) of 3)" >&2
  done
}
if [ -t 0 ] || [ "$env" = production ]; then
  if [ -t 0 ]; then trap 'stty echo' EXIT; trap 'stty echo; exit 130' INT; trap 'stty echo; exit 143' TERM; fi
  if [ "$env" = production ]; then
    echo "Backups (docs/deploy/backups.md): production needs every one of these." >&2
  else
    echo "Backups (docs/deploy/backups.md). Press Enter to leave a value empty and fill it in deploy/server.env later." >&2
  fi
  # One public key per question: a post-quantum key is 1959 characters, and
  # two on one line could pass the terminal's line limit.
  age_key='age1pq1[02-9ac-hj-np-z]{1952}|age1[02-9ac-hj-np-z]{58}'
  pairs=0
  while :; do
    ask_backup key_1 "The owner's age PUBLIC key (age1...): " "$age_key"
    ask_backup key_2 "The escrow age PUBLIC key (age1...): " "$age_key"
    [ "$env" = production ] || break
    # What deploy/backup.sh would refuse at its first run (docs/deploy/backup-keys.md).
    # Each is a post-quantum key (1959 characters) or a classic one (62).
    if [ "$key_1" = "$key_2" ]; then
      wrong="the owner's and the escrow key must be two different keys"
    elif [ "${#key_1}" -ne "${#key_2}" ]; then
      wrong="both keys must be of one kind (both age1pq1... or both age1...)"
    else
      break
    fi
    # Asked again on a terminal, like any other value; refused at once without one.
    pairs=$((pairs + 1))
    if [ ! -t 0 ] || [ "$pairs" -ge 3 ]; then
      echo "  $wrong; nothing was written" >&2
      exit 1
    fi
    echo "  $wrong; type both again ($((pairs + 1)) of 3)" >&2
  done
  if [ -n "$key_1" ] && [ -n "$key_2" ]; then
    # shellcheck disable=SC2034 # exported and written below, by name
    LOOKLY_BACKUP_AGE_RECIPIENTS="$key_1,$key_2"
  elif [ -n "$key_1$key_2" ]; then
    echo "  backups need both keys: LOOKLY_BACKUP_AGE_RECIPIENTS left empty" >&2
  fi
  # This environment's own backup bucket and token, never the other
  # environment's (docs/deploy/backups.md): the path ends in /staging or /production.
  ask_backup LOOKLY_BACKUP_REMOTE "Backup destination, $env's own bucket (offsite:<bucket>/$env): " "offsite:[a-z0-9][a-z0-9.-]{1,62}/$env"
  ask_backup LOOKLY_BACKUP_S3_ENDPOINT "The bucket's S3 address (https://<account id>.r2.cloudflarestorage.com): " 'https://[A-Za-z0-9.-]+(:[0-9]+)?/?'
  ask_backup LOOKLY_BACKUP_S3_ACCESS_KEY_ID "The $env bucket token's Access Key ID: " '[A-Za-z0-9]{16,128}'
  ask_backup LOOKLY_BACKUP_S3_SECRET_ACCESS_KEY "The $env bucket token's Secret Access Key (typing is hidden): " '[A-Za-z0-9+/=_-]{16,256}' hidden
  ask_backup LOOKLY_BACKUP_PING_URL "The backup check's ping address (https://hc-ping.com/..., typing is hidden): " 'https://[A-Za-z0-9._~:/?=&%-]+' hidden
  if [ -t 0 ]; then trap - EXIT INT TERM; fi
fi
# The answered ones are written into the file (awk reads them from the environment).
backup_names=''
for name in $backup_settings; do
  eval "value=\${$name}"
  if [ -n "$value" ]; then
    export "${name?}"
    backup_names="$backup_names $name"
  fi
done

# The monitor's settings (docs/deploy/monitoring.md). On staging each may be
# skipped with Enter and added to deploy/server.env later; production needs the
# Telegram bot and chat (owner decision D4) and the ping address. A value that
# does not look right is asked again (refused at once without a terminal).
ask_optional() { # ask_optional <prompt> <what> <pattern> <hidden: y|n> [required: y]: prints the value
  tries=0
  while :; do
    if [ -t 0 ]; then
      if [ "${5:-}" = y ]; then
        printf '%s (required): ' "$1" >&2
      else
        printf '%s (Enter to skip): ' "$1" >&2
      fi
      if [ "$4" = y ]; then stty -echo; fi
      IFS= read -r value || value=
      if [ "$4" = y ]; then
        stty echo
        printf '\n' >&2
      fi
    else
      IFS= read -r value || value=
    fi
    value=$(clean "$value")
    if { [ -z "$value" ] && [ "${5:-}" != y ]; } || { [ -n "$value" ] && printf '%s\n' "$value" | grep -Eqx -e "$3"; }; then
      printf '%s' "$value"
      return 0
    fi
    tries=$((tries + 1))
    if [ ! -t 0 ] || [ "$tries" -ge 3 ]; then
      if [ "${5:-}" = y ]; then
        echo "$env needs $2 here; nothing was written" >&2
      else
        echo "that does not look like $2; nothing was written" >&2
      fi
      return 1
    fi
    if [ "${5:-}" = y ]; then
      echo "$env needs $2 here (${#value} characters arrived); try again (try $((tries + 1)) of 3)." >&2
    else
      echo "That does not look like $2 (${#value} characters); try again (try $((tries + 1)) of 3), or press Enter to skip." >&2
    fi
  done
}
if [ -t 0 ]; then
  trap 'stty echo' EXIT; trap 'stty echo; exit 130' INT; trap 'stty echo; exit 143' TERM
  echo "Alerts: a Telegram bot and/or an e-mail address (docs/deploy/monitoring.md shows how to make the bot)." >&2
fi
required=''
if [ "$env" = production ]; then required=y; fi
tg_token=$(ask_optional "Telegram bot token from @BotFather (typing is hidden)" "a bot token" '[0-9]+:[A-Za-z0-9_-]+' y "$required") || exit 1
tg_chat=''
if [ -n "$tg_token" ]; then
  tg_chat=$(ask_optional "Telegram chat id (a number, such as 123456789 or -1001234567890)" "a chat id" '-?[0-9]+|@[A-Za-z0-9_]{5,}' n "$required") || exit 1
  if [ -z "$tg_chat" ]; then
    echo "A bot token without a chat id cannot send anything; nothing was written" >&2
    exit 1
  fi
fi
# E-mail alerts go through the app's SMTP server: without one, an address
# would only make every monitor run report a settings fault.
mail_to=''
if [ -n "$(sed -n 's/^SMTP_HOST=//p' deploy/server.env.example | tail -n 1)" ]; then
  mail_to=$(ask_optional "E-mail address for alerts (sent through the SMTP_* settings)" "an e-mail address" '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}' n) || exit 1
else
  echo "E-mail alerts need the SMTP settings: add LOOKLY_ALERT_EMAIL_TO with them later (docs/deploy/monitoring.md)." >&2
fi
ping_url=$(ask_optional "healthchecks.io ping address, https://hc-ping.com/... (typing is hidden)" "an https:// address" 'https://[A-Za-z0-9._~:/?=&%-]+' y "$required") || exit 1
if [ -t 0 ]; then trap - EXIT INT TERM; fi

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
# empty value (except the monitor's four, outside production) or a name missing
# from the template refuses the whole file.
required_names=''
if [ "$env" = production ]; then required_names="LOOKLY_ALERT_TELEGRAM_TOKEN LOOKLY_ALERT_TELEGRAM_CHAT LOOKLY_MONITOR_PING_URL"; fi
LOOKLY_ENV=$env \
ATLAS_DOMAIN=$domain \
POSTGRES_PASSWORD=$postgres_password \
JWT_SECRET=$jwt_secret \
MEDIA_SIGNING_SECRET=$media_signing_secret \
SESSION_ENC_KEY=$session_enc_key \
OPENAI_API_KEY=$key \
LOOKLY_ALERT_TELEGRAM_TOKEN=$tg_token \
LOOKLY_ALERT_TELEGRAM_CHAT=$tg_chat \
LOOKLY_ALERT_EMAIL_TO=$mail_to \
LOOKLY_MONITOR_PING_URL=$ping_url \
NAMES="LOOKLY_ENV ATLAS_DOMAIN POSTGRES_PASSWORD JWT_SECRET MEDIA_SIGNING_SECRET SESSION_ENC_KEY OPENAI_API_KEY $backup_names $required_names" \
awk '
  BEGIN { split(ENVIRON["NAMES"], names, " ")
          for (i in names) {
            set[names[i]] = 1
            if (ENVIRON[names[i]] == "") { print "empty " names[i] > "/dev/stderr"; failed = 1; exit 1 }
          }
          # These may be empty (the monitor says so until one channel is set).
          split("LOOKLY_ALERT_TELEGRAM_TOKEN LOOKLY_ALERT_TELEGRAM_CHAT LOOKLY_ALERT_EMAIL_TO LOOKLY_MONITOR_PING_URL", optional, " ")
          for (i in optional) set[optional[i]] = 1 }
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
echo "deploy/server.env written for $domain, LOOKLY_ENV=$env (secrets generated, readable by its owner only)"
if [ -z "$tg_token" ] && [ -z "$mail_to" ]; then
  echo "No alert channel yet: add LOOKLY_ALERT_* to deploy/server.env (docs/deploy/monitoring.md)." >&2
fi
