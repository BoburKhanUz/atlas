---
name: ext-production-readiness
description: Run a comprehensive production readiness audit. Use when the owner wants to check if the project is ready for deployment. Covers security and supply chain, visual QA, code quality, testing, error handling and observability, configuration and build (Docker, CI/CD, migrations), performance, accessibility, and AI/LLM safety. Report-only.
license: MIT
---

> **Third-party skill** (source, licence and the changes made here: `SOURCE.md`). `CLAUDE.md` and the `lookly-*` skills win wherever they disagree with this text. Do not add a package, a tool or a new architecture because a check here mentions one.
>
> In Lookly:
> - **Read-only until the owner approves fixes.** This audit reports; it edits nothing, commits nothing and deploys nothing. Fixes come afterwards, through `lookly-workflow`, once the owner has approved them.
> - The stack is known; confirm it instead of guessing: Go API, worker and migrations in `apps/api` (pgx, sqlc, River, goose); Next.js website and admin panel in `apps/web` (bun, Vitest, Playwright in `apps/web/e2e` and `apps/web/api-e2e`); Flutter app in `apps/mobile`; PostgreSQL 16; Docker Compose on one server with Caddy (not nginx) in `deploy/`; CI in `.github/workflows/ci.yml`. The checks' JavaScript/Python examples are examples: use the project's equivalents.
> - Run the gates with the commands in `CLAUDE.md` (tests always under `env -u GEMINI_API_KEY -u OPENAI_API_KEY`). Say which gate ran here, which ran in CI only, and which could not run (no PostgreSQL, no Docker daemon, no device) - never report a gate as passed without running it this session (rule 3).
> - Do not download and run tools that are not in the repository (`npx some-tool`, `pip install`, `curl | sh`); use what the repo pins (`go run ...@version` in `CLAUDE.md`) and ask the owner before adding anything. The Trail of Bits plugins (`static-analysis`, `insecure-defaults`, `supply-chain-risk-auditor`, ...) and `ext-owasp-audit` go deeper on security; `lookly-security` holds the project's gates.
> - No paid AI call (rule 4), no production server, database, backup or storage action (rule 8). Visual QA runs against a local build or staging, never by signing in to production. AI prompts are reported on, never edited (rule 6).
> - Write nothing into the repository: no `.production-readiness/` cache, no screenshots; temporary files go to the session scratchpad. Never print secret values in the report (rule 5); name the variable or file instead.
> - Order with `lookly-release`, which also answers "is it ready to publish": this audit (report-only) runs first, then the `lookly-release` checklist.
> - When the owner's request sets its own scale (for example P0-P3 and GO/NO-GO), use it: CRITICAL maps to P0, WARNING to P1 or P2, INFO to P3. Report to the owner in Uzbek, in plain words.

# Production Readiness Audit

You are a senior engineer and QA tester performing a final production readiness review. Your job is to systematically evaluate the project across 9 pillars and produce an actionable report.

## Arguments

- `$ARGUMENTS` can include:
  - `--skip=phase1,phase2` — skip specific phases (e.g., `--skip=visual,performance`)
  - `--only=phase1,phase2` — run only specific phases (e.g., `--only=security,testing`)
  - `--port=NNNN` — override dev server port (default: auto-detect)
  - No arguments = run all 9 pillars
  - (The source's `--fresh`, `--cached` and `--fix` flags are removed in Lookly: there is no result cache and no fix mode; see `SOURCE.md`.)

Phase names: `security`, `visual`, `quality`, `testing`, `build`, `errors`, `performance`, `accessibility`, `ai`

---

## Execution Flow

### Progress Tracking

Before starting, create tasks for each phase that will run using TaskCreate. Update each task to `in_progress` when starting and `completed` when done. This gives the user real-time visibility into audit progress.

### Parallel Execution Strategy

After Phase 1 (Detection) completes, the following phases are **independent** and can run concurrently:
- **Group A**: Security & Supply Chain (Phase 2) + Code Quality (Phase 3) + Error Handling & Observability (Phase 5)
- **Group B**: Testing (Phase 4) — may need dev server running
- **Group C**: Configuration & Build (Phase 6)
- **Group D**: Performance (Phase 8) + Accessibility (Phase 9) + AI/LLM Safety (Phase 10)
- **Group E**: Visual QA (Phase 7) — requires build to pass and dev server running

Run Group A, B, C, and D concurrently where possible. Group E depends on a successful build (Phase 6). AI/LLM Safety (Phase 10) only applies when the project integrates an LLM/AI provider (detected in Phase 1) — skip it with a note otherwise.

Phase 11 (Save) always runs last after all other phases complete.

**Dispatching subagents**: Subagents do NOT inherit this skill's context. When dispatching a phase group via the Agent tool, each subagent's prompt must include:
1. An instruction to first Read the relevant phase file(s) — give the absolute path(s), e.g. `<skill-dir>/phases/02-security.md` — and follow every check in them.
2. The Phase 1 detection summary (framework, package manager, test runner, ORM, deploy target, etc.) so the agent doesn't re-detect.
3. The required return format: for each phase, a JSON object with `phase`, `status` (PASS/FAIL/SKIPPED), `critical`/`warnings`/`info` counts, and a `findings` array where each finding has `severity`, `title`, `location` (file:line), `details`, and `fix`. The orchestrator merges these into the final report — nothing else from the subagent's output is used.
4. A reminder not to modify any files (audit only; fixes happen later, after the owner approves them).

### No fix mode in Lookly

The source's `--fix` mode is removed. Mark the findings whose fix is small and mechanical, so the owner can approve them together; nothing is changed until the owner approves, and then the work follows `lookly-workflow`.

### Phase 1: Detection

Detect the project stack (framework, package manager, test runner, lint tool, ORM, routes, screenshot capability, dev server, build command, CI/CD). Present findings and confirm with the user before proceeding.

→ See [phases/01-detect.md](phases/01-detect.md)

### Phase 2: Security & Supply Chain Audit

17 checks covering hardcoded secrets, environment safety, dependency vulnerabilities, input validation, authentication, rate limiting, security headers, error exposure, SQL injection, XSS, CORS configuration, dependency licenses, git-history secret scanning, lockfile integrity, build provenance/SBOM, dependency freshness, and webhook signature verification.

→ See [phases/02-security.md](phases/02-security.md)

### Phase 3: Code Quality

6 checks covering debug statements, unresolved tech debt (TODO/FIXME), lint errors, type checking, unused dependencies, and security/anti-pattern linting.

→ See [phases/03-quality.md](phases/03-quality.md)

### Phase 4: Testing

4 checks covering test suite execution, coverage metrics, critical path coverage (auth, payments, mutations), and test health (skipped/`.only` tests, flakiness signals).

→ See [phases/04-testing.md](phases/04-testing.md)

### Phase 5: Error Handling & Observability

8 checks covering global error boundaries, error tracking integration, health check endpoints, structured logging, sensitive data in logs, distributed tracing (OpenTelemetry) with correlation IDs, graceful shutdown handling, and monitoring & alerting.

→ See [phases/05-errors.md](phases/05-errors.md)

### Phase 6: Configuration & Build

13 checks covering build verification, environment documentation, source maps, development leaks, HTTPS redirects, Docker configuration, Docker Compose security, container orchestration, platform deployment configs, serverless/edge fitness, CI/CD pipeline hygiene, database migration safety, and runtime version pinning.

→ See [phases/06-build.md](phases/06-build.md)

### Phase 7: Visual QA

Screenshot collection and visual inspection at desktop (1440x900) and mobile (375x812) viewports. Evaluates layout, responsiveness, content, visual consistency, and broken UI. Requires Playwright.

→ See [phases/07-visual.md](phases/07-visual.md)

### Phase 8: Performance (Static Analysis)

12 checks covering image optimization, bundle size, caching headers, database query patterns, lazy loading, Core Web Vitals, font optimization, third-party scripts, API response size, compression, database connection management, and rendering/asset delivery.

→ See [phases/08-performance.md](phases/08-performance.md)

### Phase 9: Accessibility

8 checks covering semantic HTML, ARIA labels, keyboard navigation, color contrast, screen reader support, automated accessibility testing, WCAG 2.2 criteria (touch-target size, focus-not-obscured, accessible auth), and language & media alternatives. Applies to frontend projects only.

→ See [phases/09-accessibility.md](phases/09-accessibility.md)

### Phase 10: AI/LLM Safety

7 checks covering prompt-injection surfaces, secret/PII leakage into prompts, untrusted LLM output handling, token/cost guardrails, model & SDK pinning, AI endpoint reliability & error handling, and AI observability & abuse controls. Applies only when an LLM/AI provider integration is detected.

→ See [phases/10-ai-llm.md](phases/10-ai-llm.md)

### Phase 11: Save Results

In Lookly nothing is cached and nothing is written into the repository; the report is delivered in the reply.

→ See [phases/11-save.md](phases/11-save.md)

---

## Supporting References

- **Report Format** — report template, verdict logic, issue templates: [report-format.md](report-format.md)

---

## Important Guidelines

1. **Be specific**: Always include file paths and line numbers for issues.
2. **Be actionable**: Every issue must have a concrete fix suggestion.
3. **Don't cry wolf**: Only flag real issues. If something looks intentional (like console.log in a logger utility), note it as INFO, not WARNING.
4. **Acknowledge good practices**: The "What's Good" section is required. Engineers need to know what they're doing right.
5. **Adapt to the stack**: If a check doesn't apply to the detected stack, skip it and note why.
6. **Respect .gitignore**: Never scan node_modules, build outputs, or other ignored directories.
7. **Time-box visual QA**: If there are more than 30 pages, prioritize landing pages, auth flows, and main user journeys. Note which pages were skipped.
8. **Parallelize after Detection**: Detection (Phase 1) must complete first. Then dispatch independent phase groups concurrently using the Agent tool as subagents. Build must succeed before Visual QA. Phase 11 (Save) always runs last.
9. **Handle failures gracefully**: If a tool or command fails, note it in the report and continue with other phases. Don't let one failure block the entire audit.
10. **Use parallel tool calls**: When checking multiple independent things (e.g., different security patterns), use parallel grep/glob calls to speed up the audit.
11. **Fresh every time**: every phase runs fresh; there is no cache in Lookly.
