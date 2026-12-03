# Source

Third-party skill, copied on 2026-12-03 from https://github.com/bobmatnyc/claude-mpm-skills
(commit `718070a7d622921b01687799a1f9613f36c6f615`, path `toolchains/golang/golang-concurrency-patterns/`: `SKILL.md`).
Licence: MIT; the licence text is `LICENSE` in this folder.

What it is for here: Go concurrency: context cancellation, errgroup, bounded parallelism, channels and mutexes, races, leaks.

Changes made in this project:

- Frontmatter reduced to `name` (the folder name), `description` (unchanged) and `license`.
- The two `go test` commands carry `-tags nodynamic`, as every Go test in this project does.
- Added the note at the top (this project's rules win, and the points that differ here).

To update: copy the files again from that repository at a newer commit, make the same
changes, and record the commit here. Never copy the source's hooks, scripts, evals or
plugin files (see ADR 0013).
