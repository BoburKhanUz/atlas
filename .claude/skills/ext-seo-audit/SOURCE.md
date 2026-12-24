# Source

Third-party skill, copied on 2026-12-24 from https://github.com/bzsasson/pre-launch-audit-skill
(commit `f9ccf065c42214ae796edd480ac82c30cd605c53`, path `skills/pre-launch-audit/`: `SKILL.md`,
`audits/technical-seo.md`, `audits/on-page.md`, `audits/ai-accessibility.md`, `audits/performance.md`,
`references/ai-crawler-landscape.md`, `references/performance-budgets.md`).
Licence: MIT; the licence text is `LICENSE` in this folder.

Original work by Boaz Sasson. **The files in this folder were modified by the Lookly project**;
the changes are listed below.

What it is for here: SEO and launch readiness of the Next.js website (technical SEO, on-page SEO,
AI-crawler access, Core Web Vitals and caching).

Changes made in this project:

- Frontmatter: `name` changed from "Pre-Launch Website Audit" to the folder name; `description`
  made one line (the source's folded block fails the skills check), security removed, Lookly use
  cases and "Report-only" added; `license` added.
- Added the note at the top (this project's rules win, the site and its stack, local build or
  staging first and read-only requests only against production, paid DataForSEO and Screaming Frog
  need the owner, Lighthouse missing here, security goes elsewhere, report-only, Uzbek reporting).
- The security sub-audit removed from `SKILL.md` (purpose, menu, execution order, playbook lists,
  fallback table, safety notes); the Next.js row of the stack table no longer lists live security
  probes; the fallback table no longer falls back to DataForSEO without the owner.
- Reference list: the three references that were not copied replaced by one line.
- `audits/ai-accessibility.md`: the pointer to the security sub-audit points to `ext-owasp-audit`.
- Inline "Lookly:" notes (the source text is kept) wherever a playbook tells the reader to use
  DataForSEO or Screaming Frog: paid, not used without the owner's approval and a cost cap
  (`audits/performance.md` tool lines, the DataForSEO fallback and Lighthouse sections;
  `audits/on-page.md` tool lines, titles, descriptions, word count, fallback mode;
  `audits/ai-accessibility.md` tool line, AI search volume step 2, the LLM-mentions note, the fallback
  table; `audits/technical-seo.md` tool lines and the noindex check's DataForSEO path; the "DataForSEO
  supplement" and the Screaming Frog crawl of Phase 2 in `SKILL.md`; the Screaming Frog configuration
  section of `audits/technical-seo.md`).

Not copied: `audits/security.md`, `references/security-checks.md` and `references/stack-profiles.md`
(security is covered by `ext-owasp-audit` and `lookly-security`; they include live write probes, a
20-request burst at an AI endpoint that would trigger paid AI calls, and IDOR sweeps),
`references/sf-power-workflows.md` (Screaming Frog, paid licence), `.claude-plugin/`.

The playbooks still show Screaming Frog, DataForSEO and Chrome DevTools MCP calls; none of those
tools is installed; the note at the top and the inline notes govern their use.

To update: copy the files again from that repository at a newer commit, make the same
changes, and record the commit here. Never copy the source's hooks, scripts, evals or
plugin files (see ADR 0013 and ADR 0020).
