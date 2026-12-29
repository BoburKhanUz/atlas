# 0022. Servers run the images CI tested; a rollback never touches the database

- Status: accepted
- Date: 2026-12-27
- Decided by: the engineer, within the owner-approved plan H1, Phase 2 (tasks P1-A, P1-B and P1-C of [`docs/plan/H1-P1.md`](../plan/H1-P1.md))

## Context

Until now each server built its images itself from the branch's latest commit
(`docker compose up --build`). So a server ran images CI had never seen, needed about 4 GB
of memory while it built, migrated the database and switched the containers in one step
with no backup, and kept no earlier version: "rolling back" meant building an old commit
again on a database it did not know. No container had a memory limit, so one that grew
could take down every project on the server ([`server-layout.md`](../deploy/server-layout.md)).

GitHub reaches a server with one SSH key that can run one command
(`deploy/remote-deploy.sh`), after the owner's approval in a protected GitHub environment.

## Decision

### Images

1. **One name, one version.** `lookly-api`, `lookly-web` and `lookly-backup` are tagged
   with the full commit id (`LOOKLY_VERSION`). `docker-compose.yml` keeps its `build:` for
   local work (tag `dev`); the server overlay takes it away (`build: !reset null`,
   `pull_policy: never`), so on a server a missing image is an error, never a build or a pull.
   This replaces the `--build` of ADR 0021, item 1: the backup image is the release's own.
2. **Built once, in CI's docker job**, tested there, and on a push kept as the artifact
   `images-<commit>` (`docker save`, gzip, with its sha256) for 30 days. A pull request
   keeps none. (Since 2026-12-29 CI runs for a push only on `main` and the branch staging is
   deployed from; another branch must be added to `ci.yml` before it can be deployed.)
   That is about 300 MB for each push: free while the repository is public; in a private one it counts against GitHub's artifact storage, so before the repository is
   made private the days are shortened or the storage is paid for.
3. **The Deploy workflow** checks that the last CI run of a push of this commit to this
   branch ended with success, downloads the artifact of that very run by its id, compares
   the sha256, and only then opens SSH. Its steps are a script with tests
   (`deploy/github-deploy.sh`).
   A run in which a job was skipped is refused, although GitHub calls it a success: CI
   skips jobs only on pull requests (`.github/scripts/changed_parts.py`, 2026-12-29).
   One failed run is accepted too (2026-12-28, approved by the owner): the one where GitHub
   had no Mac for an iOS job, which it reports as a failed run with that job cancelled, no
   runner and no step. The two iOS jobs test the iPhone app, not the server's images. All
   other jobs must be green, the list must be exactly CI's, and an iOS job that started and
   did not pass still stops the deployment, also when a re-run of it then found no Mac.
   The run's log warns that the iPhone app of that commit is not tested: an app release
   needs its own green iOS jobs (`lookly-release`).

### The server's requests

`check`; `load <commit> <sha256>`; `deploy <commit>`; `rollback <commit>`; each of the last
three ends in `production` on a production server and only there, so a key filed under the
wrong GitHub environment changes nothing on the other server.

4. **Everything from GitHub is untrusted input.** The request must be exactly one of these
   forms, checked before and after `sudo`; the sudo rule itself spells out every hex digit
   (`deploy/deploy-sudoers.sh`) and has no `*`. The archive is read through a size limit and
   a time limit into a file only root can reach; its sha256 is compared before anything
   parses it; then `deploy/check-images.py`, running as `nobody` under a time limit, unpacks
   it and refuses anything but a plain image archive that names exactly the three images of
   that commit. Docker loads the very bytes that were checked.
   The archive's own size says little: its layers are compressed, and a file in a layer can
   be "sparse", its size only a number (an archive of 2 KB wrote 2 GB in a test with real
   Docker). So the check also unpacks every layer, counts it for each use, and refuses other
   compressions than gzip, sparse files and more than 1000 entries; Docker's disk must have
   room for that total, and 2 GB more.
   Docker's two image stores take the names from different files of the archive
   (`manifest.json`; `index.json` with the containerd store, the default since Docker 29),
   so both are checked: a check of `manifest.json` alone would let an archive overwrite
   `postgres:16-alpine` or another project's image.
5. **`load` switches nothing**, and the images of a release that has run are never replaced.
6. **A deployment** goes in this order, each step stopping the ones after it: the images
   are here; the commit is the branch's latest and contains what runs; the database is not
   newer than the commit; the settings are complete; `backup.sh --reason pre-deploy`;
   `lookly migrate` alone; the database is at the commit's newest migration; the api, the
   worker, the website and Caddy switch, without a build; all of them turn healthy; the
   release is recorded; old images go. Only a server on which no release has run and whose
   database has no table deploys without a backup.
7. **The record** is `/var/lib/lookly/releases`: time, event, commit, the newest migration
   of the application (goose) and of the job queue (River), the images' ids, the backup made
   before. The schema's version is read from the database's own version tables; the
   commit's newest migration from its files in git. Nothing in the Go program had to change.
8. **A rollback** goes only to a recorded release whose images are here and are the very
   ones that ran (by id). It never migrates and never touches the database. If the database
   holds a migration newer than that release's newest, it is refused and nothing changes;
   the message names the backup made before the newer migration and the restore command.
   Going forward again is the same request between releases of one schema. A database older
   than the release needs, as after a restore, is refused too: only a deployment migrates.
   **A rollback also brings back that release's security holes**: any of the last 5 can be
   started again by whoever may start a rollback, or holds the key. So after each security
   fix root retires the releases that have the hole (`sudo lookly-deploy retire <commit>...`
   on the server): they are never loaded, deployed or gone back to there again, and their
   images go. No request of GitHub's key can do this, or undo it.
9. **The checkout belongs to the release.** `/opt/lookly` (compose files, Caddyfile, backup
   and monitor scripts) moves with a deployment and with a rollback, and goes back when a
   deployment stops before the switch: what is checked out is what serves, so a command
   typed by hand, the daily backup and the monitor always act on the running release.
   The deployment command and the two files it needs (`stack.sh`, `check-images.py`) are
   the exception: they are root's copies in `/usr/local`, installed by
   `deploy/setup-server.sh`, so going back to an old release never brings back its older
   checks. The setup keeps them too when it runs while an older release serves, and
   `--rotate-deploy-key` changes the key and nothing else.
10. **No automatic rollback.** After a failed switch the command says what runs now, which
    releases can be gone back to and which backup was made, and stops. Whether the older
    code may run depends on the database, which the rollback request checks; and a cause
    outside the release (a full disk, a wrong setting) would fail the older one too.
11. **Cleanup** keeps the images of the last 5 releases that ran, of the checkout and of any
    container, and removes one by one only images named exactly
    `lookly-(api|web|backup):<40 hex digits>`. Nothing is pruned: the server holds other
    projects' images. Images loaded and never deployed go with the next load.
12. **One change at a time.** Load, deployment, rollback, backup, restore and setup share
    one lock. A load takes it only for `docker load`: receiving and checking an archive can
    last half an hour and has a lock of its own, so nobody can keep the daily backup waiting
    by sending archives. A deployment and a rollback run detached with a log, so a cut
    connection does not stop them half-way.
    GitHub shows that log to everyone who can see the repository, and a PostgreSQL error can
    quote a user's row. So it holds the command's own lines only; what the backup and the
    migrations print goes to `/var/lib/lookly/deploy-details.log`, root's alone.
    The runs of the backup image use `--no-deps`: Compose would otherwise make the live
    PostgreSQL container anew when one of its settings changed, before there is a backup.
13. **A restore for a rollback** leaves the app stopped (`restore.sh --leave-stopped`):
    starting it would run the newer release's migrations on the restored database again.

### Memory

14. Each container has a limit (`LOOKLY_MEM_*` in `deploy/server.env`; defaults for a 4 GB
    server in `deploy/stack.sh`), half of it reserved, and `GOMEMLIMIT` at 85 % for the Go
    programs. `deploy/compose.sh` computes and checks them; the overlay refuses to run
    without them.

    | Container | Default |
    |---|---|
    | postgres | 1200 MB |
    | worker | 900 MB |
    | api | 700 MB |
    | backup (only while it runs) | 512 MB |
    | web | 350 MB |
    | migrate (only while it runs) | 256 MB |
    | caddy | 128 MB |

    Measured on 2026-12-27 in a cloud container (4 cores, `deploy/worker-memory-test.sh`),
    the worker analysing four photos at once, the API taking them two at a time:

    | Four photos of | Worker's peak (limit 900) | API's peak so far (limit 700) |
    |---|---|---|
    | 12 megapixels, JPEG as a phone makes it | 303 MB | 278 MB |
    | 12 megapixels, PNG | 382 MB | 386 MB |
    | A cut-out of 2048×2048 with noisy transparency, PNG | 156 MB | 567 MB |
    | 40 megapixels on its side, JPEG, the heaviest kind measured that the API takes | 375 MB | 609 MB |
    | Interlaced PNG of 1.2 MB made to cost memory: refused | not reached | 609 MB |
    | Sixteen uploads of 8 MB at once, the most the API lets in | not measured | 623 MB |

    Each figure is the highest of the runs, of the process alone. Its container also holds
    the kernel's file cache, which gives way when memory is short: with the sixteen uploads
    it stood at the limit, and nothing was killed. Tried once more with sixteen pictures
    made to cost the most (transparency of noise, 40 megapixels and 2048×2048): 610 MB. The
    figure holds because a picture's memory is estimated from its header and limited before
    it is decoded (ADR 0009, amendment of 2026-12-27).

    The limits of the containers that always run add up to 3278 MB, and to 3790 MB while a
    backup runs. On a server with 4 GB that is tight: the system, Docker and the shared
    entrance need memory too, and nothing is left for another project. Not measured: the
    limits of PostgreSQL, the website, Caddy and the backup.

    The defaults of the plan hold, so none was changed. CI's docker job measures again on
    every run. The mock AI never decodes a photo in the worker, so the measurement uses the
    server's configuration with a stand-in for OpenAI inside a network with no way out.

## Consequences

- A server needs no memory for building, and a deployment is as long as its backup, its
  migrations and a restart.
- **Whoever holds GitHub's key now chooses the images**, not only the commit: the server can
  check names and digests, not who built the bytes. The protected GitHub environment
  (required reviewer, selected branches) guards the key inside GitHub; **a stolen key needs
  no approval at all.** Its holder can load images of their own under the id of the branch's
  latest commit, as long as that commit has not been deployed yet, and start them. They
  then run as Lookly: with the live database, the photos, and every secret the containers
  get from `deploy/server.env` (the database password, the signing and session keys, the AI,
  mail and SMS keys, the bucket's token). They cannot read old backups (the server has no
  private key) and are not root on the host by this alone. The key can also start a
  rollback to a kept release and delay deployments. What to do then:
  [`staging.md`](../deploy/staging.md), "If the key may be stolen".
- **Known, not done:**
  - Compose sets no user, no `cap_drop: [ALL]` and no `no-new-privileges` for the
    containers. The API and the website run as users of their own (their images say so), but
    PostgreSQL, Caddy and the backup start as root in theirs, and an image sent with a stolen
    key chooses its own user. With these settings a hostile or broken program in a container
    would have less to break out with.
  - The images carry no build attestation. Signed in CI and checked on the server, it would
    let the server refuse images CI did not build, and take most of a stolen key's worth.
- Backups must work: a server whose `LOOKLY_BACKUP_*` settings are empty cannot deploy.
  One exception since 2026-12-29 (owner decision): a staging server with
  `LOOKLY_BACKUPS=off` deploys without a backup; production refuses the setting.
- An artifact lives 30 days, and GitHub re-runs a CI run only in that time: later a commit
  needs a new push (a new commit) to be deployed.
- A server set up before this decision has no recorded release, so its first deployment with
  the new command has none to go back to; its backup is the way back.
- A new server starts Lookly with its first Deploy, and `setup-server.sh --first-admin`
  then checks HTTPS and creates the first Super Admin.
- A change of `remote-deploy.sh`, `stack.sh` or `check-images.py` reaches a server only when
  `deploy/setup-server.sh` runs there again, as before (a new key alone does not bring it).
- A migration that the previous release cannot live with makes a rollback impossible without
  losing data; a release's plan says so beforehand (`lookly-release`).

## Alternatives considered

- **A container registry (GHCR).** A pull credential on each server, another service to
  protect and clean up, and packages to keep private; the artifact of the checked run needs
  none of that. Worth another look with a second server per environment.
- **Building on the server from the tested commit.** Not the tested images, and needs the
  memory the app needs.
- **`docker load` straight from SSH.** Docker would parse the bytes, and take any image name,
  before the digest is known.
- **An automatic rollback after a failed health wait.** See decision 10.
- **Down migrations in a rollback.** They drop columns and tables with users' data; a restore
  of a checked backup is no worse and is tested.
- **Keeping the checkout at the newest commit after a rollback.** Old images would run with
  newer compose files and settings, a combination nothing tested.
- **Docker's own prune with a label or age filter.** It works on the whole server and cannot
  keep "the last 5 releases that ran".
