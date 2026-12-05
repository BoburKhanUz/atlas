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
