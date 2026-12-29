'use client'

import { useEffect, useState, useSyncExternalStore } from 'react'
import { useTranslations } from 'next-intl'

/** How long an earlier answer may stand without a word: a normal refresh is over before that. */
const QUIET_MS = 700

let running = 0
const listeners = new Set<() => void>()
function change(by: number) {
  running += by
  listeners.forEach((l) => l())
}

/** Counts a refresh of an earlier answer that is on the screen, until the returned function is called. */
export function showRefreshing(): () => void {
  change(1)
  return () => change(-1)
}

function subscribe(listener: () => void) {
  listeners.add(listener)
  return () => {
    listeners.delete(listener)
  }
}

/** "Yangilanmoqda…" over the page while what it shows is from an earlier visit and the fresh answer is slow to come. */
export function Refreshing() {
  const active = useSyncExternalStore(subscribe, () => running > 0, () => false)
  return active ? <SlowRefresh /> : null
}

function SlowRefresh() {
  const t = useTranslations('admin.errors')
  const [slow, setSlow] = useState(false)
  useEffect(() => {
    const timer = setTimeout(() => setSlow(true), QUIET_MS)
    return () => clearTimeout(timer)
  }, [])
  return (
    <div role="status" className="pointer-events-none fixed inset-x-0 top-3 z-20 flex justify-center">
      {slow && <p className="rounded-full border border-border/70 bg-card px-4 py-2 text-sm font-semibold text-muted-foreground shadow-pop">{t('refreshing')}</p>}
    </div>
  )
}
