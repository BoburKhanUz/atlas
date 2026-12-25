# The backup image (docs/deploy/backups.md, ADR 0021): PostgreSQL 16's client
# programs and its server (for the throwaway restore that checks each backup),
# age, rclone and curl, so the host needs none of them. Compose service
# "backup", profile ops; run by deploy/backup.sh and the daily systemd timer.
#
# The base is pinned by digest (postgres 16.16 on Alpine 3.25; the digest of
# the multi-platform index). The packages come from Alpine 3.25, pinned to
# their upstream version: "~" accepts Alpine's rebuilds of that version (-rN),
# which replace the older build in the repository. To update: a new digest and
# the versions in Alpine's 3.25 (or newer) branch, together, then the ops CI job.
FROM postgres:16-alpine@sha256:e7642ac3e515e24afb33f63eb6a21f3326e4c0ae6110129f5ef206ee48502c93

RUN apk add --no-cache age~1.4.0 rclone~1.76.0 curl~8.24.0

COPY --chmod=0644 lib.sh /opt/lookly-backup/
COPY --chmod=0755 backup.sh prune.sh restore.sh /opt/lookly-backup/
ENV PATH=/opt/lookly-backup:$PATH
WORKDIR /tmp
# Not the PostgreSQL server's entrypoint: a backup, a prune or a restore.
ENTRYPOINT []
CMD ["backup.sh", "--reason", "daily"]
