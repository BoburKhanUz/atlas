'use client'

import { useTranslations } from 'next-intl'
import { Bookmark, CalendarDays, Heart, Images, MessageSquare, Sparkles, ThumbsDown, ThumbsUp, TrendingUp, X, type LucideIcon } from 'lucide-react'
import { OCCASION_LABELS } from '@/lib/admin/catalog'
import { bucketLabel, formatCount, formatPercent, tashkentDay } from '@/lib/admin/format'
import type { AdminOutfitStatistics } from '@/lib/admin/types'
import { LinesChart } from './charts'
import { ChangePill, Kpi } from './kpi'
import { AdminPage, usePeriod } from './shell'
import { Bar, CountShare } from './stats'
import { Card, EmptyState, LoadError, Skeleton } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * Obrazlar statistikasi (docs/plan/B8.md: Page map; no design of its own,
 * built in the approved Garderob statistikasi style): the period's outfit
 * candidates, saved outfits and feedback, counts and shares only. One answer
 * (GET /outfits?period) fills every card.
 */

function Kpis({ o }: { o: AdminOutfitStatistics }) {
  const t = useTranslations('admin.outfits')
  const td = useTranslations('admin.dashboard')
  const counted = (c: { current: number; previous: number }) => c.current === 0 && c.previous === 0
  return (
    <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 wide:grid-cols-4">
      <Kpi
        title={t('candidates')}
        icon={Sparkles}
        empty={counted(o.candidates)}
        value={formatCount(o.candidates.current)}
        change={<ChangePill {...o.candidates} />}
        caption={td('previous', { value: formatCount(o.candidates.previous) })}
      />
      <Kpi
        title={t('saved')}
        icon={Bookmark}
        empty={counted(o.savedOutfits)}
        value={formatCount(o.savedOutfits.current)}
        change={<ChangePill {...o.savedOutfits} />}
        caption={td('previous', { value: formatCount(o.savedOutfits.previous) })}
      />
      {/* Not capped (owner decision of 2026-12-05): saved outfits are not only saved candidates, so the note says it can pass 100%. */}
      <Kpi title={t('savedShare')} icon={Images} empty={o.savedShare === null} value={o.savedShare === null ? null : formatPercent(o.savedShare)} caption={t('savedShareNote')} />
      <Kpi title={t('likedShare')} icon={Heart} empty={o.likedShare === null} value={o.likedShare === null ? null : formatPercent(o.likedShare)} caption={t('likedShareNote')} />
    </div>
  )
}

function Tile({ icon: Icon, label, value }: { icon: LucideIcon; label: string; value: number }) {
  return (
    <div className="flex flex-col gap-1 rounded-2xl bg-secondary/60 p-4">
      <dt className="flex items-center gap-2 text-sm text-muted-foreground">
        <Icon aria-hidden className="size-4" />
        {label}
      </dt>
      <dd className="text-2xl font-extrabold tracking-tight">{formatCount(value)}</dd>
    </div>
  )
}

function Feedback({ o }: { o: AdminOutfitStatistics }) {
  const t = useTranslations('admin.outfits')
  const { liked, disliked, saved, rejected } = o.feedback
  return (
    <Card title={t('feedback')} icon={MessageSquare}>
      {liked + disliked + saved + rejected === 0 ? (
        <EmptyState />
      ) : (
        <dl className="grid grid-cols-2 gap-3 lg:grid-cols-4">
          <Tile icon={ThumbsUp} label={t('liked')} value={liked} />
          <Tile icon={ThumbsDown} label={t('disliked')} value={disliked} />
          <Tile icon={Bookmark} label={t('savedFeedback')} value={saved} />
          <Tile icon={X} label={t('rejected')} value={rejected} />
        </dl>
      )}
    </Card>
  )
}

function Occasions({ o }: { o: AdminOutfitStatistics }) {
  const t = useTranslations('admin.outfits')
  // The six occasions and the generations asked for none: they add up to Obraz takliflari.
  const rows = [
    ...o.occasions.byOccasion.map((r) => ({ key: r.occasion, label: OCCASION_LABELS[r.occasion], candidates: r.candidates })),
    { key: 'none', label: t('noOccasion'), candidates: o.occasions.withoutOccasion },
  ]
  const all = rows.reduce((a, r) => a + r.candidates, 0)
  const largest = Math.max(0, ...rows.map((r) => r.candidates))
  return (
    <Card title={t('occasions')} icon={CalendarDays}>
      {all === 0 ? (
        <EmptyState />
      ) : (
        <ul className="flex flex-col gap-3.5">
          {rows.map((r) => (
            <li key={r.key} className="grid grid-cols-[minmax(0,9.5rem)_minmax(3rem,1fr)_auto] items-center gap-3 text-[15px]">
              <span className="min-w-0">{r.label}</span>
              <Bar fraction={largest > 0 ? r.candidates / largest : 0} />
              <CountShare items={r.candidates} share={r.candidates / all} />
            </li>
          ))}
        </ul>
      )}
    </Card>
  )
}

function Series({ o, periodName }: { o: AdminOutfitStatistics; periodName: string }) {
  const t = useTranslations('admin.outfits')
  const td = useTranslations('admin.dashboard')
  const title = td('titleWithPeriod', { title: t('chart'), period: periodName })
  const { unit, buckets } = o.series
  return (
    <Card title={title} icon={TrendingUp}>
      {buckets.every((b) => b.candidates === 0 && b.savedOutfits === 0) ? (
        <EmptyState />
      ) : (
        <LinesChart
          title={title}
          series={[
            { key: 'candidates', label: t('candidates'), color: 'var(--primary)' },
            { key: 'saved', label: t('saved'), color: 'var(--warning)' },
          ]}
          buckets={buckets.map((b) => ({ key: b.start, label: bucketLabel(b.start, unit), values: [b.candidates, b.savedOutfits] }))}
        />
      )}
    </Card>
  )
}

export function OutfitsPage() {
  const t = useTranslations('admin')
  const period = usePeriod()
  const { result, retry } = useAdminData<AdminOutfitStatistics>(`/outfits?period=${period}`)
  return (
    <AdminPage title={t('outfits.title')} subtitle={tashkentDay(new Date())} withPeriod>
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
          <Kpis o={result.data} />
          <Feedback o={result.data} />
          {/* Side by side, so the chart is drawn near the size its axis text was made for. */}
          <div className="grid grid-cols-1 gap-4 xl:grid-cols-2">
            <Occasions o={result.data} />
            <Series o={result.data} periodName={t(`shell.period.${period}`)} />
          </div>
        </>
      )}
    </AdminPage>
  )
}
