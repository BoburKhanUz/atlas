#!/usr/bin/env bash
# Tests of the Deploy workflow's steps (deploy/github-deploy.sh) with fake gh, ssh,
# ssh-keygen, curl and sleep that record their calls: no network, no server, no
# real key. The server's half is tested by deploy/remote-deploy-test.sh.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
passed=0 failed=0
check() {
  local name=$1
  shift
  if "$@" >"$tmp/check.out" 2>&1; then
    passed=$((passed + 1))
    printf 'PASS  %s\n' "$name"
  else
    failed=$((failed + 1))
    printf 'FAIL  %s\n' "$name"
    tail -n 20 "$tmp/check.out" "$tmp/out" | sed 's/^/      /'
  fi
}
mkdir "$tmp/fake"
# run.json is the API's answer; artifact/ is what the download gives.
cat >"$tmp/fake/gh" <<'EOF2'
#!/usr/bin/env bash
echo "gh $*" >>"$T/calls"
case "$1" in
  api) [[ ! -e $T/api-fails ]] && cat "$T/run.json" ;;
  run)
    while [[ $1 != --dir ]]; do shift; done
    [[ -d $T/artifact ]] || { echo "no valid artifacts found to download" >&2; exit 1; }
    mkdir -p "$2" && cp -r "$T/artifact/." "$2" ;;
esac
EOF2
cat >"$tmp/fake/ssh" <<'EOF2'
#!/usr/bin/env bash
request=${*: -1}
echo "ssh ${request}" >>"$T/calls"
printf '%s\n' "$@" >"$T/ssh.args"
case "$request" in load*) sha256sum | cut -d' ' -f1 >"$T/received" ;; esac
[[ ! -s $T/refuse || $request != $(<"$T/refuse")* ]]
EOF2
printf '#!/bin/sh\nexit 0\n' >"$tmp/fake/ssh-keygen"
# shellcheck disable=SC2016 # the fake expands them
printf '#!/bin/sh\necho "curl $*" >>"$T/calls"\ncat "$T/health.json"\n' >"$tmp/fake/curl"
printf '#!/bin/sh\nexit 0\n' >"$tmp/fake/sleep"
chmod 755 "$tmp"/fake/*

sha=$(printf '0123456789%.0s' 1 2 3 4)
old=$(printf 'a%.0s' {1..40})
kind='OPENSSH PRIVATE KEY'
key="-----BEGIN $kind-----
QUJD
-----END $kind-----"
step() { # step <name> [VAR=value...]: one step of the workflow; output in $tmp/out
  local name=$1
  shift
  : >"$tmp/calls"
  mkdir -p "$tmp/runner"
  env -i PATH="$tmp/fake:$PATH" T="$tmp" RUNNER_TEMP="$tmp/runner" GITHUB_REPOSITORY=example/lookly GITHUB_REF_NAME=main GITHUB_SHA="$sha" \
    GH_TOKEN=x ACTION=deploy COMMIT='' TARGET=staging DEPLOY_SSH_KEY="$key" DEPLOY_SERVER="lookly-deploy@203.0.113.5:2222 lookly.example.com ssh-ed25519 AAAA" \
    "$@" "$here/github-deploy.sh" "$name" >"$tmp/out" 2>&1
}
stops() { ! step "$@" && grep -q '^::error::' "$tmp/out"; }
says() { grep -qF -- "$1" "$tmp/out"; }
calls() { diff <(printf '%s\n' "$@") <(grep -v '^gh api\|^curl' "$tmp/calls"); }
no_ssh() { ! grep -q '^ssh' "$tmp/calls"; }
ci_run() { # ci_run <status> <conclusion> [<head_sha>] [<branch>] [<event>]
  jq -n --arg s "$1" --arg c "$2" --arg h "${3:-$sha}" --arg b "${4:-main}" --arg e "${5:-push}" \
    '{workflow_runs: [{id: 4242, status: $s, conclusion: $c, head_sha: $h, head_branch: $b, event: $e}]}' >"$tmp/run.json"
}
artifact() {
  rm -rf "$tmp/artifact" "$tmp/runner"
  mkdir "$tmp/artifact"
  echo images >"$tmp/artifact/images-$sha.tar.gz"
  (cd "$tmp/artifact" && sha256sum "images-$sha.tar.gz" >"images-$sha.tar.gz.sha256")
}
sum=$(echo images | sha256sum | cut -d' ' -f1)

echo "== the request"
check "an unknown action: stopped" stops request ACTION=migrate
check "an unknown target: stopped" stops request TARGET=prod
check "a deployment names no commit: it is always the branch's latest" stops request COMMIT="$old"
# shellcheck disable=SC2016 # a command that must stay text
for bad in '' main "${old%?}" "${old^^}" "$old production" "$old
x" '$(id)'; do
  check "a rollback to '${bad//$'\n'/ }': stopped" stops request ACTION=rollback COMMIT="$bad"
done
check "a rollback to a full commit id: accepted" step request ACTION=rollback COMMIT="$old"
check "a deployment: accepted" step request

echo "== the images of the CI run that was checked"
ci_run completed success
artifact
check "a green run: its images are downloaded and verified" step images
check "... by that run's id and the commit's name" calls "gh run download 4242 --repo example/lookly --name images-$sha --dir $tmp/runner/images"
check "... asking for the last push run of this commit on this branch" grep -qF "head_sha=$sha&event=push&branch=main&per_page=1" "$tmp/calls"
for state in "completed failure" "completed cancelled" "in_progress null"; do
  # shellcheck disable=SC2086
  ci_run $state
  artifact
  check "CI is '$state': stopped before any download" stops images
  check "... nothing downloaded" sh -c "! grep '^gh run' '$tmp/calls'"
done
echo '{"workflow_runs": []}' >"$tmp/run.json"
check "no CI run: stopped" stops images
ci_run completed success "$old"
check "an answer about another commit: stopped" stops images
ci_run completed success "$sha" other
check "an answer about another branch: stopped" stops images
ci_run completed success "$sha" main pull_request
check "a pull request's run: stopped" stops images
touch "$tmp/api-fails"
check "GitHub does not answer: stopped" stops images
rm "$tmp/api-fails"
ci_run completed success
rm -rf "$tmp/artifact" "$tmp/runner"
check "a missing artifact stops the run" stops images
check "... before any SSH" no_ssh
check "... saying how to get it again (GitHub re-runs nothing older than 30 days)" says "Push a new commit to the branch, wait until its CI is green, then run Deploy."
check "... and the server step alone has nothing to send" stops server
check "... still without SSH" no_ssh
artifact
echo changed >>"$tmp/artifact/images-$sha.tar.gz"
check "images that do not match their checksum: stopped" stops images
artifact
rm "$tmp/artifact/images-$sha.tar.gz.sha256"
check "no checksum file: stopped" stops images
artifact
echo "$sum  other" >"$tmp/artifact/images-$sha.tar.gz.sha256"
check "a checksum of another file: stopped" stops images

echo "== the server"
artifact
step images
check "a deployment: load, then deploy" step server
check "... these two requests, in this order" calls "ssh load $sha $sum" "ssh deploy $sha"
check "... with the images on standard input" test "$(cat "$tmp/received")" = "$sum"
check "... to the address and port of DEPLOY_SERVER" sh -c "grep -qx 'lookly-deploy@203.0.113.5' '$tmp/ssh.args' && grep -qx 2222 '$tmp/ssh.args'"
check "... accepting that server's host key only" sh -c "grep -qx 'StrictHostKeyChecking=yes' '$tmp/ssh.args' && grep -qxF '[203.0.113.5]:2222 ssh-ed25519 AAAA' '$tmp/runner/ssh/known_hosts'"
check "... and the key is not printed" sh -c "! grep -q QUJD '$tmp/out'"
step server TARGET=production
check "production's requests name production" calls "ssh load $sha $sum production" "ssh deploy $sha production"
echo load >"$tmp/refuse"
check "images the server refuses: stopped" stops server
check "... before the deploy request" calls "ssh load $sha $sum"
echo deploy >"$tmp/refuse"
check "a deployment that fails on the server fails the run" stops server
: >"$tmp/refuse"
rm -rf "$tmp/runner"
check "a rollback needs no images" step server ACTION=rollback COMMIT="$old"
check "... and sends one request" calls "ssh rollback $old"
step server ACTION=rollback COMMIT="$old" TARGET=production
check "... production's names production" calls "ssh rollback $old production"
check "missing secrets: stopped" stops server ACTION=rollback COMMIT="$old" DEPLOY_SSH_KEY=
check "... naming the environment" says "of the environment 'server' are not set"
check "a key without its END line: stopped" stops server ACTION=rollback COMMIT="$old" DEPLOY_SSH_KEY="-----BEGIN $kind----- QUJD"
check "a server with an option in it: stopped" stops server ACTION=rollback COMMIT="$old" DEPLOY_SERVER='-oProxyCommand=x@h d k b'
check "a server without its host key: stopped" stops server ACTION=rollback COMMIT="$old" DEPLOY_SERVER='lookly-deploy@203.0.113.5 lookly.example.com'
check "... no SSH in any of these" no_ssh
check "a bad request stops here too" stops server ACTION=rollback COMMIT=main

echo "== the health check"
printf '{"version": "%s"}' "$sha" >"$tmp/health.json"
check "the server answers with the deployed commit (this step has no key)" step health DEPLOY_SSH_KEY=
check "... at its domain" grep -qF 'https://lookly.example.com/api/health' "$tmp/calls"
check "after a rollback it must answer with that commit, not the branch's" stops health ACTION=rollback COMMIT="$old"
printf '{"version": "%s"}' "$old" >"$tmp/health.json"
check "... and passes when it does" step health ACTION=rollback COMMIT="$old"
check "the old version still answering: stopped" stops health
printf '{"version": "%s"}' "${sha:0:6}" >"$tmp/health.json"
check "a version too short to tell: stopped" stops health
printf '{}' >"$tmp/health.json"
check "no version: stopped" stops health

echo
echo "github-deploy-test: $passed passed, $failed failed"
[[ $failed == 0 ]]
