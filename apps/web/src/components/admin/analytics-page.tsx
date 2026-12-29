'use client'

import { useTranslations } from 'next-intl'
import { CalendarCheck, Footprints, Info, Monitor, Repeat, ShoppingBag, TrendingUp, UserCheck, Users } from 'lucide-react'
import { bucketLabel, formatCount, formatPercent, tashkentDate, tashkentDay } from '@/lib/admin/format'
import type { AdminAnalytics, RetentionDay } from '@/lib/admin/types'
import { cn } from '@/lib/utils'
import { LinesChart } from './charts'
import { Kpi } from './kpi'
import { AdminPage } from './shell'
import { BarList } from './stats'
import { Card, EmptyState, LoadError, Note, Skeleton } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * Analitika (docs/plan/P1-admin-insights.md, P1.1): the last 30 Tashkent days'
 * active users, how many come back, where they use Lookly from and the new
 * accounts' first steps, and the buying advisor's checks of the last 7 days
 * (docs/plan/BA2.md, BA2.4). Counts and shares only: the API sends no user.
 * One answer (GET /analytics) fills every card.
 */

function PrivacyNote() {
  const t = useTranslations('admin.analytics')
  return (
    <p role="note" className="flex items-center gap-3 rounded-[20px] border border-primary/15 bg-secondary/70 px-5 py-4 text-[17px] font-bold tracking-tight">
      <Info aria-hidden className="size-6 shrink-0 text-primary" strokeWidth={1.75} />
      {t('private')}
    </p>
  )
}

/** A date of the answer ("2026-12-06", a Tashkent day) as "06.12.2026". */
const dayText = (day: string) => tashkentDate(`${day}T00:00:00Z`)

function Kpis({ a }: { a: AdminAnalytics }) {
  const t = useTranslations('admin.analytics')
  const { today, week, month, stickiness } = a.activeUsers
  return (
    <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 wide:grid-cols-4">
      <Kpi title={t('activeToday')} icon={UserCheck} empty={month === 0} value={formatCount(today)} caption={t('activeCaption')} />
      <Kpi title={t('activeWeek')} icon={CalendarCheck} empty={month === 0} value={formatCount(week)} caption={t('activeCaption')} />
      <Kpi title={t('activeMonth')} icon={Users} empty={month === 0} value={formatCount(month)} caption={t('activeCaption')} />
      <Kpi
        title={t('stickiness')}
        icon={Repeat}
        empty={stickiness === null}
        value={stickiness === null ? null : formatPercent(stickiness)}
        caption={t('stickinessCaption')}
      />
    </div>
  )
}

function Days({ a }: { a: AdminAnalytics }) {
  const t = useTranslations('admin.analytics')
  const series = [
    { key: 'active', label: t('chartActive'), color: 'var(--primary)' },
    { key: 'new', label: t('chartNew'), color: 'var(--accent-bright)', dashed: true },
  ]
  return (
    <Card title={t('chart')} icon={TrendingUp}>
      {a.days.every((d) => d.active === 0 && d.newUsers === 0) ? (
        <EmptyState />
      ) : (
        <LinesChart
          title={t('chart')}
          series={series}
          buckets={a.days.map((d) => ({ key: d.day, label: bucketLabel(`${d.day}T00:00:00Z`, 'day'), values: [d.active, d.newUsers] }))}
        />
      )}
    </Card>
  )
}

function Returned({ day }: { day: RetentionDay }) {
  const t = useTranslations('admin.analytics')
  // Not measured yet (day N is still ahead for some of the cohort) or nobody to measure: no figure, not 0%.
  if (day.users === null) return <span className="text-sm text-muted-foreground">{t('notYet')}</span>
  if (day.share === null) return <span className="text-sm tabular-nums text-muted-foreground">{formatCount(day.users)}</span>
  return (
    <span className="flex flex-col items-end tabular-nums">
      <span className="font-bold">{formatPercent(day.share)}</span>
      <span className="text-sm text-muted-foreground">{formatCount(day.users)}</span>
    </span>
  )
}

function Retention({ a }: { a: AdminAnalytics }) {
  const t = useTranslations('admin.analytics')
  const TH = 'py-2 pr-4 font-semibold last:pr-0'
  const TD = 'py-2.5 pr-4 last:pr-0'
  return (
    <Card title={t('retention')} icon={Repeat}>
      <p className="-mt-2 text-sm text-muted-foreground">{t('retentionNote')}</p>
      {a.retention.every((c) => c.size === 0) ? (
        <EmptyState />
      ) : (
        <div role="group" aria-label={t('retention')} tabIndex={0} className="-mx-1 overflow-x-auto px-1 outline-none focus-visible:ring-[3px] focus-visible:ring-ring/30">
          <table className="w-full min-w-[34rem] border-collapse text-left text-[15px]">
            <caption className="sr-only">{t('retention')}</caption>
            <thead>
              <tr className="border-b border-border/70 text-sm text-muted-foreground">
                <th scope="col" className={TH}>
                  {t('cohort')}
                </th>
                {(['size', 'day1', 'day7', 'day30'] as const).map((col) => (
                  <th key={col} scope="col" className={cn(TH, 'text-right')}>
                    {t(col)}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {a.retention.map((c) => (
                <tr key={c.from} className="border-b border-border/70 align-top last:border-0">
                  <th scope="row" className={cn(TD, 'whitespace-nowrap font-normal')}>
                    {`${dayText(c.from)} – ${dayText(c.to)}`}
                  </th>
                  <td className={cn(TD, 'text-right font-bold tabular-nums')}>{formatCount(c.size)}</td>
                  {[c.day1, c.day7, c.day30].map((d, i) => (
                    <td key={i} className={cn(TD, 'text-right')}>
                      <Returned day={d} />
                    </td>
                  ))}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </Card>
  )
}

function Clients({ a }: { a: AdminAnalytics }) {
  const t = useTranslations('admin.analytics')
  const rows = [
    { key: 'web', label: t('web'), count: a.clients.web },
    { key: 'mobile', label: t('mobile'), count: a.clients.mobile },
  ]
  return (
    <Card title={t('clients')} icon={Monitor}>
      {rows.every((r) => r.count === 0) ? (
        <EmptyState />
      ) : (
        <>
          <dl className="flex flex-col gap-3 text-[15px]">
            {rows.map((r) => (
              <div key={r.key} className="flex items-baseline justify-between gap-3 border-b border-border/70 pb-3 last:border-0 last:pb-0">
                <dt>{r.label}</dt>
                <dd className="font-bold tabular-nums">{formatCount(r.count)}</dd>
              </div>
            ))}
          </dl>
          <Note>{t('clientsNote')}</Note>
        </>
      )}
    </Card>
  )
}

function Funnel({ a }: { a: AdminAnalytics }) {
  const t = useTranslations('admin.analytics')
  const registered = a.funnel.find((s) => s.step === 'registered')?.users ?? 0
  return (
    <Card title={t('funnel')} icon={Footprints}>
      <p className="-mt-2 text-sm text-muted-foreground">{t('funnelNote')}</p>
      {registered === 0 ? (
        <EmptyState />
      ) : (
        // A share is null only with no new account, which shows the empty card above.
        <BarList rows={a.funnel.map((s) => ({ key: s.step, label: t(`step.${s.step}`), count: s.users, share: s.share ?? 0 }))} />
      )}
    </Card>
  )
}

/** Xarid maslahati: the checks of the last 7 days and the share of the analysed ones added with "Sotib oldim". */
function PurchaseChecks({ a }: { a: AdminAnalytics }) {
  const t = useTranslations('admin.analytics')
  const pc = a.purchaseChecks
  const rows = [
    { key: 'checks', label: t('checks'), count: pc.checks },
    { key: 'ready', label: t('checksReady'), count: pc.ready },
    { key: 'added', label: t('checksAdded'), count: pc.added },
  ]
  const series = [
    { key: 'checks', label: t('chartChecks'), color: 'var(--primary)' },
    { key: 'ready', label: t('chartReady'), color: 'var(--success)' },
    { key: 'added', label: t('chartAdded'), color: 'var(--accent-bright)', dashed: true },
  ]
  return (
    <Card title={t('purchaseChecks')} icon={ShoppingBag}>
      <p className="-mt-2 text-sm text-muted-foreground">{t('purchaseChecksNote')}</p>
      {pc.checks === 0 ? (
        <EmptyState />
      ) : (
        <div className="grid grid-cols-1 gap-6 xl:grid-cols-[minmax(0,1fr)_minmax(0,1.6fr)]">
          <dl className="flex flex-col gap-3 text-[15px]">
            {rows.map((r) => (
              <div key={r.key} className="flex items-baseline justify-between gap-3 border-b border-border/70 pb-3">
                <dt>{r.label}</dt>
                <dd className="font-bold tabular-nums">{formatCount(r.count)}</dd>
              </div>
            ))}
            <div className="flex items-baseline justify-between gap-3">
              <dt className="flex flex-col">
                {t('checksAddedShare')}
                <span className="text-sm text-muted-foreground">{t('checksAddedShareNote')}</span>
              </dt>
              {/* Nothing analysed yet: no share, not 0%. */}
              {pc.addedShare === null ? (
                <dd className="text-sm text-muted-foreground">{t('checksNoShare')}</dd>
              ) : (
                <dd className="text-[22px] font-bold tabular-nums">{formatPercent(pc.addedShare)}</dd>
              )}
            </div>
          </dl>
          <LinesChart
            title={t('purchaseChecks')}
            series={series}
            buckets={pc.days.map((d) => ({ key: d.day, label: bucketLabel(`${d.day}T00:00:00Z`, 'day'), values: [d.checks, d.ready, d.added] }))}
          />
        </div>
      )}
    </Card>
  )
}

export function AnalyticsPage() {
  const t = useTranslations('admin')
  const { result, retry } = useAdminData<AdminAnalytics>('/analytics', { remember: true })
  return (
    <AdminPage title={t('analytics.title')} subtitle={tashkentDay(new Date())}>
      <PrivacyNote />
      {result.state === 'loading' && (
        <div aria-busy="true" className="flex flex-col gap-4">
          <p className="sr-only">{t('errors.loading')}</p>
          <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 wide:grid-cols-4">
            {[0, 1, 2, 3].map((i) => (
              <Skeleton key={i} className="h-36 rounded-[20px]" />
            ))}
          </div>
          <Skeleton className="h-72 rounded-[20px]" />
        </div>
      )}
      {result.state === 'error' && <LoadError message={result.message} onRetry={retry} />}
      {result.state === 'ready' && (
        <>
          <p className="text-sm text-muted-foreground">{t('analytics.range', { from: dayText(result.data.from) })}</p>
          <Kpis a={result.data} />
          <Days a={result.data} />
          <Retention a={result.data} />
          <div className="grid grid-cols-1 gap-4 xl:grid-cols-[minmax(0,1fr)_minmax(0,1.4fr)]">
            <Clients a={result.data} />
            <Funnel a={result.data} />
          </div>
          <PurchaseChecks a={result.data} />
        </>
      )}
    </AdminPage>
  )
}
