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
