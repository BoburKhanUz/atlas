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
# --build: the image follows the checked-out scripts after every deployment.
exec deploy/compose.sh run --rm -T --build backup backup.sh "$@"
