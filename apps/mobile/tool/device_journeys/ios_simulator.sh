#!/usr/bin/env bash
# Runs the device journeys on a booted iPhone simulator, as CI's journeys-ios
# job does (docs/plan/M6.md).
#
#   tool/device_journeys/ios_simulator.sh <simulator udid> <flutter test arguments>
#
# Flutter starts reading the simulator's log and, without waiting for the
# reader, launches the app; then it waits, with no time limit, for the log line
# in which the app names its VM service. On a saturated Mac that line can be
# written before the reader is attached, and `flutter test` then waits forever
# with no test begun. So a run in which no test has begun START_LIMIT seconds
# after the build is stopped, and run once more on a restarted simulator.
# Only then: once a test has begun, or when flutter ends by itself, the result
# stands, whatever it is. A failed journey is never run again.
set -euo pipefail

udid="${1:?the udid of a booted simulator}"
shift
# Seconds. In CI builds took up to 11 minutes, and the first test, the wait for
# a responsive server, began up to 4 minutes after the build.
build_limit="${BUILD_LIMIT:-1200}"
start_limit="${START_LIMIT:-420}"
command_limit="${COMMAND_LIMIT:-240}"
poll="${POLL:-5}"

work="$(mktemp -d "${TMPDIR:-/tmp}/ios-journeys.XXXXXX")"
group="" # the process group that runs now
# Each background job gets its own process group, so that a run is stopped with
# everything it started (dart, xcodebuild, simctl).
set -m

stop_group() {
  [ -n "$group" ] || return 0
  kill -TERM -- "-$group" 2>/dev/null || true
  local i
  for i in 1 2 3 4 5; do
    kill -0 -- "-$group" 2>/dev/null || break
    [ "$i" = 5 ] || sleep 1
  done
  kill -KILL -- "-$group" 2>/dev/null || true
  wait "$group" 2>/dev/null || true
  group=""
}
trap 'stop_group; rm -rf "$work"' EXIT
trap 'exit 130' INT TERM

# In the background, so that Ctrl-C reaches this script: with `set -m` a
# foreground sleep would take the terminal, and the interrupt, for itself.
pause() {
  sleep "$1" &
  wait "$!"
}

limited() { # limited <command...>: fails when it takes over command_limit
  "$@" &
  group=$!
  local end=$((SECONDS + command_limit)) code=0
  while kill -0 "$group" 2>/dev/null; do
    if [ "$SECONDS" -ge "$end" ]; then
      echo "no answer in $command_limit s: $*" >&2
      stop_group
      return 1
    fi
    pause 1
  done
  wait "$group" || code=$?
  group=""
  return "$code"
}

# Whether a test has begun: the JSON report names each test as it starts (the
# loading of the file is one too, and starts before the build). The readable
# report prints a test only when it has ended.
begun() {
  grep -E '"type":"testStart"' "$work/events.json" 2>/dev/null | grep -qv '"name":"loading ' ||
    grep -qE '✅|❌' "$work/run.log"
}

# Runs the journeys. Returns flutter's exit code, 200 when no test began in
# time after the build, 201 when the build did not end in time.
journeys() {
  local built="" code=0 late="" started=$SECONDS
  # tee ignores the TERM of stop_group: it writes down what flutter still says.
  : > "$work/run.log"
  : > "$work/events.json"
  (flutter test "$@" -d "$udid" --reporter github --file-reporter "json:$work/events.json" 2>&1 |
    (trap '' TERM; exec tee "$work/run.log")) &
  group=$!
  while kill -0 "$group" 2>/dev/null; do
    if begun; then break; fi
    if [ -z "$built" ] && grep -q 'Xcode build done' "$work/run.log"; then built=$SECONDS; fi
    if [ -n "$built" ] && [ $((SECONDS - built)) -ge "$start_limit" ]; then late=200; fi
    if [ -z "$built" ] && [ $((SECONDS - started)) -ge "$build_limit" ]; then late=201; fi
    if [ -n "$late" ]; then
      echo "Still running, with no test begun:"
      # shellcheck disable=SC2009 # pgrep prints no start time
      ps -A -o pid,etime,command | grep -E 'simctl|flutter_tools' | grep -v grep || true
      # Stopped before anything else is looked at: a test that began meanwhile
      # could fail unseen. One that failed while it was stopped still counts.
      stop_group
      if grep -q '❌' "$work/run.log"; then return 1; fi
      return "$late"
    fi
    pause "$poll"
  done
  wait "$group" || code=$?
  group=""
  return "$code"
}

# What the simulator holds after a run in which no test began. The app's line
# in the log means that the app did start and only Flutter missed it.
show_state() {
  echo "::group::The simulator after a run in which no test began"
  uptime || true
  limited xcrun simctl spawn "$udid" log show --last 15m --style compact \
    --predicate 'eventMessage CONTAINS "VM service is listening"' || true
  echo "::endgroup::"
}

# Fails when the simulator is not off in the end: bootstatus would answer at
# once for one that never went down.
restart() {
  limited xcrun simctl shutdown "$udid" || true
  limited xcrun simctl list devices > "$work/devices" || return 1
  if ! grep -F "$udid" "$work/devices" | grep -q '(Shutdown)'; then return 1; fi
  limited xcrun simctl bootstatus "$udid" -b
}

code=0
journeys "$@" || code=$?
if [ "$code" = 200 ]; then
  show_state
  echo "::warning::No journey began within $start_limit s of the build; running them once more on a restarted simulator"
  if ! restart; then
    echo "::error::The simulator did not restart"
    exit 1
  fi
  code=0
  journeys "$@" || code=$?
  if [ "$code" = 200 ]; then
    show_state
    echo "::error::No journey began within $start_limit s of the build, twice"
    exit 1
  fi
fi
if [ "$code" = 201 ]; then
  echo "::error::The app was not built within $build_limit s"
  exit 1
fi
exit "$code"
