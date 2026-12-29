# shellcheck shell=sh
# The name of each server environment's Compose project (P0-E, MR3,
# docs/deploy/production.md). Docker names the stack's containers, networks
# and volumes after it, so a staging and a production stack never share a
# database or an images volume. Sourced by deploy/compose.sh,
# deploy/backup/restore.sh and deploy/monitor/monitor.sh.
#
# Staging keeps "atlas", the name the staging server's stack was made under:
# its volumes are atlas_postgres-data and atlas_uploads, and a new name would
# start it on new, empty volumes. Production has a name of its own.

# stack_project <LOOKLY_ENV>: prints the project name; fails for any other value.
stack_project() {
  case "$1" in
    staging) echo atlas ;;
    production) echo lookly-production ;;
    *) return 1 ;;
  esac
}

# stack_env_problems <server.env>: one line per line of the file that Compose
# would read differently from these scripts, which read NAME=value lines only
# (deploy/server-env-check.sh, deploy/monitor/monitor.sh). Compose's env file
# also takes `export NAME=`, ` NAME=`, `NAME =` and `NAME: value`, the last line
# of a name wins, and COMPOSE_PROJECT_NAME there stands above the overlay's
# name; after a closing quote it reads another setting on the same line. So
# every setting is a plain, unquoted NAME=value line, LOOKLY_ENV has one line,
# and no COMPOSE_* setting is allowed. Line numbers only, never a value.
stack_env_problems() {
  awk '
    /^[[:space:]]*(#|$)/ { next }
    /^[A-Za-z_][A-Za-z0-9_]*=/ {
      n = substr($0, 1, index($0, "=") - 1)
      if (n ~ /^COMPOSE_/) print FILENAME ": line " NR ": " n " is a Compose setting; deploy/compose.sh names the project and its options, not this file"
      if (n == "LOOKLY_ENV" && seen++) print FILENAME ": line " NR ": a second LOOKLY_ENV line; keep one"
      v = substr($0, index($0, "=") + 1)
      if (v ~ /^["\047]/) print FILENAME ": line " NR ": " n " has a quoted value; write it without quotes (Compose would read more settings after the closing quote)"
      next
    }
    { print FILENAME ": line " NR ": not a NAME=value line (no export, no space before the name or around =); Compose would read it differently from the server scripts" }
  ' "$1"
}

# stack_env <server.env>: the file's LOOKLY_ENV value, read, never sourced; fails,
# naming the lines, when stack_env_problems finds any.
stack_env() {
  stack_env_found=$(stack_env_problems "$1") || return 1
  if [ -n "$stack_env_found" ]; then
    printf '%s\n' "$stack_env_found" >&2
    return 1
  fi
  sed -n 's/^LOOKLY_ENV=//p' "$1"
}

# stack_backups_off <server.env>: whether this server makes no backups: a
# staging server whose last LOOKLY_BACKUPS line is "off" (owner decision,
# 2026-12-29). Never production, whatever the file says; any other value
# leaves the backups on (deploy/server-env-check.sh refuses it by name).
stack_backups_off() {
  [ "$(stack_env "$1" 2>/dev/null)" = staging ] &&
    [ "$(sed -n 's/^LOOKLY_BACKUPS=//p' "$1" | tail -n 1)" = off ]
}

# stack_target_matches <server's LOOKLY_ENV> <request's target>: whether a deploy
# request may run on this server (deploy/remote-deploy.sh). The request without
# a target, the one the deploy workflow sent before production existed and the
# one an older remote-deploy.sh on the staging server takes, is staging's;
# production's request names production. So neither server deploys a request
# meant for the other: a production server refuses an untargeted request, and a
# staging server refuses one for production.
stack_target_matches() {
  case "$1:$2" in
    staging: | production:production) return 0 ;;
    *) return 1 ;;
  esac
}

# stack_memory <server.env>: each service's memory limit in MiB, one "NAME MiB"
# line per service, from its LOOKLY_MEM_<NAME> line (such as 700m or 2g) or the
# default for a 4 GB server (P1-C, docs/deploy/server-layout.md). The last line
# of a name wins, as in Compose. Fails, naming the setting and never its value,
# when one is not a size from 64m up. deploy/compose.sh gives the limits to
# Compose; deploy/server-env-check.sh refuses a malformed one before that.
stack_memory() {
  stack_memory_bad=''
  for stack_default in POSTGRES:1200 API:700 WORKER:900 WEB:350 CADDY:128 MIGRATE:256 BACKUP:512; do
    stack_name=${stack_default%%:*}
    stack_size=$(sed -n "s/^LOOKLY_MEM_$stack_name=//p" "$1" | tail -n 1)
    stack_size=${stack_size:-${stack_default#*:}m}
    stack_mib=0
    if printf '%s\n' "$stack_size" | grep -Eqx '[1-9][0-9]{0,5}m'; then
      stack_mib=${stack_size%m}
    elif printf '%s\n' "$stack_size" | grep -Eqx '[1-9][0-9]{0,2}g'; then
      stack_mib=$((${stack_size%g} * 1024))
    fi
    if [ "$stack_mib" -ge 64 ]; then
      echo "$stack_name $stack_mib"
    else
      echo "$1: LOOKLY_MEM_$stack_name must be a memory size of at least 64m, in whole megabytes or gigabytes, such as 700m or 2g" >&2
      stack_memory_bad=y
    fi
  done
  [ -z "$stack_memory_bad" ]
}
