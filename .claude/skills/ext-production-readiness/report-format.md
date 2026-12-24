## Report Format

After all phases complete, present a structured report.

Every phase runs fresh in Lookly (no cache). Mark each gate as run here, run in CI only, or not run (with the reason).

```markdown
# Production Readiness Report

**Project**: [name from package.json or directory]
**Date**: [current date]
**Verdict**: READY / NEEDS FIXES / BLOCKED

## Summary

| Pillar              | Status | Critical | Warnings | Info | Gate run            |
|---------------------|--------|----------|----------|------|---------------------|
| Security & Supply Chain | PASS/FAIL | N | N      | N    | here / CI only / not run |
| Visual QA           | PASS/FAIL | N     | N        | N    | here / CI only / not run |
| Code Quality        | PASS/FAIL | N     | N        | N    | here / CI only / not run |
| Testing             | PASS/FAIL | N     | N        | N    | here / CI only / not run |
| Error & Observability | PASS/FAIL | N   | N        | N    | here / CI only / not run |
| Config & Build      | PASS/FAIL | N     | N        | N    | here / CI only / not run |
| Performance         | PASS/FAIL | N     | N        | N    | here / CI only / not run |
| Accessibility       | PASS/FAIL | N     | N        | N    | here / CI only / not run |
| AI/LLM Safety       | PASS/FAIL/N-A | N | N       | N    | here / CI only / not run |
| **TOTAL**           |        | **N**    | **N**    | **N**|                     |

Show the AI/LLM Safety row only when an AI integration was detected; otherwise omit it or mark it `N/A — no AI integration`.

## Verdict Logic
- **READY**: Zero CRITICAL issues, fewer than 5 WARNINGs
- **NEEDS FIXES**: Zero CRITICAL issues, 5+ WARNINGs
- **BLOCKED**: Any CRITICAL issue — CRITICAL means "must fix before deploy", so even one blocks

A pillar's Status is **FAIL** if it has any CRITICAL finding, otherwise **PASS** (warnings and info don't fail a pillar). If a finding seems CRITICAL by pattern but is clearly not exploitable in context (e.g., a test-only Stripe key in a fixtures file), downgrade it to WARNING with a note — don't leave non-blocking CRITICALs in the report.

---

## CRITICAL Issues (must fix before deploy)

### [CRITICAL] Issue title
- **Pillar**: Security / Code Quality / etc.
- **Location**: `file/path:line` or general area
- **Details**: What's wrong and why it matters
- **Fix**: Specific actionable recommendation

---

## Warnings (should fix, not blocking)

### [WARNING] Issue title
- **Pillar**: ...
- **Location**: ...
- **Details**: ...
- **Fix**: ...

---

## Info (recommendations for improvement)

### [INFO] Issue title
- **Pillar**: ...
- **Details**: ...
- **Suggestion**: ...

---

## What's Good (things done right)

List positive findings — security measures in place, good test coverage, proper error handling, etc. This is important for morale and to confirm what doesn't need changing.

---

## Next Steps

Prioritized list of actions:
1. [CRITICAL] Fix X in file Y
2. [CRITICAL] Fix A in file B
3. [WARNING] Address C
4. ...
```
