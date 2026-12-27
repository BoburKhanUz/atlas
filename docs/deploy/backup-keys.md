# The two backup keys (MR2)

Every backup is encrypted with [age](https://age-encryption.org) to **two public keys**
(owner decision D3). Either of the two private keys opens every backup on its own; the
server holds neither. How backups are made and restored: [`backups.md`](backups.md).

| Key | Who holds the private key | Where its copies are kept |
|---|---|---|
| **Owner key** | The owner | 1. the owner's password manager (a secure note); 2. on paper, in a safe place at home |
| **Escrow key** | A second, independent place chosen by the owner: a trusted person, or a sealed envelope in a bank deposit box or with the company's lawyer | 1. on paper in a sealed envelope; 2. optionally a second password manager that is not the owner's |

The two keys must not be kept together: the escrow key exists for the day the owner's key
is lost (a lost phone and a burnt notebook, or the owner unreachable).

## What a key looks like

A key pair is made by `age-keygen`. Version 1.4 makes a post-quantum hybrid key by
default (it stays safe even against a future quantum computer, which matters for data
kept for months):

- the **private key** is one line of 77 characters, starting `AGE-SECRET-KEY-PQ-1`: this
  is what is written on paper and kept secret;
- the **public key** starts `age1pq1` and is 1959 characters long: it goes on the server
  and is not secret.

Classic keys (`age-keygen -pq=false`: private `AGE-SECRET-KEY-1...`, 74 characters;
public `age1...`, 62 characters) work too, but both keys must be of the same kind: age
refuses to encrypt one file to both kinds, and `backup.sh` refuses such a setting.

## Making the two keys (once, on the owner's own computer)

Never on the server. Each key on a computer the owner trusts, ideally with no network
for the moment:

1. Install age 1.4 or newer (the first version whose `age-keygen` makes post-quantum
   keys by default): macOS `brew install age`; Windows `winget install
   FiloSottile.age`; Linux: the release from https://github.com/FiloSottile/age/releases.
   (Ubuntu 24.04's own `age` package is 1.1 and cannot open post-quantum keys.)
2. Make the owner key: `age-keygen -o lookly-backup-owner.txt`. The file has three lines:
   when it was made, the public key, and the private key.
3. Copy the private key line into the password manager (a secure note named "Lookly
   backup key: owner"), and write it on paper in capitals, checking each character
   twice. Write the date beside it.
4. Copy the public key (`age-keygen -y lookly-backup-owner.txt`) for the server.
5. Delete the file securely (`rm lookly-backup-owner.txt`; empty the bin).
6. Repeat with `lookly-backup-escrow.txt` for the escrow key, and hand the paper copy to
   the escrow holder in a sealed envelope. Keep its public key.

Then put both public keys on the server: in `deploy/server.env`,
`LOOKLY_BACKUP_AGE_RECIPIENTS=<owner public key>,<escrow public key>` (on a new server,
`deploy/new-server-env.sh` asks for each). Run `sudo deploy/backup.sh` once to check.

## Restoring with either key

Use whichever key is at hand: the owner's from the password manager, or the escrow key
from its envelope. The drill runs **on the owner's own computer**, so the key never
leaves it: download a backup's folder from the bucket and run the drill in Docker
([`backups.md`](backups.md), the restore drill); paste either private key at the hidden
prompt (`--identity -`). The key stays in memory only.

`drills/drills.log` on that computer records which public key opened the backup, so the
record shows that both keys were tried. Before go-live, run the drill once with each key.
CI's `docker` job proves the same with two keys it makes itself: both open the backup and
restore it with matching row counts, and a third key cannot.

A key is typed on a server only for a live restore the owner has approved
([`backups.md`](backups.md), restoring the live server), at the same hidden prompt; it is
never saved there.

## Rotating a key (a new key pair replacing an old one)

When: every two years, when a holder of the escrow key changes, or at once when a key may
have been seen by someone else.

1. Make the new key pair as above; keep the old private key for now.
2. Replace the old public key in `LOOKLY_BACKUP_AGE_RECIPIENTS` with the new one, and run
   `sudo deploy/backup.sh`; run a drill with the new key.
3. Backups made before the change can still be opened only by the old key (or by the
   other key, which did not change). Keep the old private key until the last backup
   encrypted to it has been pruned: about 6 months (the monthly retention), then destroy
   its copies (shred the paper, delete the note).

Old backups are not re-encrypted: each one keeps the keys it was made with.

## What happens if a key is lost

| Event | Effect | What to do |
|---|---|---|
| One key lost (destroyed, forgotten), not seen by anyone | Nothing is lost: the other key opens every backup | Rotate the lost key at once (above), so that two keys exist again; run a drill with the remaining key |
| One key may have been **seen or copied** by someone else | That person could read any backup they can also download from the bucket (they would still need the bucket's token) | Rotate that key at once; after the first backup with the new keys has passed its drill, ask the engineer to delete the older backups from the bucket so the exposed key opens nothing that is kept (the bucket's lock refuses this for a backup's first 7 days: those go when it is over) |
| **Both keys lost** | Every existing backup is unreadable forever: there is no recovery and no back door, by design | The live database is unaffected: make two new keys at once, put them on the server and run a backup and a drill the same day |
| The server is taken over | The attacker finds only public keys: the backups cannot be read with anything on the server. The bucket token lets them delete backups older than the bucket's lock ([`backups.md`](backups.md), "If the token or the server may have been in someone else's hands") | Follow that list; rotate the server's secrets; keys need no change |

**Never paste a private key into a chat** (with a person or with an AI assistant such
as the one that builds Lookly), an e-mail or a ticket: whoever reads it can open every
backup. A private key is never stored in the repository or in `deploy/server.env`, and
never left in a file on the server. `backup.sh`
refuses to run when it finds one in its settings, without printing it.
