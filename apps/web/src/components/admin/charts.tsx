'use client'

import { useId } from 'react'
import { useTranslations } from 'next-intl'
import { axisScale } from '@/lib/admin/chart-scale'
import { formatCount, formatPercent } from '@/lib/admin/format'

/**
 * The panel's charts, drawn as SVG to the approved design: an area line for
 * one series, stacked bars with the parts' shares beside them for several.
 * Each bucket is a group with its figures in a tooltip; the drawing itself is
 * hidden from screen readers, which read the same figures from a table.
 */
export type ChartSeries = { key: string; label: string; color: string }
export type ChartBucket = { key: string; label: string; values: number[] }

// Drawn near the size it is shown at, so the axis text reads at about 12 px.
const WIDTH = 520
const HEIGHT = 210
const LEFT = 40
const RIGHT = 8
const BOTTOM = 26
const TOP = 12
const FONT = 12
const PLOT_W = WIDTH - LEFT - RIGHT
const PLOT_H = HEIGHT - BOTTOM - TOP

function axis(max: number) {
  const { step, top } = axisScale(max)
  const ticks = Array.from({ length: top / step + 1 }, (_, i) => i * step)
  const y = (v: number) => TOP + PLOT_H - (v / top) * PLOT_H
  return { ticks, y }
}

function Grid({ ticks, y }: { ticks: number[]; y: (v: number) => number }) {
  return (
    <>
      {ticks.map((v) => (
        <g key={v}>
          <line x1={LEFT} x2={WIDTH - RIGHT} y1={y(v)} y2={y(v)} stroke="var(--border)" strokeWidth={1} />
          <text x={LEFT - 8} y={y(v) + 4} textAnchor="end" fontSize={FONT} fill="var(--muted-foreground)">
            {formatCount(v)}
          </text>
        </g>
      ))}
    </>
  )
}

/** How often the buckets' labels are written: about seven along the axis. */
const labelEvery = (n: number) => Math.ceil(n / 7)

function FiguresTable({ title, series, buckets }: { title: string; series: ChartSeries[]; buckets: ChartBucket[] }) {
  const t = useTranslations('admin.dashboard')
  // The wrapper hides it: a table grows to its content whatever its own width, so sr-only on the table itself still widens a phone's page.
  return (
    <div className="sr-only">
      <table>
        <caption>{t('chartTable', { title })}</caption>
        <thead>
          <tr>
            <th scope="col">{t('when')}</th>
            {series.map((s) => (
              <th key={s.key} scope="col">
                {series.length > 1 ? s.label : t('count')}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {buckets.map((b) => (
            <tr key={b.key}>
              <th scope="row">{b.label}</th>
              {b.values.map((v, s) => (
                <td key={series[s].key}>{formatCount(v)}</td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}

/** A smooth line through the points (Catmull-Rom as cubic Béziers) whose bends never dip below the axis. */
function smoothPath(points: [number, number][], floor: number): string {
  if (points.length === 0) return ''
  let d = `M${points[0][0]},${points[0][1]}`
  for (let i = 0; i < points.length - 1; i++) {
    const p0 = points[Math.max(0, i - 1)]
    const p1 = points[i]
    const p2 = points[i + 1]
    const p3 = points[Math.min(points.length - 1, i + 2)]
    const c1x = p1[0] + (p2[0] - p0[0]) / 6
    const c1y = Math.min(floor, p1[1] + (p2[1] - p0[1]) / 6)
    const c2x = p2[0] - (p3[0] - p1[0]) / 6
    const c2y = Math.min(floor, p2[1] - (p3[1] - p1[1]) / 6)
    d += ` C${c1x},${c1y} ${c2x},${c2y} ${p2[0]},${p2[1]}`
  }
  return d
}

/** One series as an area under a smooth line, a dot on each bucket (the design's "Yangi foydalanuvchilar"). */
export function AreaChart({ title, label, color, buckets }: { title: string; label: string; color: string; buckets: ChartBucket[] }) {
  const t = useTranslations('admin.dashboard')
  const gradient = useId()
  const values = buckets.map((b) => b.values[0] ?? 0)
  const { ticks, y } = axis(Math.max(0, ...values))
  const x = (i: number) => LEFT + 10 + (buckets.length <= 1 ? (PLOT_W - 20) / 2 : (i / (buckets.length - 1)) * (PLOT_W - 20))
  const points = values.map((v, i) => [x(i), y(v)] as [number, number])
  const floor = y(0)
  const line = smoothPath(points, floor)
  const area = points.length > 1 ? `${line} L${points[points.length - 1][0]},${floor} L${points[0][0]},${floor} Z` : ''
  const every = labelEvery(buckets.length)
  const total = values.reduce((a, v) => a + v, 0)
  return (
    <figure className="flex flex-col gap-3">
      <svg aria-hidden viewBox={`0 0 ${WIDTH} ${HEIGHT}`} className="h-auto w-full overflow-visible">
        <defs>
          <linearGradient id={gradient} x1="0" x2="0" y1="0" y2="1">
            <stop offset="0" stopColor={color} stopOpacity={0.3} />
            <stop offset="1" stopColor={color} stopOpacity={0.02} />
          </linearGradient>
        </defs>
        <Grid ticks={ticks} y={y} />
        {area && <path d={area} fill={`url(#${gradient})`} />}
        <path d={line} fill="none" stroke={color} strokeWidth={2.5} strokeLinecap="round" strokeLinejoin="round" />
        {buckets.map((b, i) => (
          <g key={b.key} data-bucket={b.key}>
            <title>{`${b.label}: ${formatCount(values[i])}`}</title>
            <circle cx={points[i][0]} cy={points[i][1]} r={4} fill="var(--card)" stroke={color} strokeWidth={2.5} />
            {i % every === 0 && (
              <text x={points[i][0]} y={HEIGHT - 6} textAnchor="middle" fontSize={FONT} fill="var(--muted-foreground)">
                {b.label}
              </text>
            )}
          </g>
        ))}
      </svg>
      <figcaption className="text-sm text-muted-foreground">{t('chartTotal', { total: formatCount(total) })}</figcaption>
      <FiguresTable title={title} series={[{ key: 'value', label, color }]} buckets={buckets} />
    </figure>
  )
}

/** Several series stacked per bucket, with each part's total and share beside the bars (the design's "AI so‘rovlari"). */
export function StackedBarChart({ title, series, buckets }: { title: string; series: ChartSeries[]; buckets: ChartBucket[] }) {
  const t = useTranslations('admin.dashboard')
  const totals = buckets.map((b) => b.values.reduce((a, v) => a + v, 0))
  const grand = totals.reduce((a, v) => a + v, 0)
  const { ticks, y } = axis(Math.max(0, ...totals))
  const slot = PLOT_W / Math.max(1, buckets.length)
  const bar = Math.max(3, Math.min(34, slot * 0.62))
  const every = labelEvery(buckets.length)
  const seriesTotals = series.map((_, i) => buckets.reduce((a, b) => a + (b.values[i] ?? 0), 0))

  return (
    <figure className="flex flex-col gap-3">
      <div className="flex flex-col gap-4 2xl:flex-row 2xl:items-center">
        <svg aria-hidden viewBox={`0 0 ${WIDTH} ${HEIGHT}`} className="h-auto w-full min-w-0 flex-1">
          <Grid ticks={ticks} y={y} />
          {buckets.map((b, i) => {
            const x = LEFT + i * slot + (slot - bar) / 2
            const drawn = b.values.map((v, s) => ({ v, s })).filter(({ v }) => v > 0)
            let base = 0
            return (
              <g key={b.key} data-bucket={b.key}>
                <title>{`${b.label}: ${b.values.map((v, s) => `${series[s].label} ${formatCount(v)}`).join(', ')}`}</title>
                {drawn.map(({ v, s }, k) => {
                  const rect = <rect key={series[s].key} x={x} width={bar} y={y(base + v)} height={y(base) - y(base + v)} rx={k === drawn.length - 1 ? 4 : 0} fill={series[s].color} />
                  base += v
                  return rect
                })}
                {i % every === 0 && (
                  <text x={x + bar / 2} y={HEIGHT - 6} textAnchor="middle" fontSize={FONT} fill="var(--muted-foreground)">
                    {b.label}
                  </text>
                )}
              </g>
            )
          })}
        </svg>
        <ul className="grid grid-cols-1 gap-x-4 gap-y-2 text-[13px] sm:grid-cols-2 2xl:w-60 2xl:shrink-0 2xl:grid-cols-1">
          {series.map((s, i) => (
            <li key={s.key} className="flex items-center gap-2">
              <span aria-hidden className="size-2.5 shrink-0 rounded-full" style={{ background: s.color }} />
              <span className="min-w-0 flex-1">{s.label}</span>
              <span className="font-semibold">{formatCount(seriesTotals[i])}</span>
              <span className="text-muted-foreground">({formatPercent(grand > 0 ? seriesTotals[i] / grand : 0)})</span>
            </li>
          ))}
        </ul>
      </div>
      <figcaption className="text-sm text-muted-foreground">{t('chartTotal', { total: formatCount(grand) })}</figcaption>
      <FiguresTable title={title} series={series} buckets={buckets} />
    </figure>
  )
}
