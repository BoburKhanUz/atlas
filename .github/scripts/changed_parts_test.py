#!/usr/bin/env python3
"""Tests of changed_parts.py and of its use in .github/workflows/ci.yml."""
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import unittest

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.dont_write_bytecode = True
import changed_parts as parts  # noqa: E402

REPO = HERE.parents[1]
CI = (REPO / ".github/workflows/ci.yml").read_text(encoding="utf-8")
# Each job's text, by its id.
JOBS = dict(re.findall(r"^  ([a-z0-9-]+):\n((?:(?:    .*)?\n)+)", CI.split("\njobs:\n", 1)[1] + "\n", re.M))
ALWAYS = {"repo-rules", "secret-scan"}
# The names the ruleset "Protect main" requires; another name blocks every merge.
REQUIRED = {
    "api": '"api (Go: generate, vet, staticcheck, test, integration, vulncheck)"',
    "docker": "docker (images, the stack through Caddy, compose config)",
    "e2e": "e2e (playwright)",
    "journeys-android": "journeys-android (emulator, five journeys against Go)",
    "mobile": "mobile (format, analyze, test, debug APK, API client drift)",
    "monitor": "monitor (shellcheck, tests)",
    "ops": "ops (deployment command, backup scripts)",
    "repo-rules": "repo-rules (workflow lint, zizmor, skills)",
    "secret-scan": "secret-scan (gitleaks)",
    "web": "web (lint, typecheck, test, build)",
}


def field(job, name):
    found = re.search(rf"^    {name}: (.*)$", JOBS[job], re.M)
    return found and found[1]


class Mapping(unittest.TestCase):
    def needs(self, files, *jobs):
        self.assertEqual(parts.jobs_for(files), set(jobs), files)

    def test_texts_need_no_job(self):
        self.needs(["docs/plan/B8.md", "CLAUDE.md", "README.md", "GLOSSARY.md", ".claude/skills/lookly-testing/SKILL.md"])

    def test_one_part(self):
        journeys = ("journeys-android", "journeys-ios")
        build = ("mobile", "flutter-build")
        api = ("api", "e2e", "docker", "ops", "web", "dart-client", *journeys, *build)
        mobile = ("android-release", "ios", "web", "dart-client", *journeys, *build, "flutter-tests")
        self.needs(["apps/api/internal/quota/quota.go"], *api)
        self.needs(["apps/api/internal/catalog/catalog.json"], *api, "flutter-tests")
        self.needs(["apps/web/src/app/page.tsx"], "web", "e2e", "docker")
        self.needs(["apps/web/src/lib/legal/version.ts"], "web", "e2e", "docker", "api")
        self.needs(["apps/mobile/lib/main.dart"], *mobile)
        self.needs(["apps/mobile/lib/l10n/app_uz.arb"], *mobile, "api")
        self.needs(["deploy/stack.sh"], "docker", "ops", "monitor")
        self.needs(["docs/api/openapi.json"], "api", "e2e", "docker", "web", "dart-client", *journeys, *build, "flutter-tests")

    def test_parts_add_up(self):
        self.needs(["docs/plan/B8.md", "deploy/stack.sh", "apps/web/next.config.ts"], "docker", "ops", "monitor", "web", "e2e")

    def test_unknown_or_shared_needs_everything(self):
        for file in (
            ".github/workflows/ci.yml", ".github/workflows/deploy.yml", ".github/scripts/changed_parts.py",
            "docker-compose.yml", ".env.example", ".gitignore", "apps/new/main.go", "apps/README.md", "new.txt",
            "docs", "docs.md", "CLAUDE.md.bak", "sub/docs/x.md", "Docs/x.md",
        ):
            self.needs(["docs/a.md", file], *parts.ALL_JOBS)
        self.needs([], *parts.ALL_JOBS)

    def test_mobile_goes_with_the_jobs_it_gathers(self):
        for path, jobs in parts.JOBS_OF.items():
            self.assertEqual("mobile" in jobs, "flutter-build" in jobs, path)
            self.assertTrue("flutter-tests" not in jobs or "mobile" in jobs, path)

    def test_every_row_is_a_path_of_the_repository(self):
        for path in parts.JOBS_OF:
            self.assertTrue((REPO / path).exists(), path)

    def test_a_file_read_by_another_parts_tests_runs_them(self):
        """Each path to another part's file, written whole in a test, must run that test's job.

        A path put together from pieces, or read by a script in deploy/, is not found
        here: test_reads_the_scan_cannot_see names those.
        """
        tracked = set(subprocess.run(["git", "ls-files", "-z"], cwd=REPO, check=True, capture_output=True, text=True).stdout.split("\0"))
        readers = {
            "apps/mobile/test/": ("flutter-tests", ".dart"),
            "apps/api/": ("api", ".go"),
            "apps/web/tests/": ("web", (".ts", ".tsx")),
            "apps/web/scripts/": ("web", ".ts"),
            "apps/web/api-e2e/": ("e2e", ".ts"),
            "apps/web/e2e/": ("e2e", (".ts", ".mjs")),
        }
        crossings = set()
        for folder, (job, suffix) in readers.items():
            for name in (f for f in tracked if f.startswith(folder) and f.endswith(suffix)):
                for line in (REPO / name).read_text(encoding="utf-8").splitlines():
                    if line.lstrip().startswith(("//", "*", "/*")):
                        continue
                    for literal in re.findall(r"""["'`]([^"'`\s]+/[^"'`\s]+)["'`]""", line):
                        path = re.sub(r"^(\.\./)+", "", literal)
                        for file in {path, f"apps/{path}"} & tracked:
                            if not file.startswith("/".join(folder.split("/")[:2]) + "/"):
                                crossings.add((name, job, file))
        # A message names it; nothing reads it.
        crossings = {c for c in crossings if c[2] != "docs/release/legal-update.md"}
        self.assertGreater(len(crossings), 10)
        for name, job, file in sorted(crossings):
            self.assertIn(job, parts.jobs_for([file]), f"{name} reads {file}")


    def test_reads_the_scan_cannot_see(self):
        for reader, words, job, file in (
            ("deploy/rollback-test.sh", "docs/deploy/backups.md", "docker", "docs/deploy/backups.md"),
            ("apps/api/internal/demo/manifest_test.go", "manifest.example.json", "api", "deploy/demo/manifest.example.json"),
        ):
            self.assertIn(words, (REPO / reader).read_text(encoding="utf-8"))
            self.assertIn(job, parts.jobs_for([file]), f"{reader} reads {file}")


class Output(unittest.TestCase):
    def run_script(self, cwd, event, base="main"):
        return subprocess.run(
            [sys.executable, "-I", "-B", str(HERE / "changed_parts.py")], cwd=cwd, capture_output=True, text=True,
            env={"PATH": os.environ["PATH"], "GITHUB_EVENT_NAME": event, "GITHUB_BASE_REF": base},
        )

    def test_in_a_repository(self):
        with tempfile.TemporaryDirectory() as tmp:
            def git(*args):
                subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.com", *args], cwd=tmp, check=True, capture_output=True)

            def write(name, text):
                path = pathlib.Path(tmp, name)
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(text)
                git("add", "-A")

            git("init", "-q", "-b", "main")
            write("apps/web/a.ts", "a long enough text to be seen as renamed\n" * 9)
            git("commit", "-qm", "base")
            git("switch", "-qc", "work")
            write("docs/plan/ў.md", "x")
            git("commit", "-qm", "docs")
            git("switch", "-q", "main")
            write("deploy/x.sh", "x")
            git("commit", "-qm", "main moved on")

            # Not a merge: what changed cannot be told, so nothing is printed.
            got = self.run_script(tmp, "pull_request")
            self.assertNotEqual(got.returncode, 0)
            self.assertEqual(got.stdout, "")

            git("merge", "-q", "--no-ff", "-m", "merge", "work")
            everything = f"skip=,{','.join(sorted(parts.ALL_JOBS))},\n"
            self.assertEqual(self.run_script(tmp, "pull_request").stdout, everything)
            self.assertEqual(self.run_script(tmp, "push", base="").stdout, "skip=,,\n")
            self.assertEqual(self.run_script(tmp, "pull_request", base="another").stdout, "skip=,,\n")

            # A file moved out of a part changes that part.
            git("switch", "-qc", "move")
            git("mv", "apps/web/a.ts", "docs/a.ts")
            git("commit", "-qm", "move")
            git("switch", "-q", "main")
            git("merge", "-q", "--no-ff", "-m", "merge", "move")
            self.assertNotIn(",web,", self.run_script(tmp, "pull_request").stdout)

    def test_outside_a_repository(self):
        with tempfile.TemporaryDirectory() as tmp:
            got = self.run_script(tmp, "pull_request")
            self.assertNotEqual(got.returncode, 0)
            self.assertEqual(got.stdout, "")


class Workflow(unittest.TestCase):
    def test_the_mapping_knows_every_job(self):
        self.assertEqual(set(JOBS), parts.ALL_JOBS | ALWAYS)

    def test_a_job_is_skipped_only_when_named(self):
        for job in parts.ALL_JOBS:
            # mobile must judge a cancelled run too; the others need not start in one.
            state, needs = ("always()", "[repo-rules, flutter-build, flutter-tests]") if job == "mobile" else ("!cancelled()", "repo-rules")
            self.assertEqual(field(job, "if"), "${{ " + state + f" && !contains(needs.repo-rules.outputs.skip, ',{job},')" + " }}", job)
            self.assertEqual(field(job, "needs"), needs, job)
        for job in ALWAYS:
            self.assertIsNone(field(job, "if"), job)
            self.assertIsNone(field(job, "needs"), job)

    def test_the_required_names(self):
        self.assertEqual({job: field(job, "name") for job in REQUIRED}, REQUIRED)

    def test_mobile_is_green_only_when_its_parts_are(self):
        script = re.search(r"^        run: \|\n((?:          .*\n)+)", JOBS["mobile"], re.M)[1]
        self.assertNotIn("${{", script)
        ran, skipped = ",web,", ",flutter-tests,web,"
        for build, tests, skip, green in (
            ("success", "success", ran, True),
            ("success", "success", "", True),
            ("success", "skipped", skipped, True),
            ("success", "skipped", ran, False),
            ("success", "skipped", "", False),
            ("skipped", "success", ran, False),
            ("skipped", "skipped", skipped, False),
            *(("success", bad, skip, False) for bad in ("failure", "cancelled", "") for skip in (ran, skipped)),
            *((bad, "success", ran, False) for bad in ("failure", "cancelled", "")),
        ):
            env = {"PATH": os.environ["PATH"], "BUILD": build, "TESTS": tests, "SKIP": skip}
            got = subprocess.run(["bash", "-e", "-c", re.sub(r"^ {10}", "", script, flags=re.M)], env=env, capture_output=True)
            self.assertEqual(got.returncode == 0, green, (build, tests, skip))


if __name__ == "__main__":
    unittest.main()
