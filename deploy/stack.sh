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

# stack_env <server.env>: the file's last LOOKLY_ENV value, read, never sourced.
stack_env() {
  sed -n 's/^LOOKLY_ENV=//p' "$1" | tail -n 1
}
