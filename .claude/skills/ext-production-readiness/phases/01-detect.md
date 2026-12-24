## Phase 1: Detect — Project Analysis

Before running any checks, detect the project stack. Do NOT assume any specific technology.

### Detection Checklist

Run these checks in parallel where possible:

1. **Framework**: Read `package.json`, `requirements.txt`, `go.mod`, `Cargo.toml`, `pom.xml`, `Gemfile`, etc. Identify: Next.js, React, Vue, Angular, Express, Django, Flask, Rails, Go, Rust, etc.

2. **Package manager**: Check for `package-lock.json` (npm), `yarn.lock` (yarn), `pnpm-lock.yaml` (pnpm), `bun.lockb` (bun). (Lookly: the website uses bun with the text lockfile `apps/web/bun.lock`; there is no `package-lock.json`, so its audit is `bun audit`.)

3. **Test runner**: Look for vitest/jest/mocha/playwright/cypress/pytest/rspec/go test configs. Check `package.json` scripts for test commands.

4. **Lint tool**: Check for `.eslintrc*`, `biome.json`, `.prettierrc*`, `pyproject.toml` (ruff/flake8), `.rubocop.yml`, `golangci-lint.yml`.

5. **ORM/Database**: Prisma (`prisma/schema.prisma`), Drizzle, TypeORM, Sequelize, Django ORM, SQLAlchemy, ActiveRecord, raw SQL files.

6. **Page/route list**: Look for `e2e/app-map.ts`, `app-map.*`, route files, or scan `src/app/`, `src/pages/`, `pages/`, `routes/` directories.

7. **Screenshot capability**: Is Playwright installed? Is there a QA screenshot script (`e2e/qa/take-screenshots.qa.ts` or similar)?

8. **Dev server port**: Check `package.json` scripts, framework config files, `.env` files for port configuration.

9. **Build command**: Detect the build command from `package.json` scripts, `Makefile`, `Dockerfile`, etc.

10. **CI/CD**: Check for `.github/workflows/`, `.gitlab-ci.yml`, `Jenkinsfile`, `Dockerfile`, `vercel.json`, `netlify.toml`.

11. **Accessibility tools**: Check for `eslint-plugin-jsx-a11y`, `@axe-core/*`, `pa11y`, `jest-axe` in devDependencies. Check for `.pa11yci` or accessibility config files.

12. **AI/LLM integration**: Check dependencies for AI SDKs — `openai`, `@anthropic-ai/sdk`, `ai` / `@ai-sdk/*` (Vercel AI SDK), `langchain` / `@langchain/*`, `llamaindex`, `@google/generative-ai` / `@google/genai`, `cohere-ai`, `@mistralai/mistralai`, `ollama`, `replicate`, `groq-sdk`, `@aws-sdk/client-bedrock-runtime`; Python `openai` / `anthropic` / `langchain` / `litellm` / `google-generativeai`. Also grep for model endpoint calls (`chat.completions.create`, `messages.create`, `generateText`, `streamText`). This gates Phase 11 (AI/LLM Safety).

13. **Observability stack**: Check for OpenTelemetry (`@opentelemetry/*`), error tracking (Sentry, DataDog, etc.), and structured loggers (Pino, Winston, structlog). Informs Phase 5.

14. **Deployment target**: Note whether the project targets serverless/edge (Vercel/Netlify functions, Cloudflare Workers, Lambda, `export const runtime = 'edge'`) vs a long-running server/container. Informs Phases 5, 6, and 8.

**Tooling version notes**: capture major versions where they change checks — ESLint (9+ flat config vs legacy `.eslintrc*`), framework majors (Next.js, React, Vue), and lint/format tool (ESLint+Prettier vs Biome vs Oxlint).

### Output

Present findings to the user in a summary table before proceeding:

```
## Project Detection Summary

| Aspect           | Detected                        |
|------------------|---------------------------------|
| Framework        | Next.js 14 (App Router)         |
| Package Manager  | npm                             |
| Test Runner      | Vitest (unit) + Playwright (e2e)|
| Lint Tool        | ESLint                          |
| ORM              | Prisma                          |
| Pages/Routes     | 28 pages (from e2e/app-map.ts)  |
| Screenshot Tool  | Playwright available            |
| Dev Server Port  | 3004                            |
| Build Command    | npm run build                   |
| CI/CD            | GitHub Actions                  |
| A11y Tools       | eslint-plugin-jsx-a11y          |
| AI/LLM           | OpenAI + Vercel AI SDK detected |
| Observability    | Sentry + Pino                   |
| Deploy Target    | Vercel (serverless + edge)      |
```

If no AI/LLM integration is detected, note "AI/LLM: none — Phase 11 will be skipped."

### Before proceeding

Lookly keeps no result cache (see `SOURCE.md`); every phase runs fresh.

Ask user: "Proceeding with all 9 pillars (AI/LLM Safety runs only if an AI integration was detected). Reply with phase names to skip, or press Enter to continue."
