'use client'

import { useState, type FormEvent, type ReactNode } from 'react'
import Link from 'next/link'
import { usePathname, useRouter, useSearchParams } from 'next/navigation'
import { useTranslations } from 'next-intl'
import { ChevronLeft, ChevronRight, Search, SearchX } from 'lucide-react'
import { formatCount, tashkentDate, tashkentDateTime } from '@/lib/admin/format'
import { USER_STATUS_LABELS } from '@/lib/admin/labels'
import type { AdminUserList } from '@/lib/admin/types'
import { cn } from '@/lib/utils'
import { AdminPage } from './shell'
import { CARD, LoadError, Pill, PrimaryButton, Skeleton } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * Foydalanuvchilar (docs/plan/B8.md: Page map, story 9): the e-mail search
 * (part of the address, at least 3 characters; the API refuses a shorter
 * one, so none is sent), Holat and Ro‘yxatdan o‘tgan, 25 a page, newest
 * first; a row opens the user's card. The search, the filters and the page
 * are in the address, so a reload or a link keeps them (the top bar's
 * search opens this page with ?search=).
 */

const STATUSES = ['all', 'active', 'blocked'] as const
const JOINED = ['all', '7d', '30d', '90d'] as const
type Status = (typeof STATUSES)[number]
type Joined = (typeof JOINED)[number]

const PAGE_SIZE = 25
const MIN_SEARCH = 3

/** The address's value when it is one of `allowed`, else the first. */
function pick<T extends string>(value: string | null, allowed: readonly T[]): T {
  return allowed.includes(value as T) ? (value as T) : allowed[0]
}

/** The page of the address: a whole number from 1, else 1. */
function pageOf(value: string | null): number {
  const n = Number(value)
  return Number.isInteger(n) && n >= 1 && n <= 10000 ? n : 1
}

function useFilters() {
  const params = useSearchParams()
  const search = (params.get('search') ?? '').trim()
  return {
    search,
    // Counted as the API counts it (UTF-16 units).
    searchTooShort: search !== '' && search.length < MIN_SEARCH,
    status: pick<Status>(params.get('status'), STATUSES),
    joined: pick<Joined>(params.get('joined'), JOINED),
    page: pageOf(params.get('page')),
  }
}

function FilterSelect<T extends string>({ label, value, options, onChange }: { label: string; value: T; options: { value: T; label: string }[]; onChange: (v: T) => void }) {
  return (
    <label className="flex min-w-0 flex-col gap-1.5 text-sm font-medium">
      {label}
      <select
        value={value}
        onChange={(e) => onChange(e.target.value as T)}
        className="h-11 rounded-xl border border-input bg-card px-3 text-base outline-none focus-visible:border-ring focus-visible:ring-[3px] focus-visible:ring-ring/30"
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

function UsersTable({ list }: { list: AdminUserList }) {
  const t = useTranslations('admin.users')
  const router = useRouter()
  const none = <span className="text-muted-foreground">{t('noValue')}</span>
  const columns = ['email', 'name', 'joined', 'lastActive', 'items', 'savedOutfits', 'status'] as const
  return (
    // A table wider than a narrow screen scrolls inside its card, not the page; the region takes the focus so a keyboard can scroll it.
    <div role="region" aria-label={t('title')} tabIndex={0} className="overflow-x-auto rounded-[20px] outline-none focus-visible:ring-[3px] focus-visible:ring-ring/30">
      <table aria-label={t('title')} className="w-full min-w-[56rem] border-collapse text-left text-[15px]">
        <thead>
          <tr className="border-b border-border/70 text-sm text-muted-foreground">
            {columns.map((c) => (
              <th key={c} scope="col" className={cn('px-4 py-3 font-semibold', (c === 'items' || c === 'savedOutfits') && 'text-right')}>
                {t(`columns.${c}`)}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {list.users.map((u) => {
            const href = `/admin/users/${encodeURIComponent(u.id)}`
            return (
              // The e-mail is the row's link (keyboard and screen readers); a click anywhere on the row does the same.
              <tr key={u.id} onClick={() => router.push(href)} className="cursor-pointer border-b border-border/70 last:border-0 hover:bg-secondary/50">
                <td className="max-w-[18rem] px-4 py-3 font-semibold [overflow-wrap:anywhere]">
                  <Link href={href} onClick={(e) => e.stopPropagation()} className="text-primary hover:underline">
                    {u.email}
                  </Link>
                </td>
                <td className="px-4 py-3">{u.name ?? none}</td>
                <td className="whitespace-nowrap px-4 py-3">{tashkentDate(u.createdAt)}</td>
                <td className="whitespace-nowrap px-4 py-3">{u.lastActiveAt ? tashkentDateTime(u.lastActiveAt) : none}</td>
                <td className="px-4 py-3 text-right tabular-nums">{formatCount(u.items)}</td>
                <td className="px-4 py-3 text-right tabular-nums">{formatCount(u.savedOutfits)}</td>
                <td className="px-4 py-3">
                  <Pill tone={u.status === 'active' ? 'success' : 'danger'}>{USER_STATUS_LABELS[u.status]}</Pill>
                </td>
              </tr>
            )
          })}
        </tbody>
      </table>
    </div>
  )
}

const lastPage = (list: AdminUserList) => Math.max(1, Math.ceil(list.total / PAGE_SIZE))

function Nobody({ children }: { children: ReactNode }) {
  return (
    <div className="flex flex-col items-center gap-3 px-5 py-12 text-center">
      <span aria-hidden className="inline-flex size-12 items-center justify-center rounded-2xl bg-secondary text-primary">
        <SearchX className="size-6" />
      </span>
      {children}
    </div>
  )
}

function Pager({ list, onPage }: { list: AdminUserList; onPage: (page: number) => void }) {
  const t = useTranslations('admin.users')
  const from = (list.page - 1) * PAGE_SIZE + 1
  const to = from + list.users.length - 1
  const last = lastPage(list)
  if (list.users.length === 0 && list.total <= PAGE_SIZE) return null // nothing to page through
  const button =
    'inline-flex min-h-11 items-center gap-1.5 rounded-full border border-border/70 bg-card px-4 text-[15px] font-semibold hover:bg-secondary disabled:pointer-events-none disabled:opacity-50'
  return (
    <nav aria-label={t('pages')} className="flex flex-wrap items-center justify-between gap-3 px-1">
      <p className="text-sm text-muted-foreground">{list.users.length > 0 ? t('range', { from: formatCount(from), to: formatCount(to), total: formatCount(list.total) }) : null}</p>
      {list.total > PAGE_SIZE && (
        <div className="flex gap-2">
          <button type="button" className={button} disabled={list.page <= 1} onClick={() => onPage(list.page - 1)}>
            <ChevronLeft aria-hidden className="size-4" />
            {t('previous')}
          </button>
          <button type="button" className={button} disabled={list.page >= last} onClick={() => onPage(list.page + 1)}>
            {t('next')}
            <ChevronRight aria-hidden className="size-4" />
          </button>
        </div>
      )}
    </nav>
  )
}

function Results({ path, onPage }: { path: string; onPage: (page: number) => void }) {
  const t = useTranslations('admin.users')
  const tErr = useTranslations('admin.errors')
  const { result, retry } = useAdminData<AdminUserList>(path)
  if (result.state === 'loading') {
    return (
      <div aria-busy="true" className={cn(CARD, 'flex flex-col gap-3 p-5')}>
        <p className="sr-only">{tErr('loading')}</p>
        {[0, 1, 2, 3, 4].map((i) => (
          <Skeleton key={i} className="h-10" />
        ))}
      </div>
    )
  }
  if (result.state === 'error') return <LoadError message={result.message} onRetry={retry} />
  const list = result.data
  return (
    <>
      <div className={CARD}>
        {list.users.length === 0 && list.total > 0 ? (
          // A page past the last one (the list got shorter since, or an old link): the users are on an earlier page.
          <Nobody>
            <p className="font-semibold">{t('pastEnd', { total: formatCount(list.total) })}</p>
            <PrimaryButton type="button" variant="outline" onClick={() => onPage(lastPage(list))}>
              {t('lastPage')}
            </PrimaryButton>
          </Nobody>
        ) : list.users.length === 0 ? (
          <Nobody>
            <p className="font-semibold">{t('none')}</p>
          </Nobody>
        ) : (
          <UsersTable list={list} />
        )}
      </div>
      <Pager list={list} onPage={onPage} />
    </>
  )
}

export function UsersPage() {
  const t = useTranslations('admin.users')
  const router = useRouter()
  const pathname = usePathname()
  const params = useSearchParams()
  const f = useFilters()
  // The box keeps what was typed; the address (and so the list) changes on "Qidirish".
  const [typed, setTyped] = useState<{ for: string; text: string } | null>(null)
  const text = typed?.for === f.search ? typed.text : f.search

  const go = (changes: Record<string, string | null>) => {
    const next = new URLSearchParams(params.toString())
    for (const [key, value] of Object.entries(changes)) {
      if (value === null || value === '' || value === 'all') next.delete(key)
      else next.set(key, value)
    }
    if (!('page' in changes)) next.delete('page') // a new search or filter starts from page 1
    const query = next.toString()
    router.push(query ? `${pathname}?${query}` : pathname)
  }

  const submit = (e: FormEvent) => {
    e.preventDefault()
    setTyped(null)
    go({ search: text.trim() })
  }

  const query = new URLSearchParams()
  if (f.search && !f.searchTooShort) query.set('search', f.search)
  query.set('status', f.status)
  query.set('joined', f.joined)
  query.set('page', String(f.page))

  return (
    <AdminPage title={t('title')} withSearch={false}>
      <div className={cn(CARD, 'flex flex-col gap-4 p-5 md:flex-row md:items-end')}>
        <form onSubmit={submit} className="flex min-w-0 flex-1 flex-col gap-1.5">
          <label htmlFor="users-search" className="text-sm font-medium">
            {t('search')}
          </label>
          <div className="flex gap-2">
            <div className="relative min-w-0 flex-1">
              <Search aria-hidden className="pointer-events-none absolute left-3.5 top-1/2 size-5 -translate-y-1/2 text-muted-foreground" />
              <input
                id="users-search"
                type="search"
                value={text}
                maxLength={254}
                placeholder={t('searchPlaceholder')}
                aria-invalid={f.searchTooShort || undefined}
                aria-describedby={f.searchTooShort ? 'users-search-short' : undefined}
                onChange={(e) => setTyped({ for: f.search, text: e.target.value })}
                className="h-11 w-full rounded-xl border border-input bg-card pl-11 pr-3 text-base outline-none focus-visible:border-ring focus-visible:ring-[3px] focus-visible:ring-ring/30 aria-invalid:border-destructive"
              />
            </div>
            <PrimaryButton type="submit">{t('searchSubmit')}</PrimaryButton>
          </div>
        </form>
        <div className="grid grid-cols-2 gap-4 md:w-[22rem]">
          <FilterSelect label={t('status')} value={f.status} onChange={(v) => go({ status: v })} options={STATUSES.map((s) => ({ value: s, label: s === 'all' ? t('any') : USER_STATUS_LABELS[s] }))} />
          <FilterSelect label={t('joined')} value={f.joined} onChange={(v) => go({ joined: v })} options={JOINED.map((j) => ({ value: j, label: j === 'all' ? t('any') : t(`joinedPeriod.${j}`) }))} />
        </div>
      </div>
      {f.searchTooShort ? (
        <div className={CARD}>
          <Nobody>
            <p id="users-search-short" role="alert" className="font-semibold text-destructive">
              {t('searchShort')}
            </p>
          </Nobody>
        </div>
      ) : (
        <Results path={`/users?${query.toString()}`} onPage={(page) => go({ page: String(page) })} />
      )}
    </AdminPage>
  )
}
