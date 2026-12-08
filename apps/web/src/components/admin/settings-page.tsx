'use client'

import { useCallback, useEffect, useMemo, useRef, useState, type KeyboardEvent, type ReactNode } from 'react'
import { useTranslations } from 'next-intl'
import { Headset, Smartphone, ToggleRight, TriangleAlert, Wallet, Wrench, type LucideIcon } from 'lucide-react'
import { adminSend, errorText } from '@/lib/admin/api'
import {
  isoFromTashkentText,
  maintenanceConfirmation,
  offeredVersion,
  PLATFORM_NAMES,
  platformConfirmation,
  tashkentTextValue,
} from '@/lib/admin/app-policy'
import { settingLabel } from '@/lib/admin/audit'
import { formatUsd, tashkentDateTime } from '@/lib/admin/format'
import { MAINTENANCE_STATE_LABELS, POLICY_STATE_LABELS, RELEASE_STATUS_LABELS, type MaintenanceState, type ReleaseStatus } from '@/lib/admin/labels'
import { saveInRounds } from '@/lib/admin/save-rounds'
import type { AdminSettings, Platform } from '@/lib/admin/types'
import { cn } from '@/lib/utils'
import { Dialog } from './dialog'
import { FeatureSwitches } from './feature-switches'
import { NotSet, Row, Select, Switch, TextArea } from './settings-fields'
import { AdminPage, useAdmin } from './shell'
import { Card, Field, FormError, LoadError, Pill, PrimaryButton, Skeleton, type PillTone } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * Tizim sozlamalari (docs/plan/W3.md): four tabs, and one save bar for every edit on them, always shown to a Super
 * Admin ("Saqlash" is off until something is changed). Edits are kept per field
 * while the admin moves between tabs; "Saqlash" sends each changed group with its own PUT (the server checks and
 * audits each value: B8.md, P0-app-policy.md), the groups refused tried again after the others (saveInRounds). The
 * feature switches apply at once (feature-switches.tsx). An Admin sees the values only.
 */

const TABS = ['quick', 'mobile-app', 'support', 'ai-budget'] as const
type Tab = (typeof TABS)[number]
/** The address's part (#...) to the tab: the old card anchors still open the tab that holds them. */
const TAB_OF_HASH: Record<string, Tab> = { quick: 'quick', maintenance: 'quick', features: 'quick', 'mobile-app': 'mobile-app', stores: 'mobile-app', support: 'support', 'ai-budget': 'ai-budget' }

const STATUS_TONE: Record<ReleaseStatus, PillTone> = { not_released: 'muted', in_review: 'warning', rolling_out: 'primary', released: 'success' }
const MAINTENANCE_TONE: Record<MaintenanceState, PillTone> = { off: 'muted', scheduled: 'warning', active: 'danger', ended: 'muted' }

/** The editable values, as the boxes hold them. */
type Values = {
  support: { email: string; telegram: string; faqUrl: string }
  budget: { budget: string }
  maintenance: { enabled: boolean; message: string; startsAt: string; endsAt: string }
  release: { latestVersion: string; latestBuild: string; releaseNotes: string }
  android: { status: ReleaseStatus; minimumVersion: string; forceUpdate: boolean; storeUrl: string }
  ios: { status: ReleaseStatus; minimumVersion: string; forceUpdate: boolean; storeUrl: string }
}
type Group = keyof Values
type Edits = { [G in Group]?: Partial<Values[G]> }

function savedValues(s: AdminSettings): Values {
  const platform = (p: Platform) => ({
    status: s.mobileApp[p].status,
    minimumVersion: s.mobileApp[p].minimumVersion ?? '',
    forceUpdate: s.mobileApp[p].forceUpdate,
    storeUrl: (p === 'android' ? s.stores.googlePlay : s.stores.appStore) ?? '',
  })
  return {
    support: { email: s.support.email ?? '', telegram: s.support.telegram ?? '', faqUrl: s.support.faqUrl ?? '' },
    budget: { budget: s.aiBudget.monthlyBudgetUsd === null ? '' : String(s.aiBudget.monthlyBudgetUsd) },
    maintenance: { enabled: s.maintenance.enabled, message: s.maintenance.message ?? '', startsAt: tashkentTextValue(s.maintenance.startsAt), endsAt: tashkentTextValue(s.maintenance.endsAt) },
    release: { latestVersion: s.mobileApp.latestVersion ?? '', latestBuild: s.mobileApp.latestBuild === null ? '' : String(s.mobileApp.latestBuild), releaseNotes: s.mobileApp.releaseNotes ?? '' },
    android: platform('android'),
    ios: platform('ios'),
  }
}

/** A text box's value as the API takes it: trimmed, and empty clears it. */
const orNull = (text: string) => (text.trim() === '' ? null : text.trim())

/** A whole number typed with spaces between thousands allowed ("1 500"), or null for an empty box; throws `message` for anything else. */
function wholeNumber(text: string, message: string): number | null {
  const digits = text.replace(/\s/g, '')
  if (digits === '') return null
  if (!/^\d+$/.test(digits)) throw new Error(message)
  return Number(digits)
}

/**
 * The PUTs, each with the fields it saves. A part is sent when one of its fields changed; the answer holds every
 * setting, and only the parts of it this PUT changes are taken (another save's answer may come in between).
 */
type PartKey = 'stores' | 'release' | 'android' | 'ios' | 'maintenance' | 'support' | 'budget'
const PART_FIELDS: Record<PartKey, [Group, string[]][]> = {
  stores: [
    ['android', ['storeUrl']],
    ['ios', ['storeUrl']],
  ],
  release: [['release', ['latestVersion', 'latestBuild', 'releaseNotes']]],
  android: [['android', ['status', 'minimumVersion', 'forceUpdate']]],
  ios: [['ios', ['status', 'minimumVersion', 'forceUpdate']]],
  maintenance: [['maintenance', ['enabled', 'message', 'startsAt', 'endsAt']]],
  support: [['support', ['email', 'telegram', 'faqUrl']]],
  budget: [['budget', ['budget']]],
}
/** The order a save tries the parts in: a store link before the force update it allows, the version before a minimum. */
const PART_ORDER: PartKey[] = ['stores', 'release', 'android', 'ios', 'maintenance', 'support', 'budget']
const PART_TAB: Record<PartKey, Tab> = { stores: 'mobile-app', release: 'mobile-app', android: 'mobile-app', ios: 'mobile-app', maintenance: 'quick', support: 'support', budget: 'ai-budget' }
type Taken = (keyof AdminSettings)[]

export function SettingsPage() {
  const t = useTranslations('admin')
  const { result, retry, update } = useAdminData<AdminSettings>('/settings')
  return (
    <AdminPage title={t('settings.title')}>
      {result.state === 'ready' ? (
        <Settings settings={result.data} onSaved={(parts) => update((s) => ({ ...s, ...parts }))} />
      ) : result.state === 'error' ? (
        <LoadError message={result.message} onRetry={retry} />
      ) : (
        <div aria-busy="true" className="flex flex-col gap-4">
          <p className="sr-only">{t('errors.loading')}</p>
          <Skeleton className="h-12 w-full max-w-2xl rounded-full" />
          <div className="grid grid-cols-1 gap-4 xl:grid-cols-2">
            <Skeleton className="h-72 rounded-[20px]" />
            <Skeleton className="h-72 rounded-[20px]" />
          </div>
        </div>
      )}
    </AdminPage>
  )
}

function Settings({ settings, onSaved }: { settings: AdminSettings; onSaved: (parts: Partial<AdminSettings>) => void }) {
  const t = useTranslations('admin.settings')
  const editable = useAdmin().role === 'super_admin'
  const [tab, setTab] = useState<Tab>('quick')
  const [edits, setEdits] = useState<Edits>({})
  const [errors, setErrors] = useState<Partial<Record<PartKey, string>>>({})
  const [busy, setBusy] = useState(false)
  const [notice, setNotice] = useState<'saved' | 'partly' | null>(null)
  const [confirming, setConfirming] = useState<string[] | null>(null)

  const saved = useMemo(() => savedValues(settings), [settings])
  const values = useMemo(() => {
    const out = { ...saved } as Record<Group, Record<string, unknown>>
    for (const g of Object.keys(edits) as Group[]) out[g] = { ...saved[g], ...edits[g] }
    return out as Values
  }, [saved, edits])

  /** The fields whose box differs from what is saved, per group. */
  const changed = useCallback(
    (g: Group, field: string) => {
      const e = edits[g] as Record<string, unknown> | undefined
      return e !== undefined && field in e && e[field] !== (saved[g] as Record<string, unknown>)[field]
    },
    [edits, saved],
  )
  const dirtyParts = PART_ORDER.filter((p) => PART_FIELDS[p].some(([g, fields]) => fields.some((f) => changed(g, f))))
  const changeCount = (Object.keys(values) as Group[]).reduce((n, g) => n + Object.keys(values[g]).filter((f) => changed(g, f)).length, 0)
  const dirtyTabs = new Set(dirtyParts.map((p) => PART_TAB[p]))

  const edit = <G extends Group, K extends keyof Values[G]>(g: G, key: K, value: Values[G][K]) => {
    setNotice(null)
    // A refusal is about what was sent: editing a box of that group again hides it.
    setErrors((e) => {
      const out = { ...e }
      for (const p of PART_ORDER) if (PART_FIELDS[p].some(([pg, fields]) => pg === g && fields.includes(key as string))) delete out[p]
      return out
    })
    setEdits((e) => {
      const next = { ...(e[g] ?? {}), [key]: value } as Partial<Values[G]>
      if (value === saved[g][key]) delete next[key]
      return { ...e, [g]: next }
    })
  }
  const dropPart = (p: PartKey) =>
    setEdits((e) => {
      const out = { ...e } as Record<Group, Record<string, unknown> | undefined>
      for (const [g, fields] of PART_FIELDS[p]) {
        const rest = { ...(out[g] ?? {}) }
        for (const f of fields) delete rest[f]
        out[g] = rest
      }
      return out as Edits
    })
  const discard = () => {
    setEdits({})
    setErrors({})
    setNotice(null)
  }

  // The tab follows the address's #part: on arrival (the dashboard's link to #ai-budget) and when it changes.
  useEffect(() => {
    const follow = () => {
      const found = TAB_OF_HASH[window.location.hash.slice(1)]
      if (found) setTab(found)
    }
    follow()
    window.addEventListener('hashchange', follow)
    return () => window.removeEventListener('hashchange', follow)
  }, [])
  const choose = (next: Tab) => {
    setTab(next)
    window.history.replaceState(null, '', `#${next}`)
  }

  // Unsaved edits: leaving the page asks first (a link of the panel, a reload, closing the tab).
  const dirty = dirtyParts.length > 0
  const leaveText = t('leaveConfirm')
  useEffect(() => {
    if (!dirty) return
    const unload = (e: BeforeUnloadEvent) => e.preventDefault()
    const click = (e: MouseEvent) => {
      const link = (e.target as Element | null)?.closest?.('a[href]')
      if (!(link instanceof HTMLAnchorElement) || link.target === '_blank') return
      const to = new URL(link.href, window.location.href)
      if (to.origin === window.location.origin && to.pathname === window.location.pathname) return
      if (!window.confirm(leaveText)) {
        e.preventDefault()
        e.stopPropagation()
      }
    }
    window.addEventListener('beforeunload', unload)
    document.addEventListener('click', click, true)
    return () => {
      window.removeEventListener('beforeunload', unload)
      document.removeEventListener('click', click, true)
    }
  }, [dirty, leaveText])

  /** Each changed part's request, checked here first where the contract takes only a number or a time. */
  const prepared = useRef<{ key: PartKey; body: unknown; path: string; taken: Taken }[]>([])
  const prepare = (): boolean => {
    const out: typeof prepared.current = []
    const refused: Partial<Record<PartKey, string>> = {}
    for (const p of dirtyParts) {
      try {
        out.push({ key: p, ...request(p) })
      } catch (err) {
        refused[p] = errorText(err)
      }
    }
    prepared.current = out
    setErrors(refused)
    const first = PART_ORDER.find((p) => refused[p])
    if (first) choose(PART_TAB[first])
    return first === undefined
  }
  const request = (p: PartKey): { body: unknown; path: string; taken: Taken } => {
    const v = values
    switch (p) {
      case 'stores':
        return { path: 'stores', body: { googlePlay: orNull(v.android.storeUrl), appStore: orNull(v.ios.storeUrl) }, taken: ['stores', 'mobileApp', 'effective'] }
      case 'release':
        return {
          path: 'mobile-app',
          body: { latestVersion: orNull(v.release.latestVersion), latestBuild: wholeNumber(v.release.latestBuild, t('buildInvalid')), releaseNotes: orNull(v.release.releaseNotes) },
          taken: ['mobileApp', 'effective'],
        }
      case 'android':
      case 'ios':
        return { path: `mobile-app/${p}`, body: { minimumVersion: orNull(v[p].minimumVersion), forceUpdate: v[p].forceUpdate, status: v[p].status }, taken: ['mobileApp', 'effective'] }
      case 'maintenance':
        return {
          path: 'maintenance',
          body: { enabled: v.maintenance.enabled, message: orNull(v.maintenance.message), startsAt: isoFromTashkentText(v.maintenance.startsAt), endsAt: isoFromTashkentText(v.maintenance.endsAt) },
          taken: ['maintenance', 'effective'],
        }
      case 'support':
        return { path: 'support', body: { email: orNull(v.support.email), telegram: orNull(v.support.telegram), faqUrl: orNull(v.support.faqUrl) }, taken: ['support'] }
      case 'budget':
        return { path: 'ai-budget', body: { monthlyBudgetUsd: wholeNumber(v.budget.budget, t('budgetInvalid')) }, taken: ['aiBudget'] }
    }
  }

  const save = () => {
    if (!prepare()) return
    // What these saves would stop for users is said once, together, before anything is sent.
    const notes: string[] = []
    for (const { key, body } of prepared.current) {
      if (key === 'android' || key === 'ios') {
        const note = platformConfirmation(key, settings.mobileApp[key], body as { minimumVersion: string | null; forceUpdate: boolean })
        if (note) notes.push(note)
      }
      if (key === 'maintenance') {
        const note = maintenanceConfirmation(settings.maintenance, body as { enabled: boolean; startsAt: string | null; endsAt: string | null }, new Date())
        if (note) notes.push(note)
      }
    }
    if (notes.length > 0) setConfirming(notes)
    else void send()
  }
  const send = async () => {
    setBusy(true)
    setNotice(null)
    const refused = await saveInRounds(
      prepared.current.map(({ key, body, path, taken }) => ({
        key,
        send: async () => {
          const answer = await adminSend<AdminSettings>('PUT', `/settings/${path}`, body)
          onSaved(Object.fromEntries(taken.map((k) => [k, answer[k]])))
          dropPart(key)
        },
      })),
    )
    const out: Partial<Record<PartKey, string>> = {}
    refused.forEach((err, key) => (out[key] = errorText(err)))
    setErrors(out)
    setBusy(false)
    setConfirming(null)
    const first = PART_ORDER.find((p) => out[p])
    if (first) choose(PART_TAB[first])
    setNotice(first ? 'partly' : 'saved')
  }

  const ctx: Ctx = { settings, values, saved, editable, edit, errors, changed }
  return (
    <div className="flex flex-col gap-5">
      <Tabs tab={tab} choose={choose} dirtyTabs={dirtyTabs} />
      <div role="tabpanel" id={`panel-${tab}`} aria-labelledby={`tab-${tab}`} className="flex flex-col gap-4">
        {tab === 'quick' && <QuickTab ctx={ctx} onSaved={onSaved} />}
        {tab === 'mobile-app' && <MobileAppTab ctx={ctx} />}
        {tab === 'support' && <SupportTab ctx={ctx} />}
        {tab === 'ai-budget' && <BudgetTab ctx={ctx} />}
      </div>
      {editable && (
        <SaveBar count={changeCount} dirty={dirty} busy={busy} notice={notice} onSave={save} onDiscard={discard} />
      )}
      <Dialog open={confirming !== null} title={t('confirmTitle')} tone="danger" busy={busy} onClose={() => setConfirming(null)}>
        <ul className="flex flex-col gap-2 text-[15px]">
          {confirming?.map((note) => (
            <li key={note}>{note}</li>
          ))}
        </ul>
        <div className="flex flex-wrap justify-end gap-2">
          <PrimaryButton type="button" variant="outline" onClick={() => setConfirming(null)} disabled={busy}>
            {t('cancel')}
          </PrimaryButton>
          <PrimaryButton type="button" variant="destructive" disabled={busy} onClick={() => void send()}>
            {t('confirm')}
          </PrimaryButton>
        </div>
      </Dialog>
    </div>
  )
}

type Ctx = {
  settings: AdminSettings
  values: Values
  saved: Values
  editable: boolean
  edit: <G extends Group, K extends keyof Values[G]>(g: G, key: K, value: Values[G][K]) => void
  errors: Partial<Record<PartKey, string>>
  changed: (g: Group, field: string) => boolean
}

const TAB_ICONS: Record<Tab, LucideIcon> = { quick: ToggleRight, 'mobile-app': Smartphone, support: Headset, 'ai-budget': Wallet }

function Tabs({ tab, choose, dirtyTabs }: { tab: Tab; choose: (t: Tab) => void; dirtyTabs: Set<Tab> }) {
  const t = useTranslations('admin.settings')
  const refs = useRef<Partial<Record<Tab, HTMLButtonElement | null>>>({})
  // Arrow keys move between the tabs (the WAI-ARIA tabs pattern); the tab moved to is shown at once.
  const onKey = (e: KeyboardEvent) => {
    const i = TABS.indexOf(tab)
    const next = e.key === 'ArrowRight' ? TABS[(i + 1) % TABS.length] : e.key === 'ArrowLeft' ? TABS[(i + TABS.length - 1) % TABS.length] : e.key === 'Home' ? TABS[0] : e.key === 'End' ? TABS[TABS.length - 1] : null
    if (!next) return
    e.preventDefault()
    choose(next)
    refs.current[next]?.focus()
  }
  return (
    <div role="tablist" aria-label={t('tabsLabel')} onKeyDown={onKey} className="grid w-full grid-cols-2 gap-1 rounded-2xl border border-border/70 bg-card p-1 shadow-pop sm:flex sm:w-fit">
      {TABS.map((id) => {
        const Icon = TAB_ICONS[id]
        const selected = id === tab
        return (
          <button
            key={id}
            ref={(el) => {
              refs.current[id] = el
            }}
            id={`tab-${id}`}
            type="button"
            role="tab"
            aria-selected={selected}
            aria-controls={`panel-${id}`}
            tabIndex={selected ? 0 : -1}
            onClick={() => choose(id)}
            className={cn(
              'inline-flex min-h-11 min-w-0 items-center justify-center gap-2 rounded-xl px-2 text-center text-[14px] font-semibold leading-tight outline-none sm:shrink-0 sm:justify-start sm:px-4 sm:text-[15px] transition-colors focus-visible:ring-[3px] focus-visible:ring-ring/40',
              selected ? 'bg-primary text-primary-foreground' : 'text-foreground hover:bg-secondary',
            )}
          >
            <Icon aria-hidden className="hidden size-[18px] shrink-0 sm:block" strokeWidth={1.9} />
            {t(`tabs.${id}`)}
            {dirtyTabs.has(id) && (
              <span className={cn('size-2 rounded-full', selected ? 'bg-primary-foreground' : 'bg-warning')}>
                <span className="sr-only">{` (${t('unsavedTab')})`}</span>
              </span>
            )}
          </button>
        )
      })}
    </div>
  )
}

function SaveBar({ count, dirty, busy, notice, onSave, onDiscard }: { count: number; dirty: boolean; busy: boolean; notice: 'saved' | 'partly' | null; onSave: () => void; onDiscard: () => void }) {
  const t = useTranslations('admin.settings')
  return (
    <div
      data-testid="save-bar"
      className={cn(
        'sticky bottom-4 z-20 flex flex-wrap items-center gap-3 rounded-2xl border p-3 pl-4 shadow-card',
        notice === 'partly' ? 'border-destructive/40 bg-destructive-soft' : notice === 'saved' && !dirty ? 'border-success/30 bg-success-soft' : 'border-border/70 bg-card',
      )}
    >
      <p role={notice === 'partly' ? 'alert' : 'status'} className={cn('min-w-0 flex-1 text-[15px] font-semibold', notice === 'partly' ? 'text-destructive' : dirty ? '' : notice === 'saved' ? 'text-success' : 'font-medium text-muted-foreground')}>
        {notice === 'partly' ? t('partlySaved') : dirty ? t('unsaved', { count }) : notice === 'saved' ? t('saved') : t('noChanges')}
      </p>
      <div className="flex flex-wrap gap-2">
        {dirty && (
          <PrimaryButton type="button" variant="outline" disabled={busy} onClick={onDiscard}>
            {t('discard')}
          </PrimaryButton>
        )}
        <PrimaryButton type="button" disabled={busy || !dirty} onClick={onSave}>
          {busy ? t('saving') : t('save')}
        </PrimaryButton>
      </div>
    </div>
  )
}

/** A card's title with an optional pill beside it; the card is a region named by the title. */
function Section({ title, icon, pill, children, className }: { title: string; icon: LucideIcon; pill?: ReactNode; children: ReactNode; className?: string }) {
  return (
    <Card title={title} icon={icon} className={className}>
      {pill && <div className="-mt-2 flex flex-wrap items-center gap-2">{pill}</div>}
      {children}
    </Card>
  )
}

// ── Tezkor boshqaruv ────────────────────────────────────────────────────────

function QuickTab({ ctx, onSaved }: { ctx: Ctx; onSaved: (parts: Partial<AdminSettings>) => void }) {
  const t = useTranslations('admin.settings')
  const { settings, values, editable, edit, errors } = ctx
  const m = settings.maintenance
  // "Amalda" only when the server's state is not what the saved values say.
  const differs = settings.effective.maintenanceActive !== (m.state === 'active')
  return (
    <div className="grid grid-cols-1 items-start gap-4 xl:grid-cols-2">
      <Section
        title={t('maintenance')}
        icon={Wrench}
        className="h-auto"
        pill={
          <span className="flex flex-wrap items-center gap-2" data-testid="maintenance-state">
            <Pill tone={MAINTENANCE_TONE[m.state]}>{MAINTENANCE_STATE_LABELS[m.state]}</Pill>
            {m.startsAt && m.state === 'scheduled' && <span className="text-sm text-muted-foreground">{tashkentDateTime(m.startsAt)}</span>}
          </span>
        }
      >
        <p className="text-sm text-muted-foreground">{t('maintenanceNote')}</p>
        {differs && <Problem>{settings.effective.maintenanceActive ? t('maintenanceActiveAnyway') : t('maintenanceInactiveAnyway')}</Problem>}
        {editable ? (
          <div className="flex flex-col gap-4">
            <Switch label={t('maintenanceEnabled')} checked={values.maintenance.enabled} onChange={(v) => edit('maintenance', 'enabled', v)} />
            {values.maintenance.enabled && (
              <>
                <TextArea label={t('maintenanceMessage')} hint={t('maintenanceMessageHint')} value={values.maintenance.message} maxLength={300} onChange={(e) => edit('maintenance', 'message', e.target.value)} />
                <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
                  <Field label={t('startsAt')} hint={t('startsAtHint')} placeholder={t('timePlaceholder')} inputMode="numeric" autoComplete="off" value={values.maintenance.startsAt} onChange={(e) => edit('maintenance', 'startsAt', e.target.value)} />
                  <Field label={t('endsAt')} hint={t('endsAtHint')} placeholder={t('timePlaceholder')} inputMode="numeric" autoComplete="off" value={values.maintenance.endsAt} onChange={(e) => edit('maintenance', 'endsAt', e.target.value)} />
                </div>
              </>
            )}
            <FormError message={errors.maintenance ?? null} />
          </div>
        ) : (
          <dl className="flex flex-col">
            <Row label={t('maintenanceEnabled')}>{m.enabled ? t('on') : t('off')}</Row>
            <Row label={t('maintenanceMessage')}>{m.message ?? <NotSet />}</Row>
            <Row label={t('startsAt')}>{m.startsAt ? tashkentDateTime(m.startsAt) : <NotSet />}</Row>
            <Row label={t('endsAt')}>{m.endsAt ? tashkentDateTime(m.endsAt) : <NotSet />}</Row>
          </dl>
        )}
      </Section>
      <Section title={t('features')} icon={ToggleRight}>
        <p className="text-sm text-muted-foreground">{t('featuresNote')}</p>
        <FeatureSwitches features={settings.features} editable={editable} onSaved={onSaved} />
      </Section>
    </div>
  )
}

// ── Mobil ilova ─────────────────────────────────────────────────────────────

function MobileAppTab({ ctx }: { ctx: Ctx }) {
  const t = useTranslations('admin.settings')
  const { settings, values, editable, edit, errors } = ctx
  const app = settings.mobileApp
  const { effective } = settings
  return (
    <div className="flex flex-col gap-4">
      {(effective.policy !== 'ok' || effective.invalidKeys.length > 0) && (
        <Problem>
          {effective.policy !== 'ok' && <span className="block">{POLICY_STATE_LABELS[effective.policy]}</span>}
          {effective.invalidKeys.length > 0 && <span className="block">{t('invalidKeys', { keys: effective.invalidKeys.map(settingLabel).join(', ') })}</span>}
        </Problem>
      )}
      <Section title={t('release')} icon={Smartphone}>
        <p className="text-sm text-muted-foreground">{t('releaseNote')}</p>
        {editable ? (
          <div className="flex flex-col gap-4">
            <div className="grid grid-cols-1 gap-4 md:grid-cols-[minmax(0,14rem)_minmax(0,1fr)]">
              <Field label={t('latestVersion')} hint={t('latestVersionHint')} value={values.release.latestVersion} maxLength={14} inputMode="decimal" autoComplete="off" spellCheck={false} onChange={(e) => edit('release', 'latestVersion', e.target.value)} />
              <TextArea label={t('releaseNotes')} hint={t('releaseNotesHint')} value={values.release.releaseNotes} maxLength={500} rows={2} onChange={(e) => edit('release', 'releaseNotes', e.target.value)} />
            </div>
            <details className="group">
              <summary className="min-h-11 w-fit cursor-pointer content-center rounded-lg text-sm font-semibold text-primary outline-none focus-visible:ring-[3px] focus-visible:ring-ring/40">{t('more')}</summary>
              <div className="max-w-xs pt-2">
                <Field label={t('latestBuild')} hint={t('latestBuildHint')} value={values.release.latestBuild} maxLength={11} inputMode="numeric" autoComplete="off" onChange={(e) => edit('release', 'latestBuild', e.target.value)} />
              </div>
            </details>
            <FormError message={errors.release ?? null} />
          </div>
        ) : (
          <dl className="flex flex-col">
            <Row label={t('latestVersion')}>{app.latestVersion ?? <NotSet />}</Row>
            <Row label={t('releaseNotes')}>{app.releaseNotes ? <span className="whitespace-pre-line font-normal">{app.releaseNotes}</span> : <NotSet />}</Row>
            <Row label={t('latestBuild')}>{app.latestBuild ?? <NotSet />}</Row>
          </dl>
        )}
      </Section>
      <FormError message={errors.stores ?? null} />
      <div className="grid grid-cols-1 items-start gap-4 lg:grid-cols-2">
        <PlatformCard platform="android" ctx={ctx} />
        <PlatformCard platform="ios" ctx={ctx} />
      </div>
      {app.legacyMinimumVersion && <p className="text-sm text-muted-foreground">{t('legacyMinimum', { version: app.legacyMinimumVersion })}</p>}
    </div>
  )
}

function PlatformCard({ platform, ctx }: { platform: Platform; ctx: Ctx }) {
  const t = useTranslations('admin.settings')
  const { settings, values, editable, edit, errors } = ctx
  const policy = settings.mobileApp[platform]
  const v = values[platform]
  const offered = offeredVersion(settings.mobileApp, platform)
  // What is still missing for force update to work, from the boxes as they are now.
  const missing = v.forceUpdate
    ? [
        v.status !== 'released' && t('needs.released'),
        v.storeUrl.trim() === '' && t('needs.store'),
        values.release.latestVersion.trim() === '' && t('needs.latest'),
        v.minimumVersion.trim() === '' && t('needs.minimum'),
      ].filter((x): x is string => typeof x === 'string')
    : []
  const storeKey = platform === 'android' ? 'googlePlay' : 'appStore'
  return (
    <Section title={PLATFORM_NAMES[platform]} icon={Smartphone} pill={<Pill tone={STATUS_TONE[policy.status]}>{RELEASE_STATUS_LABELS[policy.status]}</Pill>}>
      <p className={cn('text-[15px]', policy.enforcedMinimum ? 'font-semibold text-warning' : 'text-muted-foreground')} data-testid={`${platform}-summary`}>
        {offered ? t('summaryOffered', { version: offered }) : t('summaryNotOffered')} {policy.enforcedMinimum ? t('summaryBlocks', { version: policy.enforcedMinimum }) : t('summaryNone')}
      </p>
      {editable ? (
        <div className="flex flex-col gap-4">
          <Select label={t('status')} value={v.status} options={RELEASE_STATUS_LABELS} onChange={(s) => edit(platform, 'status', s)} />
          <div className="flex flex-col gap-1.5">
            <Field label={t('storeLink')} hint={t(`${storeKey}Hint`)} type="url" inputMode="url" maxLength={2048} autoComplete="off" spellCheck={false} value={v.storeUrl} onChange={(e) => edit(platform, 'storeUrl', e.target.value)} />
            {v.storeUrl !== '' && v.storeUrl === ctx.saved[platform].storeUrl && !policy.storeUrlMatchesApp && <StoreLinkCheck />}
          </div>
          <div className="flex flex-col gap-3 rounded-xl bg-secondary/40 p-3">
            <Switch label={t('forceUpdate')} hint={t('forceUpdateHint')} checked={v.forceUpdate} onChange={(on) => edit(platform, 'forceUpdate', on)} />
            {v.forceUpdate && (
              <Field label={t('minimumVersion')} hint={t('minimumVersionHint')} value={v.minimumVersion} maxLength={14} inputMode="decimal" autoComplete="off" spellCheck={false} onChange={(e) => edit(platform, 'minimumVersion', e.target.value)} />
            )}
            {missing.length > 0 && (
              <p className="text-sm font-medium text-warning">
                {t('needsTitle')} {missing.join('; ')}.
              </p>
            )}
          </div>
          <FormError message={errors[platform] ?? null} />
        </div>
      ) : (
        <>
          <dl className="flex flex-col">
            <Row label={t('status')}>{RELEASE_STATUS_LABELS[policy.status]}</Row>
            <Row label={t('storeLink')}>{ctx.saved[platform].storeUrl || <NotSet />}</Row>
            <Row label={t('forceUpdate')}>{policy.forceUpdate ? t('on') : t('off')}</Row>
            {policy.forceUpdate && <Row label={t('minimumVersion')}>{policy.minimumVersion ?? <NotSet />}</Row>}
          </dl>
          {ctx.saved[platform].storeUrl !== '' && !policy.storeUrlMatchesApp && <StoreLinkCheck />}
        </>
      )}
    </Section>
  )
}

// ── Qo‘llab-quvvatlash and AI byudjeti ──────────────────────────────────────

function SupportTab({ ctx }: { ctx: Ctx }) {
  const t = useTranslations('admin.settings')
  const { settings, values, editable, edit, errors } = ctx
  const s = settings.support
  return (
    <Section title={t('support')} icon={Headset} className="max-w-2xl">
      <p className="text-sm text-muted-foreground">{t('supportNote')}</p>
      {editable ? (
        <div className="flex flex-col gap-4">
          <Field label={t('email')} type="email" inputMode="email" maxLength={254} autoComplete="off" spellCheck={false} value={values.support.email} onChange={(e) => edit('support', 'email', e.target.value)} />
          <Field label={t('telegram')} hint={t('telegramHint')} maxLength={33} autoComplete="off" spellCheck={false} value={values.support.telegram} onChange={(e) => edit('support', 'telegram', e.target.value)} />
          <Field label={t('faqUrl')} hint={t('urlHint')} type="url" inputMode="url" maxLength={2048} autoComplete="off" spellCheck={false} value={values.support.faqUrl} onChange={(e) => edit('support', 'faqUrl', e.target.value)} />
          <FormError message={errors.support ?? null} />
        </div>
      ) : (
        <dl className="flex flex-col">
          <Row label={t('email')}>{s.email ?? <NotSet />}</Row>
          <Row label={t('telegram')}>{s.telegram ? `@${s.telegram}` : <NotSet />}</Row>
          <Row label={t('faqUrl')}>{s.faqUrl ?? <NotSet />}</Row>
        </dl>
      )}
    </Section>
  )
}

function BudgetTab({ ctx }: { ctx: Ctx }) {
  const t = useTranslations('admin.settings')
  const { settings, values, editable, edit, errors } = ctx
  const budget = settings.aiBudget.monthlyBudgetUsd
  return (
    <Section title={t('budget')} icon={Wallet} className="max-w-2xl">
      <p className="text-sm text-muted-foreground">{t('budgetNote')}</p>
      {editable ? (
        <div className="flex flex-col gap-4">
          <Field label={t('monthlyBudget')} hint={t('budgetHint')} inputMode="numeric" maxLength={12} autoComplete="off" value={values.budget.budget} aria-invalid={errors.budget ? true : undefined} onChange={(e) => edit('budget', 'budget', e.target.value)} />
          <FormError message={errors.budget ?? null} />
        </div>
      ) : (
        <dl className="flex flex-col">
          <Row label={t('monthlyBudget')}>{budget === null ? <NotSet /> : formatUsd(budget)}</Row>
        </dl>
      )}
    </Section>
  )
}

/** A saved store link that is not Lookly's own page (the server's check: P0-app-policy.md, V12). */
function StoreLinkCheck() {
  const t = useTranslations('admin.settings')
  return <p className="text-sm font-semibold text-warning">{t('storeLinkCheck')}</p>
}

/** Something that does not work as saved: said in a warning box. */
function Problem({ children }: { children: ReactNode }) {
  return (
    <p className="flex items-start gap-2 rounded-xl bg-warning-soft px-3 py-2.5 text-sm font-medium text-warning">
      <TriangleAlert aria-hidden className="mt-0.5 size-4 shrink-0" />
      <span>{children}</span>
    </p>
  )
}
