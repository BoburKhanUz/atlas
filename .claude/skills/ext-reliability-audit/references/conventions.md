# Shared Conventions

> Copied from Nordic-AI/production-readiness-skills `docs/CONVENTIONS.md` and modified by the Lookly project (see `../SOURCE.md`). The same file sits in each of `ext-release-readiness`, `ext-scalability-review`, `ext-reliability-audit` and `ext-data-protection`. `CLAUDE.md` and the `lookly-*` skills win over it.

All audit skills from this library follow the rules below. Skill files reference this document rather than duplicating its contents.

## 1. Mode handling

Lookly change: an audit is always **plan mode** (report only). Edit mode starts only after the owner has read the report and approved the fixes; the work then follows `lookly-workflow` (test first, stage gate) and §5 below. "Edit-mode" sections in the skills describe what a fix would look like; they are not permission to apply it.

## 2. Severity rubric

All skills use this scale. Do not invent new levels.

| Level | Meaning |
|---|---|
| `critical` | Direct path to compromise, outage, data loss, or regulatory violation with active enforcement history. |
| `high` | Significant weakness that amplifies blast radius or requires only modest chaining. |
| `medium` | Defense-in-depth gap, best-practice deviation with realistic but conditional impact. |
| `low` | Minor deviation with limited real-world impact. |
| `info` | Observation — no action required, recorded for awareness. |

Skill-specific categories (e.g. `authentication`, `gdpr`, `n-plus-1`) are defined per skill, but severity is uniform.

## 3. Scope-tier blocking matrix

Lookly is the `team` tier (production, real users, one team), with one deliberate difference: production deploys, migrations there and backups are manual steps that need the owner's go-ahead each time (CLAUDE.md rule 8, `lookly-release`). Do not report the absence of automatic production deploys as a finding; do check that each step is one documented command. Each skill decides its own blocking thresholds *within* this frame:

| Tier | Description | Default blocking severity |
|---|---|---|
| `prototype` | Pre-PMF, internal, no real user data. | `critical` only. |
| `team` | Production, real users, one team. | `critical` + `high`. |
| `scalable` | Multi-team, HA, regulated / payment-critical. | `critical` + `high` + `medium`. |

A finding's `blocker_at_tier:` field lists the tiers in which it *blocks* launch. A finding can be `medium` severity but still blocker at `team` tier if the dimension warrants — each skill justifies this in its own section.

## 4. Output: finding schema

Every skill emits findings in the shape below (the source's JSON Schema file is not copied). When the owner's request sets its own scale (for example P0-P3 and GO/NO-GO), map to it: `critical` to P0, `high` to P1, `medium` to P2, `low` and `info` to P3. Minimum required fields:

```yaml
- id: <PREFIX>-<NNN>           # e.g. SEC-001, COMP-042, AI-013
  severity: critical | high | medium | low | info
  category: <skill-specific enum>
  title: <short imperative>
  description: |
    <what, why it matters, realistic exploitation / failure / enforcement scenario>
  blocker_at_tier: [prototype?, team?, scalable?]
```

Optional but encouraged:

```yaml
  location: <file:line, or "process-level" / "system-level" / "multiple">
  evidence:
    - <code snippet, config snippet, log sample, tool output>
  remediation:
    plan_mode: |
      <concrete steps to fix, specific to this codebase>
    edit_mode: |
      <diff, patch, or command sequence>
  references:
    - <OWASP / CWE / regulation + article / RFC / vendor doc>
  related_findings: [SEC-003, DATA-012]    # cross-skill dedup + context
  cve_ids: [CVE-2024-XXXX]                 # supply-chain findings
```

Each skill ends its output with a **dimension summary** (counts by severity, top 3 risks, not-assessed list). See skill files for the exact summary template.

### Finding ID prefixes

| Skill | Prefix |
|---|---|
| security-audit | `SEC` |
| compliance-check | `COMP` |
| test-coverage | `TEST` |
| reliability-audit | `REL` |
| observability-audit | `OBS` |
| supply-chain-audit | `SUPP` |
| data-protection-audit | `DATA` |
| scalability-review | `SCALE` |
| ai-readiness | `AI` |
| accessibility-audit | `A11Y` |
| release-readiness | `REL-R` |
| orchestrator (cross-cutting) | `ORCH` |

## 5. Remediation discipline (edit mode)

### After the owner approves the fixes

Lookly change: nothing is applied before the owner approves the fixes. After approval, the small changes the source called "safe" (non-behaviour-changing additions, tightening a clearly vulnerable default, missing instrumentation, missing tests) still go test first through `lookly-workflow`; never remove, skip or weaken a test.

### Always require per-change confirmation

- **Anything irreversible by `git revert`**: secret rotation, key rotation, DB migration with backfill, destructive data operations.
- **Auth flow changes**: login, signup, session, MFA, password reset, token issuance — these affect users actively logged in.
- **Trust boundary changes**: adding/removing authorization checks, changing CORS allowlists, changing CSP.
- **Dependency upgrades** (especially majors) and removals.
- **CI/CD changes** — workflows, branch protection, signing requirements.
- **Feature flag flips** in production.
- **Anything on production** — deploys, migrations, backups, storage, server settings (CLAUDE.md rule 8) — and **AI prompts or evaluator rules** (rule 6), each with the owner's separate go-ahead.
- **Changes affecting >10 files or crossing service boundaries.**

Present the diff, state why confirmation is required, wait for explicit approval.

## 6. Discovery

Lookly change: the source's GitNexus MCP is not installed. Discover with `grep`/`glob`, the OpenAPI contract (`docs/api/openapi.json`), the sqlc queries (`apps/api/internal/store/queries`), the goose migrations (`apps/api/migrations`) and the manifests.

## 7. Cross-skill referencing

Skills may reference each other's findings by `id` in `related_findings:`. Never copy another skill's finding verbatim — reference it. The source's orchestrator and its other skills are not installed in Lookly; when a check belongs to another installed skill (`ext-owasp-audit`, `ext-production-readiness`, `lookly-security`, `ext-postgresql`), note it in the report instead of duplicating the logic. Legal and compliance questions (GDPR and the like) go to the owner.

## 8. Universal do-nots

Every skill inherits these:

- **Do not claim compliance, security, or readiness as a binary verdict.** Say "no findings in the categories reviewed" — absence of detection is not absence of problems.
- **Do not silently loosen a ratchet.** Lowering a threshold, removing a test, loosening a validator, or widening a permission — never a fix. Always a finding.
- **Do not propose security / safety theatre.** Don't recommend deprecated controls (`X-XSS-Protection: 1`, SMS-only 2FA for high-risk) or checklist items that don't address the threat.
- **Do not treat tooling presence as adequacy.** "We have Sentry" ≠ observability. "We have SOC 2" ≠ security. "We have a test suite" ≠ test coverage.
- **Do not invent facts.** If you cite an article number, CVE, or RFC, it must be correct. If uncertain, cite the closest you know and flag the uncertainty.
- **Do not skip scoping.** Running audits without tier + jurisdiction + data-sensitivity context produces bad findings.
- **Do not leave `TODO: fix later` in code.** Either fix or record a finding (CLAUDE.md rule 7).

## 9. Evidence discipline

Every non-trivial finding needs evidence. Accepted forms:
- Code snippet with file path + line numbers.
- Config snippet (same).
- Command output (e.g. `npm audit` JSON excerpt).
- Directory listing where *absence* is the evidence (e.g. "no `.github/workflows/*.yml` files present").

Findings without evidence are `info` at best; they should rarely appear above `low`.

## 10. Uncertainty and limits

A skill must name what it **could not assess** and why — network isolation, missing tooling, out-of-scope user decision, insufficient access. This goes in the dimension summary's `Not assessed:` section. Silent gaps are worse than acknowledged ones.

## 11. Source versions

The source's skill versions (`metadata.version`) were all 0.1.0 at the copied commit; the commit is recorded in each folder's `SOURCE.md`. The source's authoring checklist is not copied.
