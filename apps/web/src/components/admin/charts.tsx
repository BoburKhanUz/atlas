'use client'

import { useId } from 'react'
import { useTranslations } from 'next-intl'
import { axisScale } from '@/lib/admin/chart-scale'
import { monotonePath } from '@/lib/admin/curve'
import { formatCount, formatPercent } from '@/lib/admin/format'

/**
 * The panel's charts, drawn as SVG to the approved design: an area line for
 * one series, stacked bars with the parts' shares under them for several.
 * Each bucket is a group with its figures in a tooltip; the drawing itself is
 * hidden from screen readers, which read the same figures from a table.
 */
/** A dashed series (lines chart only) reads apart from the others without its colour. */
export type ChartSeries = { key: string; label: string; color: string; dashed?: boolean }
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
                {s.label}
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

/** A bar's top part: only its top corners rounded, so it sits flush on the part below. */
function topRounded(x: number, y: number, w: number, h: number, r: number): string {
  const k = Math.min(r, h, w / 2)
  return `M${x},${y + h} V${y + k} Q${x},${y} ${x + k},${y} H${x + w - k} Q${x + w},${y} ${x + w},${y + k} V${y + h} Z`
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
  const line = monotonePath(points)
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
      <FiguresTable title={title} series={[{ key: 'value', label, color }]} buckets={buckets} />
      <figcaption className="text-sm text-muted-foreground">{t('chartTotal', { total: formatCount(total) })}</figcaption>
    </figure>
  )
}

/** Several series stacked per bucket, with each part's total and share under the bars (the design's "AI so‘rovlari"). */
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
      <div className="flex flex-col gap-4">
        <svg aria-hidden viewBox={`0 0 ${WIDTH} ${HEIGHT}`} className="h-auto w-full">
          <Grid ticks={ticks} y={y} />
          {buckets.map((b, i) => {
            const x = LEFT + i * slot + (slot - bar) / 2
            const drawn = b.values.map((v, s) => ({ v, s })).filter(({ v }) => v > 0)
            let base = 0
            return (
              <g key={b.key} data-bucket={b.key}>
                <title>{`${b.label}: ${b.values.map((v, s) => `${series[s].label} ${formatCount(v)}`).join(', ')}`}</title>
                {drawn.map(({ v, s }, k) => {
                  // a thin card-coloured edge between parts, so neighbouring light colours stay apart
                  const [top, height] = [y(base + v), y(base) - y(base + v)]
                  const part =
                    k === drawn.length - 1 ? (
                      <path key={series[s].key} d={topRounded(x, top, bar, height, 4)} fill={series[s].color} stroke="var(--card)" strokeWidth={1} />
                    ) : (
                      <rect key={series[s].key} x={x} width={bar} y={top} height={height} fill={series[s].color} stroke="var(--card)" strokeWidth={1} />
                    )
                  base += v
                  return part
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
        <ul className="grid grid-cols-1 gap-x-4 gap-y-2 text-[13px] sm:grid-cols-2">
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
      <FiguresTable title={title} series={series} buckets={buckets} />
      <figcaption className="text-sm text-muted-foreground">{t('chartTotal', { total: formatCount(grand) })}</figcaption>
    </figure>
  )
}

/**
 * Several series as lines over the same buckets (Obrazlar: candidates and saved outfits, which are not parts of one
 * whole, so they are not stacked); the first has the soft area under it, the legend gives each series' total.
 */
export function LinesChart({ title, series, buckets }: { title: string; series: ChartSeries[]; buckets: ChartBucket[] }) {
  const gradient = useId()
  const { ticks, y } = axis(Math.max(0, ...buckets.flatMap((b) => b.values)))
  const x = (i: number) => LEFT + 10 + (buckets.length <= 1 ? (PLOT_W - 20) / 2 : (i / (buckets.length - 1)) * (PLOT_W - 20))
  const floor = y(0)
  const every = labelEvery(buckets.length)
  const lines = series.map((_, s) => buckets.map((b, i) => [x(i), y(b.values[s] ?? 0)] as [number, number]))
  const totals = series.map((_, s) => buckets.reduce((a, b) => a + (b.values[s] ?? 0), 0))
  const first = lines[0] ?? []
  const area = first.length > 1 ? `${monotonePath(first)} L${first[first.length - 1][0]},${floor} L${first[0][0]},${floor} Z` : ''
  return (
    <figure className="flex flex-col gap-3">
      <svg aria-hidden viewBox={`0 0 ${WIDTH} ${HEIGHT}`} className="h-auto w-full overflow-visible">
        <defs>
          <linearGradient id={gradient} x1="0" x2="0" y1="0" y2="1">
            <stop offset="0" stopColor={series[0]?.color} stopOpacity={0.25} />
            <stop offset="1" stopColor={series[0]?.color} stopOpacity={0.02} />
          </linearGradient>
        </defs>
        <Grid ticks={ticks} y={y} />
        {area && <path d={area} fill={`url(#${gradient})`} />}
        {series.map((s, k) => (
          <path
            key={s.key}
            data-series={s.key}
            d={monotonePath(lines[k])}
            fill="none"
            stroke={s.color}
            strokeWidth={2.5}
            strokeDasharray={s.dashed ? '7 5' : undefined}
            strokeLinecap="round"
            strokeLinejoin="round"
          />
        ))}
        {buckets.map((b, i) => (
          <g key={b.key} data-bucket={b.key}>
            <title>{`${b.label}: ${b.values.map((v, s) => `${series[s].label} ${formatCount(v)}`).join(', ')}`}</title>
            {series.map((s, k) => (
              <circle key={s.key} cx={lines[k][i][0]} cy={lines[k][i][1]} r={3.5} fill="var(--card)" stroke={s.color} strokeWidth={2.5} />
            ))}
            {i % every === 0 && (
              <text x={x(i)} y={HEIGHT - 6} textAnchor="middle" fontSize={FONT} fill="var(--muted-foreground)">
                {b.label}
              </text>
            )}
          </g>
        ))}
      </svg>
      <ul className="flex flex-wrap gap-x-6 gap-y-2 text-[13px]">
        {series.map((s, i) => (
          <li key={s.key} className="flex items-center gap-2">
            {/* A dashed series shows a dashed swatch, so the legend reads without its colours too. */}
            <span
              aria-hidden
              data-swatch={s.dashed ? 'dashed' : 'solid'}
              className="h-1 w-5 shrink-0 rounded-full"
              style={{ background: s.dashed ? `repeating-linear-gradient(90deg, ${s.color} 0 6px, transparent 6px 9px)` : s.color }}
            />
            <span>{s.label}</span>
            <span className="font-semibold">{formatCount(totals[i])}</span>
          </li>
        ))}
      </ul>
      <FiguresTable title={title} series={series} buckets={buckets} />
    </figure>
  )
}
