export type BudgetLevel = 'violet' | 'amber' | 'red'

/**
 * The budget card's state from the month's share of the budget: violet below
 * 70%, amber from 70%, red from 90% — the same `>=` as the server's warning
 * e-mails (apps/api/internal/admin/budget_warning.go). None when the cost is unknown.
 */
export function budgetLevel(share: number | null): BudgetLevel | null {
  if (share === null) return null
  if (share >= 0.9) return 'red'
  if (share >= 0.7) return 'amber'
  return 'violet'
}
