'use client'

import type { ReactNode } from 'react'
import Link from 'next/link'
import { useTranslations } from 'next-intl'
import { ChevronRight, Database, Info, TriangleAlert } from 'lucide-react'
import { budgetLevel, budgetPercent, type BudgetLevel } from '@/lib/admin/budget'
import { formatPercent, formatUsd, monthName } from '@/lib/admin/format'
import type { AiBudget } from '@/lib/admin/types'
import { cn } from '@/lib/utils'
import { Card, Pill, type PillTone } from './ui'

/** A small grey line with an info icon under a card's figures. */
export function Note({ children }: { children: ReactNode }) {
  return (
    <p className="flex items-start gap-2 text-[13px] text-muted-foreground">
      <Info aria-hidden className="mt-0.5 size-4 shrink-0" />
      <span>{children}</span>
    </p>
  )
}

/**
 * This month's AI cost against the monthly budget (Boshqaruv paneli and AI markazi): violet below 70%, amber from 70%,
 * red from 90% (lib/admin/budget), the marks at 70% and 90%. `canChange` (a Super Admin on AI markazi) adds the way to
 * the budget's setting.
 */
export function BudgetCard({ budget, canChange = false }: { budget: AiBudget; canChange?: boolean }) {
  const t = useTranslations('admin.dashboard')
  const percent = budgetPercent(budget.costUsd, budget.budgetUsd)
  const level = budgetLevel(budget.costUsd, budget.budgetUsd)
  const fill: Record<BudgetLevel, string> = { violet: 'bg-accent-bright', amber: 'bg-warning', red: 'bg-destructive' }
  const tone: Record<BudgetLevel, PillTone> = { violet: 'primary', amber: 'warning', red: 'danger' }
  const cost = budget.costUsd === null ? t('costUnknown') : formatUsd(budget.costUsd)
  return (
    <Card title={t('budgetTitle', { month: monthName(budget.month) })} icon={Database}>
      {budget.budgetUsd === null ? (
        <div className="flex flex-col gap-1">
          <p className="text-[32px] font-extrabold leading-tight tracking-tight">{cost}</p>
          <p className="font-semibold">{t('budgetUnset')}</p>
          <p className="text-sm text-muted-foreground">
            {t.rich('budgetUnsetHint', {
              link: (chunks) => (
                <Link href="/admin/settings#ai-budget" className="font-semibold text-primary hover:underline">
                  {chunks}
                </Link>
              ),
            })}
          </p>
        </div>
      ) : (
        <div className="flex flex-col gap-3">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <p className="text-[32px] font-extrabold leading-tight tracking-tight">
              {cost}
              <span className="text-2xl font-bold text-muted-foreground"> / {formatUsd(budget.budgetUsd)}</span>
            </p>
            {level && percent !== null && (
              <Pill tone={tone[level]} className="text-base" testId="budget-share">
                {formatPercent(percent / 100)}
              </Pill>
            )}
          </div>
          {budget.costUsd === null && <p className="text-sm text-muted-foreground">{t('costUnknownHint')}</p>}
          {level && percent !== null && (
            <div className="pb-5">
              <div
                role="meter"
                aria-label={t('budgetBar')}
                aria-valuemin={0}
                aria-valuemax={100}
                aria-valuenow={Math.min(100, Math.floor(percent))}
                aria-valuetext={formatPercent(percent / 100)}
                className="relative h-3 rounded-full bg-secondary"
              >
                <div className={cn('h-full rounded-full', fill[level])} style={{ width: `${Math.min(100, percent)}%` }} />
                {[70, 90].map((mark) => (
                  <span key={mark} aria-hidden className="absolute -top-1 flex -translate-x-1/2 flex-col items-center" style={{ left: `${mark}%` }}>
                    <span className="h-5 border-l-2 border-dashed border-primary/60" />
                    <span className="mt-0.5 text-xs text-muted-foreground">{mark}%</span>
                  </span>
                ))}
              </div>
            </div>
          )}
          {(level === 'amber' || level === 'red') && (
            <p className={cn('flex items-center gap-2 rounded-xl px-3 py-2 text-sm font-semibold', level === 'red' ? 'bg-destructive-soft text-destructive' : 'bg-warning-soft text-warning')}>
              <TriangleAlert aria-hidden className="size-5 shrink-0" />
              {t(level === 'red' ? 'budgetUsed90' : 'budgetUsed70')}
            </p>
          )}
          <Note>{t('budgetWarnings')}</Note>
        </div>
      )}
      {canChange && budget.budgetUsd !== null && (
        <Link href="/admin/settings#ai-budget" className="mt-auto inline-flex min-h-11 items-center gap-1 self-start font-semibold text-primary hover:underline">
          {t('budgetChange')}
          <ChevronRight aria-hidden className="size-4" />
        </Link>
      )}
    </Card>
  )
}
