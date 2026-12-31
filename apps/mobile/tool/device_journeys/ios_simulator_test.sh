#!/usr/bin/env bash
# Tests of ios_simulator.sh with stand-ins for flutter and xcrun: when a run
# is started again, when it is not, and that nothing is left running.
# shellcheck disable=SC2317 # the helpers below are called through check
set -euo pipefail

script="$(cd "$(dirname "$0")" && pwd)/ios_simulator.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/ios-simulator-test.XXXXXX")"
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin"

# flutter: the nth call plays the nth word of PLAN.
cat > "$work/bin/flutter" <<'FAKE'
#!/usr/bin/env bash
echo "flutter $*" >> "$WORK/calls"
n=$(( $(cat "$WORK/runs" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$WORK/runs"
hang() { sleep 300 & echo "$!" >> "$WORK/children"; wait; }
read -r -a plan <<< "$PLAN"
case "${plan[$((n - 1))]}" in
  pass) echo "Xcode build done.   1.0s"; echo "::group::✅ (setUpAll)"; echo "🎉 5 tests passed." ;;
  slow) echo "Xcode build done.   1.0s"; echo "::group::✅ (setUpAll)"; sleep 5; echo "🎉 5 tests passed." ;;
  fail) echo "Xcode build done.   1.0s"; echo "::group::❌ 1 sign up"; sleep 5; exit 1 ;;
  nolaunch) echo "Xcode build done.   1.0s"; echo "Unable to start the app on the device."; exit 1 ;;
  hang) echo "Xcode build done.   1.0s"; hang ;;
  nobuild) echo "Running Xcode build..."; hang ;;
esac
FAKE
# xcrun: records its calls; with STUCK set, simctl never answers.
cat > "$work/bin/xcrun" <<'FAKE'
#!/usr/bin/env bash
echo "xcrun $*" >> "$WORK/calls"
if [ -n "${STUCK:-}" ]; then sleep 300 & echo "$!" >> "$WORK/children"; wait; fi
case "$*" in *"log show"*) echo "The Dart VM service is listening on http://127.0.0.1:1/" ;; esac
FAKE
chmod +x "$work/bin/flutter" "$work/bin/xcrun"

failed=0
check() { # check <what> <command...>
  local what="$1"; shift
  if "$@"; then echo "ok   $what"; else echo "FAIL $what"; sed 's/^/     | /' "$work/out"; failed=1; fi
}
run() { # run <plan> [variables...]: sets $code; the output is in $work/out
  rm -f "$work/calls" "$work/runs" "$work/children"
  local plan="$1"; shift
  code=0
  env PATH="$work/bin:$PATH" WORK="$work" PLAN="$plan" BUILD_LIMIT=6 START_LIMIT=2 COMMAND_LIMIT=2 POLL=1 "$@" \
    "$script" UDID-1 integration_test/journeys_test.dart --dart-define=A=b > "$work/out" 2>&1 || code=$?
}
ran() { [ "$(cat "$work/runs")" = "$1" ]; }
exited() { [ "$code" = "$1" ]; }
said() { grep -q -- "$1" "$work/out"; }
called() { grep -q -- "$1" "$work/calls"; }
not() { ! "$@"; }
nothing_left() {
  local pid
  [ -f "$work/children" ] || return 0
  while read -r pid; do if kill -0 "$pid" 2>/dev/null; then return 1; fi; done < "$work/children"
}

run pass
check "a run that passes: exit 0" exited 0
check "a run that passes: once" ran 1
check "the arguments reach flutter" called "flutter test integration_test/journeys_test.dart --dart-define=A=b -d UDID-1"
check "the simulator is left alone" not called shutdown

run slow
check "tests that began may outlast the start limit" exited 0
check "tests that began: once" ran 1

run "fail pass"
check "a failed journey: its exit code" exited 1
check "a failed journey is never run again" ran 1

run "nolaunch pass"
check "a run that ends by itself before a test: its exit code" exited 1
check "a run that ends by itself is never run again" ran 1

run "hang pass"
check "no test began: the second run decides" exited 0
check "no test began: two runs" ran 2
check "the simulator is restarted between them" called "simctl bootstatus UDID-1 -b"
check "the hang is a warning in the run's summary" said "::warning::"
check "the app's log is shown" said "Dart VM service is listening"
check "nothing of the first run is left" nothing_left

run "hang hang pass"
check "no test began twice: failure" exited 1
check "no test began twice: no third run" ran 2
check "no test began twice: an error" said "::error::"
check "nothing of either run is left" nothing_left

run "nobuild pass"
check "a build that never ends: failure" exited 1
check "a build that never ends is not run again" ran 1
check "nothing of the build is left" nothing_left

run "hang pass" STUCK=1
check "a simulator that does not answer: failure, not a wait" exited 1
check "a simulator that does not answer: no second run" ran 1
check "no simulator command is left" nothing_left

exit "$failed"
