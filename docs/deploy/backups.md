# Backups and the restore drill

Status: the scripts, the backup image and the CI job `ops` are built and tested (task
P0-B of [`docs/plan/H1-P0.md`](../plan/H1-P0.md)). **Not yet done on a real server:** the
upload to the real bucket and the owner's drill with the offline key. Those two steps
need the owner's bucket and keys (decisions D1 and D3) and are done together (step V
of the plan). Decisions: [ADR 0021](../adr/0021-backups-and-operations-monitoring.md).
Keys: [`backup-keys.md`](backup-keys.md).

## In short

Every night at **03:15 Tashkent time** the server makes a backup of the database (every
account, wardrobe item, outfit and purchase) and of the uploaded photos. Before the backup
is kept, the server **restores it into a throwaway database and counts every table's
rows**: a backup that cannot be restored is reported as a failure, not kept as if it were
good. The backup is then **locked with two keys** (yours and the escrow key) and **copied
to a separate storage bucket** away from the server, where it is read back and compared
byte for byte. The server holds only the "padlocks" (public keys), never a key that opens
a backup: someone who breaks into the server cannot read the backups.

If a backup fails, healthchecks.io notices (no "all good" message arrives, or a "failed"
message arrives with the end of the log) and tells you.

## What you provide (once)

| What | Why | Where it goes |
|---|---|---|
| A separate Cloudflare R2 bucket for backups (not the photos bucket), and an API token for that bucket only, with "Object Read & Write" | The off-site copy (D1). Read is needed to check each upload and to prune; write to upload and delete old backups | `LOOKLY_BACKUP_REMOTE`, `LOOKLY_BACKUP_S3_*` in `deploy/server.env` |
| Two age key pairs: yours and an escrow key | Encryption (D3, MR2): either key opens every backup | Public keys in `LOOKLY_BACKUP_AGE_RECIPIENTS`; private keys **never on the server** ([`backup-keys.md`](backup-keys.md)) |
| A healthchecks.io check (free), period 1 day, grace 2 hours | Notice a missing or failed backup from outside the server | `LOOKLY_BACKUP_PING_URL` |

Every value is typed by you on the server (`deploy/new-server-env.sh` asks for them on a
new server; on an existing one, edit `deploy/server.env` with `sudo nano`); none is put in
the repository or a chat.

## The settings (`deploy/server.env`)

| Variable | Value |
|---|---|
| `LOOKLY_BACKUP_AGE_RECIPIENTS` | The two public keys, separated by a comma: both `age1pq1...` (post-quantum, what `age-keygen` 1.4 makes) or both `age1...`. A backup refuses to run with fewer than two, with a private key here, or with one of each kind |
| `LOOKLY_BACKUP_REMOTE` | `offsite:<bucket>/staging` or `offsite:<bucket>/production`: one path per environment (MR3) |
| `LOOKLY_BACKUP_S3_ENDPOINT` | `https://<account id>.r2.cloudflarestorage.com` (R2 dashboard, the bucket's S3 API address without the bucket name) |
| `LOOKLY_BACKUP_S3_REGION` | `auto` |
| `LOOKLY_BACKUP_S3_ACCESS_KEY_ID`, `LOOKLY_BACKUP_S3_SECRET_ACCESS_KEY` | The bucket token's two values |
| `LOOKLY_BACKUP_PING_URL` | The check's ping address, `https://hc-ping.com/<uuid>` |
| `LOOKLY_BACKUP_KEEP_DAILY`, `_WEEKLY`, `_MONTHLY`, `_PRE_DEPLOY_DAYS` | Empty for the defaults 7, 4, 6 and 30 (D2) |

After a change, run one backup by hand to check it: `sudo deploy/backup.sh`.

## What one backup does

`deploy/backup.sh` (by hand, or by the timer) runs `deploy/backup/backup.sh` in the backup
image (`deploy/backup/Dockerfile`: PostgreSQL 16, age, rclone, curl), so the server needs
none of these tools. Each step stops the run with an error when it fails:

1. **Dump.** `pg_dump --format=custom` of the database, inside one database snapshot; the
   exact row count of every table is taken in the same snapshot, so a busy database gives
   the same numbers.
2. **Restore check.** `pg_restore --list` reads the dump; then the whole dump is restored
   into a throwaway PostgreSQL server started inside the backup container (on a private
   socket, not the live server) and every table's row count is compared with the source.
3. **Photos.** A `tar` archive of the uploads volume, read back. (With `STORAGE_DRIVER=r2`
   the photos are in the photos bucket instead, and this archive is empty: that bucket's
   own protection applies.)
4. **Encryption.** Both files are encrypted with age to the two public keys; the plain
   copies are deleted at once.
5. **Manifest.** `manifest.txt`: the backup's id, reason, environment, time, the
   PostgreSQL version, the sha256 and size of each encrypted file, the number of photos
   and every table's row count. It is not encrypted (it holds table names and numbers, no
   personal data), so a drill can compare against it.
6. **Off-site copy.** rclone copies the files to `LOOKLY_BACKUP_REMOTE/<id>/`; each stored
   file is downloaded again and its sha256 compared. The manifest is uploaded last: a
   folder without one is an unfinished backup.
7. **Retention.** The local copy (encrypted) stays in `deploy/backups/<id>/` for 2 days;
   `deploy/backup/prune.sh` deletes old backups from the bucket (below).
8. **Ping.** healthchecks.io gets "done", or `/fail` with the last 10 kB of the log.

A backup's id is its start time in UTC and its reason, such as `20261225T221500Z-daily`
(03:15 Tashkent is 22:15 UTC the day before). Reasons: `daily` (the timer), `pre-deploy`
(before a deployment; the new deploy pipeline will call it), `pre-restore` (taken
automatically before a live restore).

## Retention (decision D2)

| Kind | Kept |
|---|---|
| Daily | The newest backup of each of the last 7 days, of each of the last 4 weeks and of each of the last 6 months that have one |
| Pre-deploy and pre-restore | 30 days |
| Unfinished (no manifest) | 2 days, then deleted |
| The newest complete backup | Always, whatever its age |

Preview what would be deleted, without deleting:
`sudo deploy/compose.sh run --rm -T --build backup prune.sh --dry-run`.
The privacy policy must state the same periods (the lawyer's text, D2).

## The timer

`deploy/setup-server.sh` installs `deploy/systemd/lookly-backup.service` and
`lookly-backup.timer` and enables the timer. It waits (up to an hour) while a deployment
runs. Useful commands on the server:

```bash
systemctl list-timers lookly-backup.timer        # the next run
systemctl status lookly-backup.service           # the last run's result
journalctl -u lookly-backup.service -n 100       # the last run's log
sudo deploy/backup.sh                            # one backup now
```

On a server set up before this change, install the timer once:
`cd /opt/lookly && sudo install -m 644 deploy/systemd/lookly-backup.* /etc/systemd/system/ && sudo systemctl daemon-reload && sudo systemctl enable --now lookly-backup.timer`.
Backups made by the former `deploy/backup.sh` (folders such as `deploy/backups/20261207T101010Z/`
with a plain `atlas.dump`) are not encrypted: delete them once the first new backup has
passed its drill.

## The restore drill (MR1): before go-live, then monthly

The drill proves that a backup in the bucket can really be opened with **your** key and
restored. It touches nothing live. Do it once with your key and once with the escrow key
before go-live, then monthly with either.

**On the server** (simplest). Have your private key at hand (the `AGE-SECRET-KEY-...` line
from your password manager), then:

```bash
cd /opt/lookly
sudo deploy/backup/restore.sh --drill --identity -
```

Paste the key when asked (typing is hidden) and press Enter. The newest complete backup
is fetched from the bucket, its checksums are checked, it is decrypted, the database is
restored into a throwaway server and the photos into a scratch folder, and the row counts
and the number of photos are compared with the manifest. The end of a good drill reads:

```
DRILL PASSED: 20261225T221500Z-daily restored into a throwaway server; row counts of all 24 tables and 1234 images match the manifest
```

The result (time, backup, PASS or FAIL, and which public key opened it) is added to
`deploy/backups/drills.log`: the drill record. A particular backup: add `--id <id>`.

The key stays in memory for the drill only and is never written to the server's disk, but
it does pass through the server. **On your own computer** instead (needs Docker and a copy
of the repository): download the backup's folder from the R2 dashboard (its three files),
then

```bash
docker build -t lookly-backup deploy/backup
docker run --rm -it -v "$PWD/20261225T221500Z-daily:/backup:ro" lookly-backup \
  restore.sh --local --drill --identity - --source /backup
```

A drill that fails (`CHECKSUM MISMATCH`, `this key cannot open the backup`, `DRILL FAILED`)
means that backup cannot be trusted: tell the engineer, and try the previous one with
`--id`.

## Restoring the live server (only with your go-ahead)

This replaces every account's data with the backup's (CLAUDE.md rule 8). The script
refuses without `--i-have-owner-approval`, and needs the id of the backup to go back to
(a list: `sudo deploy/compose.sh run --rm -T --build backup prune.sh --dry-run`):

```bash
cd /opt/lookly
sudo deploy/backup/restore.sh --live --i-have-owner-approval --identity - --id 20261224T221500Z-daily
```

In order, it: stops the api and the worker (the website shows the API as down); takes a
fresh backup of the current data (`pre-restore`; if that fails, nothing is restored and
the api and worker start again); checks and decrypts the chosen backup; refuses a backup
of another environment (staging data never goes into production); restores the database
in **one transaction** (all or nothing); compares the row counts with the manifest;
replaces the photos; starts the api and the worker. If a step after the fresh backup
fails, the api and the worker stay stopped and the message names the `pre-restore`
backup that holds the data from before.

## Tests and what they do not cover

CI's `ops` job builds the backup image and runs `deploy/backup/test.sh` inside it, against
PostgreSQL 16 and a local directory as the bucket, with keys it makes and deletes itself:
a backup is made and restored before encryption with matching row counts; it decrypts and
restores with either of two keys (also by hand with `age` and `pg_restore`) and the photos
come back byte for byte; a third key cannot open it; a changed byte fails the checksum; a
restore that loses a row stops the backup; a failed upload exits with an error and sends
the failure ping; missing, single, mixed or private keys are refused; prune keeps exactly
the expected sets on fixed fake dates and never the newest; the live restore refuses
without the approval flag and otherwise runs its steps in order; shellcheck is clean.

Locally: `PGHOST=... PGPORT=... PGUSER=... deploy/backup/test.sh` with age 1.4 or newer,
rclone and the PostgreSQL 16 client and server programs installed (the user needs
CREATEDB; the test's databases are named `lookly_bt_<random>_*` and dropped at the end).

Not covered by CI: the real R2 bucket (its token, its S3 address, an upload over the
internet), healthchecks.io itself, the timer on a real server, and your drill with your
real keys. Those are step V of the plan, done with you on the server.

## Security notes

- The server has the two **public** keys only. The bucket token can read and delete
  backups (pruning needs delete), so whoever takes over the server can delete the
  backups, though not read them. An R2 bucket lock rule would stop that, but it also
  refuses prune's deletion of young folders (an unfinished upload, a second backup on the
  same day), which would then report a failure: whether to use one, and for how long, is
  open for the security review and the owner.
- age protects the content, not who made it: anyone with the public keys and write access
  to the bucket could put a fake backup there. The drill compares the row counts, which
  catches a wrong backup, not a careful forgery. Only the server and you can write to the
  bucket.
- The local copies in `deploy/backups/` are encrypted and readable by root only. The plain
  dump exists only inside the backup container while it runs.
- The bucket's secret reaches only rclone, through its environment; the ping address
  reaches curl through its standard input. Neither appears in the process list or the log.
