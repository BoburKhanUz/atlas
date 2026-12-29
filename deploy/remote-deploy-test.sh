#!/usr/bin/env bash
# Tests of the server's deployment command (deploy/remote-deploy.sh, ADR 0022) with
# real git, sudo, setpriv and Python, and a fake docker that records its calls and
# keeps the state of the images and of the database's version in files. The run
# against real Docker, images and a database is deploy/rollback-test.sh.
#
# Run as root (CI's ops job: sudo deploy/remote-deploy-test.sh). Everything is in
# one temporary directory: the script under test is a copy whose path settings
# point there (checked below: nothing else differs), GitHub's address leads to a
# local repository, and sudo's rule is tried in a mount namespace of its own.
#   remote-deploy-test.sh [<remote-deploy.sh to test>]
set -euo pipefail
umask 022
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo=$(dirname "$here")
script=${1:-$here/remote-deploy.sh}
[[ $(id -u) == 0 ]] || { echo "remote-deploy-test.sh: run it as root (sudo)" >&2; exit 1; }

tmp=$(mktemp -d /tmp/lookly-deploy-test.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
chmod 755 "$tmp"
passed=0 failed=0
check() { # check <name> <command...>: the command's success is the check's result
  local name=$1
  shift
  if "$@" >"$tmp/check.out" 2>&1; then
    passed=$((passed + 1))
    printf 'PASS  %s\n' "$name"
  else
    failed=$((failed + 1))
    printf 'FAIL  %s\n' "$name"
    tail -n 20 "$tmp/check.out" | sed 's/^/      /'
  fi
}
says() { grep -qF -- "$1" "$tmp/out" || { echo "'$1' is not in the output:"; tail -n 25 "$tmp/out"; return 1; }; }
fails() { ! "$@"; }

# ── The server: root's clone, the settings, the installed copies ────────────
mkdir -p "$tmp"/{bin,lib,fake,state,etc,src}
sed -e "s#^self=.*#self=$tmp/bin/lookly-deploy#" -e "s#^lib=.*#lib=$tmp/lib#" -e "s#^conf=.*#conf=$tmp/etc/conf#" \
  -e "s#^lock=.*#lock=$tmp/lock#" -e "s#^edge=.*#edge=$tmp/edge.sh#" -e "s#^log_dir=.*#log_dir=$tmp/var#" \
  "$script" >"$tmp/bin/lookly-deploy"
check "the copy under test differs from the script in its six path settings only" \
  test "$(diff "$script" "$tmp/bin/lookly-deploy" | grep -c '^>')" = 6
chmod 755 "$tmp/bin/lookly-deploy"
install -m 644 "$here/stack.sh" "$here/check-images.py" "$tmp/lib/"
printf '#!/bin/sh\necho "edge reload" >>"%s/calls"\n' "$tmp" >"$tmp/edge.sh"
chmod 755 "$tmp/edge.sh"
url=https://github.com/example/lookly.git
printf 'DIR=%s\nBRANCH=main\nREPO=%s\n' "$tmp/opt" "$url" >"$tmp/etc/conf"
export HOME=$tmp/home GIT_CONFIG_NOSYSTEM=1
mkdir "$HOME"
git config --global user.name test
git config --global user.email test@example.test
git config --global init.defaultBranch main
git config --global "url.$tmp/origin.git.insteadOf" "$url"

# The branch: A, then B with a newer migration, then C, D... with none.
newest=$(find "$repo/apps/api/migrations" -name '[0-9]*.sql' -printf '%f\n' | sort | tail -n 1)
newest=$((10#${newest%%_*}))
src=$tmp/src
mkdir -p "$src/apps/api/migrations"
cp "$repo/docker-compose.yml" "$repo/.gitignore" "$src/"
cp -r "$repo/deploy" "$src/deploy"
rm -rf "$src/deploy/server.env" "$src/deploy/backups"
cp "$repo"/apps/api/migrations/[0-9]*.sql "$src/apps/api/migrations/"
git init --quiet --bare "$tmp/origin.git"
git -C "$src" init --quiet
git -C "$src" remote add origin "$tmp/origin.git"
commit() { # commit <text>: a new commit on GitHub's main; prints its id
  echo "$1" >"$src/VERSION.txt"
  git -C "$src" add -A
  git -C "$src" commit --quiet -m "$1"
  git -C "$src" push --quiet origin HEAD:main
  git -C "$src" rev-parse HEAD
}
A=$(commit A)
git clone --quiet "$tmp/origin.git" "$tmp/opt"
settings() { # settings <LOOKLY_ENV>
  printf '%s\n' POSTGRES_PASSWORD=x JWT_SECRET=x MEDIA_SIGNING_SECRET=x SESSION_ENC_KEY=x ATLAS_DOMAIN=lookly.example.com "LOOKLY_ENV=$1" >"$tmp/opt/deploy/server.env"
}
settings staging

# ── The fake docker ─────────────────────────────────────────────────────────
# state/images: "name id" lines; state/{schema,river,tables}: the database;
# state/containers: images of containers; fail: a pattern of the call that fails.
cat >"$tmp/fake/docker" <<'EOF2'
#!/usr/bin/env bash
set -euo pipefail
FAKE=@tmp@ # compose.sh clears the environment
state=$FAKE/state
[[ ! -e /proc/self/fd/8 && ! -e /proc/self/fd/9 ]] || echo "LOCK LEAKED to docker $*" >>"$FAKE/calls"
fail() { [[ -s $FAKE/fail ]] && grep -qE -f "$FAKE/fail" <<<"$*"; }
if [[ $1 == compose ]]; then
  # What compose.sh adds is its own matter (deploy/compose-test.sh).
  while [[ $1 != --env-file ]]; do shift; done
  shift 2
  echo "compose[${LOOKLY_VERSION:0:7}] $*" | tr '\n' ' ' | sed 's/ $/\n/' >>"$FAKE/calls"
  # What only the server may see: a row in an error, the bucket's path.
  case "$*" in
    run*' migrate') echo "ERROR: Key (email)=(user@private.example)"; echo "DETAIL: Failing row (user@private.example)" >&2 ;;
    run*' backup backup.sh'*)
      # Counted over all requests: each attempt makes a backup of its own.
      echo $(($(<"$FAKE/backups") + 1)) >"$FAKE/backups"
      echo "copied to offsite:private-bucket/staging; row user@private.example" >&2 ;;
  esac
  if [[ -s $FAKE/slow ]] && grep -qE -f "$FAKE/slow" <<<"$*"; then
    for _ in {1..200}; do [[ ! -e $FAKE/go ]] || break; sleep 0.1; done
  fi
  if fail "$*"; then echo "fake failure of: $*" >&2; exit 1; fi
  case "$*" in
    *to_regclass*) printf '%s|%s|%s\n' "$([[ $(<"$state/schema") == 0 ]] && echo f || echo t)" "$([[ $(<"$state/river") == 0 ]] && echo f || echo t)" "$(<"$state/tables")" ;;
    *goose_db_version*) cat "$state/schema" ;;
    *river_migration*) cat "$state/river" ;;
    run*' migrate')
      git -C "$FAKE/opt" ls-tree --name-only "$LOOKLY_VERSION" apps/api/migrations/ | sed -E 's#.*/0*([1-9][0-9]*)_.*#\1#' | sort -n | tail -n 1 >"$state/schema"
      [[ ! -e $state/image_schema ]] || cp "$state/image_schema" "$state/schema"
      echo 6 >"$state/river"; echo 40 >"$state/tables" ;;
    run*' backup backup.sh'*) echo "20261227T0000$(printf %02d "$(<"$FAKE/backups")")Z-pre-deploy" ;;
    'ps -q --status running postgres') echo 0123456789ab ;;
    *' api worker web caddy') printf '%s\n' "lookly-api:$LOOKLY_VERSION" "lookly-web:$LOOKLY_VERSION" shop:1 >"$state/containers" ;;
  esac
  exit 0
fi
echo "docker $*" >>"$FAKE/calls"
if fail "$*"; then echo "fake failure of: $*" >&2; exit 1; fi
case "$1 ${2:-}" in
  'image inspect') awk -v n="${*: -1}" '$1 == n { print $2; found = 1 } END { exit !found }' "$state/images" ;;
  'image ls') awk '{ print $1 }' "$state/images" ;;
  'image rm') awk -v n="$3" '$1 != n' "$state/images" >"$state/images.new"; mv "$state/images.new" "$state/images" ;;
  'ps -a') cat "$state/containers" ;;
  'info -f') echo "$FAKE" ;;
  'load -i')
    flock -n "$FAKE/lock" true && echo "LOADED WITHOUT THE LOCK" >>"$FAKE/calls"
    [[ $(stat -c '%a %u' "$(dirname "$3")") == '700 0' ]] || { echo "the archive is not root's alone" >&2; exit 1; }
    for name in $(tar -xOf "$3" manifest.json | python3 -I -c 'import json, sys; print(*(t for i in json.load(sys.stdin) for t in i["RepoTags"]))'); do
      awk -v n="$name" '$1 != n' "$state/images" >"$state/images.new"
      echo "$name sha256:$(sha256sum <"$3" | cut -c1-12)-${name%%:*}" >>"$state/images.new"
      mv "$state/images.new" "$state/images"
    done ;;
  *) echo "the fake docker does not know: $*" >&2; exit 1 ;;
esac
EOF2
sed -i "s#@tmp@#$tmp#" "$tmp/fake/docker"
chmod 755 "$tmp/fake/docker"
reset_database() { echo "$1" >"$tmp/state/schema"; echo "$2" >"$tmp/state/river"; echo "$3" >"$tmp/state/tables"; }
reset_database 0 0 0
: >"$tmp/state/images"; : >"$tmp/state/containers"; : >"$tmp/fail"; : >"$tmp/slow"; echo 0 >"$tmp/backups"

server() { # server <request words...>: root's part of the script; output in $tmp/out
  : >"$tmp/calls"
  PATH="$tmp/fake:$PATH" timeout 60 "$tmp/bin/lookly-deploy" "$@" >"$tmp/out" 2>&1
}
refuses() { ! server "$@"; }
serving() { git -C "$tmp/opt" rev-parse HEAD; }
snapshot() { cat "$tmp/state/"* "$tmp/var/releases" 2>/dev/null | sha256sum; serving; }
# unchanged <request words...>: refused, and the images, the database, the
# checkout and the records are as before, with nothing migrated or switched.
unchanged() {
  local before
  before=$(snapshot)
  if server "$@"; then echo "it was not refused"; return 1; fi
  [[ $(snapshot) == "$before" ]] || { echo "something changed"; return 1; }
  ! grep -E 'compose.* (run|up .*(api|worker|web|caddy))( |$)|image rm|docker load' "$tmp/calls"
}
calls_in_order() { # calls_in_order <pattern>...: each on a later line than the one before
  local at=0 line
  for pattern in "$@"; do
    line=$(awk -v at="$at" -v p="$pattern" 'NR > at && $0 ~ p { print NR; exit }' "$tmp/calls")
    [[ -n $line ]] || { echo "no '$pattern' after line $at of:"; cat "$tmp/calls"; return 1; }
    at=$line
  done
}

# ── The archives ────────────────────────────────────────────────────────────
cat >"$tmp/archive.py" <<'EOF2'
"""archive.py <commit> <kind>: a small image archive as docker save | gzip writes it, or a broken one."""
import bz2, functools, gzip, hashlib, io, json, lzma, sys, tarfile
packed = functools.partial(gzip.compress, mtime=0) # the same bytes each time
commit, kind = sys.argv[1:3]
blob = lambda text: "blobs/sha256/" + hashlib.sha256(text.encode()).hexdigest()
def layer(text, *entries):
    """A layer's tar with a small file and the given (name, size, type, pax records)."""
    out = io.BytesIO()
    with tarfile.open(fileobj=out, mode="w") as tar:
        for name, size, type_, pax in [(text, 0, tarfile.REGTYPE, {}), *entries]:
            info = tarfile.TarInfo(name)
            info.size, info.type, info.pax_headers = size, type_, pax
            tar.addfile(info, io.BytesIO(bytes(size)))
    return out.getvalue()
def old_sparse(real):
    """GNU tar's older sparse form: the real size is a number in the header."""
    head = bytearray(layer("x")[:512])
    head[156:157], head[257:265], head[483:495] = b"S", b"ustar  \0", b"%011o\0" % real
    head[148:156] = b" " * 8
    head[148:156] = b"%06o\0 " % sum(head)
    return bytes(head) + bytes(1024)
sparse = {"GNU.sparse.major": "1", "GNU.sparse.minor": "0", "GNU.sparse.name": "big", "GNU.sparse.realsize": str(2 << 30)}
first_layer = {
    "bomb": lambda t: layer(t, ("zeros", 5_000_000, tarfile.REGTYPE, {})),
    "layer-bomb": lambda t: packed(layer(t, ("zeros", 5_000_000, tarfile.REGTYPE, {}))),
    "second-stream": lambda t: packed(layer(t)[:1024]) + packed(bytes(5_000_000)),
    "small-files": lambda t: packed(layer(t, *((f"d{n}", 0, tarfile.DIRTYPE, {}) for n in range(400)))),
    "sparse": lambda t: packed(layer(t, ("GNUSparseFile.0/big", 512, tarfile.REGTYPE, sparse))),
    "old-sparse": lambda t: packed(old_sparse(2 << 30)),
    "other-size": lambda t: packed(layer(t, ("big", 512, tarfile.REGTYPE, {"size": str(2 << 30)}))),
    "zstd": lambda t: b"\x28\xb5\x2f\xfd" + bytes(60),
    "zstd-skippable": lambda t: b"\x50\x2a\x4d\x18" + bytes(60),
    "xz": lambda t: lzma.compress(layer(t)),
    "bzip2": lambda t: bz2.compress(layer(t)),
    "not-a-layer": lambda t: b"x" * 1024,
    "layer-cut": lambda t: packed(layer(t, ("a", 5000, tarfile.REGTYPE, {}))[:2048]),
    "stream-cut": lambda t: packed(layer(t))[:-9],
    "empty-layer": lambda t: b"",
    "large-json": lambda t: b"{}" + b" " * (4 << 20),
}.get(kind, layer)
names = [f"lookly-{n}:{commit}" for n in ("api", "web", "backup")]
if kind == "missing": names.pop()
if kind == "foreign": names.append("shop:1")
if kind == "other-commit": names[2] = "lookly-backup:" + "e" * 40
if kind == "twice": names.append(names[0])
if kind == "option": names[1] = "--help"
uses = 300 if kind in ("many-uses", "many-uses-oci") else 1
manifest = [{"Config": blob(n + "c"), "RepoTags": [n], "Layers": [blob(n + "l")] * (1 if kind == "many-uses-oci" else uses)} for n in names]
if kind == "absent-layer": manifest[0]["Layers"].append("blobs/sha256/" + "c" * 64)
# The images' own manifests, which containerd's image store reads.
oci = [{"schemaVersion": 2, "layers": [{"digest": blob(n + "l").replace("blobs/sha256/", "sha256:"), "size": 1}] * uses} for n in names]
if kind == "absent-oci": oci[0]["layers"].append({"digest": "sha256:" + "c" * 64})
if kind == "odd-oci": oci[0]["layers"] = ["x"]
if kind == "case-oci": oci[0]["LAYERS"] = oci[0].pop("layers") * 300
note = lambda n: {"io.containerd.image.name": "docker.io/library/" + n, "org.opencontainers.image.ref.name": n.split(":")[-1]}
index = {"schemaVersion": 2, "manifests": [{"digest": blob(n + "m").replace("blobs/sha256/", "sha256:"), "size": 1, "annotations": note(n)} for n in names]}
if kind == "index-absent": index["manifests"][0]["digest"] = "sha256:" + "c" * 64
if kind == "two-names": manifest[0]["RepoTags"].append("postgres:16-alpine")
if kind == "unnamed": manifest[0]["RepoTags"] = None
if kind == "outside": manifest[0]["Config"] = "../../etc/shadow"
if kind == "index-foreign": index["manifests"][0]["annotations"] = note("postgres:16-alpine")
if kind == "index-extra": index["manifests"].append({"annotations": note("caddy:2.11-alpine")})
if kind == "index-registry": index["manifests"][0]["annotations"]["io.containerd.image.name"] = "evil.example/" + names[0]
texts = {"manifest.json": json.dumps(manifest), "index.json": json.dumps(index), "oci-layout": '{"imageLayoutVersion": "1.0.0"}'}
if kind == "case-key": texts["manifest.json"] = texts["manifest.json"].replace('"Layers"', '"repotags": ["postgres:16-alpine"], "Layers"', 1)
if kind == "fold-key": texts["manifest.json"] = texts["manifest.json"].replace('"Layers"', '"RepoTag\u017f": ["postgres:16-alpine"], "Layers"', 1)
if kind == "not-json": texts["manifest.json"] = "[" * 100000
if kind == "no-manifest": del texts["manifest.json"]
if kind == "no-index": del texts["index.json"], texts["oci-layout"]
if kind == "layout-only": del texts["index.json"]
if kind == "repositories": texts["repositories"] = json.dumps({"postgres": {"16-alpine": "x"}})
raw = io.BytesIO()
tar = tarfile.open(fileobj=raw, mode="w", format=tarfile.PAX_FORMAT if kind == "pax" else tarfile.USTAR_FORMAT)
def add(name, data=b"", **more):
    info = tarfile.TarInfo(name)
    info.size = len(data)
    for key, value in more.items(): setattr(info, key, value)
    tar.addfile(info, io.BytesIO(data))
add("blobs/", type=tarfile.DIRTYPE); add("blobs/sha256/", type=tarfile.DIRTYPE)
for n in dict.fromkeys(names):
    data = (first_layer if n == names[0] else layer)(n.replace(":", "-"))
    add(blob(n + "l"), data if n == names[0] and first_layer is not layer else packed(data) if "api" in n else data)
    add(blob(n + "c"), json.dumps({"os": "linux", "for": n}).encode())
    if kind != "no-index": add(blob(n + "m"), json.dumps(oci[names.index(n)]).encode())
if kind == "entries":
    for n in range(1000): add(blob(f"more {n}"), b"{}")
for name, text in texts.items():
    more = {"pax_headers": {"path": "x.json"}} if kind == "pax" and name == "index.json" else {}
    add(name, text.encode(), **more)
if kind == "duplicate": add("manifest.json", b"[]")
if kind == "link": add("blobs/sha256/" + "a" * 64, type=tarfile.SYMTYPE, linkname="/etc/shadow")
if kind == "path": add("../../etc/cron.d/x", b"x")
tar.close()
data = raw.getvalue()
if kind == "trailing": data += b"x" * 512
if kind == "hidden": at = data.index(b"manifest.json"); size = int(data[at + 124:at + 135], 8); end = at + 512 + size; data = data[:end] + b"x" + data[end + 1:]
if kind == "cut": data = data[:2000]
sys.stdout.buffer.write(data if kind == "plain" else gzip.compress(data, mtime=0))
EOF2
archive() { python3 -I -B "$tmp/archive.py" "$1" "$2" >"$tmp/archive"; sha256sum <"$tmp/archive" | cut -d' ' -f1; }
load() { # load <commit> <kind of archive> [<sha256>]
  local sum
  sum=$(archive "$1" "$2")
  server load "$1" "${3:-$sum}" <"$tmp/archive"
}
load_refused() { # load_refused <commit> <kind> [<sha256>]: refused, nothing loaded or left behind
  local before
  before=$(snapshot)
  if load "$@"; then echo "it was loaded"; return 1; fi
  [[ $(snapshot) == "$before" && ! -e $tmp/var/incoming ]] && ! grep -F 'docker load' "$tmp/calls"
}

echo "== the installed command and its requests"
check "check: ready, naming the branch and the server" server check
check "... and nothing was asked of Docker" test ! -s "$tmp/calls"
for bad in "" "deploy" "deploy ${A%?}" "deploy $A extra" "deploy $A production x" "deploy --all" "load $A" "load $A ${A}" \
  "load $A $(printf '0%.0s' {1..64}) staging" "rollback" "rollback ${A^^}" "rollback HEAD" "migrate" "check now" "run" "run check now" "run rm" "retire" "retire HEAD" "retire $A x"; do
  # Split into words on purpose.
  # shellcheck disable=SC2086
  check "root's part refuses: '$bad'" refuses $bad
done
for action in "load $A $(printf '0%.0s' {1..64})" "deploy $A" "rollback $A"; do
  # shellcheck disable=SC2086
  check "a staging server refuses production's ${action%% *}" unchanged $action production
  check "... saying whose request it was" says "this is the staging server, and the request was for production"
  settings production
  # shellcheck disable=SC2086
  check "a production server refuses staging's ${action%% *}" unchanged $action
  check "... saying whose request it was (production)" says "this is the production server, and the request was for staging"
  settings staging
done

echo "== sudo's rule: these arguments and no others"
allowed() { # allowed <arguments>: may the user nobody run the command with them through sudo?
  # In a mount namespace of its own: this machine's sudo settings stay as they are.
  # shellcheck disable=SC2016
  unshare -m sh -c 'mount --bind "$1/sudoers" /etc/sudoers && mount --bind "$1/bin" /usr/local/sbin && shift &&
    exec sudo -n -l -U nobody /usr/local/sbin/lookly-deploy "$@"' sh "$tmp" "$@"
}
{ echo 'root ALL=(ALL:ALL) ALL'; "$here/deploy-sudoers.sh" nobody; } >"$tmp/sudoers"
chmod 440 "$tmp/sudoers"
check "the rule is valid" visudo -cqf "$tmp/sudoers"
sum0=$(printf '0123456789abcdef%.0s' {1..4})
for good in check "deploy $A" "deploy $A production" "rollback $A" "rollback $A production" "load $A $sum0" "load $A $sum0 production"; do
  # shellcheck disable=SC2086
  check "sudo allows: ${good//[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]/}" allowed $good
done
for bad in "" "check x" "run deploy $A" "deploy" "deploy ${A%?}" "deploy ${A}0" "deploy ${A^^}" "deploy $A x" "deploy $A production x" \
  "deploy $A $sum0" "load $A" "load $A ${sum0%?}" "load $A $sum0 staging" "rollback $A --force" "deploy * production" "retire $A"; do
  set -f
  # shellcheck disable=SC2086
  check "sudo refuses: '$bad'" fails allowed $bad
  set +f
done

echo "== load"
load_refused_busy() { refuses load "$Y" "$sum0" </dev/null && says "of another request are being received"; }
wait_for_slow() { wait "$slow"; }
check "the images of a commit are loaded" load "$A" good
check "... saying that nothing was switched" says "nothing was switched"
check "... after the digest and the names were checked, with no container touched" test "$(grep -c compose "$tmp/calls")" = 0
check "... and only the three images are new" test "$(awk '{ print $1 }' "$tmp/state/images" | sort | tr '\n' ' ')" = "lookly-api:$A lookly-backup:$A lookly-web:$A "
check "... and the archive is gone" test ! -e "$tmp/var/incoming"
check "an archive of the classic image store (no index.json) is loaded too" load "$A" no-index
Z=$(printf 'f%.0s' {1..40})
Y=$(printf 'd%.0s' {1..40})
check "a wrong digest: refused" load_refused "$Z" good "$sum0"
check "... before anything else looks at the archive" says "the sha256 of the"
for kind in missing foreign other-commit twice option two-names unnamed outside index-foreign index-extra index-registry index-absent case-key fold-key \
  not-json no-manifest layout-only repositories pax duplicate link path trailing hidden cut plain; do
  check "an archive with the fault '$kind': refused" load_refused "$Z" "$kind"
done
no_foreign_text() { load_refused "$Z" foreign && ! grep -F 'shop:1' "$tmp/out"; }
check "a refusal does not repeat the sender's text" no_foreign_text
sed -i 's/^max_archive=.*/max_archive=600/' "$tmp/bin/lookly-deploy"
check "a stream over the limit: refused" load_refused "$Z" good
check "... for its size, before its digest" says "more than 600 bytes were sent"
endless() { ! timeout 20 "$tmp/bin/lookly-deploy" load "$Z" "$sum0" </dev/zero >"$tmp/out" 2>&1 && [[ ! -e $tmp/var/incoming ]] && says "more than 600 bytes"; }
check "an endless stream is cut at the limit" env PATH="$tmp/fake:$PATH" bash -c "$(declare -f endless says); tmp=$tmp Z=$Z sum0=$sum0; endless"
sed -i -e 's/^max_archive=.*/max_archive=1073741824/' -e 's/^max_images=.*/max_images=1000000/' "$tmp/bin/lookly-deploy"
refused_for() { load_refused "$Z" "$1" && says "$2"; }
check "a good archive is within the lower limit of the next checks" load "$Y" good
for kind in bomb layer-bomb second-stream small-files many-uses many-uses-oci case-oci; do
  check "a small archive that would fill the disk ('$kind'): refused" refused_for "$kind" "larger than allowed"
done
sed -i 's/^max_images=.*/max_images=3221225472/' "$tmp/bin/lookly-deploy"
while read -r kind reason; do
  check "a layer with the fault '$kind': refused" refused_for "$kind" "$reason"
done <<'EOF2'
sparse a file whose size is not that of its data
other-size a file whose size is not that of its data
old-sparse an unusual kind of file
zstd compressed otherwise than with gzip
zstd-skippable compressed otherwise than with gzip
xz compressed otherwise than with gzip
bzip2 compressed otherwise than with gzip
not-a-layer a tar header with an unusual checksum
layer-cut a layer is cut short
stream-cut a layer is cut short
empty-layer an empty blob
large-json a JSON blob is too large
absent-layer a layer that is not in the archive
absent-oci a layer that is not in the archive
odd-oci an image manifest has an unexpected form
entries more than 1000 entries
EOF2
free_mb() { df -Pm "$1" | awk 'NR == 2 { print $4 }'; }
sed -i "s/^free_mb_left=.*/free_mb_left=$(($(free_mb "$tmp") + 50000))/" "$tmp/bin/lookly-deploy"
too_large() { ! load "$Z" good && ! grep -F 'docker load' "$tmp/calls"; }
check "images that would leave too little of the disk: refused before docker load" too_large
check "... saying so" says "MB are needed: nothing was loaded"
sed -i 's/^free_mb_left=.*/free_mb_left=1/' "$tmp/bin/lookly-deploy"
cp "$tmp/lib/check-images.py" "$tmp/check-images.kept"
printf 'import time\ntime.sleep(30)\n' >"$tmp/lib/check-images.py"
sed -i 's/^check_seconds=.*/check_seconds=1/' "$tmp/bin/lookly-deploy"
check "a check that does not end is given up on" refused_for good "the check of the images took over 1 seconds"
printf 'import os, sys\nsys.exit(f"ids {os.getresuid()} {os.getresgid()} {os.getgroups()} " + [l for l in open("/proc/self/status") if l.startswith("NoNewPrivs")][0])\n' >"$tmp/lib/check-images.py"
sed -i 's/^check_seconds=.*/check_seconds=300/' "$tmp/bin/lookly-deploy"
check "the archive is checked as nobody, with no group and no way to more rights" refused_for good \
  "ids (65534, 65534, 65534) (65534, 65534, 65534) [] NoNewPrivs:	1"
cp "$tmp/check-images.kept" "$tmp/lib/check-images.py"
sed -i -e 's/^receive_seconds=.*/receive_seconds=1/' "$tmp/bin/lookly-deploy"
silent() { ! { sleep 5 | server load "$Z" "$sum0"; } && says "did not arrive in full"; }
check "a sender that goes silent is given up on, so the next request can come" silent
sed -i 's/^receive_seconds=.*/receive_seconds=1800/' "$tmp/bin/lookly-deploy"
# A slow sender: its request waits for the archive while others come.
slowly() { # slowly <commit>: a good archive of it, sent once $tmp/go is there
  local sum
  rm -f "$tmp/go"
  sum=$(archive "$1" good)
  cp "$tmp/archive" "$tmp/slow-archive"
  { until [[ -e $tmp/go ]]; do sleep 0.1; done; cat "$tmp/slow-archive"; } |
    PATH="$tmp/fake:$PATH" timeout 60 "$tmp/bin/lookly-deploy" load "$1" "$sum" >"$tmp/slow.out" 2>&1 &
  slow=$!
  for _ in {1..100}; do
    if grep -q Receiving "$tmp/slow.out" 2>/dev/null; then return 0; fi
    sleep 0.1
  done
  return 1
}
slowly "$Z"
check "while an archive is received, the daily backup's lock is free" flock -n "$tmp/lock" true
check "... another load is refused" load_refused_busy
exec 7>"$tmp/lock"
flock -n 7
: >"$tmp/calls"
touch "$tmp/go"
sleep 3
check "... and docker load waits for a backup that started meanwhile" sh -c "grep -q 'a backup is running; waiting' '$tmp/slow.out' && ! grep 'docker load' '$tmp/calls'"
exec 7>&-
check "... then loads" wait_for_slow
check "... with the lock held, which Docker does not inherit" sh -c "grep -q 'docker load' '$tmp/calls' && ! grep -E 'WITHOUT|LEAKED' '$tmp/calls'"
slowly "$Z"
# The script itself, not the tail or timeout around it.
kill -TERM "$(pgrep -f "^/bin/sh $tmp/bin/lookly-deploy load")"
touch "$tmp/go"
stopped_clean() { ! wait "$slow" && [[ ! -e $tmp/var/incoming ]]; }
check "a load that is stopped leaves no archive behind" stopped_clean
sed -i 's/^free_mb_needed=.*/free_mb_needed=999999999/' "$tmp/bin/lookly-deploy"
check "too little free disk: refused before anything is received" load_refused "$Z" good
check "... saying so" says "MB are free on the disk"
sed -i 's/^free_mb_needed=.*/free_mb_needed=1/' "$tmp/bin/lookly-deploy"

echo "== the first deployment on an empty server"
sed -i '/^lookly-web/d' "$tmp/state/images"
check "a deployment without all of its images: refused before the backup" unchanged deploy "$A"
check "... saying what to do" says "Start Deploy again on GitHub: it sends them first"
load "$A" good
check "A is deployed on an empty database" server deploy "$A"
check "... without a backup of nothing" says "nothing to back up"
check "... in order: the database, the migrations alone, the switch, Caddy, the entrance" calls_in_order \
  'up -d --no-build .*postgres' 'run --rm --no-deps -T migrate' 'up -d --no-build --no-deps --wait .*api worker web caddy' 'exec -T caddy caddy reload' 'edge reload'
check "... with no build step anywhere" sh -c "! grep -E 'build' '$tmp/calls' | grep -v -- --no-build"
check "... and every start says --no-build" sh -c "! grep -E 'compose.* up ' '$tmp/calls' | grep -v -- --no-build"
check "... the lock is not passed on to Docker" sh -c "! grep LEAKED '$tmp/calls'"
check "... and the release is recorded with its newest migration" sh -c "tail -n 1 '$tmp/var/releases' | cut -f 2-5 | grep -qx 'deployed	$A	$newest	6'"
check "the records and the log are root's alone" test "$(stat -c '%a %u' "$tmp/var" "$tmp/var/releases" "$tmp/var/deploy.log" | tr '\n' ' ')" = "750 0 600 0 600 0 "

echo "== a deployment with a migration"
echo 'SELECT 1;' >"$src/apps/api/migrations/$(printf %05d $((newest + 1)))_test.sql"
B=$(commit B)
load "$B" good
echo 'backup backup.sh' >"$tmp/fail"
records=$(wc -l <"$tmp/var/releases")
check "a failed backup stops the deployment" refuses deploy "$B"
check "... before the migrations and the switch" sh -c "! grep -E ' migrate|api worker web' '$tmp/calls'"
check "... the checkout is the serving release's again" test "$(serving)" = "$A"
check "... nothing is recorded, and the containers are A's" sh -c "[ \$(wc -l <'$tmp/var/releases') = $records ] && grep -qx 'lookly-api:$A' '$tmp/state/containers'"
check "... saying what to do, and where the backup's own messages are" says "the backup failed (exit 1), so nothing was migrated or switched. Why: on the server, sudo cat $tmp/var/deploy-details.log"
private='private.example|private-bucket|Failing row'
check "... the bucket's path and a user's row are not in the output GitHub shows" fails grep -E "$private" "$tmp/out" "$tmp/var/deploy.log"
check "... but in that file, root's alone" sh -c "grep -q private-bucket '$tmp/var/deploy-details.log' && [ \"\$(stat -c '%a %u' '$tmp/var/deploy-details.log')\" = '600 0' ]"
echo ' migrate$' >"$tmp/fail"
check "a failed migration stops the deployment before the switch" refuses deploy "$B"
check "... no container was switched" sh -c "! grep -E 'api worker web' '$tmp/calls'"
check "... the checkout is the serving release's again" test "$(serving)" = "$A"
check "... naming the backup made before" says "The backup made before the migrations: 20261227T"
check "... and where the migration's own messages are" says "the migrations failed (exit 1). Why: on the server, sudo cat $tmp/var/deploy-details.log"
check "... which quote a user's row on the server only" sh -c "! grep -E '$private' '$tmp/out' '$tmp/var/deploy.log' && grep -q 'Failing row' '$tmp/var/deploy-details.log' && grep -q 'Key (email)' '$tmp/var/deploy-details.log'"
: >"$tmp/fail"
echo "$newest" >"$tmp/state/image_schema"
check "images whose migrations are not the commit's stop the deployment before the switch" refuses deploy "$B"
check "... saying so" says "the image is not this commit's"
rm "$tmp/state/image_schema"
check "B is deployed" server deploy "$B"
check "... in order: the backup, the migrations alone, the switch" calls_in_order 'run --rm --no-deps -T backup backup.sh --reason pre-deploy' ' migrate$' 'api worker web caddy$'
check "... with nothing of a user in the output GitHub shows" fails grep -E "$private" "$tmp/out" "$tmp/var/deploy.log"
check "... the database's container is changed after the backup and the migrations, before the app" calls_in_order \
  'backup backup.sh' ' migrate$' 'up -d --no-build --no-deps --wait .* postgres$' 'api worker web caddy$'
check "... each with B's images" sh -c "! grep '^compose' '$tmp/calls' | grep -v '^compose.${B:0:7}'"
check "... the containers and the checkout are B's" sh -c "grep -qx 'lookly-api:$B' '$tmp/state/containers' && [ \$(git -C '$tmp/opt' rev-parse HEAD) = $B ]"
backup_of_b=$(tail -n 1 "$tmp/var/releases" | cut -f 9)
check "... after three attempts that made backups of their own" sh -c "[ \$(grep -c 'migrating	$B' '$tmp/var/releases') = 3 ] && [ $backup_of_b = 20261227T000004Z-pre-deploy ]"

echo "== rollback"
check "back to A is refused: the database is newer" unchanged rollback "$A"
check "... with the restore procedure and the newest backup made before B" says "sudo deploy/backup/restore.sh --live --i-have-owner-approval --identity - --leave-stopped --id $backup_of_b"
check "... and the owner's approval" says "owner's approval"
check "a commit this server never ran: refused" unchanged rollback "$Z"
check "... listing the releases it can go back to" says "  $A  (last started"
C=$(commit C)
load "$C" good
check "a commit that is loaded but was never deployed: refused" unchanged rollback "$C"
check "C, with the same schema, is deployed" server deploy "$C"
check "back to B works" server rollback "$B"
check "... with B's images and compose files, and Caddy's configuration loaded" calls_in_order \
  "compose.${B:0:7}. up -d --no-build --no-deps --wait .*api worker web caddy" "compose.${B:0:7}. exec -T caddy caddy reload" 'edge reload'
check "... without a migration, a backup or a touch of the database's container" sh -c "! grep -E 'migrate|backup.sh|recreate.* api' '$tmp/calls' && ! grep ' postgres' '$tmp/calls' | grep -vE 'no-recreate|exec -T'"
check "... the checkout is B's" test "$(serving)" = "$B"
check "... and it is recorded" sh -c "tail -n 1 '$tmp/var/releases' | cut -f 2-3 | grep -qx 'rolled-back	$B'"
check "forward again to C works" server rollback "$C"
check "... the checkout is C's" test "$(serving)" = "$C"
echo 7 >"$tmp/state/river"
check "a newer job queue schema refuses a rollback too" unchanged rollback "$B"
echo 5 >"$tmp/state/river"
check "an older job queue schema, as after a restore, refuses it as well" unchanged rollback "$B"
echo 6 >"$tmp/state/river"
echo "$newest" >"$tmp/state/schema"
check "an older database, as after a restore: refused, a rollback does not migrate" unchanged rollback "$B"
check "... saying what does" says "To go forward again, start Deploy with action deploy"
echo "$((newest + 1))" >"$tmp/state/schema"
sed -i "s/^\(lookly-web:$B\) .*/\1 sha256:other/" "$tmp/state/images"
check "images that are not the ones that ran: refused" unchanged rollback "$B"
check "... and Deploy may send them again" load "$B" good
check "... the digests then decide" server rollback "$B"
sed -i "/^lookly-web:$C /d" "$tmp/state/images"
check "a release whose images are gone: refused" unchanged rollback "$C"
load "$C" good
check "the images of a recorded release are not replaced" load "$C" good
check "... they are kept as they are" says "are kept as they are"
echo 'exec -T postgres' >"$tmp/fail"
check "a database that does not answer: refused" unchanged rollback "$C"
: >"$tmp/fail"
server rollback "$C"

echo "== a switch that fails"
D=$(commit D)
load "$D" good
echo 'api worker web caddy' >"$tmp/fail"
check "a failed health wait fails the deployment" refuses deploy "$D"
check "... says that nothing was undone and what runs" says "Nothing was undone by itself. What runs now:"
check "... asks Docker for it" calls_in_order 'api worker web caddy$' 'compose.* ps -a'
check "... and names where to go back to" says "  $C  (last started"
check "... the release is not recorded as one to go back to" sh -c "! grep -P 'deployed\t$D' '$tmp/var/releases'"
check "... the checkout is that of what was started" test "$(serving)" = "$D"
: >"$tmp/fail"
check "going back to C from there works" server rollback "$C"
check "... D's images, never recorded, go with the cleanup" unchanged deploy "$D"
load "$D" good
check "... and D can be loaded and deployed again" server deploy "$D"

echo "== a deployment that is interrupted"
F1=$(commit F1)
load "$F1" good
# begin <pattern> <request...>: the request in a session of its own, like SSH's,
# until Docker is at the call of that pattern, which waits for $tmp/go.
begin() {
  echo "$1" >"$tmp/slow"
  shift
  rm -f "$tmp/go"
  : >"$tmp/calls"
  PATH="$tmp/fake:$PATH" setsid "$tmp/bin/lookly-deploy" "$@" >"$tmp/out" 2>&1 &
  front=$!
  for _ in {1..100}; do
    if grep -qE -f "$tmp/slow" "$tmp/calls"; then return 0; fi
    sleep 0.1
  done
  return 1
}
half() { pgrep -f "^/bin/sh $tmp/bin/lookly-deploy run" | head -n 1; }
ended() { # ended: Docker goes on, and the detached half comes to its end
  touch "$tmp/go"
  for _ in {1..200}; do
    if [[ -z $(half) ]]; then : >"$tmp/slow"; return 0; fi
    sleep 0.1
  done
  return 1
}
check "a deployment is stopped in the middle of its backup" begin 'backup backup.sh' deploy "$F1"
kill -TERM "$(half)"
check "... it ends" ended
wait "$front" || true
check "... says that what ran is unchanged" says "STOPPED before the switch: what ran before ($D) is unchanged"
check "... with that release's checkout again, and nothing migrated" sh -c "[ \$(git -C '$tmp/opt' rev-parse HEAD) = $D ] && ! grep ' migrate' '$tmp/calls'"
check "a deployment whose SSH connection is cut while it migrates" begin ' migrate$' deploy "$F1"
kill -TERM -- "-$front"
kill -HUP "$(half)"
check "... goes on to its end" ended
check "... and is recorded" sh -c "tail -n 1 '$tmp/var/releases' | cut -f 2-3 | grep -qx 'deployed	$F1' && grep -qx 'lookly-api:$F1' '$tmp/state/containers'"
D0=$D # it ran as well
D=$F1

echo "== forward only"
check "an older commit: refused" unchanged deploy "$C"
check "... it is not the latest" says "is not the latest commit of main"
git -C "$src" reset --quiet --hard "$C"
git -C "$src" push --quiet --force origin HEAD:main
check "the branch forced back to an older commit: refused" unchanged deploy "$C"
server rollback "$C"
echo side >"$src/side.txt"
E1=$(commit side)
load "$E1" good
check "after a rollback, a branch without the commit that last migrated: refused" unchanged deploy "$E1"
check "... saying what it lacks" says "does not contain $D"
git -C "$src" reset --quiet --hard "$D"
git -C "$src" push --quiet --force origin HEAD:main
server rollback "$D"
echo "$((newest + 9))" >"$tmp/state/schema"
check "a database newer than the commit: a deployment is refused too" unchanged deploy "$D"
echo "$((newest + 1))" >"$tmp/state/schema"
echo change >>"$tmp/opt/docker-compose.yml"
check "local changes in the clone: a deployment is refused" unchanged deploy "$D"
check "local changes in the clone: a rollback is refused" unchanged rollback "$C"
git -C "$tmp/opt" checkout --quiet docker-compose.yml
echo 'LOOKLY_MEM_API=lots' >>"$tmp/opt/deploy/server.env"
check "malformed settings: refused before the backup" unchanged deploy "$D"
settings staging
chown nobody "$tmp/opt/docker-compose.yml"
check "a file of the clone that is not root's: refused" refuses check
chown root "$tmp/opt/docker-compose.yml"

echo "== one at a time"
exec 7>"$tmp/lock"
flock -n 7
for action in "load $D $sum0" "deploy $D" "rollback $C"; do
  # shellcheck disable=SC2086
  check "while another one runs, ${action%% *} is refused" unchanged $action
done
exec 7>&-

echo "== retired releases"
check "the running release cannot be retired" unchanged retire "$B" "$D"
check "... saying what to do" says "deploy the fix first"
check "a commit the server does not know: refused" unchanged retire "$Z"
exec 7>"$tmp/lock"
flock -n 7
check "while another change runs: refused" unchanged retire "$B"
exec 7>&-
not_root_retires() { ! setpriv --reuid=65534 --regid=65534 --clear-groups env SSH_ORIGINAL_COMMAND="retire $B" "$tmp/bin/lookly-deploy" >"$tmp/out" 2>&1 && says "the requests are"; }
check "GitHub's key cannot ask for it" not_root_retires
check "root retires two releases" server retire "$A" "$C"
check "... naming those a rollback can still go to" says "  $B  (last started"
check "... and not the retired ones" sh -c "! grep -F '(last started' '$tmp/out' | grep -E '$A|$C'"
check "... their images are gone, the others are not" test "$(awk '{ print $1 }' "$tmp/state/images" | sort | tr '\n' ' ')" = "$(for c in "$B" "$D0" "$D"; do printf '%s\n' "lookly-api:$c" "lookly-web:$c" "lookly-backup:$c"; done | sort | tr '\n' ' ')"
check "a rollback to a retired release: refused" unchanged rollback "$C"
check "... saying why" says "$C was retired on this server"
check "its images are not taken again" load_refused "$C" good
check "... and it is not among the releases to go back to" sh -c "PATH='$tmp/fake:$PATH' '$tmp/bin/lookly-deploy' check | grep -F '$B' && ! PATH='$tmp/fake:$PATH' '$tmp/bin/lookly-deploy' check | grep -E '$A|$C'"
check "retired twice: no second record" sh -c "PATH='$tmp/fake:$PATH' '$tmp/bin/lookly-deploy' retire '$A' && [ \$(grep -c 'retired	$A' '$tmp/var/releases') = 1 ]"
server rollback "$B"
server retire "$D"
check "a retired release that is the branch's latest commit is not deployed again" unchanged deploy "$D"
check "... saying what to do" says "Deploy a newer commit"
fix=$(commit fix)
load "$fix" good
check "the fix, which contains it, is deployed" server deploy "$fix"

echo "== cleanup"
printf '%s\n' "shop:1 sha256:1" "postgres:16-alpine sha256:2" "lookly-api:latest sha256:3" "lookly-apiserver:$Z sha256:4" "registry.example/lookly-api:$Z sha256:5" \
  "lookly-api:$Z sha256:6" "lookly-web:$(printf '9%.0s' {1..40}) sha256:7" >>"$tmp/state/images"
foreign_before=$(grep -vE "^lookly-(api|web|backup):[0-9a-f]{40} " "$tmp/state/images" | sort)
all=("$B" "$fix")
for n in 1 2 3 4 5; do
  next=$(commit "more $n")
  load "$next" good
  server deploy "$next"
  all+=("$next")
done
kept() { grep -oE "^lookly-(api|web|backup):[0-9a-f]{40} " "$tmp/state/images" | sort; }
wanted() { for c in "$@"; do printf '%s \n' "lookly-api:$c" "lookly-web:$c" "lookly-backup:$c"; done | sort; }
check "seven releases ran: the images of the last 5 are kept, the running one among them" test "$(kept)" = "$(wanted "${all[@]: -5}")"
check "... and every image that is not exactly one of Lookly's is left alone" test "$(grep -vE "^lookly-(api|web|backup):[0-9a-f]{40} " "$tmp/state/images" | sort)" = "$foreign_before"
check "... nothing is pruned for the whole server" sh -c "! grep prune '$tmp/calls'"
check "... removed without force" sh -c "! grep -E 'image rm.*(-f|--force)' '$tmp/calls'"
check "a rollback to a cleaned release: refused" unchanged rollback "$A"
check "the oldest of the 5 can be gone back to" server rollback "${all[-5]}"
last=$(commit last)
load "$last" good
server deploy "$last"
check "... and counts as started again when the next cleanup chooses" test "$(kept)" = "$(wanted "$last" "${all[-5]}" "${all[@]: -3}")"
load "$Z" good
echo "lookly-web:$Z" >>"$tmp/state/containers" # some container, stopped or not
load "$Y" good
check "images loaded and never deployed go with the next load, except one a container uses" \
  test "$(kept | grep -E ":($Z|$Y) ")" = "$({ wanted "$Y"; echo "lookly-web:$Z "; } | sort)"

echo "== a staging server without backups (LOOKLY_BACKUPS=off)"
E0=$(commit E0)
load "$E0" good
echo LOOKLY_BACKUPS=off >>"$tmp/opt/deploy/server.env"
check "a deployment goes on" server deploy "$E0"
check "... no backup is made" sh -c "! grep 'backup.sh' '$tmp/calls' && grep -q ' migrate$' '$tmp/calls'"
check "... it says so" says "NO BACKUP is made before this deployment"
check "... and the record names none" test "$(tail -n 1 "$tmp/var/releases" | cut -f 2,3,9)" = "deployed	$E0	-"
E1=$(commit E1)
load "$E1" good
echo LOOKLY_BACKUPS= >>"$tmp/opt/deploy/server.env"
echo 'backup backup.sh' >"$tmp/fail"
check "switched on again (the last line wins), a failed backup stops the deployment" refuses deploy "$E1"
: >"$tmp/fail"
settings staging
for value in no OFF 'off ' off: $'off\r'; do
  echo "LOOKLY_BACKUPS=$value" >>"$tmp/opt/deploy/server.env"
  check "LOOKLY_BACKUPS='$value' is refused" unchanged deploy "$E1"
  settings staging
done
settings production
echo LOOKLY_BACKUPS=off >>"$tmp/opt/deploy/server.env"
check "production with LOOKLY_BACKUPS=off is not deployed" unchanged deploy "$E1" production
check "... saying why" says "LOOKLY_BACKUPS=off is for staging only"
settings staging
echo LOOKLY_BACKUPS=off >>"$tmp/opt/deploy/server.env"
echo 'SELECT 1;' >"$src/apps/api/migrations/$(printf %05d $((newest + 2)))_test.sql"
E2=$(commit E2)
load "$E2" good
check "a migration without a backup" server deploy "$E2"
check "... a rollback past it is refused" unchanged rollback "$E0"
check "... saying that no backup was made" says "NO BACKUP was made before the newer release"
check "... and naming no older one to restore" sh -c "! grep -q 'restore.sh' '$tmp/out'"
settings staging

echo
echo "remote-deploy-test: $passed passed, $failed failed"
[[ $failed == 0 ]]
