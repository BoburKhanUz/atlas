#!/usr/bin/env bash
# Tests of tool/test_part.sh: on the app's own tests, and on a folder made here.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
passed=0 failed=0
check() {
  local what=$1
  shift
  if "$@" >"$T/out" 2>&1; then passed=$((passed + 1)); echo "ok:   $what"; else failed=$((failed + 1)); echo "FAIL: $what"; cat "$T/out"; fi
}
refused() { ! "$here/test_part.sh" "$@"; }
all_parts() { # all_parts <parts>: what the parts hold together
  local part
  for ((part = 1; part <= $1; part++)); do "$here/test_part.sh" "$part" "$1" || return 1; done
}
# Each file once and none missing: a file in two parts would be a line too many.
each_once() { diff <(cd "$root" && find test -type f -name '*_test.dart' | sort) <(all_parts "$1" | sort); }

root=$here/..
for parts in 1 2 3 4 5; do check "the app's tests in $parts part(s): each file once" each_once "$parts"; done

export TEST_PART_ROOT=$T/app
root=$TEST_PART_ROOT
mkdir -p "$root/test/core/deep"
touch "$root"/test/{a,b,c,d,e}_test.dart "$root/test/helper.dart"
check "a small folder in 4 parts: each file once" each_once 4
touch "$root/test/core/deep/new one_test.dart"
check "a new file, in a folder of its own, is in a part by itself" each_once 4
check "... in exactly one" test "$(all_parts 4 | grep -c 'new one_test.dart')" = 1
check "a helper is no test" sh -c "! '$here/test_part.sh' 1 1 | grep -q helper"
check "a part without a file is refused" refused 7 7
for bad in '' '0 4' '5 4' '1' 'x 4' '1 0' '-1 4'; do
  # shellcheck disable=SC2086
  check "'$bad' is refused" refused $bad
done
echo "test_part_test: $passed passed, $failed failed"
[[ $failed == 0 ]]
