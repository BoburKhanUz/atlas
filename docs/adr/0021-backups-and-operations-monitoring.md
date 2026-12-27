# 0021. Backups are restored before encryption, encrypted to two age keys and kept off the server

- Status: accepted
- Date: 2026-12-25
- Decided by: the engineer, within the owner-approved plan H1 (decisions D1, D2, D3; MR1, MR2)

Scope: this record covers the backups (task P0-B of [`docs/plan/H1-P0.md`](../plan/H1-P0.md))
and, in the section "Monitoring" at the end, the server monitor (task P0-D).

## Context

Until now `deploy/backup.sh` wrote a plain `pg_dump` and a tar of the uploads into
`deploy/backups/` on the same disk, by hand or from root's crontab, and left copying them
away to the operator ([`staging.md`](../deploy/staging.md), before this change). Nothing
checked that a dump could be restored, nothing encrypted it (it holds every account,
password hashes included), and nothing noticed a backup that did not happen. Production
cannot start that way (H1 P0-1). The owner decided:

- **D1** off-site storage: a separate Cloudflare R2 bucket for backups, reached through
  its S3 API, with a token limited to that bucket (the plan also asked for object
  versioning, which R2 does not offer; since 2026-12-25 a bucket lock rule of at least 7
  days instead: item 13);
- **D2** retention: 7 daily, 4 weekly, 6 monthly; pre-deploy backups 30 days;
- **D3** encryption with age to two public keys, the owner's (offline) and an escrow key;
  no private key on the server;
- **MR1** every backup is restored into a throwaway database before encryption, the
  uploaded copy's checksum is compared, and the owner runs a decrypt-and-restore drill;
- **MR2** the keys' making, keeping, use, rotation and loss are documented and the escrow
  key is tested.

The server is one Ubuntu VPS running Docker Compose; the host has no PostgreSQL tools, and
the stack's data is small (tens of MB) with a 24-hour recovery point accepted for now.

## Decision

1. **A backup image** (`deploy/backup/Dockerfile`): `postgres:16-alpine` pinned by digest,
   plus age, rclone and curl from Alpine, pinned to their upstream versions. It is the
   Compose service `backup` in profile `ops`, never started by `up`; `deploy/backup.sh`
   runs it with `run --rm --build`, so it always matches the checked-out scripts.
   (Since [ADR 0022](0022-servers-run-the-images-ci-tested.md) a server builds nothing:
   the image is the running release's own, built and tested in CI.)
2. **One snapshot for the dump and the counts**: a read-only repeatable-read transaction
   exports its snapshot; `pg_dump --snapshot` dumps it and the exact row count of every
   table is taken in the same transaction.
3. **Restore before encryption, in a private server**: the image's own PostgreSQL server
   is started in the container on a Unix socket in a fresh directory; the dump is restored
   there in full and every table's count compared with the source's. The live server is
   never the target of a check.
4. **age to at least two recipients**, refusing fewer, a private key in the setting, or
   post-quantum and classic keys together. The post-quantum hybrid keys (ML-KEM-768 +
   X25519) that `age-keygen` 1.4 makes by default are recommended: the backups are kept
   for months.
5. **A plain manifest** per backup (sha256 and size of each encrypted file, row counts,
   environment, photos count); the drill compares against it, and the manifest's own
   sha256 is recorded in the journal and the success ping and shown at restore. The end of
   a backup is a file of its own, `complete.txt` (the manifest's sha256), stored once the
   other stored copies are checked: a folder without it is an unfinished backup. (At first
   the manifest was the marker, uploaded under a temporary name and renamed; a rename on S3
   is a copy and a deletion, which a locked bucket refuses.)
6. **Upload with rclone, checked by download**: the S3 remote is defined in rclone's
   environment (no configuration file, no secret on a command line), and each stored file
   is downloaded and its sha256 compared, because S3 checksums (ETags) are not a sha256
   and not even an MD5 for multipart uploads.
7. **Retention by `prune.sh`** with restic-style buckets (the newest backup per day, ISO
   week and month), pre-deploy and pre-restore by age, every folder for the lock's days and
   one more (item 13), and never the newest complete backup; names that are not backup ids are never touched
   (folders dated in the future: item 14).
8. **Restore by `restore.sh`**: `--drill` restores into the same kind of private server and
   records the result and the opening key's public key in `drills.log`; a live restore
   refuses without `--i-have-owner-approval` and an explicit `--id`, runs every check that
   can refuse (environment, checksums, key, database connection) before stopping
   anything, holding the deployment lock for the whole run (refusing at once when a
   deployment or backup holds it), then stops the api and the worker, takes a `pre-restore` backup, and in one
   transaction (with a lock timeout) drops every schema, restores the backup from the SQL
   pg_restore wrote out completely beforehand, and checks, from its own file, that the
   tables and row counts are exactly the manifest's (so tables newer than the backup do not survive and
   goose's version table matches the restored schema). The private key is read at a
   hidden prompt (or from a file the operator gives) and passed to age on standard input
   only; the owner's drill runs on the owner's own computer.
9. **A systemd timer** at 03:15 Asia/Tashkent (`Persistent=true`), its run waiting on the
   deployment lock (`/run/lookly-deploy.lock`); `setup-server.sh` installs it.
10. **A dead-man ping** to healthchecks.io after each good backup, and to `/fail` after a
    failure, carrying the script's own log lines only (a tool's output can quote personal
    data and stays in the journal); the address reaches curl on standard input.
11. **CI job `ops`** builds the image and runs `deploy/backup/test.sh` inside it against
    PostgreSQL 16 and a local directory as the remote, with keys it makes itself.
12. **One bucket, token and path per environment**: `LOOKLY_BACKUP_REMOTE` must end in
    `/$LOOKLY_ENV`, and each environment has its own bucket and token, because an R2
    token cannot be limited to a path.
13. **A bucket lock rule of at least 7 days** (owner decision, 2026-12-25) on each backup
    bucket: R2 then refuses to delete or overwrite an object younger than that, whatever
    token asks; the server's "Object Read & Write" token cannot change the rule.
    `LOOKLY_BACKUP_LOCK_DAYS` tells `prune.sh` the rule's length. An object's age counts
    from its upload, a folder's from the start in its id, so prune waits one day more than
    the rule. It deletes `complete.txt` first: the youngest object, so a refusal comes
    before anything is lost and a half-deleted folder never counts as a backup. A refusal
    fails the run without stopping the other deletions. Only a `daily` backup prunes, so a
    refusal never holds up a deployment or a restore.
14. **A folder proves itself before it takes a place.** Whoever had the bucket's token for
    an hour could plant folders dated months ahead, each of which would push a real backup
    out of its day, week and month. `prune.sh`, and a restore looking for the newest backup,
    count a folder only when all its files are there in the sizes the manifest gives,
    `complete.txt` names that manifest, and the manifest names that folder and environment.
    One that fails this is kept and reported, never deleted: it may hold the only copy of
    something. While a folder has a date no backup can have (in the future, on no date, or
    more than an hour after the bucket's own clock says it was stored), nothing at all is
    deleted. A consistent forgery with the date it was stored on still passes: neither the
    server nor the bucket holds a signing secret.

## Consequences

- A backup that cannot be restored, cannot be uploaded or is changed in the bucket is
  reported (exit code, systemd, the failure ping), not kept silently.
- The server cannot read its own backups; restoring needs a private key brought by the
  owner. Losing both keys makes every backup unreadable: [`backup-keys.md`](../deploy/backup-keys.md)
  is binding, and the drill with each key is part of go-live (step V of the plan).
- The bucket token can delete backups (pruning needs it), and R2 has no object
  versioning. The lock keeps a compromised server from deleting or replacing backups
  younger than its days; older ones it can still delete. The lock costs a few more stored
  folders (seconds of a day, unfinished uploads) for 8 days. The rule is set by the owner
  in Cloudflare ([`backups.md`](../deploy/backups.md), "The bucket lock") and was not
  tried on a real bucket when this was written.
- With `STORAGE_DRIVER=r2` the photos live in the photos bucket, not in this backup.
- While it runs, a backup needs temporary space in the container for the plain dump, its
  restored copy and the encrypted files; the server's free disk must allow for that.
- When this was written no deployment called `backup.sh --reason pre-deploy` yet. Since
  [ADR 0022](0022-servers-run-the-images-ci-tested.md) every deployment makes that backup
  before its migrations and stops when it fails. Monitoring (P0-D) alerts on the age of the last good backup.
- The live restore takes the uploads volume from the environment's Compose project
  (`deploy/stack.sh`, P0-E): `atlas_uploads` on staging, `lookly-production_uploads` on
  production.

## Alternatives considered

- **pgBackRest or WAL-G with point-in-time recovery**: a smaller recovery point, but WAL
  archiving, more moving parts and its own encryption key on the server; a daily logical
  dump meets the current need and is simpler to restore and to test.
- **restic or borg**: deduplicated repositories, but their encryption is a password the
  server must hold to write, so the server could read every backup; age encrypts to
  public keys.
- **GnuPG**: public-key encryption too, but key handling, trust settings and file formats
  are much harder for the owner to keep right; age keys are one line.
- **Checking the restore in a scratch database on the live server**: simpler, but it loads
  the live server and puts a restore target next to live data.
- **Trusting the S3 ETag**: not a sha256, and not the file's MD5 for multipart uploads.
- **cron**: no catch-up after the server was off and no journal of each run; the systemd
  timer has both.

## Monitoring (P0-D)

Until P0-D nothing watched a server: a stopped container, a full disk, a worker that no
longer took jobs or a backup that stopped running went unnoticed until a user said so
(H1 P0-4, owner decision D4: Telegram first, e-mail optional, a dead-man switch).

Decision:

- **One shell script on a systemd timer** (`deploy/monitor/monitor.sh`, every 5 minutes,
  a 4-minute limit and its own time budget) instead of a monitoring server: one VPS per
  environment and one owner, nothing more to run and patch. Free outside services cover
  what a script on the server cannot see: healthchecks.io (pinged after every clean run,
  `/fail` otherwise) notices a dead server or monitor, UptimeRobot the DNS and the path
  from the internet.
- **What it checks:** the API through the shared entrance on the server itself, the
  containers and their health checks, the worker's heartbeat (P0-A) and, because a live
  process does not prove that jobs run, River's leader and jobs waiting more than 15
  minutes (the query is `deploy/monitor/jobs.sql`, tested against the real migrations),
  database growth, disk at 80 % and 90 % (with hysteresis), the newest good local backup
  older than 26 hours (the folder layout of this ADR's backups), the certificate's expiry
  within 14 days and the API's own count of 5xx responses.
- **Messages:** one per problem, none while it persists, one when it clears; a failed
  send is retried at the next run. An unhealthy worker is restarted once, then at most
  every 6 hours, and an alert follows if it stays unhealthy. During a deployment the run
  is skipped; during the nightly backup (which holds the same lock, and its own
  `/run/lookly-backup.lock` inside it, so the monitor can tell it from a deployment) it runs.
- **Secrets** (the bot token, the SMTP password, the ping address) stay in
  `deploy/server.env`, reach `curl` only through its configuration on standard input,
  and are never logged; the unit runs with the file system read-only except its own
  state directory.

Consequences: the owner creates the Telegram bot, the healthchecks.io check and the
UptimeRobot monitor once per server, each with its own address (a ping address reused on
another server would hide a dead one). Details, the meaning of every alert and what to do
about it: [`docs/deploy/monitoring.md`](../deploy/monitoring.md).
