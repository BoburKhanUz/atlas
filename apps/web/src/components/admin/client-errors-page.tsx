'use client'

import { useTranslations } from 'next-intl'
import { Bug, Info, OctagonAlert, Smartphone, Tag, TrendingUp, TriangleAlert } from 'lucide-react'
import { bucketLabel, formatCount, tashkentDateTime, tashkentDay } from '@/lib/admin/format'
import type { AdminClientErrors } from '@/lib/admin/types'
import { cn } from '@/lib/utils'
import { AreaChart } from './charts'
import { ChangePill, Kpi } from './kpi'
import { AdminPage, usePeriod } from './shell'
import { BarList } from './stats'
import { Card, EmptyState, LoadError, Pill, Skeleton } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * Xatoliklar (docs/plan/P1-admin-insights.md, P1.3): the error reports the
 * apps sent in the period, as the server stored them (scrubbed, no user, no
 * stack, kept 90 days): how many, per platform and app version, over time,
 * and the most frequent groups. One answer (GET /client-errors?period)
 * fills every card.
 */

function PrivacyNote() {
  const t = useTranslations('admin.clientErrors')
  return (
    <p role="note" className="flex items-center gap-3 rounded-[20px] border border-primary/15 bg-secondary/70 px-5 py-4 text-[17px] font-bold tracking-tight">
      <Info aria-hidden className="size-6 shrink-0 text-primary" strokeWidth={1.75} />
      {t('private')}
    </p>
  )
}

/** A share of the period's reports, 0 when there are none (the cards then show the empty state). */
const shareOf = (n: number, of: number) => (of === 0 ? 0 : n / of)

function Kpis({ e }: { e: AdminClientErrors }) {
  const t = useTranslations('admin.clientErrors')
  const td = useTranslations('admin.dashboard')
  const { reports } = e
  return (
    <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
      <Kpi
        title={t('reports')}
        icon={Bug}
        empty={reports.current === 0 && reports.previous === 0}
        value={formatCount(reports.current)}
        // More errors is worse: the pill is red when the count goes up.
        change={<ChangePill {...reports} tone={reports.current > reports.previous ? 'danger' : reports.current < reports.previous ? 'success' : 'muted'} />}
        caption={td('previous', { value: formatCount(reports.previous) })}
      />
      <Kpi title={t('fatal')} icon={OctagonAlert} empty={reports.current === 0} value={formatCount(e.fatal)} caption={t('fatalCaption')} />
    </div>
  )
}

function Platforms({ e }: { e: AdminClientErrors }) {
  const t = useTranslations('admin.clientErrors')
  return (
    <Card title={t('platforms')} icon={Smartphone}>
      {e.reports.current === 0 ? (
        <EmptyState />
      ) : (
        <BarList rows={e.platforms.map((p) => ({ key: p.platform, label: t(`platform.${p.platform}`), count: p.reports, share: shareOf(p.reports, e.reports.current) }))} />
      )}
    </Card>
  )
}

function Versions({ e }: { e: AdminClientErrors }) {
  const t = useTranslations('admin.clientErrors')
  return (
    <Card title={t('versions')} icon={Tag}>
      {e.appVersions.length === 0 ? (
        <EmptyState />
      ) : (
        <BarList rows={e.appVersions.map((v) => ({ key: v.appVersion, label: v.appVersion, count: v.reports, share: shareOf(v.reports, e.reports.current) }))} />
      )}
    </Card>
  )
}

function Series({ e, periodName }: { e: AdminClientErrors; periodName: string }) {
  const t = useTranslations('admin.clientErrors')
  const td = useTranslations('admin.dashboard')
  const title = td('titleWithPeriod', { title: t('chart'), period: periodName })
  const { unit, buckets } = e.series
  return (
    <Card title={title} icon={TrendingUp}>
      {buckets.every((b) => b.reports === 0) ? (
        <EmptyState />
      ) : (
        <AreaChart title={title} label={t('chartLabel')} color="var(--destructive)" buckets={buckets.map((b) => ({ key: b.start, label: bucketLabel(b.start, unit), values: [b.reports] }))} />
      )}
    </Card>
  )
}

function Groups({ e }: { e: AdminClientErrors }) {
  const t = useTranslations('admin.clientErrors')
  const TH = 'py-2 pr-4 font-semibold last:pr-0'
  const TD = 'py-2.5 pr-4 last:pr-0'
  return (
    <Card title={t('groups')} icon={TriangleAlert}>
      <p className="-mt-2 text-sm text-muted-foreground">{t('groupsNote')}</p>
      {e.groups.length === 0 ? (
        <EmptyState />
      ) : (
        <div role="group" aria-label={t('groups')} tabIndex={0} className="-mx-1 overflow-x-auto px-1 outline-none focus-visible:ring-[3px] focus-visible:ring-ring/30">
          <table className="w-full min-w-[44rem] border-collapse text-left text-[15px]">
            <caption className="sr-only">{t('groups')}</caption>
            <thead>
              <tr className="border-b border-border/70 text-sm text-muted-foreground">
                <th scope="col" className={TH}>
                  {t('error')}
                </th>
                <th scope="col" className={TH}>
                  {t('platforms')}
                </th>
                <th scope="col" className={cn(TH, 'text-right')}>
                  {t('count')}
                </th>
                <th scope="col" className={cn(TH, 'text-right')}>
                  {t('lastAt')}
                </th>
              </tr>
            </thead>
            <tbody>
              {e.groups.map((g) => (
                <tr key={`${g.platform}/${g.kind}/${g.errorType}/${g.message}`} className="border-b border-border/70 align-top last:border-0">
                  <td className={cn(TD, 'min-w-0')}>
                    <span className="flex flex-col gap-1">
                      <code className="font-semibold [overflow-wrap:anywhere]">{g.errorType}</code>
                      {g.message && <span className="text-sm text-muted-foreground [overflow-wrap:anywhere]">{g.message}</span>}
                      {g.fatal > 0 && (
                        <Pill tone="danger" className="w-fit px-2 text-[13px]">
                          {t('fatalCount', { count: formatCount(g.fatal) })}
                        </Pill>
                      )}
                    </span>
                  </td>
                  <td className={TD}>
                    <span className="flex flex-col">
                      <span>{t(`platform.${g.platform}`)}</span>
                      <span className="text-sm text-muted-foreground">
                        <code>{g.kind}</code> · {t('version', { version: g.appVersion })}
                      </span>
                    </span>
                  </td>
                  <td className={cn(TD, 'text-right font-bold tabular-nums')}>{formatCount(g.reports)}</td>
                  <td className={cn(TD, 'whitespace-nowrap text-right tabular-nums')}>{tashkentDateTime(g.lastAt)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </Card>
  )
}

export function ClientErrorsPage() {
  const t = useTranslations('admin')
  const period = usePeriod()
  const { result, retry } = useAdminData<AdminClientErrors>(`/client-errors?period=${period}`, { remember: true })
  return (
    <AdminPage title={t('clientErrors.title')} subtitle={tashkentDay(new Date())} withPeriod>
      <PrivacyNote />
      {result.state === 'loading' && (
        <div aria-busy="true" className="flex flex-col gap-4">
          <p className="sr-only">{t('errors.loading')}</p>
          <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
            {[0, 1].map((i) => (
              <Skeleton key={i} className="h-36 rounded-[20px]" />
            ))}
          </div>
          <Skeleton className="h-72 rounded-[20px]" />
        </div>
      )}
      {result.state === 'error' && <LoadError message={result.message} onRetry={retry} />}
      {result.state === 'ready' && (
        <>
          <Kpis e={result.data} />
          <Series e={result.data} periodName={t(`shell.period.${period}`)} />
          <div className="grid grid-cols-1 gap-4 xl:grid-cols-2">
            <Platforms e={result.data} />
            <Versions e={result.data} />
          </div>
          <Groups e={result.data} />
        </>
      )}
    </AdminPage>
  )
}
