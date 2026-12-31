#!/usr/bin/env bash
# Runs the device journeys on a booted iPhone simulator, as CI's journeys-ios
# job does (docs/plan/M6.md).
#
#   tool/device_journeys/ios_simulator.sh <simulator udid> <flutter test arguments>
#
# Flutter starts reading the simulator's log and, without waiting for the
# reader, launches the app; then it waits, with no time limit, for the log line
# in which the app names its VM service. On a saturated Mac the app writes that
# line before the reader hears anything (seen in CI on 2026-12-31: written, and
# missed, twice in one run), and `flutter test` waits forever with no test
# begun. So:
# - an app that has listened for HEARD_LIMIT seconds with nobody connected is
#   launched again, up to three times: it writes its line again, now that the
#   reader is there;
# - a run in which no test has begun START_LIMIT seconds after the build is
#   stopped, and run once more on a restarted simulator.
# Both only while no test has begun. Once one has, or when flutter ends by
# itself, the result stands, whatever it is: a failed journey is never run
# again.
set -euo pipefail

udid="${1:?the udid of a booted simulator}"
shift
# Seconds. In CI builds took up to 11 minutes, and the first test, the wait for
# a responsive server, began up to 4 minutes after the build.
build_limit="${BUILD_LIMIT:-1200}"
start_limit="${START_LIMIT:-420}"
heard_limit="${HEARD_LIMIT:-60}"
command_limit="${COMMAND_LIMIT:-240}"
poll="${POLL:-5}"

work="$(mktemp -d "${TMPDIR:-/tmp}/ios-journeys.XXXXXX")"
group=""         # the process group of the journeys that run now
command_group="" # and of a command that `limited` runs
# Each background job gets its own process group, so that a run is stopped with
# everything it started (dart, xcodebuild, simctl).
set -m

stop_group() { # stop_group <process group>
  [ -n "$1" ] || return 0
  kill -TERM -- "-$1" 2>/dev/null || true
  local i
  for i in 1 2 3 4 5; do
    kill -0 -- "-$1" 2>/dev/null || break
    [ "$i" = 5 ] || sleep 1
  done
  kill -KILL -- "-$1" 2>/dev/null || true
  wait "$1" 2>/dev/null || true
}
trap 'stop_group "$command_group"; stop_group "$group"; rm -rf "$work"' EXIT
trap 'exit 130' INT TERM

# In the background, so that Ctrl-C reaches this script: with `set -m` a
# foreground sleep would take the terminal, and the interrupt, for itself.
pause() {
  sleep "$1" &
  wait "$!"
}

limited() { # limited <command...>: fails when it takes over command_limit
  "$@" &
  command_group=$!
  local end=$((SECONDS + command_limit)) code=0
  while kill -0 "$command_group" 2>/dev/null; do
    if [ "$SECONDS" -ge "$end" ]; then
      echo "no answer in $command_limit s: $*" >&2
      stop_group "$command_group"
      command_group=""
      return 1
    fi
    pause 1
  done
  wait "$command_group" || code=$?
  command_group=""
  return "$code"
}

# Whether a test has begun: the JSON report names each test as it starts (the
# loading of the file is one too, and starts before the build). The readable
# report prints a test only when it has ended.
begun() {
  grep -E '"type":"testStart"' "$work/events.json" 2>/dev/null | grep -qv '"name":"loading ' ||
    grep -qE '✅|❌' "$work/run.log"
}

# Launches the app again, with the arguments Flutter gave it, when it has
# listened for heard_limit seconds and nobody is connected to it. A simulator's
# app is a process of the Mac, so ps and lsof see it; its path names the
# simulator, and another simulator's Flutter app is a Runner too. Only a clear
# answer counts (listening, no connection): an app that Flutter talks to is
# left alone. Both are shown when the app is first seen, so that a good run's
# log says as well what they look like on a Mac.
app_pid=""
app_seen=0
app_launches=0
launch_unheard_app() {
  local found pid arguments command_limit=$((command_limit < 60 ? command_limit : 60))
  # shellcheck disable=SC2009 # pgrep prints no arguments on a Mac
  found="$(ps -A -o pid=,command= | grep -F "/Devices/$udid/" | grep -E '/Runner\.app/Runner( |$)' | grep -v grep | head -n 1 || true)"
  read -r pid _ <<< "$found"
  if [ "$pid" != "$app_pid" ]; then
    app_pid="$pid"
    app_seen=$SECONDS
    if [ -n "$pid" ]; then
      echo "The app runs: $found"
      limited lsof -nP -a -p "$pid" -iTCP || true
    fi
  fi
  if [ -z "$pid" ] || [ $((SECONDS - app_seen)) -lt "$heard_limit" ] || [ "$app_launches" -ge 3 ]; then return 0; fi
  limited lsof -nP -a -p "$pid" -iTCP > "$work/connections" || return 0
  if ! grep -q '(LISTEN)' "$work/connections" || grep -q '(ESTABLISHED)' "$work/connections"; then return 0; fi
  if begun; then return 0; fi
  app_launches=$((app_launches + 1))
  echo "::warning::Flutter missed the app's start; launching the app again ($app_launches)"
  read -r -a arguments <<< "${found#*/Runner.app/Runner}"
  # The bundle id is the app's own (ios/Runner.xcodeproj).
  limited xcrun simctl launch --terminate-running-process "$udid" uz.lookly.app \
    ${arguments[@]+"${arguments[@]}"} || true
}

# Runs the journeys. Returns flutter's exit code, 200 when no test began in
# time after the build, 201 when the build did not end in time.
journeys() {
  local built="" code=0 late="" started=$SECONDS
  # tee ignores the TERM of stop_group: it writes down what flutter still says.
  app_pid=""
  app_launches=0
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
      stop_group "$group"
      group=""
      if grep -q '❌' "$work/run.log"; then return 1; fi
      return "$late"
    fi
    if [ -n "$built" ]; then launch_unheard_app; fi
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
