# Source

Third-party skill, copied on 2026-12-24 from https://github.com/mfkocalar/OWASP-Security-Skills
(commit `244acdc71155ece1ce860bca626a0c7191d65312`, version 1.1.0, path `skills/owasp-security-audit/`:
`SKILL.md`; `references/` `LICENSE.md`, `top10.md`, `api-top10.md`, `masvs.md`, `llm.md`, `asvs.md`,
`vulnerable-patterns.md`, `owasp-urls.json`; and the repository's `LICENSE` and `NOTICE`).

Licences (see `NOTICE`):
- `SKILL.md`: MIT, licence text in `LICENSE`. **Modified by the Lookly project**; changes below.
- Everything in `references/`: CC BY-SA 4.0 (adaptations of OWASP Foundation works by the
  source's authors), as stated in `references/LICENSE.md` and `NOTICE`. These files are copied
  **unmodified** and must stay unmodified: an edit to them would itself have to be shared under
  CC BY-SA 4.0. They are separate documents; no project code is derived from them.
- Not affiliated with or endorsed by the OWASP Foundation.

What it is for here: the OWASP checklists (Top 10 2025, API Security Top 10 2023, MASVS 2.1.0,
LLM Top 10 2026, ASVS 5.0.0) and the evidence-based report shape for a security audit, next to
`lookly-security` (project gates) and the Trail of Bits plugins (tools).

Changes made in this project (`SKILL.md` only):

- Frontmatter reduced to `name` (the folder name), `description` (Kubernetes and Agentic removed,
  quotation marks dropped) and `license`.
- Added the note at the top (this project's rules win, report-only, where each reference applies in
  Lookly, no scripts, references stay unmodified, secrets and production steps go to the owner).
- Step 2 "Run the quick scan" replaced: the bundled `scripts/quick_scan.py` is not copied or run;
  grep and the Trail of Bits `static-analysis` tools take its place.
- Routing table: the Kubernetes and Agentic rows removed; Flutter/Dart added to the MASVS row.
- Citation rule: "append the new entry to `references/owasp-urls.json`" replaced by "link the index
  page; do not edit the file".
- Reference index: the Kubernetes, Agentic, `assets/examples/` and Scripts entries removed, with a
  line saying what was not copied.

Not copied: `references/kubernetes-top10.md` (no Kubernetes in Lookly), `references/agentic.md`
(Lookly's AI calls use no tools; `llm.md` still mentions it), `references/output-contract.md`,
`references/sarif-mapping.md`, `assets/` (schemas, CWE policy, the example files that
`vulnerable-patterns.md` and `top10.md` point to), `scripts/`, the `secure-coding-practices` skill
(overlaps this one and `lookly-security`), `benchmark/`, `install.sh`, `.claude-plugin/`.

To update: copy the files again at a newer commit, make the same changes to `SKILL.md`, keep
`references/` unmodified, and record the commit here (see ADR 0013 and ADR 0019).
