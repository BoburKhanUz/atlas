# 0013. Six external skills are kept as edited copies under ext-*

- Status: accepted; amended by 0020 (seven audit skills under `ext-*`)
- Date: 2026-12-03
- Decided by: the owner (amends ADR 0006)

## Context

ADR 0006 kept external skill collections out of the repository, with one exception
(`mobile-design`), because most conflict with this project's rules. On 2026-12-03 the
owner asked for Go, PostgreSQL, Flutter and Dart skills from three collections:
alisheraxmedov/flutter-skills (MIT), Mindrally/skills (Apache-2.0) and
bobmatnyc/claude-mpm-skills (MIT). An audit read every relevant skill (39 Flutter and
Dart, 10 and 8 Go and PostgreSQL) without running anything from them.

Most were rejected: they bring another architecture (Bloc, generated Riverpod,
retrofit, freezed, `ColorScheme.fromSeed`, Gin or Echo, sqlx, golang-migrate, mocked
databases), duplicate the `lookly-*` skills, or contradict the standing rules (one says
to skip tests when asked). Installing a collection as a plugin was rejected too: the
Flutter plugin adds a hook on every session that tells Claude to run its own skill
first and logs every skill call; the Mindrally plugin brings all 265 of its skills,
including git skills that delete remote branches; the bobmatnyc collection needs its
own framework.

## Decision

- Six skills are copied into `.claude/skills/` under the prefix `ext-`, from pinned
  commits: `ext-flutter-layout`, `ext-flutter-accessibility`, `ext-flutter-performance`,
  `ext-dart-async` (flutter-skills), `ext-go-concurrency` (claude-mpm-skills) and
  `ext-postgresql` (Mindrally).
- Each folder keeps the source's `LICENSE` and a `SOURCE.md` with the repository,
  commit, the files copied and every change made. The changes: frontmatter reduced to
  `name`, `description` and `license`; the source's "Output contract" (an emoji marker on
  every reply) removed; links to skills that are not installed redirected; a note at the
  top that `CLAUDE.md` and the `lookly-*` skills win and listing what differs in this
  project; for PostgreSQL, a guard that production actions need the owner (rule 8).
- `CLAUDE.md` and the `lookly-*` skills win over any `ext-*` skill. No plugin,
  marketplace, hook, script, agent or MCP server from these collections is installed.
- `mobile-design` stays the unmodified copy described in ADR 0006.

## Consequences

- Sessions get specialist detail (layout errors, accessibility, performance, async
  Dart, Go concurrency, PostgreSQL queries) that the `lookly-*` skills only summarise.
- Every `ext-*` skill is checked by `.github/scripts/check_skills.py` in CI like the
  project skills.
- An update means copying the files again at a newer commit, making the same changes
  and recording the commit in `SOURCE.md`. A new external skill needs the owner and an
  entry here.

## Alternatives considered

- Install the collections as plugins: rejected for the hooks and the hundreds of
  unrelated or conflicting skills they bring (above).
- Copy them unchanged, as `mobile-design` is: rejected because their frontmatter fails
  the skills check, their output contract conflicts with how the owner is reported to,
  and several examples contradict project rules without a visible note.
- Install nothing: the owner chose the six skills above instead (2026-12-03).
