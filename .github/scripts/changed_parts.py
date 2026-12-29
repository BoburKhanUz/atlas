#!/usr/bin/env python3
"""Which CI jobs a pull request does not need (.github/workflows/ci.yml, job repo-rules).

Prints `skip=,<job>,<job>,`: ci.yml's jobs that no changed file concerns. A job runs
unless it is named there, so when this script fails, or prints nothing, every job runs.
Anything but a pull request into main (a push to main) skips nothing: Deploy and the Android
release accept only a run in which every job ran.

JOBS_OF below is the whole mapping. A file runs the jobs of every row it falls under;
a file under no row (.github, docker-compose.yml, a new folder) runs everything.
Tests: changed_parts_test.py.
"""
import os
import subprocess
import sys

# mobile only gathers flutter-build's and flutter-tests' results: it goes with them.
FLUTTER_BUILD = {"mobile", "flutter-build"}  # format, analyze, debug APK, client drift
FLUTTER = FLUTTER_BUILD | {"flutter-tests"}
JOURNEYS = {"journeys-android", "journeys-ios"}

JOBS_OF = {
    # The jobs that build an app or test it, and those whose tests read its files.
    "apps/api/": {"api", "e2e", "docker", "ops", "web", "dart-client"} | JOURNEYS | FLUTTER_BUILD,
    "apps/web/": {"web", "e2e", "docker"},
    "apps/mobile/": {"android-release", "ios", "web", "dart-client"} | JOURNEYS | FLUTTER,
    "deploy/": {"docker", "ops", "monitor"},
    # The contract: both apps, the website and every generated client.
    "docs/api/": {"api", "e2e", "docker", "web", "dart-client"} | JOURNEYS | FLUTTER,
    # Single files another app's tests read, on top of their folder's row.
    "apps/api/internal/catalog/catalog.json": FLUTTER,
    "apps/api/internal/legal/documents.json": FLUTTER,
    "apps/mobile/lib/core/weather/data/cities.dart": {"api"},
    "apps/mobile/lib/l10n/": {"api"},
    "apps/web/src/lib/legal/": {"api"},
    "deploy/demo/": {"api"},
    "deploy/monitor/": {"api"},
    "docs/deploy/backups.md": {"docker"},  # deploy/rollback-test.sh runs its SQL
    # Texts no test reads, but the one above; repo-rules and secret-scan, which always run, check them.
    "docs/": set(),
    ".claude/": set(),
    "CLAUDE.md": set(),
    "GLOSSARY.md": set(),
    "README.md": set(),
}
ALL_JOBS = {"monitor"}.union(*JOBS_OF.values())


def jobs_for(files):
    """The jobs these changed files need."""
    needed = set()
    for file in files:
        rows = [jobs for path, jobs in JOBS_OF.items() if file == path or path.endswith("/") and file.startswith(path)]
        if not rows:
            return ALL_JOBS
        needed = needed.union(*rows)
    return needed if files else ALL_JOBS


def changed_files():
    """What the pull request changes: GitHub checks out its merge into the base, whose first parent is the base."""
    diff = ["git", "diff", "--name-only", "--no-renames", "-z", "HEAD^1", "HEAD"]
    subprocess.run(["git", "rev-parse", "--verify", "--quiet", "HEAD^2"], check=True, stdout=subprocess.DEVNULL)
    return [name for name in subprocess.run(diff, check=True, capture_output=True, text=True).stdout.split("\0") if name]


def main():
    skip = set()
    # A pull request into another branch leaves out what that branch changed, and its
    # checks would still count after its base is changed to main: it runs everything.
    if os.environ["GITHUB_EVENT_NAME"] == "pull_request" and os.environ["GITHUB_BASE_REF"] == "main":
        files = changed_files()
        skip = ALL_JOBS - jobs_for(files)
        print(f"{len(files)} changed files; not needed: {', '.join(sorted(skip)) or 'none'}", file=sys.stderr)
    print(f"skip=,{','.join(sorted(skip))},")


if __name__ == "__main__":
    main()
