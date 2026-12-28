#!/usr/bin/env bash
# Tests of tool/gradle_retry.sh with a build that only plays the answers of
# $T/answers, one a line: no Gradle, no network, no waiting.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
T=$(mktemp -d)
export T GRADLE_USER_HOME="$T/gradle"
trap 'rm -rf "$T"' EXIT
mkdir "$T/fake"
cat >"$T/fake/build" <<'E2'
#!/usr/bin/env bash
mode=online
for f in "$GRADLE_USER_HOME"/init.d/*; do
  [[ -f $f ]] && grep -q 'startParameter.offline = true' "$f" && mode=offline
done
printf '%s' "$mode" >>"$T/calls"
printf ' [%s]' "$@" >>"$T/calls"
echo >>"$T/calls"
answer=$(head -n 1 "$T/answers")
sed -i 1d "$T/answers"
[[ $answer != ok ]] || exit 0
# As Flutter does: what went wrong goes to standard error.
printf '%b\n' "$answer" >&2
exit 1
E2
# shellcheck disable=SC2016 # the fake expands them
printf '#!/bin/sh\necho "sleep $1" >>"$T/calls"\n' >"$T/fake/sleep"
chmod 755 "$T"/fake/*

limit='   > Could not HEAD '\''https://repo.maven.apache.org/x.jar'\''. Received status code 429 from server: Too Many Requests'
hidden="Plugin [id: 'org.jetbrains.kotlin.android', version: '2.4.0', apply: false] was not found in any of the following sources:"
disabled='      > Repository Google is disabled due to earlier error below:'
flutter='[!] Gradle threw an error while downloading artifacts from the network.'
uncached='   > No cached version of io.flutter:x:1 available for offline mode.'
ndk="> NDK not configured. Download it with SDK manager. Preferred NDK version is '28.2.13676358'."
cmake="> [CXX1300] CMake '3.22.1' was not found in SDK, PATH, or by cmake.dir property."
broken="lib/main.dart:1:1: Error: Expected ';' after this."
built='\xe2\x9c\x93 Built build/app/outputs/flutter-apk/app-debug.apk'
passed=0 failed=0
expect() { # expect <what> <exit status> <calls, separated by commas> <answers...>
  local what=$1 status=$2 calls=$3 got=0
  shift 3
  printf '%s\n' "$@" >"$T/answers"
  : >"$T/calls"
  PATH="$T/fake:$PATH" "$here/gradle_retry.sh" build 'an argument' >"$T/out" 2>&1 || got=$?
  if [[ $got == "$status" && $(sed 's/ \[an argument\]$//' "$T/calls" | paste -sd,) == "$calls" ]] &&
    [[ -z $(ls -A "$GRADLE_USER_HOME/init.d" 2>/dev/null) ]] && { [[ $1 == ok ]] || grep -qF -- "${1%%\\n*}" "$T/out"; }; then
    passed=$((passed + 1))
    echo "PASS  $what"
  else
    failed=$((failed + 1))
    echo "FAIL  $what: status $got, calls $(paste -sd, "$T/calls")"
    sed 's/^/      /' "$T/out"
  fi
}
expect "a build that passes runs once" 0 online ok
expect "a build that is wrong is not tried again" 1 online "$broken"
expect "rate-limited: the cache alone is enough" 0 online,offline "$limit" ok
expect "a rate limit Gradle calls a missing plugin" 0 online,offline "$hidden" ok
expect "a refused download Gradle names no more" 0 online,offline "$disabled" ok
expect "a rate limit only Flutter names" 0 online,offline "$flutter" ok
expect "not all in the cache: online again after a pause" 0 "online,offline,sleep 60,online" "$limit" "$uncached" ok
expect "the NDK is not there yet: online again after a pause" 0 "online,offline,sleep 60,online" "$limit" "$ndk" ok
expect "CMake is not there yet: online again after a pause" 0 "online,offline,sleep 60,online" "$limit" "$cmake" ok
expect "Gradle itself is not in the cache: online again after a pause" 0 "online,offline,sleep 60,online" "$flutter" "$flutter" ok
expect "wrong code found offline is not tried again" 1 online,offline "$limit" "$broken"
expect "wrong code found on the second try online" 1 "online,offline,sleep 60,online" "$limit" "$uncached" "$broken"
expect "a plugin that is not in the cache: online again after a pause" 0 "online,offline,sleep 60,online" "$hidden" "$hidden" ok
# Flutter tries Gradle a second time by itself; the first try's message stays.
expect "a journey that fails after the app was built is not tried again" 1 online "$flutter\\n$built\\nSome tests failed."
expect "... nor after it was built offline" 1 online,offline "$limit" "$uncached\\n$built\\nSome tests failed."
expect "three times without the network is the end" 1 \
  "online,offline,sleep 60,online,offline,sleep 120,online,offline" \
  "$limit" "$uncached" "$limit" "$uncached" "$limit" "$uncached"
echo
echo "gradle_retry_test: $passed passed, $failed failed"
[[ $failed == 0 ]]
