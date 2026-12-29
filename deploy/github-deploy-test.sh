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
# run.json and jobs.json are the API's answers (the commit's CI run, that run's
# jobs); artifact/ is what the download gives.
cat >"$tmp/fake/gh" <<'EOF2'
#!/usr/bin/env bash
echo "gh $*" >>"$T/calls"
case "$1" in
  api)
    case "$2" in
      */actions/runs/4242/jobs\?filter=all\&per_page=100 | */actions/runs/4242/jobs\?filter=latest\&per_page=100) [[ ! -e $T/jobs-fail ]] && cat "$T/jobs.json" ;;
      */actions/workflows/ci.yml/runs\?*) [[ ! -e $T/api-fails ]] && cat "$T/run.json" ;;
      *) exit 1 ;;
    esac ;;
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
    '{workflow_runs: [{id: 4242, run_attempt: 3, status: $s, conclusion: $c, head_sha: $h, head_branch: $b, event: $e}]}' >"$tmp/run.json"
}
# The jobs of .github/workflows/ci.yml, by the names GitHub shows: flutter-tests is one
# job for each part of its matrix, the only one there is.
ci_jobs=$(sed -n '/^jobs:/,$p' "$here/../.github/workflows/ci.yml" | sed -nE 's/^    name: "?([^"]*)"?$/\1/p')
read -r -a parts <<<"$(sed -nE 's/^        part: \[(.*)\]$/\1/p' "$here/../.github/workflows/ci.yml" | tr -d ,)"
# shellcheck disable=SC2016 # GitHub's expressions, not the shell's
ci_jobs=$(while IFS= read -r name; do
  if [[ $name == *'${{ matrix.part }}'* ]]; then
    name=${name//'${{ strategy.job-total }}'/${#parts[@]}}
    for part in "${parts[@]}"; do echo "${name//'${{ matrix.part }}'/$part}"; done
  else
    echo "$name"
  fi
done <<<"$ci_jobs")
ios='ios (simulator build, native tests)'
journeys_ios='journeys-ios (simulator, five journeys against Go)'
# jobs [<jq filter>]: the jobs of that run's last attempt, every one green, then
# changed by the filter. job("<name>"), ios and journeys_ios are one of them;
# unstarted is what GitHub answers for a job it found no runner for (runs
# 52122432864, 52130114785); before(<name>; <change>) adds the attempt before the
# last, where only that job was not green (GitHub lists every job of each attempt).
jobs() {
  jq -R . <<<"$ci_jobs" | jq -s --arg sha "$sha" --arg ios "$ios" --arg journeys_ios "$journeys_ios" '
    def job(name): .jobs[] | select(.name == name);
    def ios_name: $ios;
    def ios: job($ios);
    def journeys_ios: job($journeys_ios);
    def unstarted: .conclusion = "cancelled" | .steps = [] | .runner_id = 0 | .runner_name = "";
    def before(name; change): .jobs += [.jobs[] | . + {run_attempt: 2, conclusion: "success", runner_id: 7,
      steps: [{name: "Set up job"}]} | if .name == name then change else . end] | .total_count = (.jobs | length);
    {total_count: length, jobs: map({name: ., run_id: 4242, run_attempt: 3, head_sha: $sha, status: "completed", conclusion: "success",
      runner_id: 7, runner_name: "GitHub Actions 7", steps: [{name: "Set up job", conclusion: "success"}]})}
    | '"${1:-.}" >"$tmp/jobs.json"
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
jobs
artifact
check "a green run: its images are downloaded and verified" step images
check "... by that run's id and the commit's name" calls "gh run download 4242 --repo example/lookly --name images-$sha --dir $tmp/runner/images"
check "... asking for the last push run of this commit on this branch" grep -qF "head_sha=$sha&event=push&branch=main&per_page=1" "$tmp/calls"
jobs '(job("web (lint, typecheck, test, build)") | .conclusion) = "failure"'
for state in "completed failure" "completed cancelled" "in_progress null"; do
  # shellcheck disable=SC2086
  ci_run $state
  artifact
  check "CI is '$state': stopped before any download" stops images
  check "... nothing downloaded" sh -c "! grep '^gh run' '$tmp/calls'"
done

echo "== a green run in which not every job ran"
ci_run completed success
while IFS= read -r name; do
  jobs "(job(\"$name\") | .conclusion) = \"skipped\""
  artifact
  check "'$name' skipped: stopped" stops images
  check "... naming it" says "did not run: $name)"
  check "... nothing downloaded" sh -c "! grep '^gh run' '$tmp/calls'"
done <<<"$ci_jobs"
for change in '.jobs |= .[1:] | .total_count -= 1' '.jobs += [.jobs[0]] | .total_count += 1' '.jobs[0].name = "new"' \
  '.total_count += 1' '.jobs[0].head_sha = "x"' '.jobs[0].run_id = 1' '.jobs[0].status = "queued"' '., .' \
  '{total_count: 0, jobs: []}' '{message: "x"}'; do
  jobs "$change"
  artifact
  check "jobs changed by '$change': stopped" stops images
done
jobs '(job("dart client from OpenAPI (non-blocking)") | .conclusion) = "failure"'
artifact
check "the job that blocks nothing failed: accepted, as GitHub counts it" step images
jobs
touch "$tmp/jobs-fail"
check "GitHub does not list the jobs of a green run: stopped" stops images
rm "$tmp/jobs-fail"

echo "== a run that failed only because GitHub had no Mac for an iOS job"
check "the script knows every job of ci.yml, by its name" diff <(sort <<<"$ci_jobs") \
  <(sed -n "/^ci_jobs='/,/'\$/p" "$here/github-deploy.sh" | sed "s/^ci_jobs='//; s/'\$//" | sort)
ci_run completed failure
for both in ios journeys_ios 'ios, journeys_ios'; do
  jobs "($both) |= unstarted"
  artifact
  check "$both never started, the other jobs green: accepted" step images
  check "... with that run's own images" calls "gh run download 4242 --repo example/lookly --name images-$sha --dir $tmp/runner/images"
  check "... and a warning that iOS was not checked" grep -q '^::warning::.*ios (sim\|^::warning::.*journeys-ios (sim' "$tmp/out"
done
check "... which names both jobs" sh -c "grep '^::warning::' '$tmp/out' | grep -F '$ios' | grep -qF '$journeys_ios'"
jobs 'ios |= unstarted | before(ios_name; unstarted)'
artifact
check "no Mac in the attempt before either: accepted" step images
jobs 'ios |= unstarted | before("mobile (format, analyze, test, debug APK, API client drift)"; .conclusion = "failure")'
artifact
check "a server job that failed before and is green now: accepted" step images
refused() { # refused <what> <jq filter on the jobs>
  jobs "$2"
  artifact
  check "$1: stopped" stops images
  check "... nothing downloaded" sh -c "! grep '^gh run' '$tmp/calls'"
}
refused "iOS failed" '(ios | .conclusion) = "failure"'
check "... naming the job" says "(not green: $ios)"
refused "one iOS job never started, the other failed" 'journeys_ios |= unstarted | (ios | .conclusion) = "failure"'
refused "iOS failed, and its re-run found no Mac" 'ios |= unstarted | before(ios_name; .conclusion = "failure")'
check "... saying so" says "failed in an earlier attempt: $ios"
refused "iOS was cancelled at work, and its re-run found no Mac" 'ios |= unstarted | before(ios_name; .conclusion = "cancelled")'
refused "a re-run started meanwhile" 'ios |= unstarted | before(ios_name; .) | .jobs[-1].run_attempt = 4'
refused "iOS cancelled after it had started" '(ios | .conclusion) = "cancelled"'
refused "iOS cancelled with a runner but no steps" 'ios |= (unstarted | .runner_id = 7)'
refused "iOS cancelled, its steps not told" 'ios |= (unstarted | del(.steps))'
refused "iOS cancelled, its runner not told" 'ios |= (unstarted | del(.runner_id))'
refused "iOS timed out" 'ios |= (unstarted | .conclusion = "timed_out")'
refused "iOS skipped" 'ios |= (unstarted | .conclusion = "skipped")'
refused "iOS queued again" 'ios |= (unstarted | .status = "queued")'
refused "a server job running again" 'ios |= unstarted | (job("e2e (playwright)") | .status) = "in_progress"'
refused "iOS running again" 'ios |= (.status = "in_progress" | .conclusion = null)'
while IFS= read -r name; do
  [[ $name != "$ios" && $name != "$journeys_ios" ]] || continue
  refused "no Mac, and '$name' failed" "ios |= unstarted | (job(\"$name\") | .conclusion) = \"failure\""
  refused "'$name' itself never started" "job(\"$name\") |= unstarted"
done <<<"$ci_jobs"
refused "a job is missing" 'ios |= unstarted | .jobs |= map(select(.name | startswith("api") | not)) | .total_count = (.jobs | length)'
refused "a job nobody knows" 'ios |= unstarted | .jobs += [.jobs[0] | .name = "new"] | .total_count = (.jobs | length)'
refused "a job twice, once failed" 'ios |= unstarted | .jobs += [.jobs[0] | .conclusion = "failure"] | .total_count = (.jobs | length)'
refused "a job twice, both green" 'ios |= unstarted | .jobs += [.jobs[0]] | .total_count = (.jobs | length)'
refused "two answers in one" '(ios |= unstarted), (.jobs[0].conclusion = "failure")'
refused "not all jobs listed" 'ios |= unstarted | .total_count += 1'
refused "jobs of another commit" 'ios |= unstarted | .jobs[0].head_sha = "x"'
refused "jobs of another run" 'ios |= unstarted | .jobs[0].run_id = 1'
refused "every job green in a run that failed" .
refused "no jobs" '{total_count: 0, jobs: []}'
refused "an answer that is not the jobs" '{message: "x"}'
echo 'not JSON' >"$tmp/jobs.json"
check "an answer that is not JSON: stopped" stops images
jobs 'ios |= unstarted'
touch "$tmp/jobs-fail"
check "GitHub does not list the jobs: stopped" stops images
rm "$tmp/jobs-fail"
ci_run completed cancelled
check "a run somebody cancelled is refused, whatever its jobs say" stops images
ci_run completed timed_out
check "... and one that timed out" stops images

echo "== no run to take the images from"
jobs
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

echo "== CI runs for what Deploy accepts"
# Deploy takes only a CI run of a push. Without its branch here, no commit could go out.
ci_push=$(sed -n '/^on:/,/^permissions:/p' "$here/../.github/workflows/ci.yml" | sed -n '/^  push:/,/^  [a-z_]*request:/p')
for branch in main claude/kind-lovelace-jcagr9; do
  check "a push to $branch has a CI run" grep -qE "^    branches: \\[(.*, )?$branch(, .*)?\\]$" <<<"$ci_push"
done

echo
echo "github-deploy-test: $passed passed, $failed failed"
[[ $failed == 0 ]]
