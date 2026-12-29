#!/usr/bin/env bash
# For the workflow "Release Android": CI passed on this commit of main, every job
# but the two iPhone ones, which need a Mac GitHub often has none for and test
# nothing of the Android app. Tests: ci_passed_test.sh.
# Environment: GH_TOKEN and GitHub's own GITHUB_REPOSITORY, GITHUB_SHA, GITHUB_REF.
set -euo pipefail
fail() {
  echo "::error::$*"
  exit 1
}
[[ $GITHUB_REF == refs/heads/main ]] || fail "A release is built only from main, not from $GITHUB_REF."
runs=$(gh api "repos/$GITHUB_REPOSITORY/actions/workflows/ci.yml/runs?head_sha=$GITHUB_SHA&event=push&branch=main&per_page=1") ||
  fail "GitHub did not say whether CI passed on $GITHUB_SHA; run this again."
run=$(jq -r --arg sha "$GITHUB_SHA" '.workflow_runs[0]
  | if . == null or .head_sha != $sha or .head_branch != "main" or .event != "push" then "none"
    elif .status != "completed" then "running" else .id end' <<<"$runs")
[[ $run != none ]] || fail "CI has not run on $GITHUB_SHA."
[[ $run != running ]] || fail "CI is still running on $GITHUB_SHA; wait until it is green."
[[ $run =~ ^[0-9]+$ ]] || fail "GitHub gave no usable id of the CI run."
# The latest attempt of each job.
jobs=$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$run/jobs?per_page=100") || fail "GitHub did not list the jobs of CI run $run."
verdict=$(jq -r --arg sha "$GITHUB_SHA" '
  if (.jobs | type) != "array" or .total_count != (.jobs | length) or any(.jobs[]; .head_sha != $sha)
  then "GitHub did not list all its jobs"
  else (.jobs | map(select(.name | test("^(ios|journeys-ios) \\(") | not))) as $jobs
  | ($jobs | map(select(.status != "completed" or .conclusion != "success") | .name)) as $bad
  | if $bad != [] then "not green: " + ($bad | join("; "))
    elif (["mobile (", "android-release (", "secret-scan ("] - [$jobs[].name | sub("\\(.*"; "(")]) != [] then "a job of the app is missing"
    else "green" end
  end' <<<"$jobs") || fail "GitHub's list of the jobs of CI run $run could not be read."
[[ $verdict == green ]] || fail "CI run $run on $GITHUB_SHA did not pass ($verdict); release a commit with green CI."
echo "CI run $run passed on $GITHUB_SHA (the iPhone jobs do not count here)"
