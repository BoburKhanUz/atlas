#!/usr/bin/env bash
# Tests of ci_passed.sh with a `gh` that answers from files: no network.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
T=$(mktemp -d)
export T
trap 'rm -rf "$T"' EXIT
mkdir "$T/fake"
cat >"$T/fake/gh" <<'E2'
#!/usr/bin/env bash
echo "$*" >>"$T/calls"
case $2 in
  */workflows/ci.yml/runs*) cat "$T/runs" ;;
  */actions/runs/77/jobs*) cat "$T/jobs" ;;
  *) exit 1 ;;
esac
E2
chmod 755 "$T/fake/gh"
sha=$(printf 'a%.0s' {1..40})
# The names are ci.yml's own.
names=$(sed -n '/^jobs:/,$p' "$here/../../../../.github/workflows/ci.yml" | sed -nE 's/^    name: "?([^"]*)"?$/\1/p')
run='{"id":77,"head_sha":"'$sha'","head_branch":"main","event":"push","status":"completed","conclusion":"success"}'
passed=0 failed=0
# expect <what> <pass, or the refusal's words> <change of the run> <change of the jobs> [ref]
expect() {
  local what=$1 want=$2 got held=1
  jq --argjson run "$run" -n "{workflow_runs: [\$run | $3]}" >"$T/runs"
  jq -R . <<<"$names" | jq -s --arg sha "$sha" "{jobs: (map({name: ., head_sha: \$sha, status: \"completed\", conclusion: \"success\"}) | $4)} | .total_count = (.jobs | length)" >"$T/jobs"
  if PATH=$T/fake:$PATH GITHUB_REPOSITORY=o/r GITHUB_SHA=$sha GITHUB_REF=${5:-refs/heads/main} "$here/ci_passed.sh" >"$T/out" 2>&1; then got=pass; else got=refused; fi
  if [[ $want == pass ]]; then
    [[ $got != pass ]] || held=0
  elif [[ $got == refused ]] && grep -qF -- "$want" "$T/out"; then
    held=0
  fi
  if [[ $held == 0 ]]; then passed=$((passed + 1)); echo "ok:   $what"; else failed=$((failed + 1)); echo "FAIL: $what"; cat "$T/out"; fi
}
job() { echo "map(if .name | startswith(\"$1\") then $2 else . end)"; }
expect 'every job green' pass . .
expect 'no Mac for the iPhone jobs' pass '.conclusion = "failure"' "$(job ios '.conclusion = "cancelled"') | $(job journeys-ios '.conclusion = "cancelled"')"
for name in mobile android-release journeys-android api web secret-scan; do
  expect "$name failed" "not green: $name (" . "$(job "$name" '.conclusion = "failure"')"
done
expect 'a job cancelled' 'not green: docker (' . "$(job docker '.conclusion = "cancelled"')"
expect 'a job skipped' 'not green: e2e (' . "$(job e2e '.conclusion = "skipped"')"
expect 'the bundle job missing' 'a job of the app is missing' . 'map(select(.name | startswith("android-release") | not))'
expect 'no jobs at all' 'a job of the app is missing' . '[]'
expect 'jobs of another commit' 'did not list all' . "$(job api '.head_sha = "b"')"
expect 'CI still running' 'still running' '.status = "in_progress"' .
expect 'no run' 'has not run' null .
expect 'a run of another commit' 'has not run' '.head_sha = "b"' .
expect 'a run of a pull request' 'has not run' '.event = "pull_request"' .
expect 'another branch' 'built only from main' . . refs/heads/claude/work
expect 'a tag named main' 'built only from main' . . refs/tags/main
echo "ci_passed_test: $passed passed, $failed failed"
[[ $failed == 0 ]]
