import { describe, expect, it } from 'vitest'
import { barFractions, donutSegments } from '@/lib/admin/geometry'

// Worked out by hand on a ring of length 100.
describe('the colour donut’s arcs', () => {
  it('clockwise from the top in the parts’ order, each its count over the base, a gap between neighbours', () => {
    expect(donutSegments([50, 30, 20], 100, 100, 1)).toEqual([
      { dash: 49, start: 0 },
      { dash: 29, start: 50 },
      { dash: 19, start: 80 },
    ])
  })
  it('one part is the whole ring, with no gap', () => {
    expect(donutSegments([10], 10, 100, 1)).toEqual([{ dash: 100, start: 0 }])
    expect(donutSegments([0, 7, 0], 7, 100, 1)).toEqual([
      { dash: 0, start: 0 },
      { dash: 100, start: 0 },
      { dash: 0, start: 100 },
    ])
  })
  it('a part shorter than the gap is not drawn; an empty part takes no room', () => {
    expect(donutSegments([199, 1], 200, 100, 1)).toEqual([
      { dash: 98.5, start: 0 },
      { dash: 0, start: 99.5 },
    ])
    expect(donutSegments([5, 0, 5], 10, 100, 1)).toEqual([
      { dash: 49, start: 0 },
      { dash: 0, start: 50 },
      { dash: 49, start: 50 },
    ])
  })
  it('nothing counted: nothing drawn', () => {
    expect(donutSegments([0, 0], 0, 100, 1)).toEqual([
      { dash: 0, start: 0 },
      { dash: 0, start: 0 },
    ])
  })
})

describe('the statistics bars', () => {
  it('each row against the largest one', () => {
    expect(barFractions([2430, 1215, 0])).toEqual([1, 0.5, 0])
  })
  it('a row with no share has no bar and does not set the scale', () => {
    expect(barFractions([0.2, null, 0.1])).toEqual([1, 0, 0.5])
  })
  it('nothing counted: no bar', () => {
    expect(barFractions([0, 0])).toEqual([0, 0])
    expect(barFractions([])).toEqual([])
  })
})
