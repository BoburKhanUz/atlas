#!/usr/bin/env bash
# For CI: runs a build that calls Gradle, and again only when Gradle could not
# download; any other failure ends it at once, and so does any failure after the
# app was built (a journey that failed is never tried again).
#   tool/gradle_retry.sh flutter build apk --debug
# Maven Central limits how much a runner may ask (HTTP 429), and Gradle asks even
# with a full cache: that a file does not exist (every plugin marker has no jar)
# it remembers for 24 hours only, and CI's cache is older. So after such a
# failure the build first runs offline, where Gradle takes its cache as it is;
# only what is not cached needs another try online, after a pause.
# Tests: tool/gradle_retry_test.sh.
set -euo pipefail

log=$(mktemp)
init_d=${GRADLE_USER_HOME:-$HOME/.gradle}/init.d
offline_script=$init_d/lookly-ci-offline.gradle
trap 'rm -f "$log" "$offline_script"' EXIT
# Flutter passes no --offline on to Gradle, so an init script sets it.
run() { "$@" 2>&1 | tee "$log"; }
# All seen when a download was refused; the third is all Gradle says of a plugin.
no_network='Too Many Requests|is disabled due to earlier error|was not found in any of the following sources|error while downloading artifacts from the network'
# What an offline run says when something is not in the cache: Gradle's own word,
# the same as above for a plugin and for Gradle itself, and the NDK and CMake,
# which Gradle fetches while it builds, but only online.
not_cached="$no_network|available for offline mode|NDK not configured|CMake .* was not found in SDK"
# Flutter's line once Gradle has succeeded. An earlier message may still be in the
# log then: Flutter itself runs Gradle a second time after a network error.
built='Built build/'
failed_with() { ! grep -qF "$built" "$log" && grep -qE "$1" "$log"; }

for attempt in 1 2 3; do
  if run "$@"; then exit 0; fi
  failed_with "$no_network" || exit 1
  echo "::warning::Gradle could not download (attempt $attempt of 3); trying with the cache alone"
  mkdir -p "$init_d"
  echo 'gradle.startParameter.offline = true' >"$offline_script"
  if run "$@"; then exit 0; fi
  rm -f "$offline_script"
  failed_with "$not_cached" || exit 1
  if ((attempt < 3)); then
    echo "::warning::Not everything is in Gradle's cache; online again in $((attempt * 60)) s"
    sleep "$((attempt * 60))"
  fi
done
exit 1
