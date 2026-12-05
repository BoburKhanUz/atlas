'use client'

import { useId, type ReactNode } from 'react'
import { useTranslations } from 'next-intl'
import { Activity, ArrowDownRight, ArrowRight, ArrowUpRight, Gauge, History, Sparkles, UserPlus, Users, Wallet, type LucideIcon } from 'lucide-react'
import { bucketLabel, formatChange, formatCount, formatPercent, formatSeconds, formatUsd, monthName, tashkentDateTime } from '@/lib/admin/format'
import { AI_PART_LABELS, AUDIT_ACTION_LABELS, STATUS_STATE_LABELS, type AiPart, type StatusState } from '@/lib/admin/labels'
import type { AdminAuditList, AdminDashboard, AdminSystemStatus, AuditEntry } from '@/lib/admin/types'
import { cn } from '@/lib/utils'
import { BarChart, type ChartSeries } from './charts'
import { AdminPage, usePeriod } from './shell'
import { Card, EmptyState, LoadError, NoData, Skeleton } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * Boshqaruv paneli (docs/plan/B8.md, stories 15, 18, 30): the KPIs, the two
 * charts, the AI cost against the budget, AI quality and activity come in
 * one answer (GET /dashboard), so one "Qayta urinish" covers them; the
 * system status and the last actions have their own answers and cards.
 */

const PART_COLORS: Record<AiPart, string> = {
  clothing_analysis: 'var(--primary)',
  outfit_explanation: 'var(--accent-bright)',
  stylist_chat: 'var(--chart-3)',
  color_analysis: 'var(--success)',
}

const STATE_DOT: Record<StatusState, string> = {
  ok: 'bg-success',
  slow: 'bg-warning',
  down: 'bg-destructive',
  unknown: 'bg-muted-foreground',
}

function ChangeChip({ current, previous }: { current: number; previous: number }) {
  const change = formatChange(current, previous)
  if (!change) return null
  const Icon = change.direction === 'up' ? ArrowUpRight : change.direction === 'down' ? ArrowDownRight : ArrowRight
  return (
    <span className="inline-flex items-center gap-1 rounded-md bg-secondary px-2 py-0.5 text-sm font-semibold text-primary">
      <Icon aria-hidden className="size-4" />
      {change.text}
    </span>
  )
}

function Kpi({ title, icon: Icon, empty, value, children, className }: { title: string; icon: LucideIcon; empty: boolean; value: ReactNode; children?: ReactNode; className?: string }) {
  const id = useId()
  return (
    <section aria-labelledby={id} className={cn('surface-card flex min-w-0 flex-col gap-3 p-5', className)}>
      <span aria-hidden className="inline-flex size-10 shrink-0 items-center justify-center rounded-xl bg-secondary text-primary">
        <Icon className="size-5" />
      </span>
      <h2 id={id} className="text-sm font-medium leading-snug text-muted-foreground">
        {title}
      </h2>
      {empty ? (
        <NoData className="py-2" />
      ) : (
        <div className="flex flex-col gap-1.5">
          <p className="text-3xl font-bold tracking-tight">{value}</p>
          <div className="flex flex-wrap items-center gap-2 text-sm text-muted-foreground">{children}</div>
        </div>
      )}
    </section>
  )
}

function Kpis({ d }: { d: AdminDashboard }) {
  const t = useTranslations('admin.dashboard')
  const { users, ai } = d
  const cost = ai.current.costUsd
  const noCalls = ai.current.calls === 0 && ai.previous.calls === 0
  return (
    <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-5">
      <Kpi title={t('totalUsers')} icon={Users} empty={users.total === 0} value={formatCount(users.total)}>
        {t('inPeriod', { count: formatCount(users.newUsers.current) })}
      </Kpi>
      <Kpi title={t('newUsers')} icon={UserPlus} empty={users.newUsers.current === 0 && users.newUsers.previous === 0} value={formatCount(users.newUsers.current)}>
        <ChangeChip {...users.newUsers} />
        {t('previous', { value: formatCount(users.newUsers.previous) })}
      </Kpi>
      <Kpi title={t('activeUsers')} icon={Activity} empty={users.active.current === 0 && users.active.previous === 0} value={formatCount(users.active.current)}>
        <ChangeChip {...users.active} />
        {t('previous', { value: formatCount(users.active.previous) })}
      </Kpi>
      <Kpi title={t('aiCalls')} icon={Sparkles} empty={noCalls} value={formatCount(ai.current.calls)}>
        <ChangeChip current={ai.current.calls} previous={ai.previous.calls} />
        {t('previous', { value: formatCount(ai.previous.calls) })}
      </Kpi>
      {/* No call in either period: no data (the server reads such a cost as 0). Story 21: a cost it cannot work out is unknown, never $0. */}
      <Kpi title={t('aiCost')} icon={Wallet} className="sm:col-span-2 lg:col-span-1" empty={noCalls} value={cost === null ? t('costUnknown') : formatUsd(cost)}>
        {cost === null ? (
          t('costUnknownHint')
        ) : (
          <>
            {ai.previous.costUsd !== null && <ChangeChip current={cost} previous={ai.previous.costUsd} />}
            {t('previous', { value: ai.previous.costUsd === null ? t('costUnknown') : formatUsd(ai.previous.costUsd) })}
          </>
        )}
      </Kpi>
    </div>
  )
}

function Charts({ d, periodName }: { d: AdminDashboard; periodName: string }) {
  const t = useTranslations('admin.dashboard')
  const { unit, buckets } = d.series
  const usersEmpty = buckets.every((b) => b.newUsers === 0)
  const callsEmpty = buckets.every((b) => b.aiCalls.every((c) => c.calls === 0))
  const parts = Object.keys(AI_PART_LABELS) as AiPart[]
  const series: ChartSeries[] = parts.map((p) => ({ key: p, label: AI_PART_LABELS[p], color: PART_COLORS[p] }))
  const newUsersTitle = t('titleWithPeriod', { title: t('newUsers'), period: periodName })
  const aiTitle = t('titleWithPeriod', { title: t('aiCalls'), period: periodName })
  return (
    <div className="grid grid-cols-1 gap-4 xl:grid-cols-2">
      <Card title={newUsersTitle}>
        {usersEmpty ? (
          <EmptyState />
        ) : (
          <BarChart
            title={newUsersTitle}
            series={[{ key: 'newUsers', label: t('newUsers'), color: 'var(--primary)' }]}
            buckets={buckets.map((b) => ({ key: b.start, label: bucketLabel(b.start, unit), values: [b.newUsers] }))}
          />
        )}
      </Card>
      <Card title={aiTitle}>
        {callsEmpty ? (
          <EmptyState icon={Sparkles} />
        ) : (
          <BarChart
            title={aiTitle}
            series={series}
            buckets={buckets.map((b) => ({ key: b.start, label: bucketLabel(b.start, unit), values: parts.map((p) => b.aiCalls.find((c) => c.feature === p)?.calls ?? 0) }))}
          />
        )}
      </Card>
    </div>
  )
}

function BudgetCard({ d }: { d: AdminDashboard }) {
  const t = useTranslations('admin.dashboard')
  const { budget } = d
  const share = budget.share
  const fill = share === null ? null : share >= 0.9 ? 'bg-destructive' : share >= 0.7 ? 'bg-warning' : 'bg-primary'
  return (
    <Card title={t('budgetTitle', { month: monthName(budget.month) })}>
      {budget.budgetUsd === null ? (
        <div className="flex flex-col gap-1">
          <p className="text-2xl font-bold">{budget.costUsd === null ? t('costUnknown') : formatUsd(budget.costUsd)}</p>
          <p className="font-semibold">{t('budgetUnset')}</p>
          <p className="text-sm text-muted-foreground">{t('budgetUnsetHint')}</p>
        </div>
      ) : (
        <div className="flex flex-col gap-3">
          <p className="text-2xl font-bold">
            {t('budgetOf', { cost: budget.costUsd === null ? t('costUnknown') : formatUsd(budget.costUsd), budget: formatUsd(budget.budgetUsd) })}
            {share !== null && <span className="ml-2 text-base font-semibold text-muted-foreground">{formatPercent(share)}</span>}
          </p>
          {share !== null && (
            <div
              role="meter"
              aria-label={t('budgetBar')}
              aria-valuemin={0}
              aria-valuemax={100}
              aria-valuenow={Math.min(100, Math.round(share * 100))}
              aria-valuetext={formatPercent(share)}
              className="relative h-3 overflow-hidden rounded-full bg-secondary"
            >
              <div className={cn('h-full rounded-full', fill)} style={{ width: `${Math.min(1, share) * 100}%` }} />
              <span aria-hidden className="absolute inset-y-0 left-[70%] w-0.5 bg-card" />
              <span aria-hidden className="absolute inset-y-0 left-[90%] w-0.5 bg-card" />
            </div>
          )}
          <p className="text-sm text-muted-foreground">{t('budgetWarnings')}</p>
        </div>
      )}
    </Card>
  )
}

function Row({ label, value }: { label: string; value: ReactNode }) {
  return (
    <div className="flex items-baseline justify-between gap-3 border-b border-border py-2 last:border-0">
      <dt className="text-sm text-muted-foreground">{label}</dt>
      <dd className="text-right font-semibold">{value}</dd>
    </div>
  )
}

function QualityCard({ d }: { d: AdminDashboard }) {
  const t = useTranslations('admin.dashboard')
  const { failureShare, avgLatencyMs } = d.ai.current
  const { correctedShare, correctedItems, analysedItems } = d.corrections
  const none = <NoData className="font-normal" />
  return (
    <Card title={t('quality')}>
      {failureShare === null && avgLatencyMs === null && correctedShare === null ? (
        <EmptyState icon={Gauge} />
      ) : (
        <dl>
          <Row label={t('failures')} value={failureShare === null ? none : formatPercent(failureShare)} />
          <Row label={t('avgLatency')} value={avgLatencyMs === null ? none : formatSeconds(avgLatencyMs)} />
          <Row
            label={t('corrected')}
            value={correctedShare === null ? none : `${formatPercent(correctedShare)} (${formatCount(correctedItems)} / ${formatCount(analysedItems)})`}
          />
        </dl>
      )}
    </Card>
  )
}

function ActivityCard({ d, periodName }: { d: AdminDashboard; periodName: string }) {
  const t = useTranslations('admin.dashboard')
  const a = d.activity
  const rows: [string, number][] = [
    [t('itemsAdded'), a.itemsAdded],
    [t('candidates'), a.candidatesShown],
    [t('savedOutfits'), a.savedOutfits],
    [t('stylistMessages'), a.stylistMessages],
  ]
  return (
    <Card title={t('titleWithPeriod', { title: t('activity'), period: periodName })}>
      {rows.every(([, n]) => n === 0) ? (
        <EmptyState icon={Activity} />
      ) : (
        <dl>
          {rows.map(([label, n]) => (
            <Row key={label} label={label} value={formatCount(n)} />
          ))}
        </dl>
      )}
    </Card>
  )
}

function HealthCard() {
  const t = useTranslations('admin.dashboard')
  const { result, retry } = useAdminData<AdminSystemStatus>('/status')
  const rows: [string, keyof Pick<AdminSystemStatus, 'api' | 'database' | 'worker' | 'storage' | 'openai'>][] = [
    [t('api'), 'api'],
    [t('database'), 'database'],
    [t('worker'), 'worker'],
    [t('storage'), 'storage'],
    [t('openai'), 'openai'],
  ]
  return (
    <Card title={t('health')}>
      {result.state === 'loading' && <Skeleton className="h-40" />}
      {result.state === 'error' && <LoadError message={result.message} onRetry={retry} />}
      {result.state === 'ready' && (
        <ul className="flex flex-col">
          {rows.map(([label, key]) => {
            const state = result.data[key].state
            return (
              <li key={key} className="flex items-center justify-between gap-3 border-b border-border py-2.5 last:border-0">
                <span>{label}</span>
                <span className="inline-flex items-center gap-2 text-sm font-semibold">
                  <span aria-hidden className={cn('size-2.5 rounded-full', STATE_DOT[state])} />
                  {STATUS_STATE_LABELS[state]}
                </span>
              </li>
            )
          })}
        </ul>
      )}
    </Card>
  )
}

/** Who made an entry: an admin by name; the server command and the worker by what they are; an unknown e-mail as typed. */
function actorName(a: AuditEntry['actor'], t: (key: 'actorCommand' | 'actorServer') => string) {
  if (a.kind === 'admin') return a.name ?? a.email
  if (a.kind === 'command') return t('actorCommand')
  if (a.kind === 'server') return t('actorServer')
  return a.email
}

function RecentCard() {
  const t = useTranslations('admin.dashboard')
  const { result, retry } = useAdminData<AdminAuditList>('/audit')
  return (
    <Card title={t('recent')}>
      {result.state === 'loading' && <Skeleton className="h-40" />}
      {result.state === 'error' && <LoadError message={result.message} onRetry={retry} />}
      {result.state === 'ready' &&
        (result.data.entries.length === 0 ? (
          <EmptyState icon={History} />
        ) : (
          <ul className="flex flex-col">
            {result.data.entries.slice(0, 5).map((e) => (
              <li key={e.id} className="flex flex-col gap-0.5 border-b border-border py-2.5 last:border-0 sm:flex-row sm:items-baseline sm:justify-between sm:gap-4">
                <span className="min-w-0">
                  <span className="font-semibold">{AUDIT_ACTION_LABELS[e.action]}</span>
                  <span className="text-muted-foreground"> · {actorName(e.actor, t)}</span>
                  {e.target?.label && <span className="block truncate text-sm text-muted-foreground">{e.target.label}</span>}
                </span>
                <time dateTime={e.at} className="shrink-0 text-sm text-muted-foreground">
                  {tashkentDateTime(e.at)}
                </time>
              </li>
            ))}
          </ul>
        ))}
    </Card>
  )
}

export function DashboardPage() {
  const t = useTranslations('admin')
  const period = usePeriod()
  const { result, retry } = useAdminData<AdminDashboard>(`/dashboard?period=${period}`)
  const periodName = t(`shell.period.${period}`)
  return (
    <AdminPage title={t('dashboard.title')} withPeriod>
      {result.state === 'loading' && (
        <div aria-busy="true" className="flex flex-col gap-4">
          <p className="sr-only">{t('errors.loading')}</p>
          <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-5">
            {[0, 1, 2, 3, 4].map((i) => (
              <Skeleton key={i} className="h-32" />
            ))}
          </div>
          <Skeleton className="h-72" />
        </div>
      )}
      {result.state === 'error' && <LoadError message={result.message} onRetry={retry} />}
      {result.state === 'ready' && (
        <>
          <Kpis d={result.data} />
          <Charts d={result.data} periodName={periodName} />
          <div className="grid grid-cols-1 gap-4 lg:grid-cols-3">
            <BudgetCard d={result.data} />
            <QualityCard d={result.data} />
            <ActivityCard d={result.data} periodName={periodName} />
          </div>
        </>
      )}
      <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
        <HealthCard />
        <RecentCard />
      </div>
    </AdminPage>
  )
}
