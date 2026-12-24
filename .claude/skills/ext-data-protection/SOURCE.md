# Source

Third-party skill, copied on 2026-12-24 from https://github.com/Nordic-AI/production-readiness-skills
(commit `0105f3d67755a20837b7217fd36e1a5ba1cae647`, path `skills/data-protection-audit/SKILL.md`, and
`docs/CONVENTIONS.md` as `references/conventions.md`).
Licence: Apache-2.0; the licence text is `LICENSE` in this folder.

Original work by Nordic AI (https://github.com/Nordic-AI). **The files in this folder were modified
by the Lookly project** (Apache-2.0 section 4(b)); the changes are listed below.

What it is for here: personal-data inventory, encryption, retention and deletion, key management, backups.

Changes made in this project:

- Frontmatter reduced to `name` (the folder name), `description` (the orchestrator and slash-command
  wording replaced by Lookly use cases, "Report-only" added) and `license`; the source's `metadata`
  (version 0.1.0, finding-id prefix) dropped.
- Added the note at the top (this project's rules win, where to look in Lookly, report-only, the
  `team` tier with owner-gated production steps, the mapping of sibling skills that are not
  installed, Uzbek reporting).
- "Inputs": "From orchestrator ..." replaced by the Lookly inputs; GitNexus MCP calls replaced by
  grep over the sqlc queries and migrations; "Edit mode" bullets and the "Edit-mode remediation"
  headings now say fixes wait for the owner's approval.
- `references/conventions.md` (the same edited file in all four Nordic folders): a header line;
  §1 mode handling is report-only; §3 Lookly is the `team` tier with manual, owner-approved
  production steps; §4 the JSON Schema link replaced and a P0-P3 mapping added; §5 "safe to apply
  without confirmation" replaced by "after the owner approves", production and prompt changes
  added to the confirmation list; §6 GitNexus replaced by local discovery; §7 orchestrator
  replaced by the installed skills; §9 the GitNexus evidence line removed; §11-12 versioning and
  authoring checklist replaced by one line.
- `SKILL.md`: the overlap paragraph names the installed skills; the schema-discovery line names the
  goose migrations and sqlc queries.
- `SKILL.md` "Edit-mode remediation": an inline note on the "safe" list that storage changes, retention
  deletes, indexes on the production database and anything touching production data still need the
  owner's go-ahead each time (CLAUDE.md rule 8).

Not copied: the other eight skills of the collection and its orchestrator (see ADR 0020),
`schemas/`, `scripts/validate_skills.py`, `docs/skill-template.md`, CI files.

To update: copy the files again from that repository at a newer commit, make the same
changes, and record the commit here. Never copy the source's hooks, scripts, evals or
plugin files (see ADR 0013 and ADR 0020).
