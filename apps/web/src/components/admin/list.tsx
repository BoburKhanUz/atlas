'use client'

import { useEffect, useRef, useState, useTransition, type ReactNode } from 'react'
import { usePathname, useRouter, useSearchParams } from 'next/navigation'
import { useTranslations } from 'next-intl'
import { ChevronLeft, ChevronRight, SearchX } from 'lucide-react'
import { formatCount } from '@/lib/admin/format'

/** The panel's lists (Foydalanuvchilar, Audit jurnali): a filter, the "nothing found" panel and the pager. */

/** The address's value when it is one of `allowed`, else the first. */
export function pick<T extends string>(value: string | null, allowed: readonly T[]): T {
  return allowed.includes(value as T) ? (value as T) : allowed[0]
}

/** The page of the address: a whole number from 1 to 10 000 (the API's limit), else 1. */
export function pageOf(value: string | null): number {
  const n = Number(value)
  return Number.isInteger(n) && n >= 1 && n <= 10000 ? n : 1
}

/**
 * Changes the list's address: a null or empty value, or the filter's default
 * (`defaults`), leaves its key out; any change but the page's starts from page 1.
 *
 * The address follows a change only when its navigation ends, so a change made
 * before that starts from the last address asked for, not from the one still
 * shown: two filters changed quickly are both kept.
 */
export function useListAddress(defaults: Record<string, string> = {}) {
  const router = useRouter()
  const pathname = usePathname()
  const shown = useSearchParams().toString()
  const [navigating, startNavigation] = useTransition()
  const asked = useRef<string | null>(null)
  useEffect(() => {
    if (!navigating) asked.current = null
  }, [navigating])
  return (changes: Record<string, string | null>) => {
    const next = new URLSearchParams(asked.current ?? shown)
    for (const [key, value] of Object.entries(changes)) {
      if (value === null || value === '' || value === defaults[key]) next.delete(key)
      else next.set(key, value)
    }
    if (!('page' in changes)) next.delete('page')
    const query = next.toString()
    asked.current = query
    startNavigation(() => router.push(query ? `${pathname}?${query}` : pathname))
  }
}

/** A search box's text: what was typed, until the address's value (`committed`) changes; `clear` goes back to the address's value. */
export function useTypedText(committed: string): { text: string; type: (text: string) => void; clear: () => void } {
  const [typed, setTyped] = useState<{ for: string; text: string } | null>(null)
  return { text: typed?.for === committed ? typed.text : committed, type: (text) => setTyped({ for: committed, text }), clear: () => setTyped(null) }
}

export const lastPage = (total: number, pageSize: number) => Math.max(1, Math.ceil(total / pageSize))

export function FilterSelect<T extends string>({ label, value, options, onChange }: { label: string; value: T; options: { value: T; label: string }[]; onChange: (v: T) => void }) {
  return (
    <label className="flex min-w-0 flex-col gap-1.5 text-sm font-medium">
      {label}
      <select
        value={value}
        onChange={(e) => onChange(e.target.value as T)}
        className="h-11 min-w-0 rounded-xl border border-input bg-card px-3 text-base outline-none focus-visible:border-ring focus-visible:ring-[3px] focus-visible:ring-ring/30"
      >
        {options.map((o) => (
          <option key={o.value} value={o.value}>
            {o.label}
          </option>
        ))}
      </select>
    </label>
  )
}

export function Nobody({ children }: { children: ReactNode }) {
  return (
    <div className="flex flex-col items-center gap-3 px-5 py-12 text-center">
      <span aria-hidden className="inline-flex size-12 items-center justify-center rounded-2xl bg-secondary text-primary">
        <SearchX className="size-6" />
      </span>
      {children}
    </div>
  )
}

/** "1–25 / 120" and Oldingi / Keyingi; nothing when there is nothing to page through. */
export function Pager({ page, pageSize, shown, total, onPage }: { page: number; pageSize: number; shown: number; total: number; onPage: (page: number) => void }) {
  const t = useTranslations('admin.list')
  const from = (page - 1) * pageSize + 1
  const to = from + shown - 1
  const last = lastPage(total, pageSize)
  if (shown === 0 && total <= pageSize) return null
  const button =
    'inline-flex min-h-11 items-center gap-1.5 rounded-full border border-border/70 bg-card px-4 text-[15px] font-semibold hover:bg-secondary disabled:pointer-events-none disabled:opacity-50'
  return (
    <nav aria-label={t('pages')} className="flex flex-wrap items-center justify-between gap-3 px-1">
      <p className="text-sm text-muted-foreground">{shown > 0 ? t('range', { from: formatCount(from), to: formatCount(to), total: formatCount(total) }) : null}</p>
      {total > pageSize && (
        <div className="flex gap-2">
          <button type="button" className={button} disabled={page <= 1} onClick={() => onPage(page - 1)}>
            <ChevronLeft aria-hidden className="size-4" />
            {t('previous')}
          </button>
          <button type="button" className={button} disabled={page >= last} onClick={() => onPage(page + 1)}>
            {t('next')}
            <ChevronRight aria-hidden className="size-4" />
          </button>
        </div>
      )}
    </nav>
  )
}
