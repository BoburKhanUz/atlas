'use client'

import { useEffect, type ReactNode } from 'react'
import { useTranslations } from 'next-intl'
import { Bot, CalendarClock, Database, HardDrive, ListOrdered, RotateCw, Server, ServerCog, Tag, type LucideIcon } from 'lucide-react'
import { Button } from '@/components/ui/button'
import { formatCount, formatInterval, tashkentDateTime } from '@/lib/admin/format'
import { JOB_LABELS, type StatusState } from '@/lib/admin/labels'
import type { AdminSystemStatus } from '@/lib/admin/types'
import { AdminPage } from './shell'
import { StatePill } from './state'
import { Card, LoadError, Skeleton } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * Tizim holati (docs/plan/B8.md: Page map, B8.7c): one answer (GET /status)
 * fills every card. "Yangilash" and a refresh every 30 seconds ask again and
 * keep the page on screen meanwhile; the server caches the storage check, so
 * the page cannot flood the storage.
 */

const REFRESH_MS = 30_000

function StateCard({ title, icon, state, children }: { title: string; icon: LucideIcon; state: StatusState; children: ReactNode }) {
  return (
    <Card title={title} icon={icon}>
      <div className="flex flex-col items-start gap-2">
        <StatePill state={state} />
        <div className="flex flex-col gap-0.5 text-sm text-muted-foreground [overflow-wrap:anywhere]">{children}</div>
      </div>
    </Card>
  )
}

function States({ s }: { s: AdminSystemStatus }) {
  const t = useTranslations('admin.status')
  const { api, database, worker, storage, openai } = s
  return (
    <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3 wide:grid-cols-5">
      <StateCard title={t('api')} icon={Server} state={api.state}>
        <p>{t('version', { version: api.version })}</p>
        <p>{t('startedAt', { time: tashkentDateTime(api.startedAt) })}</p>
      </StateCard>
      <StateCard title={t('database')} icon={Database} state={database.state}>
        <p>{database.pingMs === null ? t('noAnswer') : t('ping', { value: formatCount(database.pingMs) })}</p>
      </StateCard>
      <StateCard title={t('worker')} icon={ServerCog} state={worker.state}>
        <p>{worker.leaderUntil === null ? t('noLeader') : t('leaderUntil', { time: tashkentDateTime(worker.leaderUntil) })}</p>
      </StateCard>
      <StateCard title={t('storage')} icon={HardDrive} state={storage.state}>
        <p>{storage.checkMs === null ? t('noAnswer') : t('storageCheck', { value: formatCount(storage.checkMs) })}</p>
        <p>{t('storageCheckedAt', { time: tashkentDateTime(storage.checkedAt) })}</p>
      </StateCard>
      <StateCard title={t('openai')} icon={Bot} state={openai.state}>
        {openai.calls === 0 ? (
          <p>{t('openaiNone')}</p>
        ) : (
          <>
            <p>{t('openaiCalls', { calls: formatCount(openai.calls), failed: formatCount(openai.failed) })}</p>
            {openai.medianMs !== null && <p>{t('openaiMedian', { value: formatCount(openai.medianMs) })}</p>}
          </>
        )}
      </StateCard>
    </div>
  )
}

function Jobs({ s }: { s: AdminSystemStatus }) {
  const t = useTranslations('admin.status')
  return (
    <Card title={t('jobs')} icon={CalendarClock}>
      {/* On a phone the table may scroll sideways: the scrolling box takes the keyboard focus so it can be scrolled without a mouse. */}
      <div tabIndex={0} role="group" aria-label={t('jobs')} className="-mx-5 overflow-x-auto px-5 focus-visible:outline-2 focus-visible:outline-primary">
        <table className="w-full border-collapse text-left text-[15px]">
          <thead>
            <tr className="border-b border-border/70 text-sm text-muted-foreground">
              <th scope="col" className="py-2 pr-3 font-semibold">
                {t('job')}
              </th>
              <th scope="col" className="py-2 pr-3 font-semibold">
                {t('interval')}
              </th>
              <th scope="col" className="py-2 pr-3 font-semibold">
                {t('lastSuccess')}
              </th>
              <th scope="col" className="py-2 font-semibold">
                {t('state')}
              </th>
            </tr>
          </thead>
          <tbody>
            {s.jobs.map((j) => (
              <tr key={j.kind} className="border-b border-border/70 last:border-0">
                <td className="py-2.5 pr-3 font-medium">{JOB_LABELS[j.kind]}</td>
                <td className="py-2.5 pr-3 text-muted-foreground">{formatInterval(j.intervalMinutes)}</td>
                <td className="whitespace-nowrap py-2.5 pr-3">{j.lastSuccessAt === null ? <span className="text-muted-foreground">{t('never')}</span> : tashkentDateTime(j.lastSuccessAt)}</td>
                <td className="py-2.5">
                  <StatePill state={j.state} />
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </Card>
  )
}

function Figures({ title, icon, rows }: { title: string; icon: LucideIcon; rows: [string, string][] }) {
  return (
    <Card title={title} icon={icon}>
      <dl className="flex flex-col">
        {rows.map(([label, value]) => (
          <div key={label} className="flex items-baseline justify-between gap-3 border-b border-border/70 py-2 last:border-0">
            <dt className="text-muted-foreground">{label}</dt>
            <dd className="text-right font-bold tabular-nums [overflow-wrap:anywhere]">{value}</dd>
          </div>
        ))}
      </dl>
    </Card>
  )
}

export function StatusPage() {
  const t = useTranslations('admin')
  const { result, retry, reload } = useAdminData<AdminSystemStatus>('/status')

  // Asks again every 30 seconds while the page is open; "Yangilash" asks at once.
  useEffect(() => {
    const timer = setInterval(reload, REFRESH_MS)
    return () => clearInterval(timer)
  }, [reload])

  const refresh = (
    <div className="flex flex-wrap items-center gap-x-4 gap-y-2">
      <Button variant="outline" className="h-11 px-4" onClick={reload}>
        <RotateCw aria-hidden />
        {t('status.refresh')}
      </Button>
      <p className="text-sm text-muted-foreground">
        {result.state === 'ready' && <span>{t('status.checkedAt', { time: tashkentDateTime(result.data.checkedAt) })} · </span>}
        {t('status.autoRefresh')}
      </p>
    </div>
  )

  return (
    <AdminPage title={t('status.title')} aside={refresh}>
      {result.state === 'loading' && (
        <div aria-busy="true" className="flex flex-col gap-4">
          <p className="sr-only">{t('errors.loading')}</p>
          <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3 wide:grid-cols-5">
            {[0, 1, 2, 3, 4].map((i) => (
              <Skeleton key={i} className="h-32 rounded-[20px]" />
            ))}
          </div>
          <Skeleton className="h-56 rounded-[20px]" />
        </div>
      )}
      {result.state === 'error' && <LoadError message={result.message} onRetry={retry} />}
      {result.state === 'ready' && (
        <>
          <States s={result.data} />
          <Jobs s={result.data} />
          <div className="grid grid-cols-1 gap-4 md:grid-cols-2">
            <Figures
              title={t('status.queue')}
              icon={ListOrdered}
              rows={[
                [t('status.waiting'), formatCount(result.data.queue.waiting)],
                [t('status.retrying'), formatCount(result.data.queue.retrying)],
                [t('status.failed24h'), formatCount(result.data.queue.failed24h)],
              ]}
            />
            <Figures
              title={t('status.versions')}
              icon={Tag}
              rows={[
                [t('status.server'), result.data.versions.server],
                [t('status.schema'), String(result.data.versions.schema)],
                [t('status.minApp'), result.data.versions.minAppVersion ?? t('status.notSet')],
              ]}
            />
          </div>
        </>
      )}
    </AdminPage>
  )
}
