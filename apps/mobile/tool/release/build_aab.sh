#!/usr/bin/env bash
# The App Bundle for Google Play, signed with the upload key, built and checked
# (docs/release/android-release.md). GitHub runs it in the workflow "Release
# Android"; build_aab_test.sh runs it in CI with a key made for that run alone.
#   build_aab.sh check <domain>    the signing key is there, opens and is the pinned one
#   build_aab.sh build <domain>    the same, then the bundle for the server https://<domain>
# Without a complete, right key nothing is built: there is no unsigned bundle.
# Environment: two GitHub secrets, never printed or passed as arguments (which
# other users' processes can read),
#   ANDROID_UPLOAD_KEYSTORE_BASE64    the keystore file, in base64
#   ANDROID_UPLOAD_KEYSTORE_PASSWORD  its password (the key's too)
# and two variables that are not secret,
#   ANDROID_UPLOAD_KEY_ALIAS          the key's name in the keystore
#   ANDROID_UPLOAD_CERT_SHA256        the SHA-256 fingerprint of the key's certificate,
#                                     as Google Play shows it: another key is refused
# OUT_DIR (default build/play) gets the bundle, its sha256 and R8's mapping.txt.
set -euo pipefail
umask 077
export LC_ALL=C
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
app=$(cd "$here/../.." && pwd)
key_properties=$app/android/key.properties
fail() {
  echo "::error::$*" >&2
  exit 1
}

mode=${1:-} domain=${2:-}
[[ $# -eq 2 && $mode =~ ^(check|build)$ ]] || fail "usage: build_aab.sh check|build <domain>"
# The app refuses any other address only when it starts, on the phone.
[[ $domain =~ ^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$ && ! $domain =~ \.(local|localhost|internal|test|invalid)$ ]] ||
  fail "The production server '$domain' is not a public domain name such as app.example.com (no https://, no path)."

missing=()
for name in ANDROID_UPLOAD_KEYSTORE_BASE64 ANDROID_UPLOAD_KEYSTORE_PASSWORD ANDROID_UPLOAD_KEY_ALIAS ANDROID_UPLOAD_CERT_SHA256; do
  [[ -n ${!name:-} ]] || missing+=("$name")
done
((${#missing[@]} == 0)) ||
  fail "The signing key is not set up, so nothing was built. Missing: ${missing[*]} (docs/release/android-release.md)."
pinned=${ANDROID_UPLOAD_CERT_SHA256//[: ]/}
pinned=${pinned^^}
[[ $pinned =~ ^[0-9A-F]{64}$ ]] || fail "ANDROID_UPLOAD_CERT_SHA256 is not a SHA-256 fingerprint (64 characters 0-9 and A-F, with or without colons)."
# Someone's own signing settings are never overwritten or removed.
[[ ! -e $key_properties ]] || fail "android/key.properties already exists; build with it directly, or move it away."

work=$(mktemp -d) # the key's
tools=$(mktemp -d)
cleanup() { rm -rf "$work" "$tools" "$key_properties"; }
trap cleanup EXIT
trap 'exit 130' INT TERM
keystore=$work/upload.keystore
base64 --decode --ignore-garbage <<<"$ANDROID_UPLOAD_KEYSTORE_BASE64" >"$keystore" 2>/dev/null ||
  fail "ANDROID_UPLOAD_KEYSTORE_BASE64 is not base64."

# A certificate request can be made only with the private key itself, so this
# proves that the password opens the key too, not only the keystore's list.
key_args=(-keystore "$keystore" -alias "$ANDROID_UPLOAD_KEY_ALIAS" -storepass:env ANDROID_UPLOAD_KEYSTORE_PASSWORD)
keytool -certreq "${key_args[@]}" -keypass:env ANDROID_UPLOAD_KEYSTORE_PASSWORD >/dev/null 2>&1 ||
  fail "The upload key does not open: the keystore, its password or the key's alias is wrong, or the key has a password of its own (it must be the keystore's)."
keytool -exportcert -rfc "${key_args[@]}" 2>/dev/null >"$work/cert.pem" || fail "The upload key's certificate could not be read."
cert() { openssl x509 -in "$work/cert.pem" -noout "$@"; }
[[ $(cert -subject) != *"Android Debug"* ]] || fail "This is Android's debug key, which everyone has; Google Play refuses it."
fingerprint=$(cert -fingerprint -sha256)
fingerprint=${fingerprint#*=}
[[ ${fingerprint//:/} == "$pinned" ]] ||
  fail "The key is not the one in ANDROID_UPLOAD_CERT_SHA256: its fingerprint is $fingerprint."
bits=$(cert -pubkey | openssl pkey -pubin -noout -text | sed -nE '1s/.*\(([0-9]+) bit\).*/\1/p')
[[ $(cert -text) == *"Public Key Algorithm: rsaEncryption"* && $bits -ge 2048 ]] || fail "Google Play takes an RSA upload key of 2048 bits or more."
# Google Play's rule for a key: valid until after 22 October 2033.
cert -checkend "$(($(date -d 2033-10-23T00:00:00Z +%s) - $(date +%s)))" >/dev/null ||
  fail "The key's certificate ends before 23 October 2033, which Google Play does not take."
echo "The upload key opens; its certificate is the pinned one: $fingerprint"
[[ $mode == build ]] || exit 0

# Java reads .properties with escapes (a backslash, a space at the start, a letter
# outside Latin-1): every character is written as its code, so any password works.
KEYSTORE=$keystore python3 -I - >"$key_properties" <<'PY'
import os
password = os.environ["ANDROID_UPLOAD_KEYSTORE_PASSWORD"]
for name, value in {"storeFile": os.environ["KEYSTORE"], "storePassword": password,
                    "keyAlias": os.environ["ANDROID_UPLOAD_KEY_ALIAS"], "keyPassword": password}.items():
    units = value.encode("utf-16-be")
    print(name + "=" + "".join(f"\\u{units[i]:02x}{units[i + 1]:02x}" for i in range(0, len(units), 2)))
PY
# Gradle reads the key from that file; no build tool gets it handed over by accident.
# This is tidiness, not a wall: a hostile Gradle plugin runs as the same user and
# could read the file (android-release.md, "The signing key").
unset ANDROID_UPLOAD_KEYSTORE_BASE64 ANDROID_UPLOAD_KEYSTORE_PASSWORD ANDROID_UPLOAD_KEY_ALIAS

# Fetched now: a failed download must not cost a finished build.
if [[ -z ${BUNDLETOOL_JAR:-} ]]; then
  export BUNDLETOOL_JAR=$tools/bundletool.jar
  python3 -I "$here/verify_aab.py" --fetch-bundletool "$BUNDLETOOL_JAR"
fi

cd "$app"
bundle=build/app/outputs/bundle/release/app-release.aab
mapping=build/app/outputs/mapping/release/mapping.txt
# Never an earlier build's.
rm -f "$bundle" "$mapping"
tool/gradle_retry.sh flutter build appbundle --release \
  --dart-define=ATLAS_ENV=production --dart-define="ATLAS_API_BASE_URL=https://$domain"
rm -rf "$work" "$key_properties"
[[ -f $bundle && -f $mapping ]] || fail "The build left no bundle or no R8 mapping."

python3 -I "$here/verify_aab.py" "$bundle" --cert-sha256 "$pinned" --server "https://$domain"
version=$(sed -nE 's/^version: *([0-9.]+\+[0-9]+) *$/\1/p' pubspec.yaml)
out=${OUT_DIR:-build/play}
name=lookly-$version.aab
umask 022
mkdir -p "$out"
cp "$bundle" "$out/$name"
cp "$mapping" "$out/lookly-$version-mapping.txt"
(cd "$out" && sha256sum "$name" | tee "$name.sha256")
