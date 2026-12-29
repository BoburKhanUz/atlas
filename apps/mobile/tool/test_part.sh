#!/usr/bin/env bash
# The test files of one of CI's parallel parts, one a line:
#   tool/test_part.sh <part, from 1> <parts>
# Every *_test.dart file under test/ (what `flutter test` runs by itself), sorted by
# name and dealt out in turn, so a new file is in exactly one part without being listed
# anywhere. Not `flutter test --total-shards`: that loads every file in every part.
# Tests: test_part_test.sh.
set -euo pipefail
cd "${TEST_PART_ROOT:-$(dirname "${BASH_SOURCE[0]}")/..}"
if ! [[ ${1:-} =~ ^[1-9][0-9]?$ && ${2:-} =~ ^[1-9][0-9]?$ && $1 -le $2 ]]; then
  echo "usage: test_part.sh <part> <parts>" >&2
  exit 2
fi
files=$(find test -name '*_test.dart' | LC_ALL=C sort | awk -v part="$1" -v parts="$2" 'NR % parts == part % parts')
# No file must never become a bare `flutter test`, which runs them all.
[[ -n $files ]] || { echo "part $1 of $2 has no test file" >&2; exit 1; }
printf '%s\n' "$files"
