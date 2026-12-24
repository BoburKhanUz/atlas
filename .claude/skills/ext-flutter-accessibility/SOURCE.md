# Source

Third-party skill, copied on 2026-12-03 from https://github.com/alisheraxmedov/flutter-skills
(commit `11d765487f13bec98c8bd35f34ba15e97d67e9ab`, path `flutter/skills/accessibility/`: `SKILL.md`, `reference/contrast-touch.md`, `reference/semantics.md`, `reference/testing-a11y.md`, `reference/text-scaling.md`).
Licence: MIT; the licence text is `LICENSE` in this folder.

What it is for here: Flutter accessibility: semantics labels, screen readers, TextScaler and large text, contrast, 48 pt targets, guideline tests.

Changes made in this project:

- Frontmatter reduced to `name` (the folder name), `description` (unchanged) and `license`.
- Removed the `## Output contract` section (it asked every reply to open with an emoji marker, which conflicts with how this project reports).
- Renamed the `reference/` folder to `references/` and its links, so the project's skills check (`.github/scripts/check_skills.py`) verifies them.
- Links to skills of the source collection that are not installed here now point to the installed `ext-*` skill or to `lookly-flutter`.
- Added the note at the top (this project's rules win, and the points that differ here).
- 2026-12-24: the note at the top updated to the app as it is now (text-scale cap 2.0, golden tests, labels from the ARB files in three languages).

To update: copy the files again from that repository at a newer commit, make the same
changes, and record the commit here. Never copy the source's hooks, scripts, evals or
plugin files (see ADR 0013).
