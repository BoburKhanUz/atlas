#!/usr/bin/env bash
# The steps of the Deploy workflow (.github/workflows/deploy.yml), on GitHub's
# runner; the server's half is deploy/remote-deploy.sh (ADR 0022).
#   github-deploy.sh request   the run's inputs are valid
#   github-deploy.sh images    CI passed on this commit; the images that very run
#                              tested, downloaded and checked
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
        else .conclusion end' <<<"$answer")
    case $run in
      "success "*) run=${run#success } ;;
      running) fail "CI is still running on $commit; wait until it is green, then run Deploy again." ;;
      none) fail "CI has not run on $commit ($GITHUB_REF_NAME)." ;;
      *) fail "CI on $commit ($GITHUB_REF_NAME) ended '$run', not success; deploy a commit with green CI." ;;
    esac
    [[ $run =~ ^[0-9]+$ ]] || fail "GitHub named no CI run for $commit."
    echo "CI passed on $commit (run $run)"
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
