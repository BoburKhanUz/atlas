# Lookly — instructions for Claude Code

Lookly is a personal AI stylist: users photograph their own wardrobe and get outfit
recommendations (weather, occasion, colour profile) and a stylist chat. Uzbek-first.
Existing internal identifiers keep the working name `atlas` (Dart packages, env vars
`ATLAS_*`, cookies `atlas_at`/`atlas_rt`, header `X-Atlas-Client`) because clients
depend on them. New code that has no compatibility constraint uses `lookly` (the Go
module and binary). The product name users see is **Lookly**.

## Standing rules (owner decisions — do not override)

1. **Talk to the owner in Uzbek.** Code, commit messages, comments and repo docs are in English.
   The owner is not a programmer: explain outcomes, decisions and risks in plain words.
   Give times to the owner in Tashkent time (UTC+5), not UTC (owner request, 2026-11-28).
2. **Git** (owner approval, 2026-11-25). On the session's assigned branch you may commit
   and push without asking again: (a) a slice whose tests and checks pass locally, so
   work is never lost when the session ends; (b) a stage or bug fix that passed the
   stage gate in `lookly-workflow`. Never push a red build on purpose. Anything else —
   other branches, PRs, force-push, rebase, `reset --hard`, `clean`, stash, destructive
   checkout — needs explicit owner approval.
3. **Never claim something works without fresh evidence from this session.** Say plainly
   what was not verified (device, iOS, live AI, production).
4. **Paid AI calls only with owner approval** (count and cost cap stated in advance).
   Run test suites with `env -u GEMINI_API_KEY -u OPENAI_API_KEY`.
5. **Secrets:** never print or commit keys, tokens or passwords; refer to variables by
   name; never ask the owner to paste a secret into chat.
6. **AI prompts and evaluator verdict rules** change only with separate owner approval;
   a prompt change bumps its version constant.
7. **No placeholders in finished work:** no TODO, stub, fake data or dead code in a
   feature called done. No test may be skipped, disabled or weakened to get green.
8. **Production and user data:** deploying to production, running migrations there,
   restoring or moving backups, and changing storage need the owner's go-ahead each time.
   **The server of `lookly.uz` also runs the owner's other projects** (owner, 2026-12-30).
   Before a command there, think of them: a restart (`reboot`, Docker), `/opt/edge`, the
   firewall, ports, memory, disk and any clean-up touch them too. Say so to the owner first,
   look at what is there, keep a copy of a shared file before replacing it, and never
   remove or prune anything that is not Lookly's.
9. **Tests while working** (owner decision, 2026-12-29): run only the tests of what
   changed; never repeat a run that passed on unchanged code; one full run at the end of
   the work, on the finished code (`lookly-testing`, "How much to run").

## Where things are

| Path | What |
|---|---|
| `docs/plan/README.md` | Stages (S0, B0–B8, M1–M7, W1–W2, F1), exit criteria, start commits — read before starting a stage |
| `apps/mobile` | Flutter app (Android + iOS), Riverpod 3, go_router, generated API client in `apps/mobile/packages/atlas_api` |
| `apps/web` | Next.js website (landing, legal pages, the reset-link page; ADR 0012) and the AI evaluation harness (`scripts/ai-eval`). The old API, Prisma and the user web pages are in git history at e57764f |
| `apps/api` | Go backend: the only API, its worker and the schema (`lookly migrate`) |
| `docs/api/openapi.json` | The API contract, hand-owned (ADR 0003): edit it, then regenerate the Go server and the Dart client |
| `docs/adr/` | Architecture decision records — binding; read before changing architecture |
| `docs/architecture/`, `docs/ai/`, `docs/database/`, `docs/deploy/`, `docs/release/` | Design notes, AI design, database cutover, deployment, release checklists |
| `deploy/` | Single-server deployment (Compose overlay, Caddy, backup script) |
| `GLOSSARY.md` | Domain terms and the words to avoid |
| `.claude/skills/` | Project skills (below) |

## Skills — use them

| Skill | When |
|---|---|
| `lookly-workflow` | Start of any feature, stage, bug fix or non-trivial change; before calling anything done |
| `lookly-testing` | Before writing code and before claiming a result |
| `lookly-code-review` | When a slice of work is finished |
| `lookly-go-backend` | Any work in `apps/api` |
| `lookly-flutter` | Any work in `apps/mobile` (it wins over `mobile-design` where they disagree) |
| `mobile-design` | Any screen or visual change in `apps/mobile` |
| `lookly-security` | Auth, sessions, uploads/media, AI calls, quotas, admin, secrets, CI; and before a release |
| `lookly-release` | Preparing a store or production release |
| `ext-flutter-layout` | Flutter layout errors: constraints, overflow, unbounded sizes, keys, slivers |
| `ext-flutter-accessibility` | Semantics, screen readers, large text, contrast, touch targets |
| `ext-flutter-performance` | Jank, rebuilds, long lists, memory leaks |
| `ext-dart-async` | Futures, Streams, cancellation, isolates |
| `ext-go-concurrency` | Goroutines, context, errgroup, bounded parallelism, races and leaks |
| `ext-postgresql` | Query plans, indexes, JSONB, locks, data types |
| `ext-production-readiness` | A production-readiness audit across the whole project (the hub; start here) |
| `ext-owasp-audit` | OWASP security audit: Top 10, API Top 10, MASVS (mobile), LLM Top 10, ASVS |
| `ext-reliability-audit` | Backend architecture review: timeouts, retries, idempotency, transactions, degradation |
| `ext-scalability-review` | Database and API performance: indexes, N+1, pooling, caching, pagination, load |
| `ext-release-readiness` | CI/CD, Docker/Compose deploys, rollback and migration safety |
| `ext-data-protection` | Personal data, retention and deletion, encryption, backups |
| `ext-seo-audit` | SEO, AI-crawler access and Core Web Vitals of the website |

The `ext-*` skills are third-party references, edited copies kept with their licence and
`SOURCE.md` (ADR 0013, ADR 0020); `CLAUDE.md` and the `lookly-*` skills win on any conflict.
The seven audit skills (ADR 0020) only report: fixes wait for the owner's approval.

Trail of Bits plugins (enabled in `.claude/settings.json`) are the tools behind the
security gates: `static-analysis`, `sharp-edges`, `insecure-defaults`,
`differential-review`, `supply-chain-risk-auditor`, `variant-analysis`,
`audit-context-building`.

## Commands

```bash
# Flutter (apps/mobile). In cloud sessions: export PATH=/opt/flutter/bin:$PATH
dart format --output=none --set-exit-if-changed lib test tool integration_test
flutter analyze
TZ=UTC env -u GEMINI_API_KEY -u OPENAI_API_KEY flutter test   # goldens need UTC
tool/openapi/generate_api.sh --check            # generated client matches the contract
# Device journeys (emulator, simulator): tool/device_journeys/server.sh, then
#   flutter test integration_test/journeys_test.dart -d <device>; steps in docs/plan/M6.md

# Website and the suites against Go (apps/web); <lookly> = a binary built from apps/api
bun install
bun run lint && bun run typecheck
env -u GEMINI_API_KEY -u OPENAI_API_KEY bun run test
bun run openapi:validate
bun run brand:check
E2E_GO_BINARY=<lookly> e2e/run-local.sh   # browser suite: a trust-auth PostgreSQL 16 on a Unix socket
                            # (defaults /var/tmp/atlas-pg, port 55432; override PGHOST_DIR/PGPORT_NUM)
E2E_GO_BINARY=<lookly> E2E_DATABASE_URL=... bun run test:api-e2e   # API journeys, a migrated database
LOOKLY_BINARY=<lookly> bun run test:eval-go                         # AI evaluation through Go, offline

# Go backend (apps/api); full list in apps/api/README.md
# -tags nodynamic: always (the WebP encoder must be the built-in one, ADR 0009)
scripts/generate.sh --check && go vet -tags nodynamic ./... \
  && go run honnef.co/go/tools/cmd/staticcheck@v0.8.2 -tags integration,nodynamic ./... \
  && go test -race -tags nodynamic ./...
LOOKLY_TEST_DATABASE_URL=... go test -race -tags integration,nodynamic ./...   # needs a PostgreSQL 16
go run golang.org/x/vuln/cmd/govulncheck@v1.9.0 ./...
```

Tools that may be missing in a fresh cloud session: `semgrep`, a running Docker daemon
(start `dockerd`; Docker Hub may rate-limit pulls). staticcheck and govulncheck run
pinned through `go run`. Say when a gate ran in CI only.

CI (`.github/workflows/ci.yml`) runs the web, e2e, api (Go), mobile, ios (simulator
build and native tests, macOS), journeys-android and journeys-ios (the app's five main
journeys on an emulator and a simulator against Go, `docs/plan/M6.md`), android-release
(a signed App Bundle with a throwaway key, `docs/release/android-release.md`), dart-client,
docker, ops, monitor, secret-scan and repo-rules jobs. A push to `main` or to the branch
staging is deployed from runs all of them; a pull request runs those its changed files
concern (`.github/scripts/changed_parts.py`: the one mapping; a new folder at the top, or a
test that reads another app's file, may need a row), the others show as skipped; a branch
without a pull request gets no run. `mobile` gathers `flutter-build` and `flutter-tests`
(four parallel parts). Never rename a job: the ruleset on `main` requires them by name. The
web job also runs `brand:check`. A red CI on our branch is the next task, before anything else.
