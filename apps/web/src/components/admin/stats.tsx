'use client'

import { formatCount, formatPercent } from '@/lib/admin/format'

/** The statistics pages' bar and figure (the approved Garderob statistikasi design). */

/** A bar on a light track: its length is `fraction` of the track. */
export function Bar({ fraction }: { fraction: number }) {
  return (
    <span aria-hidden className="block h-3 w-full overflow-hidden rounded-full bg-secondary">
      <span className="block h-full rounded-full bg-[linear-gradient(90deg,var(--accent-bright),var(--primary))]" style={{ width: `${Math.max(0, Math.min(1, fraction)) * 100}%` }} />
    </span>
  )
}

/** "2 430 (24,6%)": a count and its share, the share muted. */
export function CountShare({ items, share }: { items: number; share: number | null }) {
  return (
    <span className="flex items-baseline justify-end gap-1.5 whitespace-nowrap tabular-nums">
      <span className="font-bold">{formatCount(items)}</span>
      <span className="text-sm text-muted-foreground">({formatPercent(share ?? 0)})</span>
    </span>
  )
}
