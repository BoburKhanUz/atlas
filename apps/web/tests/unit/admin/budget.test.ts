import { readFileSync } from 'fs'
import path from 'path'
import { describe, expect, it } from 'vitest'
import { BUDGET_AMBER, BUDGET_RED, budgetLevel, budgetPercent } from '@/lib/admin/budget'

describe('the thresholds', () => {
  it('are the ones the server sends its warning e-mails at', () => {
    const source = readFileSync(path.resolve(__dirname, '../../../../api/internal/admin/budget_warning.go'), 'utf8')
    const found = /var budgetThresholds = \[\]int\{(\d+), (\d+)\}/.exec(source)
    expect(found, 'budgetThresholds in budget_warning.go').not.toBeNull()
    expect([Number(found![2]), Number(found![1])]).toEqual([BUDGET_AMBER, BUDGET_RED])
  })
})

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

describe('budgetPercent', () => {
  it('cuts the percent to one decimal, so the card never reads 70% or 90% before the server warns', () => {
    expect(budgetPercent(359.85, 400)).toBe(89.9) // 89.9625%
    expect(budgetPercent(359.999999, 400)).toBe(89.9)
    expect(budgetPercent(360, 400)).toBe(90)
    expect(budgetPercent(279.85, 400)).toBe(69.9)
    expect(budgetPercent(280, 400)).toBe(70)
    expect(budgetPercent(184, 400)).toBe(46)
    expect(budgetPercent(0, 400)).toBe(0)
  })

  it('counts in millionths of a dollar like the server (8,10 of 9 is 90%, not 89,9%)', () => {
    expect(budgetPercent(8.1, 9)).toBe(90)
    expect(budgetPercent(11.7, 13)).toBe(90)
    expect(budgetPercent(500, 400)).toBe(125)
  })

  it('has no percent when the cost is unknown or no budget is set', () => {
    expect(budgetPercent(null, 400)).toBeNull()
    expect(budgetPercent(10, null)).toBeNull()
  })
})
