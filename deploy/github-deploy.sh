#!/usr/bin/env bash
# The steps of the Deploy workflow (.github/workflows/deploy.yml), on GitHub's
# runner; the server's half is deploy/remote-deploy.sh (ADR 0022).
#   github-deploy.sh request   the run's inputs are valid
#   github-deploy.sh images    CI passed on this commit, every job of it (but for an iOS job GitHub
#                              had no Mac for); the images that very run tested,
#                              downloaded and checked
#   github-deploy.sh server    over SSH: load and deploy, or rollback
#   github-deploy.sh health    the server answers with the expected version
# Environment: ACTION (deploy, rollback), COMMIT (a rollback's), TARGET (staging,
# production), DEPLOY_SSH_KEY (server) and DEPLOY_SERVER (server and health), the
# secrets of the target's GitHub environment, GH_TOKEN (images) and GitHub's own
# variables.
set -euo pipefail

fail() { echo "::error::$*"; exit 1; }
case ${ACTION:-} in
  deploy)
    [[ -z ${COMMIT:-} ]] || fail "A deployment always takes the latest commit of the chosen branch: leave the commit empty (it is for the action rollback)."
    commit=$GITHUB_SHA
    ;;
  rollback)
    [[ ${COMMIT:-} =~ ^[0-9a-f]{40}$ ]] || fail "A rollback needs the full commit id (40 characters, 0-9 and a-f) of a release this server has run; the log of the last deployment lists them."
    commit=$COMMIT
    ;;
  *) fail "Unknown action." ;;
esac
case ${TARGET:-} in
  staging) target='' environment=server doc='staging.md, "Deploy from GitHub"' ;;
  production) target=' production' environment=production doc="production.md, \"GitHub's production environment\"" ;;
  *) fail "Unknown target." ;;
esac
archive=$RUNNER_TEMP/images/images-$commit.tar.gz

# archive_sum: the images' sha256, after comparing it with the one CI wrote.
archive_sum() {
  local want name got
  [[ -f $archive && -f $archive.sha256 ]] || return 1
  read -r want name <"$archive.sha256" || return 1
  got=$(sha256sum <"$archive")
  got=${got%% *}
  [[ $want == "$got" && $name == "${archive##*/}" ]] || return 1
  printf '%s\n' "$got"
}

# CI's jobs by the names GitHub shows, .github/workflows/ci.yml's own
# (github-deploy-test.sh compares them), and the two that need a Mac.
ci_jobs='web (lint, typecheck, test, build)
e2e (playwright)
dart client from OpenAPI (non-blocking)
docker (images, the stack through Caddy, compose config)
ops (deployment command, backup scripts)
secret-scan (gitleaks)
api (Go: generate, vet, staticcheck, test, integration, vulncheck)
repo-rules (workflow lint, zizmor, skills)
monitor (shellcheck, tests)
mobile (format, analyze, test, debug APK, API client drift)
flutter-tests (part 1 of 4)
flutter-tests (part 2 of 4)
flutter-tests (part 3 of 4)
flutter-tests (part 4 of 4)
flutter-build (format, analyze, debug APK, API client drift)
android-release (signed App Bundle with a throwaway key, its checks)
ios (simulator build, native tests)
journeys-android (emulator, five journeys against Go)
journeys-ios (simulator, five journeys against Go)'
mac_jobs='ios (simulator build, native tests)
journeys-ios (simulator, five journeys against Go)'

# every_job_ran <run>: a run with a skipped job is green to GitHub. CI skips jobs only on
# pull requests; should it ever do so on a push, that commit was not tested in full.
every_job_ran() {
  local jobs verdict
  jobs=$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$1/jobs?filter=latest&per_page=100") ||
    fail "GitHub did not list the jobs of CI run $1 on $commit; run Deploy again."
  verdict=$(jq -r --argjson run "$1" --arg sha "$commit" --arg all "$ci_jobs" '
    if (.jobs | type) != "array" or .total_count != (.jobs | length) or any(.jobs[]; .run_id != $run or .head_sha != $sha)
    then "GitHub did not list all its jobs"
    elif (.jobs | map(.name) | sort) != ($all | split("\n") | sort) then "its jobs are not the ones CI has"
    else (.jobs | map(select(.status != "completed" or .conclusion == null or .conclusion == "skipped") | .name)) as $not
    | if $not == [] then "every job ran" else "did not run: " + ($not | join("; ")) end
    end' <<<"$jobs") ||
    fail "GitHub's list of the jobs of CI run $1 could not be read; run Deploy again."
  [[ $verdict == "every job ran" ]] ||
    fail "CI on $commit ($GITHUB_REF_NAME) is green but not a full run (${verdict//$'\n'/; }); deploy a commit whose every CI job ran."
}

# only_macs_missing <run> <attempt>: the run failed only because GitHub found no
# Mac for an iOS job. GitHub reports such a job as cancelled, with no runner and
# no step, and its run as failed. Nothing of iOS is in the server's images, so
# they may be deployed. Everything else is refused: an iOS job that started and
# did not pass (in an earlier attempt too: a re-run that finds no Mac must not
# hide it), any other job that is not green, a job missing, unknown or there
# twice, and an answer that does not hold all this.
only_macs_missing() {
  local jobs verdict
  jobs=$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$1/jobs?filter=all&per_page=100") ||
    fail "CI on $commit did not pass, and GitHub did not list its jobs; run Deploy again."
  verdict=$(jq -r --argjson run "$1" --argjson attempt "$2" --arg sha "$commit" --arg all "$ci_jobs" --arg macs "$mac_jobs" '
    ($all | split("\n") | sort) as $all | ($macs | split("\n")) as $macs
    | def green: .status == "completed" and .conclusion == "success";
      def unstarted: .status == "completed" and .conclusion == "cancelled" and .steps == [] and .runner_id == 0
        and (.name | IN($macs[]));
      def names: map(.name) | unique | join("; ");
    if (.jobs | type) != "array" or .total_count != (.jobs | length)
      or any(.jobs[]; .run_id != $run or .head_sha != $sha or (.run_attempt | IN(range(1; $attempt + 1)) | not))
    then "GitHub did not list all its jobs"
    else (.jobs | map(select(.run_attempt == $attempt))) as $last
    | ($last | map(select(green | not))) as $missing
    | (.jobs | map(select((.name | IN($missing[].name)) and (green or unstarted | not)))) as $failed
    | if ($last | map(.name) | sort) != $all then "its jobs are not the ones CI has"
      elif any($missing[]; unstarted | not) then "not green: " + ($missing | map(select(unstarted | not)) | names)
      elif $failed != [] then "failed in an earlier attempt: " + ($failed | names)
      elif $missing == [] then "every job is green, but the run is not"
      else "no Mac: " + ($missing | names) end
    end' <<<"$jobs") ||
    fail "CI on $commit did not pass, and GitHub's list of its jobs could not be read; run Deploy again."
  # One line: an answer of two parts must not pass by its first.
  [[ $verdict == "no Mac: "* && $verdict != *$'\n'* ]] ||
    fail "CI on $commit ($GITHUB_REF_NAME) did not pass (${verdict//$'\n'/; }); deploy a commit with green CI."
  echo "::warning::GitHub had no Mac for: ${verdict#no Mac: }. Every other CI job passed on $commit, so the server can be deployed; the iPhone app of this commit is NOT tested."
}

no_secrets() {
  fail "The secrets DEPLOY_SSH_KEY and DEPLOY_SERVER of the environment '$environment' are not set (docs/deploy/$doc)."
}
# read_server: DEPLOY_SERVER in its parts.
read_server() {
  [[ -n ${DEPLOY_SERVER:-} ]] || no_secrets
  local words address
  # Split on any spaces or line breaks; a key wrapped by the terminal when
  # copied arrives in pieces.
  read -r -d '' -a words <<<"${DEPLOY_SERVER//$'\r'/}" || true
  ((${#words[@]} >= 4)) || fail "DEPLOY_SERVER must be one line: lookly-deploy@address[:port] domain key-type key."
  user=${words[0]%%@*}
  address=${words[0]#*@}
  host=${address%%:*}
  port=22
  [[ $address != *:* ]] || port=${address#*:}
  site=${words[1]}
  key_type=${words[2]}
  host_key=$(printf '%s' "${words[@]:3}")
  [[ $user$host$port$site$key_type != *[!A-Za-z0-9.@:_-]* && $user != -* && $host != -* ]] || fail "DEPLOY_SERVER has an unexpected character."
  [[ $host_key != *[!A-Za-z0-9+/=]* ]] || fail "The host key in DEPLOY_SERVER has an unexpected character."
  [[ $port =~ ^[0-9]+$ ]] || fail "The port in DEPLOY_SERVER is not a number."
}

# write_key: the key and the server's host key in $RUNNER_TEMP/ssh, which the
# workflow removes at the end.
write_key() {
  local kind begin end flat body known
  [[ -n ${DEPLOY_SSH_KEY:-} ]] || no_secrets
  umask 077
  mkdir -p "$RUNNER_TEMP/ssh"
  # Copying from a terminal can join the key's lines, or add spaces, carriage
  # returns or line breaks: keep only what lies between the BEGIN and END
  # lines, drop every space and line break, and lay the key out again in lines
  # of 70 characters.
  # Built from parts, so the secret scan does not take the markers for a key.
  kind='OPENSSH PRIVATE KEY'
  begin="-----BEGIN $kind-----"
  end="-----END $kind-----"
  flat=${DEPLOY_SSH_KEY//[$'\r\n\t']/ }
  [[ $flat == *"$begin"*"$end"* ]] || fail "DEPLOY_SSH_KEY lacks the line $begin or $end; copy the key again from the setup, those two lines included."
  body=${flat#*"$begin"}
  body=${body%%"$end"*}
  body=${body// /}
  [[ -n $body && $body != *[!A-Za-z0-9+/=]* ]] ||
    fail "DEPLOY_SSH_KEY has characters a key does not have between its BEGIN and END lines (${#body} characters there); copy it again from the setup."
  { echo "$begin"; fold -w 70 <<<"$body"; echo "$end"; } >"$RUNNER_TEMP/ssh/key"
  ssh-keygen -y -f "$RUNNER_TEMP/ssh/key" >/dev/null 2>&1 ||
    fail "DEPLOY_SSH_KEY is not a valid private key (${#body} characters between its BEGIN and END lines; a key from the setup has about 310); a part may be missing: copy it again from the setup."
  if [[ $port == 22 ]]; then known=$host; else known="[$host]:$port"; fi
  printf '%s %s %s\n' "$known" "$key_type" "$host_key" >"$RUNNER_TEMP/ssh/known_hosts"
}
request() { # request <words>: one request to deploy/remote-deploy.sh
  ssh -i "$RUNNER_TEMP/ssh/key" -p "$port" -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=30 \
    -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$RUNNER_TEMP/ssh/known_hosts" \
    -o GlobalKnownHostsFile=/dev/null -o ServerAliveInterval=30 \
    -- "$user@$host" "$1"
}

case ${1:-} in
  request)
    echo "$ACTION $commit on $TARGET"
    ;;
  images)
    # The latest CI run of a push of this commit to this branch (a pull
    # request's run tests another tree; an earlier success does not count once
    # a re-run failed).
    answer=$(gh api "repos/$GITHUB_REPOSITORY/actions/workflows/ci.yml/runs?head_sha=$commit&event=push&branch=$GITHUB_REF_NAME&per_page=1") ||
      fail "GitHub did not say whether CI passed on $commit; run Deploy again."
    run=$(jq -r --arg sha "$commit" --arg branch "$GITHUB_REF_NAME" '.workflow_runs[0]
      | if . == null then "none"
        elif .head_sha != $sha or .head_branch != $branch or .event != "push" then "none"
        elif .status != "completed" then "running"
        elif .conclusion == "success" then "success \(.id)"
        elif .conclusion == "failure" then "failure \(.id) \(.run_attempt)"
        else .conclusion end' <<<"$answer")
    case $run in
      "success "*)
        run=${run#success }
        [[ $run =~ ^[0-9]+$ ]] || fail "GitHub gave no usable id of the CI run on $commit."
        every_job_ran "$run"
        ;;
      "failure "*)
        read -r _ run attempt <<<"$run"
        [[ $run =~ ^[0-9]+$ && $attempt =~ ^[0-9]+$ ]] || fail "GitHub gave no usable id of the CI run on $commit."
        only_macs_missing "$run" "$attempt"
        ;;
      running) fail "CI is still running on $commit; wait until it is green, then run Deploy again." ;;
      none) fail "CI has not run on $commit ($GITHUB_REF_NAME)." ;;
      *) fail "CI on $commit ($GITHUB_REF_NAME) ended '$run', not success; deploy a commit with green CI." ;;
    esac
    [[ $run =~ ^[0-9]+$ ]] || fail "GitHub named no CI run for $commit."
    echo "The images are those of CI run $run on $commit"
    # By the id of the run just checked, so no other run's images can come.
    gh run download "$run" --repo "$GITHUB_REPOSITORY" --name "images-$commit" --dir "$RUNNER_TEMP/images" ||
      fail "The images of $commit are not in CI run $run (they are kept for 30 days). Push a new commit to the branch, wait until its CI is green, then run Deploy. (Only for a run younger than 30 days can GitHub also do Re-run all jobs.) Nothing was sent to the server."
    archive_sum >/dev/null || fail "The images of $commit do not match the sha256 CI wrote. Nothing was sent to the server."
    echo "The images match their sha256"
    ;;
  server)
    if [[ $ACTION == deploy ]]; then
      sum=$(archive_sum) || fail "The checked images of $commit are not here. Nothing was sent to the server."
    fi
    read_server
    write_key
    if [[ $ACTION == rollback ]]; then
      request "rollback $commit$target" || fail "The rollback was refused or failed: the lines above say why and what runs now."
    else
      request "load $commit $sum$target" <"$archive" ||
        fail "The server did not take the images: the lines above say why; what runs there is unchanged. (A server prepared before ADR 0022 needs deploy/setup-server.sh once more: docs/deploy/staging.md, \"Deploy from GitHub\".)"
      request "deploy $commit$target" || fail "The deployment was refused or failed: the lines above say why, what runs now and what to do."
    fi
    ;;
  health)
    read_server
    for _ in {1..18}; do
      if health=$(curl -fsS --max-time 10 "https://$site/api/health"); then
        version=$(jq -r '.version // ""' <<<"$health" 2>/dev/null) || version=''
        if [[ ${#version} -ge 7 && $commit == "$version"* ]]; then
          echo "https://$site runs $version"
          exit 0
        fi
        echo "https://$site still answers version '$version', expected ${commit:0:7}"
      fi
      sleep 10
    done
    fail "https://$site/api/health does not show ${commit:0:7} after 3 minutes."
    ;;
  *) fail "usage: github-deploy.sh request|images|server|health" ;;
esac
