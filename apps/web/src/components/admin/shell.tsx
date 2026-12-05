'use client'

import { useEffect, useRef, useState, type ReactNode } from 'react'
import Link from 'next/link'
import { usePathname, useRouter, useSearchParams } from 'next/navigation'
import { useTranslations } from 'next-intl'
import { CreditCard, KeyRound, LayoutDashboard, LogOut, Menu, ShieldCheck, X, type LucideIcon } from 'lucide-react'
import { adminMe, adminSend, onSessionEnded } from '@/lib/admin/api'
import { ROLE_LABELS } from '@/lib/admin/labels'
import { signInPath } from '@/lib/admin/return-path'
import type { AdminProfile, Period } from '@/lib/admin/types'
import { cn } from '@/lib/utils'
import { LoadError, Skeleton } from './ui'

/**
 * The panel's frame (docs/plan/B8.md: Menu and top bar): the signed-in
 * admin, the left menu and the pages inside it. A page renders only once
 * GET /me answered: with no session the sign-in page opens (story 28); a
 * request that answers 401 later means the session ended, and the sign-in
 * page says so and comes back here afterwards (story 6).
 */

type NavItem = { href: string; key: string; icon: LucideIcon }
// The menu in the design's order; Adminlar is the Super Admin's.
const NAV: NavItem[] = [{ href: '/admin', key: 'dashboard', icon: LayoutDashboard }]

/** The address being shown, for coming back to it. */
const here = () => `${window.location.pathname}${window.location.search}`

function Brand() {
  const t = useTranslations('admin.shell')
  return (
    <p className="flex items-center gap-2">
      <span className="text-2xl font-extrabold tracking-tight text-primary">Lookly</span>
      <span className="rounded-md bg-secondary px-2 py-0.5 text-sm font-semibold text-primary">{t('brandTag')}</span>
    </p>
  )
}

function Nav({ admin, onNavigate }: { admin: AdminProfile; onNavigate: () => void }) {
  const t = useTranslations('admin.shell')
  const pathname = usePathname()
  const router = useRouter()
  const [error, setError] = useState<string | null>(null)
  const isCurrent = (href: string) => (href === '/admin' ? pathname === '/admin' : pathname === href || pathname.startsWith(`${href}/`))

  async function signOut() {
    setError(null)
    try {
      await adminSend('POST', '/auth/logout')
      router.replace('/admin/login')
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err))
    }
  }

  const itemClass = 'flex min-h-11 items-center gap-3 rounded-xl px-3 text-[15px] font-medium transition-colors'
  return (
    <div className="flex h-full flex-col gap-6">
      <Brand />
      <nav aria-label={t('menu')} className="flex-1">
        <ul className="flex flex-col gap-1">
          {NAV.map(({ href, key, icon: Icon }) => (
            <li key={href}>
              <Link
                href={href}
                onClick={onNavigate}
                aria-current={isCurrent(href) ? 'page' : undefined}
                className={cn(itemClass, isCurrent(href) ? 'bg-secondary text-primary' : 'text-foreground hover:bg-secondary/60')}
              >
                <Icon aria-hidden className="size-5 shrink-0" />
                {t(`nav.${key}`)}
              </Link>
            </li>
          ))}
          <li>
            {/* Payments come with B11: shown, not usable. */}
            <span role="link" aria-disabled="true" className={cn(itemClass, 'cursor-not-allowed text-muted-foreground')}>
              <CreditCard aria-hidden className="size-5 shrink-0" />
              <span className="whitespace-nowrap">{t('nav.payments')}</span>
              <span className="ml-auto whitespace-nowrap rounded-md bg-secondary px-1.5 py-0.5 text-xs font-semibold text-primary">{t('soon')}</span>
            </span>
          </li>
        </ul>
      </nav>
      <div data-testid="admin-me" className="flex flex-col gap-3 rounded-2xl border border-border bg-background p-4">
        <div className="min-w-0">
          <p className="truncate font-semibold">{admin.name}</p>
          <p className="truncate text-sm text-muted-foreground">{ROLE_LABELS[admin.role]}</p>
        </div>
        {admin.twoFactor && (
          <p className="inline-flex w-fit items-center gap-1.5 rounded-md bg-success-soft px-2 py-1 text-xs font-semibold text-success">
            <ShieldCheck aria-hidden className="size-4" />
            {t('twoFactor')}
          </p>
        )}
        <Link href="/admin/password" onClick={onNavigate} className="inline-flex min-h-11 items-center gap-2 text-sm font-medium text-primary hover:underline">
          <KeyRound aria-hidden className="size-4" />
          {t('changePassword')}
        </Link>
        <button type="button" onClick={signOut} className="inline-flex min-h-11 items-center gap-2 text-left text-sm font-medium text-destructive hover:underline">
          <LogOut aria-hidden className="size-4" />
          {t('signOut')}
        </button>
        {error && (
          <p role="alert" className="text-sm text-destructive">
            {error}
          </p>
        )}
      </div>
    </div>
  )
}

/** The elements of the folded menu that take the focus, in order. */
const focusable = (root: HTMLElement) => Array.from(root.querySelectorAll<HTMLElement>('a[href], button:not([disabled])'))

export function AdminShell({ children }: { children: ReactNode }) {
  const t = useTranslations('admin.shell')
  const tErr = useTranslations('admin.errors')
  const router = useRouter()
  const [admin, setAdmin] = useState<AdminProfile | null>(null)
  const [failure, setFailure] = useState<string | null>(null)
  const [attempt, setAttempt] = useState(0)
  const [open, setOpen] = useState(false)
  const toggle = useRef<HTMLButtonElement>(null)
  const panel = useRef<HTMLDivElement>(null)
  // Set when the folded menu closes: its button takes the focus back once the page behind is usable again.
  const refocus = useRef(false)

  useEffect(() => {
    onSessionEnded(() => router.replace(signInPath(here(), true)))
    return () => onSessionEnded(null)
  }, [router])

  useEffect(() => {
    let alive = true
    adminMe().then(
      (me) => alive && setAdmin(me.admin),
      (err) => {
        if (!alive) return
        // No session yet: the sign-in page, without "Seans tugadi".
        if (err?.status === 401) router.replace(signInPath(here()))
        else setFailure(err instanceof Error ? err.message : String(err))
      },
    )
    return () => {
      alive = false
    }
  }, [attempt, router])

  // The folded menu is a modal dialog: the focus goes into it and stays there (the page behind is inert), and goes back
  // to its button when it closes (Escape, the scrim, the close button, a link). A window widened to the full menu closes it.
  const close = () => {
    if (open) refocus.current = true
    setOpen(false)
  }
  useEffect(() => {
    if (!open) {
      if (refocus.current) toggle.current?.focus()
      refocus.current = false
      return
    }
    const root = panel.current
    if (root) focusable(root)[0]?.focus()
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        refocus.current = true
        setOpen(false)
        return
      }
      if (e.key !== 'Tab' || !root) return
      const items = focusable(root)
      if (items.length === 0) return
      const first = items[0]
      const last = items[items.length - 1]
      const inside = root.contains(document.activeElement)
      if (e.shiftKey && (!inside || document.activeElement === first)) {
        e.preventDefault()
        last.focus()
      } else if (!e.shiftKey && (!inside || document.activeElement === last)) {
        e.preventDefault()
        first.focus()
      }
    }
    const wide = window.matchMedia('(min-width: 1024px)')
    const onWide = () => wide.matches && setOpen(false)
    window.addEventListener('keydown', onKey)
    wide.addEventListener('change', onWide)
    return () => {
      window.removeEventListener('keydown', onKey)
      wide.removeEventListener('change', onWide)
    }
  }, [open])

  if (failure) {
    return (
      <main className="mx-auto max-w-lg px-4 py-16">
        <LoadError
          message={failure}
          onRetry={() => {
            setFailure(null)
            setAttempt((n) => n + 1)
          }}
        />
      </main>
    )
  }
  if (!admin) {
    return (
      <main aria-busy="true" className="flex min-h-screen gap-6 p-6">
        <p className="sr-only">{tErr('loading')}</p>
        <Skeleton className="hidden h-[calc(100vh-3rem)] w-64 lg:block" />
        <div className="flex flex-1 flex-col gap-4">
          <Skeleton className="h-10 w-72" />
          <Skeleton className="h-32" />
          <Skeleton className="h-64" />
        </div>
      </main>
    )
  }

  return (
    <div className="min-h-screen bg-background lg:flex">
      <header inert={open} className="flex items-center justify-between border-b border-border bg-card px-4 py-3 lg:hidden">
        <Brand />
        <button
          ref={toggle}
          type="button"
          aria-expanded={open}
          aria-controls="admin-menu"
          onClick={() => setOpen((v) => !v)}
          className="inline-flex size-11 items-center justify-center rounded-xl border border-border bg-card"
        >
          <Menu aria-hidden className="size-5" />
          <span className="sr-only">{t('menuButton')}</span>
        </button>
      </header>
      {open && <div aria-hidden className="fixed inset-0 z-30 bg-foreground/40 lg:hidden" onClick={close} />}
      {/* The menu's background runs the page's whole height; the menu stays in view while the page scrolls. */}
      <div className="lg:w-72 lg:shrink-0 lg:border-r lg:border-border lg:bg-card">
        <aside
          id="admin-menu"
          ref={panel}
          role={open ? 'dialog' : undefined}
          aria-modal={open || undefined}
          aria-label={open ? t('menu') : undefined}
          className={cn(
            'z-40 w-72 shrink-0 border-r border-border bg-card p-5',
            'lg:sticky lg:top-0 lg:block lg:h-screen lg:overflow-y-auto lg:border-r-0',
            open ? 'fixed inset-y-0 left-0 block overflow-y-auto' : 'hidden',
          )}
        >
          {open && (
            <button type="button" onClick={close} className="absolute right-3 top-3 inline-flex size-11 items-center justify-center rounded-xl lg:hidden">
              <X aria-hidden className="size-5" />
              <span className="sr-only">{t('closeMenu')}</span>
            </button>
          )}
          <Nav admin={admin} onNavigate={close} />
        </aside>
      </div>
      <div inert={open} className="min-w-0 flex-1">
        {children}
      </div>
    </div>
  )
}

const PERIODS: Period[] = ['today', '7d', '30d']

/** The period of the address (?period=), 7 kun when absent or unknown. */
export function usePeriod(): Period {
  const value = useSearchParams().get('period')
  return PERIODS.includes(value as Period) ? (value as Period) : '7d'
}

/** A page of the panel: the top bar (title, the period switch where the page has one) and the content. */
export function AdminPage({ title, withPeriod = false, children }: { title: string; withPeriod?: boolean; children: ReactNode }) {
  const t = useTranslations('admin.shell')
  const router = useRouter()
  const pathname = usePathname()
  const params = useSearchParams()
  const period = usePeriod()
  const choose = (p: Period) => {
    const next = new URLSearchParams(params.toString())
    next.set('period', p)
    router.push(`${pathname}?${next.toString()}`)
  }
  return (
    <main className="flex flex-col gap-6 px-4 py-6 sm:px-6 lg:px-8">
      <div className="flex flex-wrap items-center justify-between gap-4">
        <h1 className="text-2xl font-bold tracking-tight sm:text-[28px]">{title}</h1>
        {withPeriod && (
          <div role="group" aria-label={t('period.label')} className="inline-flex rounded-xl border border-border bg-card p-1">
            {PERIODS.map((p) => (
              <button
                key={p}
                type="button"
                aria-pressed={period === p}
                onClick={() => choose(p)}
                className={cn('min-h-10 rounded-lg px-4 text-sm font-semibold transition-colors', period === p ? 'bg-primary text-primary-foreground' : 'text-foreground hover:bg-secondary')}
              >
                {t(`period.${p}`)}
              </button>
            ))}
          </div>
        )}
      </div>
      {children}
    </main>
  )
}
