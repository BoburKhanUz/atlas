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
message arrives with the script's own lines: which step failed and why) and tells you.

## What you provide (once)

| What | Why | Where it goes |
|---|---|---|
| For **each** environment its own Cloudflare R2 bucket for backups (not the photos bucket), such as `lookly-backups-staging` and `lookly-backups-production`, and for each bucket its own API token limited to that bucket, with "Object Read & Write" | The off-site copy (D1). Read is needed to check each upload and to prune; write to upload and delete old backups. One bucket and token per environment, because an R2 token cannot be limited to a folder: with one shared token, a taken-over staging server could delete or replace production's backups | `LOOKLY_BACKUP_REMOTE`, `LOOKLY_BACKUP_S3_*` in each server's `deploy/server.env` |
| Two age key pairs: yours and an escrow key | Encryption (D3, MR2): either key opens every backup | Public keys in `LOOKLY_BACKUP_AGE_RECIPIENTS`; private keys **never on the server** ([`backup-keys.md`](backup-keys.md)) |
| A healthchecks.io check (free), period 1 day, grace 2 hours | Notice a missing or failed backup from outside the server | `LOOKLY_BACKUP_PING_URL` |

Every value is typed by you on the server (`deploy/new-server-env.sh` asks for them on a
new server; on an existing one, edit `deploy/server.env` with `sudo nano`); none is put in
the repository or a chat.

## The settings (`deploy/server.env`)

| Variable | Value |
|---|---|
| `LOOKLY_BACKUP_AGE_RECIPIENTS` | The two public keys, separated by a comma: both `age1pq1...` (post-quantum, what `age-keygen` 1.4 makes) or both `age1...`. A backup refuses to run with fewer than two, with a private key here, or with one of each kind |
| `LOOKLY_BACKUP_REMOTE` | `offsite:<that environment's bucket>/<LOOKLY_ENV>`, such as `offsite:lookly-backups-production/production` (MR3). The backup, prune and restore scripts refuse a value that does not end in `/` and the server's own `LOOKLY_ENV`, so a server never writes to or prunes another environment's folder |
| `LOOKLY_BACKUP_S3_ENDPOINT` | `https://<account id>.r2.cloudflarestorage.com` (R2 dashboard, the bucket's S3 API address without the bucket name) |
| `LOOKLY_BACKUP_S3_REGION` | `auto` |
| `LOOKLY_BACKUP_S3_ACCESS_KEY_ID`, `LOOKLY_BACKUP_S3_SECRET_ACCESS_KEY` | The two values of this environment's bucket token (never the other environment's) |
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
   personal data), so a drill can compare against it. The manifest's own sha256 is written
   to the journal and sent in the success ping; a restore shows it again, so you can
   compare the two.
6. **Off-site copy.** rclone copies the files to `LOOKLY_BACKUP_REMOTE/<id>/`; each stored
   file is downloaded again and its sha256 compared. The manifest goes last, under a
   temporary name until its stored copy is checked: a folder without `manifest.txt` is an
   unfinished backup.
7. **Retention.** The local copy (encrypted) stays in `deploy/backups/<id>/` for 2 days
   (an unfinished local folder left by a killed run is removed after 2 days too);
   `deploy/backup/prune.sh` deletes old backups from the bucket (below).
8. **Ping.** healthchecks.io gets "done", or `/fail`, with the script's own lines (the
   steps, the manifest's sha256, the error). The tools' output (pg_dump, pg_restore,
   rclone) is never sent: a database error can quote a row, such as an e-mail address.
   It stays in the server's journal.

A backup's id is its start time in UTC and its reason, such as `20261225T221500Z-daily`
(03:15 Tashkent is 22:15 UTC the day before). Reasons: `daily` (the timer), `pre-deploy`
(before a deployment; no deployment takes one yet: the deploy pipeline that will is H1
Phase 2, P1-1, so today a deployment's newest backup is the last daily one, or one you
start by hand with `sudo deploy/backup.sh --reason pre-deploy`), `pre-restore` (taken
automatically before a live restore).

## Retention (decision D2)

| Kind | Kept |
|---|---|
| Daily | The newest backup of each of the last 7 days, of each of the last 4 weeks and of each of the last 6 months that have one |
| Pre-deploy and pre-restore | 30 days |
| Unfinished (no manifest) | 2 days, then deleted |
| The newest complete backup | Always, whatever its age |
| A folder dated in the future (a wrong clock, or a planted folder) | Ignored: not counted as newest, never deleted; prune lists it as `ignore` |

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

**Do it on your own computer**, not on the server: the private key then never leaves
your computer. You need Docker and a copy of the repository.

1. In the R2 dashboard, open the environment's backup bucket and download one backup's
   folder (its three files: `db.dump.age`, `uploads.tar.gz.age`, `manifest.txt`) into a
   folder on your computer, for example `20261225T221500Z-daily`.
2. In a terminal, in the repository's folder:

   ```bash
   docker build -t lookly-backup deploy/backup
   mkdir -p drills
   docker run --rm -it -v "$PWD/20261225T221500Z-daily:/backup:ro" -v "$PWD/drills:/backups" \
     lookly-backup restore.sh --local --drill --identity - --source /backup
   ```

3. Paste the private key when asked (the `AGE-SECRET-KEY-...` line from your password
   manager or the paper copy; typing is hidden) and press Enter.

The backup's checksums are checked, it is decrypted, the database is restored into a
throwaway server and the photos into a scratch folder, and the row counts and the number
of photos are compared with the manifest. The end of a good drill reads:

```
DRILL PASSED: 20261225T221500Z-daily restored into a throwaway server; row counts of all 24 tables and 1234 images match the manifest
```

The drill also prints the manifest's sha256: it should be the one in that night's success
ping (healthchecks.io shows each ping's text) or in the server's journal. The result
(time, backup, PASS or FAIL, and which public key opened it) is added to
`drills/drills.log` on your computer: the drill record. The backup's id is read from its
manifest, whatever the folder is called.

A drill that fails (`CHECKSUM MISMATCH`, `this key cannot open the backup`, `DRILL FAILED`)
means that backup cannot be trusted: tell the engineer, and try the previous one.

The server can run the drill too (`sudo deploy/backup/restore.sh --drill --identity -`),
but the private key then passes through the server's memory. Type a key on the server
only for a live restore you have approved (below). **Never paste a private key into a
chat** (with a person or with an AI assistant), an e-mail or a ticket: whoever reads it
can open every backup.

## Restoring the live server (only with your go-ahead)

This replaces every account's data with the backup's (CLAUDE.md rule 8). The script
refuses without `--i-have-owner-approval`, and needs the id of the backup to go back to
(a list: `sudo deploy/compose.sh run --rm -T --build backup prune.sh --dry-run`):

```bash
cd /opt/lookly
sudo deploy/backup/restore.sh --live --i-have-owner-approval --identity - --id 20261224T221500Z-daily
```

It does not run while a deployment or a backup runs: it takes the same lock
(`/run/lookly-deploy.lock`) and, if that is held, stops at once with "a deployment or a
backup is running" and changes nothing; run it again later. It holds the lock until it
ends, so no deployment or timer backup starts in the middle. In order, it:

1. **checks, with nothing stopped**: the chosen backup is fetched, its checksums
   compared, it is decrypted with your key, its environment must be this server's
   (staging data never goes into production; a backup of an unknown environment is
   refused too), and the database must be reachable. Any refusal here changes nothing;
2. stops the api and the worker (the website shows the API as down);
3. takes a fresh backup of the current data (`pre-restore`; if that fails, nothing is
   restored and the api and worker start again);
4. restores the database in **one transaction** (all or nothing): the backup is first
   written out as SQL, and if that fails nothing is touched; then every schema is
   dropped, so tables added after the backup (by a newer migration) do not survive,
   the backup is restored, and its tables and row counts must be exactly the
   manifest's, or the whole transaction is rolled back. If another session holds a
   table (for example one left open in a transaction), the restore gives up after 60
   seconds ("lock timeout") instead of waiting for ever, and nothing is changed;
5. replaces the photos in this environment's uploads volume (`atlas_uploads` on staging,
   `lookly-production_uploads` in production: `deploy/stack.sh`, [`production.md`](production.md));
6. starts the api and the worker.

If step 4 or 5 fails, the message says plainly that **the app is stopped**, whether the
database is unchanged, that the data from before is in the `pre-restore` backup made in
step 3, and how to start the app again (`sudo deploy/compose.sh up -d api worker`). After
a restore to an older backup, the next deployment runs the newer migrations again.

## Tests and what they do not cover

CI's `ops` job builds the backup image and runs `deploy/backup/test.sh` inside it, against
PostgreSQL 16 and a local directory as the bucket, with keys it makes and deletes itself:
a backup is made and restored before encryption with matching row counts; it decrypts and
restores with either of two keys (also by hand with `age` and `pg_restore`) and the photos
come back byte for byte; the drill from a folder mounted as `/backup` works exactly as
shown above; a third key cannot open it; a changed byte fails the checksum; a restore that
loses a row stops the backup; a stored copy that reads back changed fails the backup and
leaves no `manifest.txt`; a failed upload exits with an error and sends the failure ping,
and a database error quoting an e-mail address does not reach the ping; the database
password does not reach curl; missing, single, mixed or private keys, a missing
`LOOKLY_ENV` and another environment's remote path are refused; a remote that cannot be
listed is an error; prune keeps exactly the expected sets on fixed fake dates, never the
newest, and ignores a folder dated in the future; the live restore refuses without the
approval flag, without `LOOKLY_ENV`, or for another or an unknown environment, runs its
checks before stopping anything, and otherwise runs its steps in order; a restore over a
database with newer tables (one with a foreign key to an existing table) leaves exactly
the backup's tables and goose's migration version; an extra table rolls the restore
back; shellcheck is clean.

Locally: `PGHOST=... PGPORT=... PGUSER=... deploy/backup/test.sh` with age 1.4 or newer,
rclone and the PostgreSQL 16 client and server programs installed (the user needs
CREATEDB; the test's databases are named `lookly_bt_<random>_*` and dropped at the end).

Not covered by CI: the real R2 bucket (its token, its S3 address, an upload over the
internet), healthchecks.io itself, the timer on a real server, and your drill with your
real keys. Those are step V of the plan, done with you on the server.

## Owner decision needed: protecting the backups from deletion

The server has the two **public** keys only, so whoever takes over a server cannot read
its backups. But the bucket token can delete them (pruning needs delete), so they could
delete that environment's backups. Plan H1 asked for R2 object versioning against that
(D1); **R2 has no object versioning**, so D1 cannot be met as written. The choices:

| Option | Protects against deletion | Cost |
|---|---|---|
| A. No lock (today) | No: a taken-over server can delete its environment's backups | Nothing; prune works as described |
| B. An R2 bucket lock rule on the backup bucket (for example 30 days) | Yes, for backups younger than the lock period | prune can no longer delete young folders (a second backup on the same day, an unfinished upload); prune would have to be changed to leave folders younger than the lock alone, and the bucket grows by those folders |
| C. A token without delete for the server, and pruning from elsewhere | Would | Not possible on R2 today: a token with write access can also delete |

Until you decide, option A applies, limited by one bucket and token per environment (a
staging server cannot touch production's backups). The engineer recommends B with a lock
period of at least 7 days, decided before production starts.

## Security notes

- age protects the content, not who made it: anyone with the public keys and write access
  to the bucket could put a fake backup there. The drill compares the row counts, and the
  manifest's sha256 can be compared with the one the success ping recorded, which catches
  a replaced backup unless the ping service is also controlled. Only that environment's
  server and you can write to its bucket.
- The local copies in `deploy/backups/` are encrypted and readable by root only. While a
  backup runs, the plain dump and its restored copy are on the server's disk, in the
  backup container's `/tmp`; they are deleted (not overwritten) once the encrypted copies
  exist, and the container is removed at the end. Someone with root on the server could
  read them during that time, as they could read the live database itself. A restore
  (drill or live) does the same: the decrypted dump, the images archive and the backup
  written out as SQL sit in its container's `/tmp`, several times the size of the
  encrypted backup, and are deleted when it ends; check the free disk space first.
- The bucket's secret reaches only rclone, through its environment; the database password
  reaches only the PostgreSQL programs (not rclone, age or curl); the ping address reaches
  curl through its standard input. None of them appears in the process list or the log.
