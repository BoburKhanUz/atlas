import { describe, expect, it } from 'vitest'
import { budgetLevel } from '@/lib/admin/budget'

describe('budgetLevel', () => {
  it('is violet below 70%, amber from 70%, red from 90% (the server warns at >= 70% and >= 90%)', () => {
    expect(budgetLevel(0)).toBe('violet')
    expect(budgetLevel(0.6999)).toBe('violet')
    expect(budgetLevel(0.7)).toBe('amber')
    expect(budgetLevel(0.8999)).toBe('amber')
    expect(budgetLevel(0.9)).toBe('red')
    expect(budgetLevel(1.25)).toBe('red')
  })

  it('has no level when the share is unknown', () => {
    expect(budgetLevel(null)).toBeNull()
  })
})
