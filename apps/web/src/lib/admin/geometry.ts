/**
 * The geometry of the statistics pages' charts, kept apart from the markup so
 * it can be checked by hand.
 */

export type Arc = { dash: number; start: number }

/**
 * The colour donut's arcs on a ring of length `circumference`: each value's
 * share of `base`, clockwise from the top in the values' order. Neighbours are
 * kept apart by `gap`; a single drawn part is the whole ring, with no gap. A
 * part shorter than the gap is not drawn but still takes its room.
 */
export function donutSegments(values: number[], base: number, circumference: number, gap: number): Arc[] {
  if (base <= 0) return values.map(() => ({ dash: 0, start: 0 }))
  const drawn = values.filter((v) => v > 0).length
  const space = drawn > 1 ? gap : 0
  let start = 0
  return values.map((v) => {
    const length = (v * circumference) / base
    const arc = { dash: Math.max(0, length - space), start }
    start += length
    return arc
  })
}

/** Each bar's length against the largest row; a row with no value (null) has no bar. */
export function barFractions(values: (number | null)[]): number[] {
  const largest = Math.max(0, ...values.map((v) => v ?? 0))
  return values.map((v) => (v !== null && largest > 0 ? v / largest : 0))
}
