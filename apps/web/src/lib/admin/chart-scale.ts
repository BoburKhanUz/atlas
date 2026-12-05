/** The axis's step and top: a round step (1, 2 or 5 times a power of ten) giving about four whole-number lines, at least 0–4. */
export function axisScale(max: number): { step: number; top: number } {
  if (max <= 4) return { step: 1, top: 4 }
  const raw = max / 4
  const power = 10 ** Math.floor(Math.log10(raw))
  const step = [1, 2, 5, 10].map((m) => m * power).find((s) => s >= raw)!
  return { step, top: Math.ceil(max / step) * step }
}
