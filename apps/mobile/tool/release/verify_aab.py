#!/usr/bin/env python3
"""Checks a finished App Bundle before anyone uploads it to Google Play.

  python3 -I tool/release/verify_aab.py <app.aab> --cert-sha256 <fingerprint> --server https://<domain>
  python3 -I tool/release/verify_aab.py --fetch-bundletool <file.jar>   for BUNDLETOOL_JAR, before a long build

Everything is read from the bundle itself, not from the project's settings:
  - signature: whole, by one key, the one whose certificate has this fingerprint;
  - manifest: Lookly's id, the version of pubspec.yaml, the SDK levels, not
    debuggable, no backup, no plain http, exactly the permissions known here;
  - native code: every processor type, 16 KB memory pages (Google Play's rule for
    64-bit phones), the server's address inside;
  - R8 ran: the bundle carries its mapping.
The expected values are written out on purpose: a change of one is a decision
about the release (docs/release/android-release.md), not a side effect.
Needs Java and bundletool (downloaded by its pinned sha256, or BUNDLETOOL_JAR).
Tests: build_aab_test.sh.
"""
import argparse
import hashlib
import os
import re
import struct
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

APP_ID = "uz.lookly.app"
MIN_SDK, TARGET_SDK = "24", "36"
PERMISSIONS = {
    "android.permission.INTERNET",
    "android.permission.ACCESS_NETWORK_STATE",
    "android.permission.ACCESS_COARSE_LOCATION",
    "android.permission.RECEIVE_BOOT_COMPLETED",
    "android.permission.POST_NOTIFICATIONS",
    "android.permission.VIBRATE",
    "com.android.vending.BILLING",
    # AndroidX's own, held by no other app (receivers not open to others).
    APP_ID + ".DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION",
}
ABIS = {"arm64-v8a", "armeabi-v7a", "x86_64"}
PAGE_16K = 16384
BUNDLETOOL_URL = "https://github.com/google/bundletool/releases/download/1.18.3/bundletool-all-1.18.3.jar"
BUNDLETOOL_SHA256 = "a099cfa1543f55593bc2ed16a70a7c67fe54b1747bb7301f37fdfd6d91028e29"
ANDROID = "{http://schemas.android.com/apk/res/android}"
MOBILE = Path(__file__).resolve().parents[2]

problems: list[str] = []


def check(ok: bool, what: str) -> None:
    print(("ok:   " if ok else "FAIL: ") + what)
    if not ok:
        problems.append(what)


def run(*command: str) -> tuple[int, str]:
    env = {**os.environ, "LC_ALL": "C"}
    done = subprocess.run(command, capture_output=True, text=True, env=env, check=False)
    return done.returncode, done.stdout


def signature(bundle: str, fingerprint: str) -> None:
    english = ("-J-Duser.language=en", "-J-Duser.country=US")
    status, said = run("jarsigner", *english, "-verify", bundle)
    # jarsigner ends with 0 for a file that is not signed, or not wholly.
    whole = status == 0 and "jar verified." in said and "unsigned entries" not in said
    check(whole, "every file in the bundle is signed and unchanged")
    # jarsigner only warns, in newer versions, about a signed file taken out.
    with zipfile.ZipFile(bundle) as z:
        names = z.namelist()
        lines = z.read("META-INF/MANIFEST.MF") if "META-INF/MANIFEST.MF" in names else b""
    # A name longer than a line goes on in the next one, after a space, even
    # from the middle of a letter: joined first, read as text after.
    text = re.sub(rb"\r?\n ", b"", lines).replace(b"\r", b"").decode()
    listed = set(re.findall(r"^Name: (.+)$", text, re.M))
    gone = sorted(listed - set(names))
    check(bool(listed) and not gone, "no signed file was taken out" + "".join(f"; gone: {n}" for n in gone[:5]))
    _, said = run("keytool", *english, "-printcert", "-jarfile", bundle)
    signers = len(re.findall(r"^Signer #", said, re.M))
    found = [f.replace(":", "") for f in re.findall(r"SHA256: ([0-9A-F:]{95})", said)]
    check(signers == 1 and found == [fingerprint], f"signed once, by the key {fingerprint[:8]}...{fingerprint[-8:]}")


def fetch_bundletool(jar: Path) -> None:
    for wait in (5, 15, 30, None):
        try:
            with urllib.request.urlopen(BUNDLETOOL_URL, timeout=60) as answer:
                jar.write_bytes(answer.read())
            break
        except (OSError, urllib.error.URLError) as e:
            if wait is None:
                sys.exit(f"bundletool could not be downloaded: {e}")
            time.sleep(wait)
    trusted(jar)


def bundletool() -> str:
    given = os.environ.get("BUNDLETOOL_JAR")
    if given:
        return trusted(Path(given))
    jar = Path(tempfile.mkdtemp()) / "bundletool.jar"
    fetch_bundletool(jar)
    return str(jar)


def trusted(jar: Path) -> str:
    if hashlib.sha256(jar.read_bytes()).hexdigest() != BUNDLETOOL_SHA256:
        sys.exit("bundletool does not have its pinned sha256")
    return str(jar)


def manifest(bundle: str) -> None:
    jar = bundletool()
    status, _ = run("java", "-jar", jar, "validate", f"--bundle={bundle}")
    check(status == 0, "bundletool takes the bundle as valid")
    status, text = run("java", "-jar", jar, "dump", "manifest", f"--bundle={bundle}")
    if status != 0:
        check(False, "bundletool reads the manifest")
        return
    root = ET.fromstring(text)
    app = root.find("application")
    sdk = root.find("uses-sdk")
    pubspec = (MOBILE / "pubspec.yaml").read_text()
    name, code = re.search(r"^version: *([0-9.]+)\+([0-9]+) *$", pubspec, re.M).groups()
    check(root.get("package") == APP_ID, f"the app is {APP_ID}")
    version = (root.get(ANDROID + "versionName"), root.get(ANDROID + "versionCode"))
    check(version == (name, code), f"version {name}, code {code}, as in pubspec.yaml (found {version})")
    levels = (sdk.get(ANDROID + "minSdkVersion"), sdk.get(ANDROID + "targetSdkVersion"))
    check(levels == (MIN_SDK, TARGET_SDK), f"minSdk {MIN_SDK}, targetSdk {TARGET_SDK} (found {levels})")
    check(app.get(ANDROID + "debuggable", "false") == "false", "not debuggable")
    check(app.get(ANDROID + "testOnly", "false") == "false", "not a test-only build")
    check(app.get(ANDROID + "allowBackup") == "false", "no backup of the app's data")
    # Android reads this file and then ignores usesCleartextTraffic.
    config = "base/res/xml/network_security_config.xml"
    with zipfile.ZipFile(bundle) as z:
        rules = z.read(config) if config in z.namelist() else b""
    # Compiled XML (aapt2's protobuf): the attribute's name, then its value's tag and length.
    allowed = re.findall(rb"cleartextTrafficPermitted\x1a.(true|false|.)", rules, re.S)
    check(app.get(ANDROID + "networkSecurityConfig") == "@xml/network_security_config"
          and allowed == [b"false"] and b"domain-config" not in rules, "no plain http, to any address")
    held = {p.get(ANDROID + "name") for tag in ("uses-permission", "uses-permission-sdk-23") for p in root.iter(tag)}
    check(held == PERMISSIONS, f"exactly the {len(PERMISSIONS)} known permissions"
          + "".join(f"; new: {p}" for p in sorted(held - PERMISSIONS))
          + "".join(f"; gone: {p}" for p in sorted(PERMISSIONS - held)))


def page_size(library: bytes) -> int:
    """The smallest alignment of the parts of an ELF file that are loaded."""
    if library[:6] != b"\x7fELF\x02\x01":
        return 0  # not a 64-bit little-endian library
    start, = struct.unpack_from("<Q", library, 32)
    size, count = struct.unpack_from("<HH", library, 54)
    aligned = [struct.unpack_from("<Q", library, start + i * size + 48)[0] for i in range(count)
               if struct.unpack_from("<I", library, start + i * size)[0] == 1]
    return min(aligned, default=0)


def native(bundle: str, server: str) -> None:
    with zipfile.ZipFile(bundle) as z:
        names = z.namelist()
        libraries = [n for n in names if re.fullmatch(r"base/lib/[^/]+/[^/]+\.so", n)]
        abis = {n.split("/")[2] for n in libraries}
        check(abis == ABIS, f"native code for {', '.join(sorted(ABIS))} (found {', '.join(sorted(abis))})")
        small = [n for n in libraries if n.split("/")[2] in ("arm64-v8a", "x86_64") and page_size(z.read(n)) < PAGE_16K]
        check(not small, "64-bit libraries load in 16 KB pages" + "".join(f"; not {n}" for n in small))
        apps = [f"base/lib/{abi}/libapp.so" for abi in sorted(ABIS)]
        speaks = all(n in names and server.encode() in z.read(n) for n in apps)
        check(speaks, f"the app's code names the server {server}")
        check("BUNDLE-METADATA/com.android.tools.build.obfuscation/proguard.map" in names, "R8 shrank the code; its mapping is inside")


def main() -> int:
    parser = argparse.ArgumentParser(description="Checks an App Bundle before its upload to Google Play.")
    parser.add_argument("bundle", nargs="?")
    parser.add_argument("--cert-sha256")
    parser.add_argument("--server")
    parser.add_argument("--fetch-bundletool", type=Path, metavar="FILE")
    args = parser.parse_args()
    if args.fetch_bundletool:
        fetch_bundletool(args.fetch_bundletool)
        return 0
    if not (args.bundle and args.cert_sha256 and args.server):
        parser.error("a bundle, --cert-sha256 and --server are needed")
    fingerprint = re.sub(r"[: ]", "", args.cert_sha256).upper()
    if not re.fullmatch(r"[0-9A-F]{64}", fingerprint):
        sys.exit("--cert-sha256 is not a SHA-256 fingerprint")
    signature(args.bundle, fingerprint)
    manifest(args.bundle)
    native(args.bundle, args.server)
    print(f"{args.bundle}: {os.path.getsize(args.bundle) / 1e6:.1f} MB, "
          + (f"{len(problems)} problem(s): do not upload it" if problems else "every check passed"))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
