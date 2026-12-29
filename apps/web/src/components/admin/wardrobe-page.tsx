'use client'

import { useTranslations } from 'next-intl'
import { Database, Info, Layers, Palette, Shirt, Sparkles, SquarePlus, TrendingUp, UserPlus } from 'lucide-react'
import { CATEGORY_LABELS, COLORS } from '@/lib/admin/catalog'
import { bucketLabel, formatCount, formatDecimal, formatPercent, tashkentDay } from '@/lib/admin/format'
import { barFractions, donutSegments } from '@/lib/admin/geometry'
import type { AdminWardrobeStatistics } from '@/lib/admin/types'
import { cn } from '@/lib/utils'
import { AreaChart } from './charts'
import { ChangePill, Kpi } from './kpi'
import { Bar, BarList, CountShare } from './stats'
import { AdminPage, usePeriod } from './shell'
import { Card, EmptyState, LoadError, Skeleton } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * Garderob statistikasi (docs/plan/B8.md: Page map, stories 16 and 18),
 * built to the owner's approved design (apps/web/design/admin-wardrobe-approved.webp):
 * counts and shares across all wardrobes, never a user, a picture or an item
 * (the API sends none). One answer (GET /wardrobe?period) fills every card.
 */

// Boshqa: the colours outside the top seven, in the panel's light violet.
const OTHER_COLOR = 'color-mix(in srgb, var(--accent-bright) 22%, var(--card))'

function PrivacyNote() {
  const t = useTranslations('admin.wardrobe')
  return (
    <p role="note" className="flex items-center gap-3 rounded-[20px] border border-primary/15 bg-secondary/70 px-5 py-4 text-[17px] font-bold tracking-tight">
      <Info aria-hidden className="size-6 shrink-0 text-primary" strokeWidth={1.75} />
      {t('private')}
    </p>
  )
}

function Kpis({ w }: { w: AdminWardrobeStatistics }) {
  const t = useTranslations('admin.wardrobe')
  const td = useTranslations('admin.dashboard')
  const { total, owners, averagePerOwner, added } = w.items
  return (
    <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 wide:grid-cols-4">
      <Kpi title={t('total')} icon={Shirt} empty={total === 0} value={formatCount(total)} caption={td('inPeriod', { count: formatCount(added.current) })} />
      <Kpi title={t('owners')} icon={UserPlus} empty={owners === 0} value={formatCount(owners)} caption={t('ownersCaption')} />
      <Kpi
        title={t('average')}
        icon={Layers}
        empty={averagePerOwner === null}
        value={averagePerOwner === null ? null : t('averageValue', { value: formatDecimal(averagePerOwner) })}
        caption={t('averageCaption')}
      />
      <Kpi
        title={t('added')}
        icon={SquarePlus}
        empty={added.current === 0 && added.previous === 0}
        value={formatCount(added.current)}
        change={<ChangePill {...added} />}
        caption={td('previous', { value: formatCount(added.previous) })}
      />
    </div>
  )
}

function Categories({ w }: { w: AdminWardrobeStatistics }) {
  const t = useTranslations('admin.wardrobe')
  return (
    <Card title={t('categories')} icon={Database}>
      {w.items.total === 0 ? (
        <EmptyState />
      ) : (
        // Each bar is the category against the largest one, as in the design; the share beside it is of all items.
        // A share is null only when there are no items, which shows the empty card above.
        <BarList rows={w.categories.map((c) => ({ key: c.category, label: CATEGORY_LABELS[c.category], count: c.items, share: c.share ?? 0 }))} />
      )}
    </Card>
  )
}

const R = 40
const RING = 18
const CIRCUMFERENCE = 2 * Math.PI * R
const GAP = 0.8

function Colours({ w }: { w: AdminWardrobeStatistics }) {
  const t = useTranslations('admin.wardrobe')
  const { itemsWithColor, top, other } = w.colors
  // Boshqa always ends the legend (owner decision of 2026-12-04), "0 (0%)" when every colour is in the top.
  // A share is null only when no item has a colour, which shows the empty card instead.
  const parts = [
    ...top.map((c) => ({ key: c.color, label: COLORS[c.color].label, color: COLORS[c.color].hex, items: c.items, share: c.share ?? 0 })),
    { key: 'other', label: t('otherColor'), color: OTHER_COLOR, items: other.items, share: other.share ?? 0 },
  ]
  const arcs = donutSegments(
    parts.map((p) => p.items),
    itemsWithColor,
    CIRCUMFERENCE,
    GAP,
  )
  return (
    <Card title={t('colors')} icon={Palette}>
      {itemsWithColor === 0 ? (
        <EmptyState />
      ) : (
        <div className="grid grid-cols-1 items-center gap-6 sm:grid-cols-[minmax(0,13rem)_minmax(0,1fr)]">
          <div className="relative mx-auto aspect-square w-full max-w-[13rem]">
            <svg aria-hidden viewBox="0 0 100 100" className="size-full">
              {/* The ring's edges, so a white part (Oq) shows on the white card. */}
              <circle cx={50} cy={50} r={R + RING / 2} fill="none" stroke="var(--border)" strokeWidth={0.6} />
              <circle cx={50} cy={50} r={R - RING / 2} fill="none" stroke="var(--border)" strokeWidth={0.6} />
              {parts.map((p, i) =>
                // A part with no item, or too small to show past the gap, is not drawn (the legend still lists it).
                arcs[i].dash === 0 ? null : (
                  <circle
                    key={p.key}
                    data-segment={p.key}
                    cx={50}
                    cy={50}
                    r={R}
                    fill="none"
                    stroke={p.color}
                    strokeWidth={RING}
                    strokeDasharray={`${arcs[i].dash} ${CIRCUMFERENCE}`}
                    strokeDashoffset={-arcs[i].start}
                    transform="rotate(-90 50 50)"
                  >
                    <title>{`${p.label}: ${formatCount(p.items)} (${formatPercent(p.share)})`}</title>
                  </circle>
                ),
              )}
            </svg>
            <p className="absolute inset-0 flex flex-col items-center justify-center text-center">
              <span className="text-[26px] font-extrabold leading-tight tracking-tight">{formatCount(itemsWithColor)}</span>
              <span className="text-sm text-muted-foreground">{t('colorsCentre')}</span>
            </p>
          </div>
          <ul className="flex min-w-0 flex-col gap-2.5 text-[15px]">
            {parts.map((p) => (
              <li key={p.key} className="flex items-center gap-3">
                <span aria-hidden className="size-3.5 shrink-0 rounded-full border border-border" style={{ background: p.color }} />
                <span className="min-w-0 flex-1">{p.label}</span>
                <CountShare count={p.items} share={p.share} />
              </li>
            ))}
          </ul>
        </div>
      )}
    </Card>
  )
}

function Quality({ w }: { w: AdminWardrobeStatistics }) {
  const t = useTranslations('admin.wardrobe')
  const te = useTranslations('admin.errors')
  const measured = w.corrections.some((c) => c.analysedItems > 0)
  const fractions = barFractions(w.corrections.map((c) => c.correctedShare))
  return (
    <Card title={t('quality')} icon={Sparkles}>
      <p className="-mt-3 text-sm text-muted-foreground">{t('qualityNote')}</p>
      {!measured ? (
        <EmptyState />
      ) : (
        // The bar and the figure are their own columns, so the bars line up whatever the figure's width.
        <table className="w-full border-collapse text-left text-[15px]">
          <thead>
            <tr className="border-b border-border/70 text-sm text-muted-foreground">
              <th scope="col" className="py-2 pr-3 font-semibold">
                {t('category')}
              </th>
              <th scope="col" colSpan={2} className="py-2 text-right font-semibold">
                {t('correctedShare')}
              </th>
            </tr>
          </thead>
          <tbody>
            {w.corrections.map((c, i) => (
              <tr key={c.category} className="border-b border-border/70 last:border-0">
                <td className="py-2.5 pr-3">{CATEGORY_LABELS[c.category]}</td>
                {/* No item of the category was analysed in the period: no share and no bar, not 0%. */}
                <td aria-hidden className="w-full min-w-12 py-2.5 pr-3">
                  {c.correctedShare !== null && <Bar fraction={fractions[i]} />}
                </td>
                <td className={cn('py-2.5 text-right tabular-nums', c.correctedShare === null ? 'text-sm text-muted-foreground' : 'whitespace-nowrap font-bold')}>
                  {c.correctedShare === null ? te('noData') : formatPercent(c.correctedShare)}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </Card>
  )
}

function Series({ w, periodName }: { w: AdminWardrobeStatistics; periodName: string }) {
  const t = useTranslations('admin.wardrobe')
  const td = useTranslations('admin.dashboard')
  const title = td('titleWithPeriod', { title: t('chart'), period: periodName })
  const { unit, buckets } = w.series
  return (
    <Card title={title} icon={TrendingUp}>
      {buckets.every((b) => b.itemsAdded === 0) ? (
        <EmptyState />
      ) : (
        <AreaChart title={title} label={t('chartLabel')} color="var(--primary)" buckets={buckets.map((b) => ({ key: b.start, label: bucketLabel(b.start, unit), values: [b.itemsAdded] }))} />
      )}
    </Card>
  )
}

export function WardrobePage() {
  const t = useTranslations('admin')
  const period = usePeriod()
  const { result, retry } = useAdminData<AdminWardrobeStatistics>(`/wardrobe?period=${period}`, { remember: true })
  return (
    <AdminPage title={t('wardrobe.title')} subtitle={tashkentDay(new Date())} withPeriod>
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
          <Kpis w={result.data} />
          <div className="grid grid-cols-1 gap-4 xl:grid-cols-[minmax(0,1.15fr)_minmax(0,1fr)]">
            <Categories w={result.data} />
            <Colours w={result.data} />
          </div>
          <div className="grid grid-cols-1 gap-4 xl:grid-cols-[minmax(0,1fr)_minmax(0,1.25fr)]">
            <Quality w={result.data} />
            <Series w={result.data} periodName={t(`shell.period.${period}`)} />
          </div>
        </>
      )}
    </AdminPage>
  )
}
