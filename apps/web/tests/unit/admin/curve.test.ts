import { describe, expect, it } from 'vitest'
import { monotonePath } from '@/lib/admin/curve'

/** Every number in a path, in order. */
const numbers = (d: string) => (d.match(/-?\d+(\.\d+)?/g) ?? []).map(Number)
/** The y of every point and control point (the path is x,y pairs). */
const ys = (d: string) => numbers(d).filter((_, i) => i % 2 === 1)

describe('monotonePath', () => {
  it('draws nothing for no point, a move for one, a straight curve for two', () => {
    expect(monotonePath([])).toBe('')
    expect(monotonePath([[10, 20]])).toBe('M10,20')
    // two points: the control points lie on the line, a third of the way from each end
    expect(
      numbers(
        monotonePath([
          [0, 30],
          [30, 0],
        ]),
      ),
    ).toEqual([0, 30, 10, 20, 20, 10, 30, 0])
  })

  it('never bends above the highest point or below the lowest (no overshoot)', () => {
    // SVG y grows downwards: 12 is the top line, 200 the floor
    const d = monotonePath([
      [0, 200],
      [100, 12],
      [200, 12],
      [300, 200],
    ])
    expect(Math.min(...ys(d))).toBe(12)
    expect(Math.max(...ys(d))).toBe(200)
    const zigzag = monotonePath([
      [0, 100],
      [50, 20],
      [100, 180],
      [150, 20],
      [200, 100],
    ])
    expect(Math.min(...ys(zigzag))).toBeGreaterThanOrEqual(20)
    expect(Math.max(...ys(zigzag))).toBeLessThanOrEqual(180)
  })

  it('flattens steep neighbouring tangents so a bend never passes the next point (the Fritsch–Carlson step)', () => {
    // without the step, the second segment's first control point falls below the floor (y 200)
    const d = monotonePath([
      [0, 200],
      [10, 199],
      [20, 100],
      [30, 100],
    ])
    expect(Math.max(...ys(d))).toBeLessThanOrEqual(200)
    // every control point lies between its segment's two ends
    const p = numbers(d)
    for (let i = 2; i + 5 < p.length; i += 6) {
      const [ya, c1, c2, yb] = [p[i - 1], p[i + 1], p[i + 3], p[i + 5]]
      for (const c of [c1, c2]) expect(c >= Math.min(ya, yb) && c <= Math.max(ya, yb)).toBe(true)
    }
  })

  it('stays flat along equal values', () => {
    const d = monotonePath([
      [0, 50],
      [10, 50],
      [20, 50],
    ])
    expect(new Set(ys(d))).toEqual(new Set([50]))
  })
})
