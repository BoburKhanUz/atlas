#!/usr/bin/env bash
# Tests of ios_simulator.sh with stand-ins for flutter and xcrun: when a run
# is started again, when it is not, and that nothing is left running. The
# cases run at the same time, each in its own folder.
# shellcheck disable=SC2317 # the helpers below are called through check
set -euo pipefail

script="$(cd "$(dirname "$0")" && pwd)/ios_simulator.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/ios-simulator-test.XXXXXX")"
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin"

# flutter: the nth call plays the nth word of PLAN.
cat > "$work/bin/flutter" <<'FAKE'
#!/usr/bin/env bash
echo "flutter $*" >> "$CASE/calls"
n=$(( $(cat "$CASE/runs" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$CASE/runs"
arguments="$*"; events="${arguments##*json:}"
event() { echo "{\"test\":{\"id\":1,\"name\":\"$1\"},\"type\":\"testStart\",\"time\":0}" >> "$events"; }
app() { "$CASE/Devices/UDID-1/Runner.app/Runner" "$@" & echo "$!" > "$CASE/app"; echo "$!" >> "$CASE/children"; }
hang() { sleep 300 & echo "$!" >> "$CASE/children"; wait; }
read -r -a plan <<< "$PLAN"
play="${plan[$((n - 1))]}"
event "loading journeys_test.dart"
if [ "$play" = nobuild ]; then echo "Running Xcode build..."; hang; fi
echo "Xcode build done.   1.0s"
case "$play" in
  pass) event "(setUpAll)"; echo "::group::✅ (setUpAll)"; echo "🎉 5 tests passed." ;;
  slow) event "(setUpAll)"; sleep 7; echo "::group::✅ (setUpAll)"; echo "🎉 5 tests passed." ;;
  fail) event "(setUpAll)"; sleep 7; echo "::group::❌ (setUpAll) (failed)"; exit 79 ;;
  nolaunch) echo "Unable to start the app on the device."; exit 79 ;;
  hang) hang ;;
  # Misses the first start of the app; the test begins when it starts again.
  missed | connected)
    [ "$play" = missed ] || touch "$CASE/connected"
    app --enable-dart-profiling --verify-entry-points
    for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16; do [ -f "$CASE/relaunched" ] && break; sleep 0.5; done
    event "(setUpAll)"; sleep 1; echo "::group::✅ (setUpAll)"; echo "🎉 5 tests passed."
    kill "$(cat "$CASE/app")"
    ;;
  stubborn) trap '' TERM; hang ;;
  lastmoment) trap 'echo "::group::❌ 1 sign up (failed)"; exit 0' TERM; hang ;;
esac
FAKE
# xcrun: a simulator that can be shut down, unless STAYS_ON is set; with STUCK
# set, simctl never answers.
cat > "$work/bin/xcrun" <<'FAKE'
#!/usr/bin/env bash
echo "xcrun $*" >> "$CASE/calls"
if [ -n "${STUCK:-}" ]; then sleep 300 & echo "$!" >> "$CASE/children"; wait; fi
case "$*" in
  *"log show"*) echo "The Dart VM service is listening on http://127.0.0.1:1/" ;;
  "simctl launch"*)
    kill "$(cat "$CASE/app")"
    "$CASE/Devices/UDID-1/Runner.app/Runner" "${@:6}" > /dev/null 2>&1 & echo "$!" > "$CASE/app"; echo "$!" >> "$CASE/children"
    touch "$CASE/relaunched"
    ;;
  "simctl shutdown UDID-1") [ -n "${STAYS_ON:-}" ] || touch "$CASE/off" ;;
  "simctl list devices") if [ -f "$CASE/off" ]; then echo "iPhone (UDID-1) (Shutdown)"; else echo "iPhone (UDID-1) (Booted)"; fi ;;
esac
FAKE
# ps: the real one, but only this case's app: the cases run at the same time.
cat > "$work/bin/ps" <<'FAKE'
#!/usr/bin/env bash
# Another simulator's app, which Flutter has nothing to do with, comes first.
echo "1 $CASE/Devices/UDID-2/Runner.app/Runner --other-app"
"$REAL_PS" "$@" | grep -F "$CASE/Devices/UDID-1/Runner.app/Runner" || true
FAKE
# lsof: an app that listens, and Flutter's connection to it when there is one.
cat > "$work/bin/lsof" <<'FAKE'
#!/usr/bin/env bash
echo "lsof $*" >> "$CASE/calls"
echo "Runner 1 TCP 127.0.0.1:58339 (LISTEN)"
if [ -f "$CASE/connected" ] && [ "$*" != "-nP -a -p 1 -iTCP" ]; then echo "Runner 1 TCP 127.0.0.1:58339->127.0.0.1:58340 (ESTABLISHED)"; fi
FAKE
# The app: a process under the name a simulator's app has.
cat > "$work/bin/app" <<'FAKE'
#!/usr/bin/env bash
sleep 300 & trap 'kill $!; exit 0' TERM; wait
FAKE
chmod +x "$work/bin/"*
REAL_PS="$(command -v ps)"
export REAL_PS

start() { # start <case> <plan> [variables...]
  local case="$work/$1" plan="$2"; shift 2
  mkdir -p "$case/Devices/UDID-1/Runner.app"
  cp "$work/bin/app" "$case/Devices/UDID-1/Runner.app/Runner"
  (
    code=0
    env PATH="$work/bin:$PATH" CASE="$case" PLAN="$plan" BUILD_LIMIT=8 START_LIMIT=4 HEARD_LIMIT=2 COMMAND_LIMIT=4 POLL=1 "$@" \
      "$script" UDID-1 integration_test/journeys_test.dart --dart-define=A=b > "$case/out" 2>&1 || code=$?
    echo "$code" > "$case/code"
  ) &
}
start pass pass
start slow slow
start fail "fail pass"
start nolaunch "nolaunch pass"
start again "hang pass"
start againfail "hang fail pass"
start twice "hang hang pass"
start missed "missed pass" START_LIMIT=20
start connected "connected pass" START_LIMIT=20
start stubborn "stubborn pass"
start lastmoment "lastmoment pass"
start nobuild "nobuild pass"
start stuck "hang pass" STUCK=1
start stayson "hang pass" STAYS_ON=1
# A run that is interrupted, as by Ctrl-C.
mkdir "$work/interrupted"
env PATH="$work/bin:$PATH" CASE="$work/interrupted" PLAN=hang START_LIMIT=60 POLL=1 \
  "$script" UDID-1 integration_test/journeys_test.dart > "$work/interrupted/out" 2>&1 &
interrupted=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -f "$work/interrupted/children" ] && break; sleep 1; done
kill -TERM "$interrupted"
code=0; wait "$interrupted" || code=$?
echo "$code" > "$work/interrupted/code"
# The same by a key press in a terminal, which signals the terminal's
# foreground group and not the script alone.
mkdir "$work/ctrlc"
env PATH="$work/bin:$PATH" CASE="$work/ctrlc" PLAN=hang START_LIMIT=60 POLL=2 python3 -I - "$script" > "$work/ctrlc/out" 2>&1 <<'TERMINAL' &
import os, pty, signal, sys, time
case = os.environ["CASE"]
pid, terminal = pty.fork()
if pid == 0:
    # A shell's background job ignores the interrupt; a run in a terminal does not.
    signal.signal(signal.SIGINT, signal.SIG_DFL)
    os.execv(sys.argv[1], [sys.argv[1], "UDID-1", "integration_test/journeys_test.dart"])
end = time.time() + 20
while not os.path.exists(case + "/children") and time.time() < end:
    time.sleep(0.2)
time.sleep(1)
os.write(terminal, b"\x03")
code, end = "still running", time.time() + 20
while time.time() < end:
    done, status = os.waitpid(pid, os.WNOHANG)
    if done:
        code = os.waitstatus_to_exitcode(status)
        break
    time.sleep(0.2)
with open(case + "/code", "w") as f:
    f.write(f"{code}\n")
TERMINAL
wait

failed=0
check() { # check <case> <what> <command...>
  here="$work/$1"
  local what="$1: $2"; shift 2
  if "$@"; then echo "ok   $what"; else echo "FAIL $what"; sed 's/^/     | /' "$here/out"; failed=1; fi
}
ran() { [ "$(cat "$here/runs")" = "$1" ]; }
exited() { [ "$(cat "$here/code")" = "$1" ]; }
said() { grep -q -- "$1" "$here/out"; }
called() { grep -q -- "$1" "$here/calls"; }
not() { ! "$@"; }
nothing_left() {
  local pid
  [ -s "$here/children" ] || return 1
  while read -r pid; do if kill -0 "$pid" 2>/dev/null; then return 1; fi; done < "$here/children"
}

check pass "exit 0" exited 0
check pass "one run" ran 1
check pass "the arguments reach flutter" called "flutter test integration_test/journeys_test.dart --dart-define=A=b -d UDID-1"
check pass "the simulator is left alone" not called shutdown

check slow "a test that began may end after the start limit" exited 0
check slow "one run" ran 1

check fail "a test that began and failed after the start limit: flutter's exit code" exited 79
check fail "never run again" ran 1

check nolaunch "ended by itself before a test: flutter's exit code" exited 79
check nolaunch "never run again" ran 1

check again "no test began: the second run decides" exited 0
check again "two runs" ran 2
check again "the simulator is shut down" called "simctl shutdown UDID-1"
check again "the simulator is started" called "simctl bootstatus UDID-1 -b"
check again "a warning on the run's page" said "::warning::"
check again "the app's log is shown" said "Dart VM service is listening"
check again "nothing is left" nothing_left

check againfail "the second run's failure stands: flutter's exit code" exited 79
check againfail "two runs" ran 2

check twice "no test began twice: failure" exited 1
check twice "no third run" ran 2
check twice "an error on the run's page" said "::error::No journey began"
check twice "nothing is left" nothing_left

check missed "the app is launched again with its arguments" \
  called "simctl launch --terminate-running-process UDID-1 uz.lookly.app --enable-dart-profiling --verify-entry-points"
check missed "another simulator's app is not looked at" not called "lsof -nP -a -p 1 -iTCP"
check missed "the run goes on" exited 0
check missed "one run" ran 1
check missed "a warning on the run's page" said "::warning::Flutter missed"
check missed "nothing is left" nothing_left

check connected "an app that Flutter talks to is looked at" called lsof
check connected "and left alone" not called "simctl launch"
check connected "exit 0" exited 0

check stubborn "a run that ignores being asked to stop is ended" nothing_left
check stubborn "the second run decides" exited 0

check lastmoment "a test that failed while the run was stopped: failure" exited 1
check lastmoment "never run again" ran 1

check nobuild "a build that never ends: failure" exited 1
check nobuild "never run again" ran 1
check nobuild "the reason" said "::error::The app was not built"
check nobuild "nothing is left" nothing_left

check stuck "a simulator that does not answer: failure" exited 1
check stuck "no second run" ran 1
check stuck "the command that did not answer is named" said "no answer in 4 s: xcrun simctl list devices"
check stuck "nothing is left" nothing_left

check stayson "a simulator that does not go off: failure" exited 1
check stayson "no second run" ran 1

check interrupted "its exit code" exited 130
check interrupted "nothing is left" nothing_left
check ctrlc "its exit code" exited 130
check ctrlc "nothing is left" nothing_left

exit "$failed"
