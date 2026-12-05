export type BudgetLevel = 'violet' | 'amber' | 'red'

/**
 * The budget card's state: violet below 70% of the budget, amber from 70%,
 * red from 90%. Worked out as the server's warning e-mails are
 * (apps/api/internal/admin/budget_warning.go): in whole millionths of a
 * dollar with `>=`, not from the rounded share, so the card and the e-mail
 * agree at the threshold ($8.10 of $9 is 90%). None when the cost is unknown
 * or no budget is set.
 */
export function budgetLevel(costUsd: number | null, budgetUsd: number | null): BudgetLevel | null {
  if (costUsd === null || budgetUsd === null) return null
  const cost = Math.round(costUsd * 1e6)
  const limit = budgetUsd * 1e6
  if (cost * 100 >= limit * 90) return 'red'
  if (cost * 100 >= limit * 70) return 'amber'
  return 'violet'
}

/**
 * The share of the budget used, as the card shows it: a percent cut (not
 * rounded) to one decimal, from the same millionths of a dollar, so it never
 * reads 70% or 90% before the server warns ($359.85 of $400 is 89.9%, not
 * 90%). None when the cost is unknown or no budget is set.
 */
export function budgetPercent(costUsd: number | null, budgetUsd: number | null): number | null {
  if (costUsd === null || budgetUsd === null) return null
  const cost = Math.round(costUsd * 1e6)
  const limit = budgetUsd * 1e6
  return Math.floor((cost * 1000) / limit) / 10
}
