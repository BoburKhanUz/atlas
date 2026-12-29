'use client'

import { createContext, useContext, useEffect, useRef, useState, type FormEvent, type ReactNode } from 'react'
import Link, { useLinkStatus } from 'next/link'
import { usePathname, useRouter, useSearchParams } from 'next/navigation'
import { PrefetchKind } from 'next/dist/client/components/router-reducer/router-reducer-types'
import { useTranslations } from 'next-intl'
import { Activity, ArrowLeft, Bot, Bug, ChartLine, CreditCard, UserCog, FileText, Flag, Settings, Images, KeyRound, LayoutGrid, LogOut, Menu, Search, ShieldCheck, Shirt, Users, X, type LucideIcon } from 'lucide-react'
import { adminMe, adminSend, onSessionEnded, errorText } from '@/lib/admin/api'
import { mayLeave } from '@/lib/admin/leave-guard'
import { ROLE_LABELS } from '@/lib/admin/labels'
import { signInPath } from '@/lib/admin/return-path'
import type { AdminProfile, Period } from '@/lib/admin/types'
import { cn } from '@/lib/utils'
import { Refreshing } from './refreshing'
import { BACKDROP, Brand, LoadError, Skeleton } from './ui'

/**
 * The panel's frame (docs/plan/B8.md: Menu and top bar): the signed-in
 * admin, the left menu and the pages inside it. A page renders only once
 * GET /me answered: with no session the sign-in page opens (story 28); a
 * request that answers 401 later means the session ended, and the sign-in
 * page says so and comes back here afterwards (story 6).
 */

type NavItem = { href: string; key: string; icon: LucideIcon }
// The menu in the design's order; Adminlar is the Super Admin's.
const NAV: NavItem[] = [
  { href: '/admin', key: 'dashboard', icon: LayoutGrid },
  { href: '/admin/analytics', key: 'analytics', icon: ChartLine },
  { href: '/admin/users', key: 'users', icon: Users },
  { href: '/admin/wardrobe', key: 'wardrobe', icon: Shirt },
  { href: '/admin/outfits', key: 'outfits', icon: Images },
  { href: '/admin/ai', key: 'ai', icon: Bot },
  { href: '/admin/reports', key: 'reports', icon: Flag },
  { href: '/admin/errors', key: 'clientErrors', icon: Bug },
]
// Obuna va to‘lovlar comes here with B11; until then it is not shown (docs/plan/W3.md).
const NAV_AFTER: NavItem[] = [
  { href: '/admin/payments', key: 'payments', icon: CreditCard },
  { href: '/admin/settings', key: 'settings', icon: Settings },
  { href: '/admin/status', key: 'status', icon: Activity },
  { href: '/admin/audit', key: 'audit', icon: FileText },
]
// Last, and only for a Super Admin (the API refuses the others anyway).
const NAV_SUPER_ADMIN: NavItem = { href: '/admin/admins', key: 'admins', icon: UserCog }

/** The pages ahead wait this long, so the opened page's own requests go first. */
const AHEAD_MS = 500

const AdminContext = createContext<AdminProfile | null>(null)

/** The signed-in admin, for a page inside the panel (its role decides which actions it offers; the API checks again). */
export function useAdmin(): AdminProfile {
  const admin = useContext(AdminContext)
  if (!admin) throw new Error('useAdmin outside the admin panel')
  return admin
}

/** The address being shown, for coming back to it. */
const here = () => `${window.location.pathname}${window.location.search}`

/** Marks the pressed entry while its page is not here yet (pressed before the page was fetched ahead). */
function Opening() {
  return useLinkStatus().pending ? <span hidden data-opening /> : null
}

function Nav({ admin, onNavigate }: { admin: AdminProfile; onNavigate: () => void }) {
  const t = useTranslations('admin.shell')
  const pathname = usePathname()
  const router = useRouter()
  const [error, setError] = useState<string | null>(null)
  const isCurrent = (href: string) => (href === '/admin' ? pathname === '/admin' : pathname === href || pathname.startsWith(`${href}/`))

  // The pages hold no data of their own (each asks the API when it opens), so every one is fetched ahead, whole: a click
  // then opens it without waiting for the server. Those already here are not asked for again. Not <Link prefetch>: that
  // waits until the entry is in view, and a phone's folded menu or a short screen's scrolled one would open slowly.
  const superAdmin = admin.role === 'super_admin'
  useEffect(() => {
    const items = [...NAV, ...NAV_AFTER, ...(superAdmin ? [NAV_SUPER_ADMIN] : [])]
    const timer = setTimeout(() => {
      for (const href of [...items.map((i) => i.href), '/admin/password']) router.prefetch(href, { kind: PrefetchKind.FULL })
    }, AHEAD_MS)
    return () => clearTimeout(timer)
  }, [router, superAdmin, pathname])

  async function signOut() {
    if (!mayLeave()) return
    setError(null)
    try {
      await adminSend('POST', '/auth/logout')
      router.replace('/admin/login')
    } catch (err) {
      setError(errorText(err))
    }
  }

  const itemClass = 'flex min-h-11 items-center gap-3 rounded-2xl px-3 text-base font-medium transition-colors'
  const navLink = ({ href, key, icon: Icon }: NavItem) => (
    <li key={href}>
      <Link
        href={href}
        prefetch={false}
        onClick={onNavigate}
        aria-current={isCurrent(href) ? 'page' : undefined}
        className={cn(itemClass, isCurrent(href) ? 'bg-secondary font-bold text-primary' : 'text-foreground hover:bg-secondary/60 has-data-opening:bg-secondary has-data-opening:text-primary')}
      >
        <Opening />
        <Icon aria-hidden className="size-[22px] shrink-0" strokeWidth={1.75} />
        {t(`nav.${key}`)}
      </Link>
    </li>
  )
  return (
    // On a short screen only the menu's list scrolls: the account and "Chiqish" stay in view.
    <div className="flex h-full min-h-0 flex-col gap-5">
      <Brand />
      <nav aria-label={t('menu')} className="-m-1 min-h-0 flex-1 overflow-y-auto p-1">
        <ul className="flex flex-col gap-1">
          {NAV.map(navLink)}
          {NAV_AFTER.map(navLink)}
          {superAdmin && navLink(NAV_SUPER_ADMIN)}
        </ul>
      </nav>
      <div data-testid="admin-me" className="flex shrink-0 flex-col gap-1 border-t border-border/70 pt-3">
        <div className="flex min-w-0 items-center gap-3">
          <span
            aria-hidden
            className="inline-flex size-11 shrink-0 items-center justify-center rounded-full bg-[linear-gradient(135deg,var(--accent-bright),var(--primary))] text-lg font-bold text-primary-foreground"
          >
            {initial(admin.name)}
          </span>
          <div className="min-w-0">
            <p className="truncate font-bold">{admin.name}</p>
            <p className="flex flex-wrap items-center gap-x-2 text-sm text-muted-foreground">
              <span className="truncate">{ROLE_LABELS[admin.role]}</span>
              {admin.twoFactor && (
                <span className="inline-flex items-center gap-1 text-[13px] font-semibold text-success">
                  <ShieldCheck aria-hidden className="size-3.5" />
                  {t('twoFactor')}
                </span>
              )}
            </p>
          </div>
        </div>
        <Link href="/admin/password" prefetch={false} onClick={onNavigate} className="inline-flex min-h-11 items-center gap-3 px-1 text-[15px] font-medium text-primary hover:underline">
          <KeyRound aria-hidden className="size-5" strokeWidth={1.75} />
          {t('changePassword')}
        </Link>
        <button type="button" onClick={signOut} className="inline-flex min-h-11 items-center gap-3 px-1 text-left text-[15px] font-medium text-foreground hover:underline">
          <LogOut aria-hidden className="size-5" strokeWidth={1.75} />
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

/** The avatar's letter: the name's first letter in upper case (decorative: the name itself is written beside it). */
const initial = (name: string) => Array.from(name.trim())[0]?.toLocaleUpperCase('uz') ?? ''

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
        else setFailure(errorText(err))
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
      <main aria-busy="true" className={cn('flex min-h-screen gap-6 p-4', BACKDROP)}>
        <p className="sr-only">{tErr('loading')}</p>
        <Skeleton className="hidden h-[calc(100vh-2rem)] w-72 rounded-[24px] lg:block" />
        <div className="flex flex-1 flex-col gap-4">
          <Skeleton className="h-10 w-72" />
          <Skeleton className="h-32" />
          <Skeleton className="h-64" />
        </div>
      </main>
    )
  }

  return (
    <div className={cn('min-h-screen lg:flex', BACKDROP)}>
      <header inert={open} className="flex items-center justify-between border-b border-border/70 bg-card/90 px-4 py-3 backdrop-blur lg:hidden">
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
      {/* The design's floating menu card; it stays in view while the page scrolls. */}
      <div className="lg:w-[19rem] lg:shrink-0 lg:py-4 lg:pl-4">
        <aside
          id="admin-menu"
          ref={panel}
          role={open ? 'dialog' : undefined}
          aria-modal={open || undefined}
          aria-label={open ? t('menu') : undefined}
          className={cn(
            'z-40 w-72 shrink-0 border-r border-border bg-card p-5',
            'lg:sticky lg:top-4 lg:flex lg:h-[calc(100vh-2rem)] lg:flex-col lg:rounded-[24px] lg:border lg:border-border/70 lg:shadow-card',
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
        <Refreshing />
        <AdminContext.Provider value={admin}>{children}</AdminContext.Provider>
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

/** The top bar's e-mail search: opens Foydalanuvchilar with the query (that page checks its length). */
function TopSearch() {
  const t = useTranslations('admin.shell')
  const router = useRouter()
  const [text, setText] = useState('')
  const submit = (e: FormEvent) => {
    e.preventDefault()
    if (!mayLeave()) return
    const query = text.trim()
    router.push(query ? `/admin/users?${new URLSearchParams({ search: query }).toString()}` : '/admin/users')
  }
  return (
    <form role="search" onSubmit={submit} className="relative w-full sm:w-80">
      <Search aria-hidden className="pointer-events-none absolute left-4 top-1/2 size-5 -translate-y-1/2 text-muted-foreground" />
      <input
        type="search"
        value={text}
        onChange={(e) => setText(e.target.value)}
        maxLength={254}
        aria-label={t('search')}
        placeholder={t('searchPlaceholder')}
        className="h-12 w-full rounded-full border border-border/70 bg-card pl-12 pr-4 text-[15px] shadow-pop outline-none placeholder:text-muted-foreground focus-visible:border-ring focus-visible:ring-[3px] focus-visible:ring-ring/30"
      />
    </form>
  )
}

/**
 * A page of the panel: the top bar (an optional way back, the title,
 * the period switch where the page has one, the e-mail search), the page's
 * actions under it, and the content.
 */
export function AdminPage({
  title,
  subtitle,
  withPeriod = false,
  withSearch = true,
  back,
  aside,
  children,
}: {
  title: string
  subtitle?: ReactNode
  withPeriod?: boolean
  withSearch?: boolean
  back?: { href: string; label: string }
  aside?: ReactNode
  children: ReactNode
}) {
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
    <main className="flex flex-col gap-5 px-4 py-6 sm:px-6 lg:py-5">
      {back && (
        <Link href={back.href} className="-mb-2 inline-flex min-h-11 w-fit items-center gap-2 text-[15px] font-semibold text-primary hover:underline">
          <ArrowLeft aria-hidden className="size-5" />
          {back.label}
        </Link>
      )}
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div className="min-w-0">
          <h1 className="text-[28px] font-extrabold leading-tight tracking-tight [overflow-wrap:anywhere] sm:text-[34px]">{title}</h1>
          {subtitle && <p className="mt-0.5 text-[15px] text-muted-foreground">{subtitle}</p>}
        </div>
        <div className="flex flex-wrap items-center gap-3">
          {withPeriod && (
            <div role="group" aria-label={t('period.label')} className="inline-flex rounded-full border border-border/70 bg-card p-1 shadow-pop">
              {PERIODS.map((p) => (
                <button
                  key={p}
                  type="button"
                  aria-pressed={period === p}
                  onClick={() => choose(p)}
                  className={cn('min-h-11 rounded-full px-5 text-[15px] font-semibold transition-colors', period === p ? 'bg-primary text-primary-foreground' : 'text-foreground hover:bg-secondary')}
                >
                  {t(`period.${p}`)}
                </button>
              ))}
            </div>
          )}
          {withSearch && <TopSearch />}
        </div>
      </div>
      {aside}
      {children}
    </main>
  )
}
