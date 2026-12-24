# Source

Third-party skill, copied on 2026-12-24 from https://github.com/Meghshyams/production-readiness
(commit `b0e77b2bb7838f12599f5d72ca539da43e9ee6dc`, version 3.1.0, path `skills/production-readiness/`:
`SKILL.md`, `report-format.md`, `phases/01-detect.md` to `phases/11-save.md`).
Licence: MIT; the licence text is `LICENSE` in this folder.

Original work by Meghshyam Sonar. **The files in this folder were modified by the Lookly project**;
the changes are listed below.

What it is for here: the hub of a production-readiness audit (security and supply chain, code
quality, tests, errors and observability, build/Docker/CI/migrations, visual QA, performance,
accessibility, AI/LLM safety), with a report format and a verdict.

Changes made in this project:

- Frontmatter reduced to `name` (the folder name), `description` (shortened, "Report-only" added)
  and `license`. The source's `user-invocable`, `disable-model-invocation`, `allowed-tools`
  (which pre-approved `curl`, `docker`, `pip`, `npx` and others) and `argument-hint` are dropped.
- Added the note at the top (this project's rules win, report-only, the known stack, the gates in
  `CLAUDE.md`, no downloaded tools, no paid AI or production actions, nothing written into the repo,
  P0-P3 mapping, Uzbek reporting).
- Removed the result cache: the `--fresh` and `--cached` flags, the "Cache Status Check" in
  `phases/01-detect.md`, the cache wording in `SKILL.md` and `report-format.md` (its "Source" column
  became "Gate run"), and `cache-management.md` (not copied). `phases/11-save.md` was rewritten:
  the source wrote `.production-readiness/cache.json` and `last-report.md` into the project root.
- Removed the `--fix` mode (it applied edits after one confirmation); replaced by "No fix mode in
  Lookly".
- Added a line to the note at the top: this audit runs before the `lookly-release` checklist.
- Inline "Lookly:" notes (the source text is kept): `phases/01-detect.md` (the website's lockfile is
  `bun.lock`, audited with `bun audit`); `phases/02-security.md` (2.3: `bun audit` and `govulncheck`,
  the npm/yarn/pnpm/pip lines do not apply; 2.12: `npx license-checker` not run);
  `phases/03-quality.md` (`npx eslint`, `npx biome`, `npx oxlint`, `npx tsc`, `npx depcheck` not run,
  the repo's own lint and typecheck instead; `go vet` with `-tags nodynamic`); `phases/06-build.md`
  (`pip install -e .` not run, the repo's builds instead); `phases/07-visual.md` (no `npx playwright`).

Not copied: `.claude-plugin/` (plugin and marketplace manifests), `examples/take-screenshots.qa.ts`,
`tests/validate-plugin.sh`, CI files, README, PRIVACY, CONTRIBUTING.

To update: copy the files again from that repository at a newer commit, make the same
changes, and record the commit here. Never copy the source's hooks, scripts, evals or
plugin files (see ADR 0013 and ADR 0020).
