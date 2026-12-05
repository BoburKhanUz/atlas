import { describe, expect, it } from 'vitest'
import { axisScale } from '@/lib/admin/chart-scale'

describe('axisScale', () => {
  it('shows 0–4 by ones for small counts, nothing included', () => {
    expect(axisScale(0)).toEqual({ step: 1, top: 4 })
    expect(axisScale(3)).toEqual({ step: 1, top: 4 })
    expect(axisScale(4)).toEqual({ step: 1, top: 4 })
  })

  it('takes a round step and the first line at or above the highest bar', () => {
    expect(axisScale(5)).toEqual({ step: 2, top: 6 })
    expect(axisScale(37)).toEqual({ step: 10, top: 40 })
    expect(axisScale(40)).toEqual({ step: 10, top: 40 })
    expect(axisScale(41)).toEqual({ step: 20, top: 60 })
    expect(axisScale(165)).toEqual({ step: 50, top: 200 })
    expect(axisScale(1000)).toEqual({ step: 500, top: 1000 })
  })
})
