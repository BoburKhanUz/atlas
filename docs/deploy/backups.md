# Backups and the restore drill

Status: the scripts, the backup image and their CI tests (the `docker` job) are built and tested (task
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
| For **each** environment its own Cloudflare R2 bucket for backups (not the photos bucket), such as `lookly-backups-staging` and `lookly-backups-production`, and for each bucket its own API token limited to that bucket, with "Object Read & Write"; and on each bucket a lock rule of 7 days or more, made with the bucket ("The bucket lock" below) | The off-site copy (D1). Read is needed to check each upload and to prune; write to upload and delete old backups. One bucket and token per environment, because an R2 token cannot be limited to a folder: with one shared token, a taken-over staging server could delete or replace production's backups | `LOOKLY_BACKUP_REMOTE`, `LOOKLY_BACKUP_S3_*` in each server's `deploy/server.env` |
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
| `LOOKLY_BACKUP_LOCK_DAYS` | The number of days of the bucket's lock rule, never fewer than 7; empty for 7 ("The bucket lock" below) |

After a change, run one backup by hand to check it: `sudo deploy/backup.sh`.

**Without backups, staging only** (owner decision, 2026-12-29): `LOOKLY_BACKUPS=off` in a
staging server's `deploy/server.env`. A deployment then makes no backup and says so, the
daily timer is off after the next setup run and the monitor's `backup` alert is silent.
Nothing can be restored there. Production refuses the value, and any other value than
empty or `off` is refused everywhere.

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
   file is downloaded again and its sha256 compared. `complete.txt`, which holds the
   manifest's sha256, goes last, once the others are checked: a folder without it is an
   unfinished backup, and one whose `complete.txt` does not match is a damaged one. A restore
   from the bucket refuses both; a drill from a downloaded folder warns when the file is missing and refuses a wrong one.
7. **Retention.** The local copy (encrypted) stays in `deploy/backups/<id>/` for 2 days
   (an unfinished local folder left by a killed run is removed after 2 days too);
   after a `daily` backup, `deploy/backup/prune.sh` deletes old backups from the bucket
   (below). `pre-deploy` and `pre-restore` backups delete none: a refused deletion must
   not stop a deployment or a restore, nor may the backup about to be restored be deleted.
8. **Ping.** healthchecks.io gets "done", or `/fail`, with the script's own lines (the
   steps, the manifest's sha256, the error). The tools' output (pg_dump, pg_restore,
   rclone) is never sent: a database error can quote a row, such as an e-mail address.
   It stays in the server's journal.

A backup's id is its start time in UTC and its reason, such as `20261225T221500Z-daily`
(03:15 Tashkent is 22:15 UTC the day before). Reasons: `daily` (the timer), `pre-deploy`
(made by every deployment before its migrations; if it fails, the deployment stops:
[ADR 0022](../adr/0022-servers-run-the-images-ci-tested.md)), `pre-restore` (taken
automatically before a live restore).

## Retention (decision D2)

| Kind | Kept |
|---|---|
| Daily | The newest backup of each of the last 7 days, of each of the last 4 weeks and of each of the last 6 months that have one |
| Pre-deploy and pre-restore | 30 days |
| Any folder, an unfinished one (no `complete.txt`) or a second one of its day included | While the bucket's lock covers it: 8 days (the lock's 7 and one more; "The bucket lock" below) |
| The newest complete backup | Always, whatever its age |
| A folder with a date no backup can have (in the future, on no date, or later than the bucket stored it) | Never counted as a backup. While there is one, prune deletes nothing and fails ("A folder prune calls suspect or damaged" below) |
| A folder with a `complete.txt` that is no whole backup (a file missing or of another size, a manifest changed or of another backup) | Never counted as a backup and never deleted by prune, which prunes the rest and fails (same section) |

Preview what would be deleted, without deleting:
`sudo deploy/compose.sh run --rm --no-deps -T backup prune.sh --dry-run`.
The privacy policy must state the same periods (the lawyer's text, D2). In days, the
lock changes them only for the first 8: no backup is deleted sooner than that.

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
   folder (its files: `db.dump.age`, `uploads.tar.gz.age`, `manifest.txt` and
   `complete.txt`; one without `complete.txt` is unfinished, take another) into a folder on
   your computer, for example `20261225T221500Z-daily`.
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

This replaces every account's data with the backup's (CLAUDE.md rule 8). Before you
confirm the backup, compare the manifest's sha256 the script shows with the one in that
backup's success ping: a planted copy of an old backup under a new name shows another. The script
refuses without `--i-have-owner-approval`, and needs the id of the backup to go back to
(a list: `sudo deploy/compose.sh run --rm --no-deps -T backup prune.sh --dry-run`):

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
6. starts the api and the worker, after the migrations of the version that runs (with
   `--leave-stopped` it leaves them stopped: next section).

If step 4 or 5 fails, the message says plainly that **the app is stopped**, whether the
database is unchanged, that the data from before is in the `pre-restore` backup made in
step 3, and how to start the app again (`sudo deploy/compose.sh up -d api worker`). After
a restore to an older backup, the start in step 6 runs the newer migrations again.

### What comes back with an older backup, and must go again

The database is then exactly what it was at that moment, so what people ended since has
begun again:

- **deleted accounts**, with their photos and chats: their owners asked for them to be
  gone, and that request still stands;
- **sessions that were ended**: signed-out devices, sessions closed after a password reset
  or a stolen phone;
- **old passwords**, and **admins** who were removed or lost a role.

So before users reach the app again:

1. Restore with `--leave-stopped`, so that the api and the worker do not start by themselves.
2. End every session, users' and admins', on the server (everybody signs in again):

   ```bash
   cd /opt/lookly
   sudo deploy/compose.sh exec -T postgres sh -c 'psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"' <<'SQL'
   BEGIN;
   DELETE FROM "AdminSession";
   DELETE FROM "Session";
   DELETE FROM "SessionFamily";
   COMMIT;
   SQL
   ```

3. With the engineer: compare the accounts and the admins with the `pre-restore` backup made
   in step 3 above (restored into a throwaway server, never the live one). Accounts missing
   there were deleted since: delete them again. Do the same with the admins and their roles.
4. Start the app: the rollback, or `sudo deploy/compose.sh up -d api worker`. Write down in
   the incident's notes which backup was restored and that this was done, and tell the users
   that a password changed since the backup is the old one again.

There is no script for step 3 yet.

## Going back to an older release together with the database

Only when a rollback was refused because the database is newer than the release
([`staging.md`](staging.md), "Going back to an earlier version"), a fix in a new version
will not do, and you have approved it: **everything users did since that backup is lost**.

1. Take the backup's id from the refusal's message (the run's log): the one made just
   before the newer release's migrations, if it still exists (pre-deploy backups are deleted
   after `LOOKLY_BACKUP_KEEP_PRE_DEPLOY_DAYS`, 30 days). Otherwise choose the newest one from
   before that release from the list (`prune.sh --dry-run`, above).
2. On the server:

   ```bash
   cd /opt/lookly
   sudo deploy/backup/restore.sh --live --i-have-owner-approval --identity - --leave-stopped --id <id>
   ```

   `--leave-stopped` matters: without it the app starts as the newer release and migrates
   the restored database again. Lookly is down from here until step 3 is done. (The data
   from before is in the `pre-restore` backup the script makes first.)
3. GitHub > Actions > Deploy with action `rollback` and the same commit as before: now the
   database is one that release knows, and it starts. Before this step, end the sessions and
   delete again what was deleted since the backup ("What comes back with an older backup,
   and must go again", above).

`deploy/rollback-test.sh` does exactly this in CI's docker job, with the id taken from the
refusal's message.

## Tests and what they do not cover

CI's `docker` job builds the backup image (the one the servers run) and runs `deploy/backup/test.sh` inside it, against
PostgreSQL 16 and a local directory as the bucket, with keys it makes and deletes itself:
a backup is made and restored before encryption with matching row counts; it decrypts and
restores with either of two keys (also by hand with `age` and `pg_restore`) and the photos
come back byte for byte; the drill from a folder mounted as `/backup` works exactly as
shown above; a third key cannot open it; a changed byte fails the checksum; a restore that
loses a row stops the backup; a stored copy that reads back changed fails the backup and
leaves no `complete.txt`; a failed upload exits with an error and sends the failure ping,
and a database error quoting an e-mail address does not reach the ping; the database
password does not reach curl; missing, single, mixed or private keys, a missing
`LOOKLY_ENV` and another environment's remote path are refused; a remote that cannot be
listed is an error; a damaged or copied folder takes no real backup's place and is never
deleted, and one with an impossible date stops prune before any deletion; prune keeps
exactly the expected sets on fixed fake dates, never the newest; with a stand-in for a
locked bucket, a backup never tries to delete, rename or overwrite, 45 nights of backups
and pruning leave exactly the expected set with nothing refused, and a rule longer than
the setting is reported while the other expired backups still go; the live restore refuses
without the approval flag, without `LOOKLY_ENV`, or for another or an unknown environment,
runs its checks before stopping anything, and otherwise runs its steps in order; a restore
over a database with newer tables (one with a foreign key to an existing table) leaves
exactly the backup's tables and goose's migration version; an extra table rolls the
restore back; shellcheck is clean.

Locally: `PGHOST=... PGPORT=... PGUSER=... deploy/backup/test.sh` with age 1.4 or newer,
rclone and the PostgreSQL 16 client and server programs installed (the user needs
CREATEDB; the test's databases are named `lookly_bt_<random>_*` and dropped at the end).

Not covered by CI: the real R2 bucket (its token, its S3 address, an upload over the
internet), healthchecks.io itself, the timer on a real server, and your drill with your
real keys. Those are step V of the plan, done with you on the server.

## The bucket lock: backups cannot be deleted for 7 days

**Decided by the owner on 2026-12-25** (H1, second round, decision 3). The server has the
two **public** keys only, so whoever takes over a server cannot read its backups. But the
bucket token can delete them (pruning needs delete; R2 has no token that writes without
deleting, and no object versioning). So each backup bucket gets an R2 **bucket lock
rule**: for at least 7 days after a file is stored, nobody holding the server's token can
delete or overwrite it. The scripts are built for it; **the rule itself is not set yet**:
it is made in Cloudflare by the owner, when the bucket is made (step V).

What you do, for **each** environment's backup bucket (once, before its first backup):

1. Cloudflare dashboard, R2, the backup bucket (never the photos bucket: the app deletes
   photos there), **Settings**, **Bucket lock rules**, add a rule.
2. Prefix: leave empty (the whole bucket). Retention: **7 days**.
3. The server's API token stays "**Object Read & Write**", limited to this bucket. That
   kind cannot change the bucket's rules; an "Admin" token could remove the lock, so none
   is ever put on a server.
4. If you choose more than 7 days, put the same number in `LOOKLY_BACKUP_LOCK_DAYS` in
   that server's `deploy/server.env`. Fewer than 7 is refused.

How the scripts live with the lock:

- **Nothing expires early.** Every folder is kept while the lock covers it: for
  `LOOKLY_BACKUP_LOCK_DAYS` (7) days and one more, counted from the id's time. The extra
  day covers the time between a backup's start (its id) and its upload (when the lock
  starts counting).
- **Everything expired goes.** From that moment the retention table above decides alone,
  so the lock only delays the deletion of what the table would have deleted sooner: a
  second backup of the same day, an unfinished folder. The bucket grows by those few.
- **A backup never needs to delete, rename or overwrite** anything it has just stored,
  because the lock refuses all three. That is why the end of a backup is marked by a file
  of its own, `complete.txt`, stored last.
- **A refused deletion is reported, not hidden.** If the bucket's rule is longer than
  `LOOKLY_BACKUP_LOCK_DAYS`, the bucket refuses prune's deletion: that backup stays whole,
  the other expired ones are still deleted, and the run ends as failed (healthchecks.io's
  `/fail`). The ping says that pruning failed; the message naming the setting is in the
  server's journal. The new backup itself is stored by then.

What the lock does **not** protect:

- **Backups older than the lock.** Whoever holds the server's token can delete those at
  once.
- **Against someone who controls the server unnoticed for longer than the lock.** They can
  make useless backups and still send "done" to healthchecks.io, so the messages alone
  prove nothing then; after 7 days the last good backup can be deleted. Only a check from
  outside the server notices: your drill on your own computer. A drill once a month can
  come too late for a 7-day lock; a longer lock (30 days or more, step 4) closes that gap
  for the price of storage.
- **Against someone in your Cloudflare account.** Turn on two-factor sign-in there.
- **When the rule is missing or wrong.** No script can see that: the backups work the same
  without it. Look at the rule in Cloudflare at each monthly drill.

### A folder prune calls suspect or damaged

Either makes the nightly run fail (healthchecks.io's `/fail`), normally until the folder is
gone; new backups are stored meanwhile. The journal names it:
`journalctl -u lookly-backup.service | grep -E ' ?(suspect|damaged) '`. While it lasts, that
failure can hide another one, and the success of a `pre-deploy` or `pre-restore` backup turns
the check green until the next night, so do not leave it.

- `suspect <folder> <reason>`: no backup of the server can have this date
  (`dated-in-the-future`, `no-such-date`, or `stored-before-its-date`: the bucket received it
  more than an hour before the time in its name). Prune deletes nothing at all. The server's
  clock was wrong once, or someone who had the bucket's token put the folder there, so that it
  later takes a real backup's place. Check the clock (`timedatectl`); if it was right, treat
  it as a stolen token (below). If it had been ahead, the folder may be a good backup under a
  wrong date: delete it only once a newer backup has passed a drill. (A folder dated ahead
  that has no `complete.txt` stops being reported when its date comes: it is then an
  unfinished one, counts for nothing and is deleted after the lock.)
- `damaged <folder> <reason>`: the folder has a `complete.txt`, but a file is missing or of
  another size, or the manifest was changed or belongs to another backup. Prune keeps it and
  prunes the rest. If that night's run had failed at its last upload, this is that failure
  and nothing more. Otherwise someone changed or copied the folder: treat it as a stolen
  token, and look at the whole folder first: a file that is not one of the four was added.
  Its data may still be good, so do not delete it before the engineer has looked. (A prune
  started by hand while the nightly one runs can also show a folder that is just being
  deleted: run it again.)
- "cannot read the manifests" with rclone's error above it: one file of the bucket could not
  be read; the error names it. Nothing was deleted.

Once it is clear that the folder is no good backup, delete it in the Cloudflare dashboard,
when its lock is over.

### If the token or the server may have been in someone else's hands

1. In Cloudflare, make a new token for the bucket and **delete the old one** there;
   putting a new one in `deploy/server.env` alone leaves the old one working.
2. Look at the bucket's folders in the dashboard before the next night's prune: each must
   be a backup you know, with the manifest's sha256 from that night's success ping (or
   the journal). A folder with no such ping was not made by the server: delete it, or once
   its lock is over. A careful forgery (its files consistent, its date the day it was stored)
   passes `prune.sh`, so this step is by eye.
3. Run a drill of the newest backup whose sha256 matches.

Tested against a stand-in for a locked bucket (`deploy/backup/test.sh`), written from
Cloudflare's documentation; **not yet against a real R2 bucket** (step V: after the first
backup, try to delete one of its files with the server's token and see it refused, then
make another backup, in case the lock was missing and the file is gone; and after 9 days
see that prune did delete what had expired).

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
