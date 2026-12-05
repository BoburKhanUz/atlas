'use client'

import { formatCount, formatPercent } from '@/lib/admin/format'
import { barFractions } from '@/lib/admin/geometry'

/** The statistics pages' bars and figures (the approved Garderob statistikasi design). */

/** A bar on a light track: its length is `fraction` of the track. */
export function Bar({ fraction }: { fraction: number }) {
  return (
    <span aria-hidden className="block h-3 w-full overflow-hidden rounded-full bg-secondary">
      <span data-bar className="block h-full rounded-full bg-[linear-gradient(90deg,var(--accent-bright),var(--primary))]" style={{ width: `${Math.max(0, Math.min(1, fraction)) * 100}%` }} />
    </span>
  )
}

/** "2 430 (24,6%)": a count and its share, the share muted. With no share (nothing to share in), the count alone. */
export function CountShare({ items, share }: { items: number; share: number | null }) {
  return (
    <span className="flex items-baseline justify-end gap-1.5 whitespace-nowrap tabular-nums">
      <span className="font-bold">{formatCount(items)}</span>
      {share !== null && <span className="text-sm text-muted-foreground">({formatPercent(share)})</span>}
    </span>
  )
}

export type BarRow = { key: string; label: string; items: number; share: number | null }

/** Rows of a label, a bar against the largest row and the count with its share. */
export function BarList({ rows }: { rows: BarRow[] }) {
  const fractions = barFractions(rows.map((r) => r.items))
  return (
    <ul className="flex flex-col gap-3.5">
      {rows.map((r, i) => (
        <li key={r.key} className="grid grid-cols-[minmax(0,9.5rem)_minmax(3rem,1fr)_auto] items-center gap-3 text-[15px]">
          <span className="min-w-0">{r.label}</span>
          <Bar fraction={fractions[i]} />
          <CountShare items={r.items} share={r.share} />
        </li>
      ))}
    </ul>
  )
}
