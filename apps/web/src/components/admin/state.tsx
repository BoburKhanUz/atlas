'use client'

import { STATUS_STATE_LABELS, type StatusState } from '@/lib/admin/labels'
import { cn } from '@/lib/utils'
import { Pill, type PillTone } from './ui'

/** A system state's colours (docs/plan/B8.md: Tizim holati): Ishlayapti green, Sekin amber, Ishlamayapti red, Ma’lumot yo‘q grey. */
export const STATE_DOT: Record<StatusState, string> = {
  ok: 'bg-success',
  slow: 'bg-warning',
  down: 'bg-destructive',
  unknown: 'bg-muted-foreground',
}

export const STATE_TONE: Record<StatusState, PillTone> = { ok: 'success', slow: 'warning', down: 'danger', unknown: 'muted' }

/** The state as a coloured dot and its word. */
export function StatePill({ state }: { state: StatusState }) {
  return (
    <Pill tone={STATE_TONE[state]}>
      <span aria-hidden className={cn('size-2 rounded-full', STATE_DOT[state])} />
      {STATUS_STATE_LABELS[state]}
    </Pill>
  )
}
