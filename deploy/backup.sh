#!/bin/sh
# One backup now, as the daily timer makes it (deploy/systemd/lookly-backup.timer):
# the database and the uploaded images, checked by a full restore, encrypted to
# the two age public keys and copied to the off-site bucket; after a daily one,
# old backups are pruned. The work runs in the backup image
# (deploy/backup/backup.sh), so the server needs no tools. Settings: the
# LOOKLY_BACKUP_* values in deploy/server.env.
# Runbook: docs/deploy/backups.md.
#   sudo deploy/backup.sh [--reason daily|pre-deploy]
set -eu
cd "$(dirname "$0")/.."
# The local copies (encrypted, kept 2 days) are readable by root only.
mkdir -p deploy/backups
chmod 700 deploy/backups
if [ -z "$(deploy/compose.sh ps -q --status running postgres)" ]; then
  # The backup is run all the same: it fails and sends the failure ping.
  echo "backup.sh: PostgreSQL is not running, so this backup will fail. Start it, then run the backup again: sudo deploy/compose.sh up -d --no-build --no-recreate --wait postgres" >&2
fi
# The backup image is the running release's, loaded with it (ADR 0022). With
# --no-deps, as Compose would otherwise recreate the live PostgreSQL first when
# one of its settings has changed, before there is a backup.
exec deploy/compose.sh run --rm --no-deps -T backup backup.sh "$@"
