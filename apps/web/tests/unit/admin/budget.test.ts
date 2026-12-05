import { describe, expect, it } from 'vitest'
import { budgetLevel } from '@/lib/admin/budget'

describe('budgetLevel', () => {
  it('is violet below 70%, amber from 70%, red from 90% of the budget', () => {
    expect(budgetLevel(0, 400)).toBe('violet')
    expect(budgetLevel(279.99, 400)).toBe('violet')
    expect(budgetLevel(280, 400)).toBe('amber')
    expect(budgetLevel(359.99, 400)).toBe('amber')
    expect(budgetLevel(360, 400)).toBe('red')
    expect(budgetLevel(500, 400)).toBe('red')
  })

  it('compares in millionths of a dollar like the server, not the rounded share (8,10 of 9 is 90%)', () => {
    // 8.1 / 9 is 0.8999999999999999 in floating point; the server sends the 90% warning here
    expect(budgetLevel(8.1, 9)).toBe('red')
    expect(budgetLevel(11.7, 13)).toBe('red')
    expect(budgetLevel(8.099999, 9)).toBe('amber')
    expect(budgetLevel(6.3, 9)).toBe('amber')
  })

  it('has no level when the cost is unknown or no budget is set', () => {
    expect(budgetLevel(null, 400)).toBeNull()
    expect(budgetLevel(10, null)).toBeNull()
  })
})
