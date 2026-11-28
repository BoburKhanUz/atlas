# Parity with the TypeScript backend

The Go backend must behave like the Next.js API it replaced where clients depend on it
(removed in B7.6; its sources are in git history at e57764f, and the recorded vectors
under `apps/api/testdata/golden/` are now fixed).
"Behave like" has three strengths; pick the right one per area.

| Strength | Areas | How it is checked |
|---|---|---|
| **Exact** | Outfit engine (pure scoring and ordering), catalog validation, quota and consent rules, error codes and statuses, session protocol | Golden vectors: fixed `{input, output}` records under `apps/api/testdata/golden/` (recorded from the TypeScript code before B7.6); Go must give byte-equal output |
| **Within tolerance** | Colour analysis, colour cross-check, deterministic mock vision, image variants (all depend on libvips pixel output) | Same golden inputs (fixture images); compare the decisions (season, undertone, primary colour, dimensions) exactly and floating values within an agreed tolerance recorded in the test and the ADR |
| **Same contract** | Everything else | Contract tests plus the Playwright e2e suite against the Go server |

## Golden vectors

1. The records were generated from the TypeScript code at a known commit (most JSON
   headers record it as `sourceCommit`, and the script as `generatedBy`) by scripts under `apps/web/scripts/`, removed with it in B7.6 (git
   history at e57764f). They cannot be regenerated and are never edited to make Go pass.
2. A new case is written by hand, its expected output taken from an independent source
   (the TypeScript code at e57764f read by hand, the contract, the spec in `docs/`, or
   an owner decision), never from the Go code under test. Say in the record or the
   commit where the expected output came from.
3. The Go test loads every record and compares. A mismatch is investigated, never
   "regenerated away".

## Traps that break exact parity

- `Math.round` rounds half up (towards +∞); Go's `math.Round` rounds half away from zero.
  Reproduce it as `r := math.Floor(x); if x-r >= 0.5 { r++ }` — not `math.Floor(x+0.5)`,
  which returns 1 for `0.49999999999999994` where JavaScript returns 0. Test that value and
  negative halves (`-2.5` gives `-2` in JavaScript).
- JavaScript sorts are stable; use `sort.SliceStable` / `slices.SortStableFunc`.
- Number-to-string conversions (`String(seed)`) feed hashes: reproduce JavaScript's
  shortest round-trip formatting (`strconv.FormatFloat(f, 'g', -1, 64)` differs for some
  values; test them).
- Float expressions may be fused into FMA on arm64; write explicit `float64(...)`
  conversions around intermediate results that must round.
- Dates: the TypeScript code uses UTC milliseconds and Tashkent days; never use the
  server's local time zone.
