/** A coordinate as written into a path: two decimals at most. */
const n = (v: number) => String(Math.round(v * 100) / 100)

/**
 * A smooth SVG path through the points (x strictly increasing) that never bends past
 * its neighbours: monotone cubic interpolation (Fritsch–Carlson). Between two
 * points the curve stays within their values, so a peak is never drawn higher
 * than it is and a line never dips below the axis.
 */
export function monotonePath(points: [number, number][]): string {
  if (points.length === 0) return ''
  const [x0, y0] = points[0]
  if (points.length === 1) return `M${n(x0)},${n(y0)}`
  const last = points.length - 1
  const slope = points.slice(0, last).map(([x, y], i) => (points[i + 1][1] - y) / (points[i + 1][0] - x))
  const tangent = points.map((_, i) => {
    if (i === 0) return slope[0]
    if (i === last) return slope[last - 1]
    const [a, b] = [slope[i - 1], slope[i]]
    return a * b <= 0 ? 0 : (a + b) / 2
  })
  for (let i = 0; i < last; i++) {
    if (slope[i] === 0) {
      tangent[i] = 0
      tangent[i + 1] = 0
      continue
    }
    const a = tangent[i] / slope[i]
    const b = tangent[i + 1] / slope[i]
    const r = a * a + b * b
    if (r > 9) {
      const t = 3 / Math.sqrt(r)
      tangent[i] = t * a * slope[i]
      tangent[i + 1] = t * b * slope[i]
    }
  }
  let d = `M${n(x0)},${n(y0)}`
  for (let i = 0; i < last; i++) {
    const [xa, ya] = points[i]
    const [xb, yb] = points[i + 1]
    const h = (xb - xa) / 3
    d += ` C${n(xa + h)},${n(ya + tangent[i] * h)} ${n(xb - h)},${n(yb - tangent[i + 1] * h)} ${n(xb)},${n(yb)}`
  }
  return d
}
