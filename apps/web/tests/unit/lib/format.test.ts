import { describe, expect, it } from 'vitest'
import { formatSom, tashkentDate } from '@/lib/format'

describe('the shared formats', () => {
  it('money in tiyin, shown in whole so‘m with a no-break space between thousands', () => {
    expect(formatSom(4_900_000)).toBe('49\u00a0000 so‘m')
    expect(formatSom(49_000_000)).toBe('490\u00a0000 so‘m')
    expect(formatSom(100_000)).toBe('1\u00a0000 so‘m')
    expect(formatSom(99)).toBe('0 so‘m')
  })
  it('the Tashkent day of a moment', () => {
    expect(tashkentDate('2026-12-31T20:00:00Z')).toBe('01.01.2027')
    expect(tashkentDate('2026-12-31T18:59:59Z')).toBe('31.12.2026')
    expect(tashkentDate('2026-12-23T10:00:00Z')).toBe('23.12.2026')
  })
})
