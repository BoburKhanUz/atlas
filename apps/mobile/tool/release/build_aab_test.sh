#!/usr/bin/env bash
# Tests of build_aab.sh and verify_aab.py with a signing key made here for this
# run alone and thrown away with it; it is not Lookly's upload key, and no secret
# is needed. In CI (job android-release); locally with the Android SDK, about ten
# minutes:
#   apps/mobile$ tool/release/build_aab_test.sh            everything, one real build
#   apps/mobile$ tool/release/build_aab_test.sh refusals   only what is refused before a build
# The bundle it makes is never published: it talks to api.example.com.
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
app=$(cd "$here/../.." && pwd)
key_properties=$app/android/key.properties
[[ ! -e $key_properties ]] || { echo "android/key.properties exists; refusing to touch a real signing config" >&2; exit 2; }
T=$(mktemp -d)
trap 'rm -rf "$T" "$key_properties"' EXIT
passed=0 failed=0
report() { # report <what> <0 if it held>
  if [[ $2 == 0 ]]; then
    passed=$((passed + 1)); echo "ok:   $1"
  else
    failed=$((failed + 1)); echo "FAIL: $1"; sed 's/^/      /' "$T/out" | tail -n 25
  fi
}

# Characters that shells, Java's .properties and base64 tools trip over.
# shellcheck disable=SC2089 # the quotes are the password's own
PASS=" #!\\u0041=:'\"\$x $(openssl rand -hex 12)"
# shellcheck disable=SC2090
export PASS
make_key() { # make_key <file> <alias> [keytool options...]
  local file=$1 alias=$2
  shift 2
  keytool -genkeypair -storetype PKCS12 -keystore "$file" -alias "$alias" -storepass:env PASS -keypass:env PASS \
    -dname "${NAME:-CN=Lookly CI key thrown away after the run NOT FOR RELEASE}" "$@" >"$T/out" 2>&1 ||
    { cat "$T/out"; exit 1; }
}
fingerprint() { # fingerprint <file> <alias>
  keytool -list -v -keystore "$1" -alias "$2" -storepass:env PASS 2>/dev/null | sed -nE 's/^.*SHA256: ([0-9A-F:]{95})$/\1/p'
}
rsa=(-keyalg RSA -keysize 2048)
make_key "$T/key.p12" upload "${rsa[@]}" -validity 10000
make_key "$T/other.p12" upload "${rsa[@]}" -validity 10000
make_key "$T/short.p12" upload "${rsa[@]}" -validity 365
make_key "$T/ec.p12" upload -keyalg EC -groupname secp256r1 -validity 10000
NAME='C=US, O=Android, CN=Android Debug' make_key "$T/debug.p12" androiddebugkey "${rsa[@]}" -validity 10000
print=$(fingerprint "$T/key.p12" upload)

# with <file> <alias> <fingerprint> <command...>: the command as GitHub would run it
with() {
  local file=$1 alias=$2 cert=$3
  shift 3
  ANDROID_UPLOAD_KEYSTORE_BASE64=$(base64 "$file") ANDROID_UPLOAD_KEYSTORE_PASSWORD=$PASS \
    ANDROID_UPLOAD_KEY_ALIAS=$alias ANDROID_UPLOAD_CERT_SHA256=$cert "$@"
}
build=$here/build_aab.sh

# In the refusals `flutter` only notes that it was called: it must not be.
mkdir "$T/fake" "$T/tmp"
printf '#!/bin/sh\necho called >>"%s"\nexit 1\n' "$T/flutter-called" >"$T/fake/flutter"
chmod 755 "$T/fake/flutter"
# refuses <what> <message> <command...>
refuses() {
  local what=$1 message=$2 held=0
  shift 2
  rm -f "$T/flutter-called"
  if TMPDIR=$T/tmp PATH="$T/fake:$PATH" "$@" >"$T/out" 2>&1; then held=1; fi
  grep -qF -- "$message" "$T/out" || held=1
  ! grep -qF -- "${PASS: -24}" "$T/out" || { held=1; echo "the password was printed" >>"$T/out"; }
  [[ ! -e $T/flutter-called ]] || { held=1; echo "a build was started" >>"$T/out"; }
  [[ -z $(ls -A "$T/tmp") && ! -e $key_properties ]] || { held=1; echo "the key was left behind" >>"$T/out"; }
  report "$what" "$held"
}

refuses 'no signing key: nothing is built, every missing name is told' \
  'Missing: ANDROID_UPLOAD_KEYSTORE_BASE64 ANDROID_UPLOAD_KEYSTORE_PASSWORD ANDROID_UPLOAD_KEY_ALIAS ANDROID_UPLOAD_CERT_SHA256' \
  "$build" build api.example.com
for name in ANDROID_UPLOAD_KEYSTORE_BASE64 ANDROID_UPLOAD_KEYSTORE_PASSWORD ANDROID_UPLOAD_KEY_ALIAS ANDROID_UPLOAD_CERT_SHA256; do
  refuses "without $name" "Missing: $name (" with "$T/key.p12" upload "$print" env "$name=" "$build" build api.example.com
done
refuses 'a fingerprint that is none' 'is not a SHA-256 fingerprint' with "$T/key.p12" upload "${print%:*}" "$build" build api.example.com
refuses 'another key than the pinned one' 'The key is not the one' with "$T/other.p12" upload "$print" "$build" build api.example.com
refuses 'a wrong password' 'The upload key does not open' \
  with "$T/key.p12" upload "$print" env ANDROID_UPLOAD_KEYSTORE_PASSWORD=wrong-password "$build" build api.example.com
refuses 'a wrong alias' 'The upload key does not open' with "$T/key.p12" nobody "$print" "$build" build api.example.com
refuses 'a file that is no keystore' 'The upload key does not open' with "$build" upload "$print" "$build" build api.example.com
refuses "Android's debug key" "Android's debug key" \
  with "$T/debug.p12" androiddebugkey "$(fingerprint "$T/debug.p12" androiddebugkey)" "$build" build api.example.com
refuses 'a key that ends too early for Google Play' 'ends before 23 October 2033' \
  with "$T/short.p12" upload "$(fingerprint "$T/short.p12" upload)" "$build" build api.example.com
refuses 'a key that is not RSA' 'takes an RSA upload key' with "$T/ec.p12" upload "$(fingerprint "$T/ec.p12" upload)" "$build" build api.example.com
for domain in https://lookly.uz lookly.uz/api localhost 10.0.2.2 backend.local 'lookly.uz --debug' ''; do
  refuses "the server '$domain'" 'is not a public domain name' with "$T/key.p12" upload "$print" "$build" build "$domain"
done

with "$T/key.p12" upload "$print" "$build" key >"$T/out" 2>&1 && held=0 || held=1
grep -qF "$print" "$T/out" && [[ ! -e $key_properties ]] || held=1
report 'the right key passes, whatever characters its password has' "$held"
# The fingerprint as Google Play shows it, or as other tools print it.
plain=${print//:/}
with "$T/key.p12" upload "${plain,,}" "$build" key >"$T/out" 2>&1 && held=0 || held=1
report 'the fingerprint without colons and in small letters' "$held"

echo 'storeFile=mine' >"$key_properties"
with "$T/key.p12" upload "$print" "$build" build api.example.com >"$T/out" 2>&1 && held=1 || held=0
grep -qF 'already exists' "$T/out" && [[ $(cat "$key_properties") == storeFile=mine ]] || held=1
report "someone's own key.properties is neither used nor touched" "$held"
rm -f "$key_properties"

finish() {
  echo "build_aab_test: $passed passed, $failed failed"
  [[ $failed == 0 ]]
  exit
}
[[ ${1:-} != refusals ]] || finish

# --- One real build ---------------------------------------------------------
mkdir "$T/out-dir"
with "$T/key.p12" upload "$print" env OUT_DIR="$T/out-dir" "$build" build api.example.com 2>&1 | tee "$T/out" && held=0 || held=1
report 'the bundle is built, signed and checked' "$held"
[[ $held == 0 ]] || finish
aab=$(ls "$T"/out-dir/*.aab)
[[ ! -e $key_properties && -s $(ls "$T"/out-dir/*-mapping.txt) ]] && (cd "$T/out-dir" && sha256sum --quiet -c ./*.sha256) && held=0 || held=1
report 'the key is gone; the bundle, its sha256 and the mapping are there' "$held"
! grep -qF -- "${PASS: -24}" "$T/out" && held=0 || held=1
report "the build's output does not hold the password" "$held"

# --- The check finds what is wrong with a bundle -----------------------------
verify=(python3 -I "$here/verify_aab.py")
sign() { # sign <bundle> [keystore]
  jarsigner -keystore "${2:-$T/key.p12}" -storepass:env PASS -sigalg SHA256withRSA -digestalg SHA-256 "$1" upload >/dev/null 2>&1
}
# change <bundle> <python that changes files, a dict of path to bytes>
change() {
  python3 -I - "$aab" "$1" "$2" <<'PY'
import sys, zipfile
source, target, code = sys.argv[1:]
with zipfile.ZipFile(source) as z:
    files = {n: z.read(n) for n in z.namelist()}
unsigned = lambda: [files.pop(n) for n in list(files) if n.startswith("META-INF/") and n.endswith((".SF", ".RSA", ".MF"))]
exec(code)
with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED, compresslevel=1) as z:
    for n, data in files.items():
        z.writestr(n, data)
PY
}
# finds <what> <the check's line> <bundle> [options that replace the right ones]
finds() {
  local what=$1 line=$2 bundle=$3
  shift 3
  "${verify[@]}" "$bundle" --cert-sha256 "$print" --server https://api.example.com "$@" >"$T/out" 2>&1 && held=1 || held=0
  grep -qF "FAIL: $line" "$T/out" || held=1
  report "$what" "$held"
}
finds 'the bundle of another server' "the app's code names the server" "$aab" --server https://lookly.example.com
finds 'the bundle of another key' 'signed once, by the key' "$aab" --cert-sha256 "$(fingerprint "$T/other.p12" upload)"

change "$T/changed.aab" 'files["base/assets/flutter_assets/AssetManifest.bin"] += b"x"'
finds 'a file changed after the signing' 'every file in the bundle is signed' "$T/changed.aab"
change "$T/added.aab" 'files["base/assets/added.txt"] = b"x"'
finds 'a file added after the signing' 'every file in the bundle is signed' "$T/added.aab"
change "$T/unsigned.aab" 'unsigned()'
finds 'a bundle that is not signed' 'every file in the bundle is signed' "$T/unsigned.aab"
cp "$T/unsigned.aab" "$T/other.aab"
sign "$T/other.aab" "$T/other.p12"
finds 'a bundle signed again by another key' 'signed once, by the key' "$T/other.aab"

change "$T/abi.aab" 'unsigned(); [files.pop(n) for n in list(files) if n.startswith("base/lib/arm64-v8a/")]'
sign "$T/abi.aab"
finds 'a bundle without the code for most phones' 'native code for' "$T/abi.aab"
# The first loaded part's alignment (a program header of type 1), set to 4 KB.
change "$T/pages.aab" 'unsigned()
import struct
name = "base/lib/arm64-v8a/libapp.so"
data = bytearray(files[name])
start, = struct.unpack_from("<Q", data, 32)
at = next(start + i * 56 for i in range(20) if struct.unpack_from("<I", data, start + i * 56)[0] == 1)
struct.pack_into("<Q", data, at + 48, 4096)
files[name] = bytes(data)'
sign "$T/pages.aab"
finds 'a library for 4 KB pages only' '64-bit libraries load in 16 KB pages; not base/lib/arm64-v8a/libapp.so' "$T/pages.aab"
finish
