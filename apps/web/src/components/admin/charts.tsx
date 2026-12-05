'use client'

import { useTranslations } from 'next-intl'
import { axisScale } from '@/lib/admin/chart-scale'
import { formatCount } from '@/lib/admin/format'

/**
 * The panel's bar charts, drawn as SVG: one bar per bucket, stacked when
 * there are several series. The figures are also in a table that screen
 * readers read (the drawing itself is hidden from them).
 */
export type ChartSeries = { key: string; label: string; color: string }
export type ChartBucket = { key: string; label: string; values: number[] }

// Drawn near the size it is shown at, so the axis text reads at about 12 px.
const WIDTH = 520
const HEIGHT = 220
const LEFT = 36
const BOTTOM = 26
const TOP = 10
const FONT = 12

export function BarChart({ title, series, buckets }: { title: string; series: ChartSeries[]; buckets: ChartBucket[] }) {
  const t = useTranslations('admin.dashboard')
  const totals = buckets.map((b) => b.values.reduce((a, v) => a + v, 0))
  const { step, top } = axisScale(Math.max(0, ...totals))
  const ticks = Array.from({ length: top / step + 1 }, (_, i) => i * step)
  const plotW = WIDTH - LEFT
  const plotH = HEIGHT - BOTTOM - TOP
  const slot = plotW / Math.max(1, buckets.length)
  const bar = Math.max(2, Math.min(32, slot * 0.6))
  const labelEvery = Math.ceil(buckets.length / 7)
  const y = (v: number) => TOP + plotH - (v / top) * plotH
  const seriesTotals = series.map((_, i) => buckets.reduce((a, b) => a + (b.values[i] ?? 0), 0))

  return (
    <figure className="flex flex-col gap-3">
      <svg aria-hidden viewBox={`0 0 ${WIDTH} ${HEIGHT}`} className="h-auto w-full">
        {ticks.map((v) => (
          <g key={v}>
            <line x1={LEFT} x2={WIDTH} y1={y(v)} y2={y(v)} stroke="var(--border)" strokeWidth={1} />
            <text x={LEFT - 8} y={y(v) + 4} textAnchor="end" fontSize={FONT} fill="var(--muted-foreground)">
              {formatCount(v)}
            </text>
          </g>
        ))}
        {buckets.map((b, i) => {
          const x = LEFT + i * slot + (slot - bar) / 2
          let base = 0
          return (
            <g key={b.key} data-bucket={b.key}>
              <title>{`${b.label}: ${b.values.map((v, s) => (series.length > 1 ? `${series[s].label} ${formatCount(v)}` : formatCount(v))).join(', ')}`}</title>
              {b.values.map((v, s) => {
                if (v <= 0) return null
                const rect = <rect key={series[s].key} x={x} width={bar} y={y(base + v)} height={y(base) - y(base + v)} rx={3} fill={series[s].color} />
                base += v
                return rect
              })}
              {i % labelEvery === 0 && (
                <text x={x + bar / 2} y={HEIGHT - 6} textAnchor="middle" fontSize={FONT} fill="var(--muted-foreground)">
                  {b.label}
                </text>
              )}
            </g>
          )
        })}
      </svg>
      {series.length > 1 && (
        <ul className="flex flex-wrap gap-x-5 gap-y-2 text-sm">
          {series.map((s, i) => (
            <li key={s.key} className="inline-flex items-center gap-2">
              <span aria-hidden className="size-3 rounded-sm" style={{ background: s.color }} />
              {s.label}
              <span className="font-semibold">{formatCount(seriesTotals[i])}</span>
            </li>
          ))}
        </ul>
      )}
      <figcaption className="text-sm text-muted-foreground">{t('chartTotal', { total: formatCount(totals.reduce((a, v) => a + v, 0)) })}</figcaption>
      <table className="sr-only">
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
    </figure>
  )
}
