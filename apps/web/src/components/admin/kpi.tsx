'use client'

import { useId, type ReactNode } from 'react'
import { ArrowDownRight, ArrowRight, ArrowUpRight, type LucideIcon } from 'lucide-react'
import { formatChange } from '@/lib/admin/format'
import { cn } from '@/lib/utils'
import { CARD, NoData, Pill, type PillTone } from './ui'

/** The panel's KPI card and its change pill (the approved dashboard's top row; the statistics pages use the same). */

export function ChangePill({ current, previous, tone }: { current: number; previous: number; tone?: PillTone }) {
  const change = formatChange(current, previous)
  if (!change) return null
  const Icon = change.direction === 'up' ? ArrowUpRight : change.direction === 'down' ? ArrowDownRight : ArrowRight
  const byDirection: PillTone = change.direction === 'up' ? 'success' : change.direction === 'down' ? 'danger' : 'muted'
  return (
    <Pill tone={tone ?? byDirection} className="px-2 text-[13px]">
      <Icon aria-hidden className="size-3.5" strokeWidth={2.5} />
      {change.text}
    </Pill>
  )
}

export function Kpi({
  title,
  icon: Icon,
  empty,
  value,
  change,
  caption,
  iconAboveWide = false,
  className,
}: {
  title: string
  icon: LucideIcon
  empty: boolean
  value: ReactNode
  change?: ReactNode
  caption?: ReactNode
  /** In a five-card row (from 1400 px) a title beside the icon would have about 100 px: the icon goes above it there. */
  iconAboveWide?: boolean
  className?: string
}) {
  const id = useId()
  return (
    <section aria-labelledby={id} className={cn(CARD, 'flex min-w-0 flex-col gap-3 p-5', className)}>
      <div className={cn('flex items-center gap-3', iconAboveWide && 'wide:flex-col wide:items-start')}>
        <span aria-hidden className="inline-flex size-12 shrink-0 items-center justify-center rounded-2xl bg-secondary text-primary">
          <Icon className="size-6" strokeWidth={1.75} />
        </span>
        <h2 id={id} className="min-w-0 text-[15px] font-semibold leading-snug">
          {title}
        </h2>
      </div>
      {empty ? (
        <NoData className="py-1.5" />
      ) : (
        <div className="flex flex-col gap-1">
          <div className="flex flex-wrap items-center gap-x-2 gap-y-1">
            <p className="text-[30px] font-extrabold leading-tight tracking-tight">{value}</p>
            {change}
          </div>
          {caption && <p className="text-[13px] text-muted-foreground">{caption}</p>}
        </div>
      )}
    </section>
  )
}
