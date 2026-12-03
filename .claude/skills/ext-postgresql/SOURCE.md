# Source

Third-party skill, copied on 2026-12-03 from https://github.com/Mindrally/skills
(commit `7682ca77710e0971eab4e0ae5dddfa281aea0ba5`, path `postgresql-best-practices/`: `SKILL.md`).
Licence: Apache-2.0; the licence text is `LICENSE` in this folder.

Original work by Mindrally (https://github.com/Mindrally/skills), converted there from
PatrickJS/awesome-cursorrules. **The files in this folder were modified by the Lookly project**
(Apache-2.0 section 4(b)); the changes are listed below.

What it is for here: PostgreSQL: data types, indexes, EXPLAIN ANALYZE, CTEs, window functions, JSONB, locks.

Changes made in this project:

- Frontmatter reduced to `name` (the folder name), `description` (unchanged) and `license`.
- Replaced the `SERIAL` id advice and the PgBouncer transaction-pooling advice; added a production guard to the Maintenance, Security and Monitoring sections.
- Added the note at the top (this project's rules win, and the points that differ here).

To update: copy the files again from that repository at a newer commit, make the same
changes, and record the commit here. Never copy the source's hooks, scripts, evals or
plugin files (see ADR 0013).
