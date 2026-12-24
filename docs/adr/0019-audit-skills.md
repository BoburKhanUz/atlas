# 0019. Seven audit skills are kept as edited copies under ext-*

- Status: accepted
- Date: 2026-12-24
- Decided by: the owner (amends ADR 0013)

## Context

Before the production-readiness audit, the owner asked (2026-12-24) for audit skills from six
GitHub repositories: production readiness, OWASP security, backend architecture, frontend quality,
database, API testing, performance, Docker/DevOps, CI/CD, Playwright E2E, SEO and accessibility.
Each repository was read at a pinned commit without running anything from it:

| Repository | Commit (date) | Licence | Provides |
|---|---|---|---|
| Meghshyams/production-readiness | `b0e77b2` (2026-07-02, 17 commits) | MIT | one skill (hub and 11 phase files), plugin manifests |
| Nordic-AI/production-readiness-skills | `0105f3d` (2026-04-18, 3 commits) | Apache-2.0 | 12 skills (orchestrator and 11 audits), a validator script |
| jojojobring/claude-skills | `ff69789` (2026-03-22, 3 commits) | none stated | 21 skill folders (mostly copies of obra/superpowers and anthropics/skills), scripts, agents, commands |
| mfkocalar/OWASP-Security-Skills | `244acdc` (2026-12-15, active) | MIT; references CC BY-SA 4.0 | 2 skills, scanner and validator scripts, a benchmark, `install.sh` |
| bzsasson/pre-launch-audit-skill | `f9ccf06` (2026-05-10, 12 commits) | MIT | one skill (5 sub-audits, 5 references), plugin manifests |
| adibirzu/claude-prod-ready-plugin | `d3d77ca` (2026-02-02, 2 commits) | MIT | one slash command, `install.sh` |

None installs hooks, but several conflict with the standing rules: a `--fix` mode and "safe"
edit modes that change code during an audit, result caches written into the project root,
`npx`/`pip` downloads, automatic dependency upgrades and branch creation (adibirzu), paid
services (DataForSEO, Screaming Frog), and live probes that write data or fire 20 requests at an
AI endpoint (bzsasson's security references; rule 4 and rule 8).

## Decision

- Seven skills are copied into `.claude/skills/` by the ADR 0013 method (pinned commit, the
  source's licence, a `SOURCE.md` listing files and every change, frontmatter reduced to `name`,
  `description`, `license`, a note at the top that `CLAUDE.md` and the `lookly-*` skills win):

  | Skill | From | Area |
  |---|---|---|
  | `ext-production-readiness` | Meghshyams | the audit hub: security basics, code quality, tests, observability, build/Docker/CI, visual QA with Playwright, performance, web accessibility, AI safety |
  | `ext-owasp-audit` | mfkocalar (`owasp-security-audit`) | OWASP Top 10, API Top 10, MASVS, LLM Top 10, ASVS |
  | `ext-reliability-audit` | Nordic-AI | backend architecture: timeouts, retries, idempotency, transactions |
  | `ext-scalability-review` | Nordic-AI | database and API performance: indexes, N+1, pooling, caching, pagination |
  | `ext-release-readiness` | Nordic-AI | CI/CD, Docker/Compose deploys, rollback, migrations |
  | `ext-data-protection` | Nordic-AI (`data-protection-audit`) | personal data, retention, encryption, backups |
  | `ext-seo-audit` | bzsasson (`pre-launch-audit`, without its security part) | SEO, AI-crawler access, Core Web Vitals of the website |

- Every one is report-only until the owner approves fixes: fix modes, caches and "safe without
  confirmation" edit lists are removed or overridden. Paid tools need the owner first; production
  is touched only by read-only requests to public pages.
- `ext-owasp-audit/references/` is CC BY-SA 4.0 and is kept unmodified with its licence and the
  source's `NOTICE`; only the MIT `SKILL.md` is edited. ADR 0006 kept the CC BY-SA Trail of Bits
  text out; these files are reference documents that no project code is derived from, and the
  owner's request covers them.
- Not taken, with the reason:
  - jojojobring/claude-skills, all of it: no licence for the repository, so nothing may be copied;
    its superpowers skills were already rejected in ADR 0006, `webapp-testing` depends on its
    Python server script, and `full-review` and `owasp-security` duplicate the skills above.
  - adibirzu `/prod-ready`: auto-applies dependency upgrades, creates branches, targets Python and
    Google Cloud Build; its `install.sh` edits `~/.claude/settings.json`. Covered by
    `ext-production-readiness`.
  - Nordic-AI `production-readiness` (orchestrator; needs all eleven siblings and a GitNexus MCP),
    `security-audit` (duplicates `ext-owasp-audit`), `supply-chain-audit` (duplicates the Trail of
    Bits `supply-chain-risk-auditor` and `govulncheck`), `test-coverage` (a fixed 90 % threshold and
    generated test scaffolds conflict with `lookly-testing` and rule 7), `observability-audit` (the
    hub's phase 5 covers it at this size), `accessibility-audit` (the hub's phase 9 and
    `ext-flutter-accessibility` cover it), `compliance-check` (EU jurisdiction questions are for the
    owner), `ai-readiness` (the hub's phase 10 and `references/llm.md` cover it; prompt changes need
    the owner, rule 6).
  - mfkocalar `secure-coding-practices`: duplicates `ext-owasp-audit` and `lookly-security`; its
    Kubernetes and Agentic references: no Kubernetes, and Lookly's AI calls use no tools.
  - bzsasson security sub-audit and its `security-checks`, `stack-profiles` and Screaming Frog
    references: live write and burst probes, paid tool, covered by the security skills.
- No plugin, marketplace, hook, script, agent, command or MCP server from these repositories is
  installed, and nothing from them was run.

## Consequences

- An audit has a checklist per area; findings keep file and line and map to P0-P3.
- API testing and Playwright E2E have no dedicated skill: `ext-production-readiness` phases 4 and
  7, `lookly-testing` and the existing suites (`bun run test:api-e2e`, `e2e/run-local.sh`) cover them.
- Tools the skills mention that this container lacks: semgrep, gitleaks, trufflehog, Lighthouse,
  Screaming Frog, DataForSEO, a Chrome DevTools MCP. A skill says so instead of guessing.
- The seven skills are checked by `.github/scripts/check_skills.py` like the others. An update
  means copying at a newer commit, repeating the changes in `SOURCE.md` and recording the commit.

## Alternatives considered

- Install the repositories as plugins or marketplaces (their official method): rejected for the
  fix modes, caches, downloads and probes above, and because ADR 0013 rules it out.
- Copy every skill of the six repositories: rejected for the duplicates and conflicts above.
