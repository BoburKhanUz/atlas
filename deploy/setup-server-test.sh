#!/usr/bin/env bash
# Tests of deploy/setup-server.sh on a server that has Lookly already: a new
# deployment key alone, another branch, a run after a rollback, and the first run
# with ADR 0022's deployment command on a server where an older version runs.
#
# Run as root (CI's ops job: sudo deploy/setup-server-test.sh) on Ubuntu. The script
# runs as it is, on a terminal of its own, in a mount namespace whose /etc (a
# copy), /opt, /run, /var/lib, /usr/local/lib and /usr/local/sbin are directories
# of the test: nothing of this machine changes. Docker, apt, the firewall, SSH and
# the network are fakes that record their calls; git, install, useradd and visudo
# are real. A new server's whole setup (Docker's installer, the entrance, DNS and
# HTTPS) is not tested here.
set -euo pipefail
umask 022
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo=$(dirname "$here")
[[ $(id -u) == 0 ]] || { echo "setup-server-test.sh: run it as root (sudo)" >&2; exit 1; }
tmp=$(mktemp -d /tmp/lookly-setup-test.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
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
    tail -n 25 "$tmp/check.out" "$tmp/out" | sed 's/^/      /'
  fi
}
says() { tr -s '\r\n' ' ' <"$tmp/out" | grep -qF -- "$1" || { echo "'$1' is not in the output"; return 1; }; }
fails() { ! "$@"; }

# ── The fakes ───────────────────────────────────────────────────────────────
mkdir "$tmp/fake" "$tmp/home"
cat >"$tmp/fake/fake" <<'EOF2'
#!/bin/sh
FAKE=@tmp@ # compose.sh clears the environment
name=$(basename "$0")
echo "$name $*" >>"$FAKE/calls"
case "$name $*" in
  *'service=api') cat "$FAKE/api-runs" ;;
  'sshd -T') printf 'port 22\npubkeyauthentication yes\n' ;;
  'getent ahostsv4'*) echo "203.0.113.5 STREAM lookly.example.com" ;;
  curl*) echo '{"status":"ok"}' ;;
  snap*) exit 1 ;;
  ssh-keygen*)
    while [ "$1" != -f ]; do shift; done
    echo "a private key" >"$2"
    echo "ssh-ed25519 NEWKEY lookly-github-deploy" >"$2.pub" ;;
esac
EOF2
sed -i "s#@tmp@#$tmp#" "$tmp/fake/fake"
chmod 755 "$tmp/fake/fake"
for name in apt-get curl docker getent resolvectl snap ss ssh ssh-keygen sshd systemctl ufw; do ln -s fake "$tmp/fake/$name"; done

# ── GitHub: the branch old (releases A, then B), main (with B) and side (without) ──
url=https://github.com/example/lookly.git
export HOME=$tmp/home GIT_CONFIG_NOSYSTEM=1
git config --global user.name test
git config --global user.email test@example.test
git config --global init.defaultBranch old
# The address stays GitHub's; only what is fetched comes from here.
cat >"$tmp/fake/git" <<EOF2
#!/bin/sh
case " \$* " in
  *' fetch '* | *' clone '*) exec $(command -v git) -c "url.$tmp/origin.git.insteadOf=$url" "\$@" ;;
esac
exec $(command -v git) "\$@"
EOF2
chmod 755 "$tmp/fake/git"
mkdir "$tmp/src"
(cd "$repo" && git ls-files -z --cached --others --exclude-standard deploy docker-compose.yml .gitignore | tar --null -T - -c) |
  tar -x --no-same-owner -C "$tmp/src"
printf '#!/bin/sh\necho "edge reload $*"\n' >"$tmp/src/deploy/edge/reload.sh"
git init --quiet --bare "$tmp/origin.git"
git -C "$tmp/src" init --quiet
git -C "$tmp/src" remote add origin "$tmp/origin.git"
commit() { # commit <text>: a new commit on the branch that is checked out; prints its id
  echo "$1" >"$tmp/src/release.txt"
  git -C "$tmp/src" add -A
  git -C "$tmp/src" commit --quiet -m "$1"
  git -C "$tmp/src" push --quiet origin HEAD
  git -C "$tmp/src" rev-parse HEAD
}
A=$(commit A)
B=$(commit B)
git -C "$tmp/src" checkout --quiet -b main
commit main >/dev/null
git -C "$tmp/src" checkout --quiet -b side "$A"
commit side >/dev/null

# ── The server ──────────────────────────────────────────────────────────────
s=$tmp/server
server() { # server <commit in /opt/lookly> <record>...: a server set up before; a record is "<event> <commit>"
  local commit=$1 record
  shift
  rm -rf "$s"
  mkdir -p "$s"/{opt/edge/sites,run,var-lib/lookly,var-lib/lookly-deploy/.ssh,lib/lookly-deploy,sbin}
  cp -a /etc "$s/etc"
  rm -rf "$s"/etc/{docker,lookly-deploy.conf,sudoers.d/lookly-deploy}
  mkdir -p "$s/etc/ssh" "$s/etc/docker"
  echo '{}' >"$s/etc/docker/daemon.json"
  echo 'ssh-ed25519 HOSTKEY host' >"$s/etc/ssh/ssh_host_ed25519_key.pub"
  "$tmp/fake/git" clone --quiet --branch old "$url" "$s/opt/lookly"
  git -C "$s/opt/lookly" checkout --quiet -B old "$commit"
  touch "$s/opt/edge/compose.yml"
  printf '%s\n' POSTGRES_PASSWORD=x JWT_SECRET=x MEDIA_SIGNING_SECRET=x SESSION_ENC_KEY=x ATLAS_DOMAIN=lookly.example.com LOOKLY_ENV=staging \
    >"$s/opt/lookly/deploy/server.env"
  for record in "$@"; do
    printf '2026-12-27T00:00:00Z\t%s\t%s\t1\t1\ta\tb\tc\t-\n' "${record% *}" "${record#* }" >>"$s/var-lib/lookly/releases"
  done
  # The installed copies of a newer release than the checkout's.
  echo '# a newer command' | tee "$s/sbin/lookly-deploy" "$s/lib/lookly-deploy/stack.sh" "$s/lib/lookly-deploy/check-images.py" >/dev/null
  chmod 755 "$s/sbin/lookly-deploy"
  echo '# a newer rule' >"$s/etc/sudoers.d/lookly-deploy"
  echo 'lookly-deploy:x:64999:64999::/var/lib/lookly-deploy:/bin/sh' >>"$s/etc/passwd"
  echo 'lookly-deploy:*:20000::::::' >>"$s/etc/shadow"
  printf 'DIR=/opt/lookly\nBRANCH=old\nREPO=%s\n# as installed\n' "$url" >"$s/etc/lookly-deploy.conf"
  echo 'command="..." ssh-ed25519 OLDKEY' >"$s/var-lib/lookly-deploy/.ssh/authorized_keys"
  : >"$tmp/api-runs"
}
setup() { # setup <directory> <answers> <options...>: the script, on a terminal
  local dir=$1 answers=$2
  shift 2
  : >"$tmp/calls"
  # shellcheck disable=SC2016 # expanded by the inner shell
  printf '%b' "$answers" | timeout 100 env PATH="$tmp/fake:$PATH" LOOKLY_PUBLIC_IP=203.0.113.5 S="$s" DIR="$dir" OPTIONS="$*" script -qec '
    exec unshare -m sh -c '\''
      mount --bind "$S/etc" /etc && mount --bind "$S/opt" /opt && mount --bind "$S/run" /run && mount --bind "$S/var-lib" /var/lib &&
        mount --bind "$S/lib" /usr/local/lib && mount --bind "$S/sbin" /usr/local/sbin && cd "$DIR" &&
        exec deploy/setup-server.sh $OPTIONS lookly.example.com'\''' /dev/null >"$tmp/out" 2>&1
}
installed() { # what a new key must leave as it is
  (cd "$s" && sha256sum sbin/lookly-deploy lib/lookly-deploy/* etc/lookly-deploy.conf etc/sudoers.d/lookly-deploy opt/edge/compose.yml)
  git -C "$s/opt/lookly" rev-parse HEAD
}
branch_is() { [[ $(sed -n 's/^BRANCH=//p' "$s/etc/lookly-deploy.conf") == "$1" ]]; }
key_is() { grep -q "$1" "$s/var-lib/lookly-deploy/.ssh/authorized_keys"; }
current() { cmp "$repo/deploy/remote-deploy.sh" "$s/sbin/lookly-deploy" && cmp "$repo/deploy/check-images.py" "$s/lib/lookly-deploy/check-images.py" && grep -q NOPASSWD "$s/etc/sudoers.d/lookly-deploy"; }

echo "== a new deployment key, after a rollback"
server "$A" "deployed $A" "deployed $B" "rolled-back $A"
before=$(installed)
check "the key is made" setup /opt/lookly '\n' --rotate-deploy-key
check "... and shown, with the server's address" says "lookly-deploy@203.0.113.5 lookly.example.com ssh-ed25519 HOSTKEY"
check "... it is the only one that works" sh -c "grep -q NEWKEY '$s/var-lib/lookly-deploy/.ssh/authorized_keys' && ! grep -q OLDKEY '$s/var-lib/lookly-deploy/.ssh/authorized_keys'"
check "... and nothing else changed: the command, its helpers, its settings, the sudo rule, the checkout" test "$(installed)" = "$before"
check "... nor did anything run in Docker" fails grep -E '^(docker|apt-get|systemctl|ufw) ' "$tmp/calls"
rm "$s/var-lib/lookly-deploy/.ssh/authorized_keys"
check "after a stolen key was removed by hand (docs/deploy/staging.md), a new one is made" setup /opt/lookly '\n' --rotate-deploy-key
check "... and it works" key_is NEWKEY
rm "$s/etc/sudoers.d/lookly-deploy"
check "a server whose deployment command is not set up: refused" fails setup /opt/lookly '\n' --rotate-deploy-key
check "... with what to run" says "run sudo deploy/setup-server.sh --env staging lookly.example.com"

echo "== the setup again"
server "$A" "deployed $A" "deployed $B" "rolled-back $A"
check "after a rollback" setup /opt/lookly 'n\nn\n'
check "... the newer deployment command and its rule are kept" test "$(cat "$s/sbin/lookly-deploy" "$s/lib/lookly-deploy/check-images.py" "$s/etc/sudoers.d/lookly-deploy")" = "# a newer command
# a newer command
# a newer rule"
check "... and it says so" says "are kept: /opt/lookly is at a release this server went back to"
server "$B" "deployed $A" "deployed $B"
check "on the newest release" setup /opt/lookly 'n\nn\n'
check "... the deployment command of the checkout is installed" current
check "... and the key is kept" key_is OLDKEY
check "... with the daily backup on" grep -qx 'systemctl enable --now lookly-backup.timer' "$tmp/calls"
echo LOOKLY_BACKUPS=off >>"$s/opt/lookly/deploy/server.env"
check "with LOOKLY_BACKUPS=off" setup /opt/lookly 'n\nn\n'
check "... the daily backup is switched off" sh -c "grep -qx 'systemctl disable --now lookly-backup.timer' '$tmp/calls' && ! grep 'enable.*lookly-backup' '$tmp/calls'"
check "... and it says so" says "this staging server makes no backups"

echo "== another branch"
"$tmp/fake/git" clone --quiet --branch main "$url" "$tmp/checkout"
server "$B" "deployed $A" "deployed $B"
check "from a checkout of main, confirmed" setup "$tmp/checkout" 'main\nn\nn\n'
check "... Deploy takes main from now on" branch_is main
check "... the release that runs stays" test "$(git -C "$s/opt/lookly" rev-parse HEAD)" = "$B"
check "... on main, so that a later run keeps it" test "$(git -C "$s/opt/lookly" rev-parse --abbrev-ref HEAD)" = main
check "... and it says what to change in GitHub" says "Settings > Environments > server > Deployment branches"
check "... a run again asks nothing about it" setup /opt/lookly 'n\nn\n'
check "... and keeps main" branch_is main
server "$B" "deployed $A" "deployed $B"
check "from a checkout of main, not confirmed" setup "$tmp/checkout" '\nn\nn\n'
check "... the branch stays" branch_is old
git -C "$tmp/checkout" checkout --quiet side
server "$B" "deployed $A" "deployed $B"
check "a branch without the release that runs: refused" fails setup "$tmp/checkout" 'side\nn\nn\n'
check "... saying why" says "does not contain the release that runs here"
check "... with nothing changed" branch_is old

echo "== the first setup with this deployment command, where an older version runs"
server "$B"
echo 0123456789ab >"$tmp/api-runs"
check "it ends well" setup /opt/lookly 'n\n'
check "... installs the deployment command" current
check "... starts, stops and builds nothing" fails grep -E '^docker compose .*(up|down|stop|restart|build)' "$tmp/calls"
check "... says that the version from before still runs" says "The version from before still runs at https://lookly.example.com, unchanged"
check "... that the first Deploy has no release to roll back to" says "it has no release to roll back to"
check "... and speaks neither of a server without Lookly nor of a first admin" fails grep -E 'not deployed on it yet|first Super Admin|does not run' "$tmp/out"
check "... and that it makes a backup first" says "That first Deploy makes a backup before it migrates, but it has no release"
echo LOOKLY_BACKUPS=off >>"$s/opt/lookly/deploy/server.env"
check "the same with LOOKLY_BACKUPS=off" setup /opt/lookly 'n\n'
check "... promises no backup" says "That first Deploy makes NO backup before it migrates (LOOKLY_BACKUPS=off), and it has no release"
check "... and speaks of no nightly one" fails grep -E 'nightly backup|Daily backup timer' "$tmp/out"
server "$B"
check "where nothing runs yet" setup /opt/lookly 'n\n'
check "... it says how to start Lookly and make the first admin" says "creates the first Super Admin"

echo
echo "setup-server-test: $passed passed, $failed failed"
[[ $failed == 0 ]]
