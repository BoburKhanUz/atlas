'use client'

import { useCallback, useEffect, useMemo, useRef, useState, type KeyboardEvent, type ReactNode } from 'react'
import { useTranslations } from 'next-intl'
import { Bot, Headset, MessageSquare, Smartphone, ToggleRight, TriangleAlert, Wallet, Wrench, type LucideIcon } from 'lucide-react'
import { adminSend, errorText } from '@/lib/admin/api'
import { maintenanceConfirmation, offeredVersion, PLATFORM_NAMES, platformConfirmation } from '@/lib/admin/app-policy'
import { settingLabel } from '@/lib/admin/audit'
import { smsWorks } from '@/lib/admin/features'
import { formatUsd, tashkentDateTime } from '@/lib/admin/format'
import { MAINTENANCE_STATE_LABELS, POLICY_STATE_LABELS, RELEASE_STATUS_LABELS, type MaintenanceState, type ReleaseStatus } from '@/lib/admin/labels'
import { setLeaveGuard } from '@/lib/admin/leave-guard'
import { saveInRounds } from '@/lib/admin/save-rounds'
import {
  forceUpdateNeeds,
  PART_FIELDS,
  PART_ORDER,
  partOfField,
  partRequest,
  savedValues,
  storeRefusalPlatform,
  type Edits,
  type Group,
  type PartKey,
  type Values,
} from '@/lib/admin/settings-form'
import type { AdminSettings, Platform } from '@/lib/admin/types'
import { cn } from '@/lib/utils'
import { Dialog } from './dialog'
import { FeatureSwitches } from './feature-switches'
import { NotSet, Row, Select, Switch, TextArea } from './settings-fields'
import { AdminPage, useAdmin } from './shell'
import { SmsGateway } from './sms-gateway'
import { TelegramBot } from './telegram-bot'
import { Card, Field, FormError, LoadError, Pill, PrimaryButton, Skeleton, type PillTone } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * Tizim sozlamalari (docs/plan/W3.md): six tabs, and one save bar for every edit on them, always shown to a Super
 * Admin ("Saqlash" is off until something is changed). Edits are kept per field
 * while the admin moves between tabs; "Saqlash" sends each changed group with its own PUT (the server checks and
 * audits each value: B8.md, P0-app-policy.md), the groups refused tried again after the others (saveInRounds). The
 * feature switches apply at once (feature-switches.tsx), and so does everything about the Telegram bot
 * (telegram-bot.tsx) and the SMS service (sms-gateway.tsx). An Admin sees the values only.
 */

const TABS = ['quick', 'mobile-app', 'support', 'ai-budget', 'telegram-bot', 'sms'] as const
type Tab = (typeof TABS)[number]
/** The address's part (#...) to the tab: the old card anchors still open the tab that holds them. */
const TAB_OF_HASH: Record<string, Tab> = { quick: 'quick', maintenance: 'quick', features: 'quick', 'mobile-app': 'mobile-app', stores: 'mobile-app', support: 'support', 'ai-budget': 'ai-budget', 'telegram-bot': 'telegram-bot', sms: 'sms' }

const STATUS_TONE: Record<ReleaseStatus, PillTone> = { not_released: 'muted', in_review: 'warning', rolling_out: 'primary', released: 'success' }
const MAINTENANCE_TONE: Record<MaintenanceState, PillTone> = { off: 'muted', scheduled: 'warning', active: 'danger', ended: 'muted' }

const PART_TAB: Record<PartKey, Tab> = { stores: 'mobile-app', release: 'mobile-app', android: 'mobile-app', ios: 'mobile-app', maintenance: 'quick', support: 'support', budget: 'ai-budget' }
type Notice = 'saved' | 'partly' | 'refused'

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
  // The bot's tab asks the server, and the server Telegram: only once the tab is opened.
  const [botSeen, setBotSeen] = useState(false)
  if (tab === 'telegram-bot' && !botSeen) setBotSeen(true)
  const [smsSeen, setSmsSeen] = useState(false)
  if (tab === 'sms' && !smsSeen) setSmsSeen(true)
  const [edits, setEdits] = useState<Edits>({})
  const [errors, setErrors] = useState<Partial<Record<PartKey, string>>>({})
  const [busy, setBusy] = useState(false)
  const [notice, setNotice] = useState<Notice | null>(null)
  // A refused store-link save is shown in the card of the platform the server names (both links are one PUT).
  const [storesAt, setStoresAt] = useState<Platform | null>(null)
  // Counts the saves tried (refused on the page or by the server): a release refusal opens "Qo‘shimcha" once per try.
  const [tries, setTries] = useState(0)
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
      delete out[partOfField(g, key as string)]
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
    setStoresAt(null)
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

  // Unsaved edits: leaving the page asks first (a link of the panel, a reload, closing the tab; the search and
  // "Chiqish" ask through the leave guard). The browser's own back button is not asked: the panel's router has no way to hold it.
  const dirty = dirtyParts.length > 0
  const leaveText = t('leaveConfirm')
  useEffect(() => {
    if (!dirty) return
    const unload = (e: BeforeUnloadEvent) => {
      e.preventDefault()
      e.returnValue = '' // what older browsers read to ask
    }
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
    setLeaveGuard(() => window.confirm(leaveText))
    return () => {
      setLeaveGuard(null)
      window.removeEventListener('beforeunload', unload)
      document.removeEventListener('click', click, true)
    }
  }, [dirty, leaveText])

  /** Each changed part's request, checked here first where the contract takes only a number or a time. */
  const prepared = useRef<({ key: PartKey } & ReturnType<typeof partRequest>)[]>([])
  const prepare = (): boolean => {
    const out: typeof prepared.current = []
    const refused: Partial<Record<PartKey, string>> = {}
    for (const p of dirtyParts) {
      try {
        out.push({ key: p, ...partRequest(p, values, { buildInvalid: t('buildInvalid'), budgetInvalid: t('budgetInvalid') }) })
      } catch (err) {
        refused[p] = errorText(err)
      }
    }
    prepared.current = out
    setErrors(refused)
    setStoresAt(null)
    setTries((n) => n + 1)
    const first = PART_ORDER.find((p) => refused[p])
    if (first) choose(PART_TAB[first])
    return first === undefined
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
    setStoresAt(storeRefusalPlatform(refused.get('stores')))
    setTries((n) => n + 1)
    setBusy(false)
    setConfirming(null)
    const first = PART_ORDER.find((p) => out[p])
    if (first) choose(PART_TAB[first])
    setNotice(first === undefined ? 'saved' : refused.size === prepared.current.length ? 'refused' : 'partly')
  }

  const ctx: Ctx = { settings, values, saved, editable, edit, errors, storesAt, tries, changed }
  return (
    <div className="flex flex-col gap-5">
      <Tabs tab={tab} choose={choose} dirtyTabs={dirtyTabs} />
      {/* Every tab's panel stays drawn, the others hidden: what a tab holds (a switch's answer, "Qo‘shimcha" opened)
          is still there when the admin comes back. Locked while a save is on its way: an edit typed then would be
          dropped with its part when the answer comes. */}
      {TABS.map((id) => (
        <div key={id} role="tabpanel" id={`panel-${id}`} aria-labelledby={`tab-${id}`} hidden={id !== tab}>
          <fieldset disabled={busy} className="flex min-w-0 flex-col gap-4">
            {id === 'quick' && <QuickTab ctx={ctx} onSaved={onSaved} />}
            {id === 'mobile-app' && <MobileAppTab ctx={ctx} />}
            {id === 'support' && <SupportTab ctx={ctx} />}
            {id === 'ai-budget' && <BudgetTab ctx={ctx} />}
            {id === 'telegram-bot' && botSeen && <TelegramBot editable={editable} sms={smsWorks(settings.features)} />}
            {id === 'sms' && smsSeen && <SmsGateway features={settings.features} editable={editable} onSaved={onSaved} />}
          </fieldset>
        </div>
      ))}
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
  storesAt: Platform | null
  tries: number
  changed: (g: Group, field: string) => boolean
}

const TAB_ICONS: Record<Tab, LucideIcon> = { quick: ToggleRight, 'mobile-app': Smartphone, support: Headset, 'ai-budget': Wallet, 'telegram-bot': Bot, sms: MessageSquare }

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
    <div role="tablist" aria-label={t('tabsLabel')} onKeyDown={onKey} className="grid w-full grid-cols-2 gap-1 rounded-2xl border border-border/70 bg-card p-1 shadow-pop sm:grid-cols-3 xl:flex xl:w-fit">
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
              'inline-flex min-h-11 min-w-0 items-center justify-center gap-2 rounded-xl px-2 text-center text-[14px] font-semibold leading-tight outline-none sm:px-4 sm:text-[15px] xl:shrink-0 xl:px-2.5 2xl:px-4 transition-colors focus-visible:ring-[3px] focus-visible:ring-ring/40',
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

function SaveBar({ count, dirty, busy, notice, onSave, onDiscard }: { count: number; dirty: boolean; busy: boolean; notice: Notice | null; onSave: () => void; onDiscard: () => void }) {
  const t = useTranslations('admin.settings')
  const failed = notice === 'partly' || notice === 'refused'
  return (
    <div
      data-testid="save-bar"
      className={cn(
        'sticky bottom-4 z-20 flex flex-wrap items-center gap-3 rounded-2xl border p-3 pl-4 shadow-card',
        failed ? 'border-destructive/40 bg-destructive-soft' : notice === 'saved' && !dirty ? 'border-success/30 bg-success-soft' : 'border-border/70 bg-card',
      )}
    >
      {/* One live region for every state: its words change, its role does not (each refusal is an alert in its own card). */}
      <p role="status" className={cn('min-w-0 flex-1 text-[15px] font-semibold', failed ? 'text-destructive' : dirty ? '' : notice === 'saved' ? 'text-success' : 'font-medium text-muted-foreground')}>
        {notice === 'partly' ? t('partlySaved') : notice === 'refused' ? t('notSaved') : dirty ? t('unsaved', { count }) : notice === 'saved' ? t('saved') : t('noChanges')}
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
                <TextArea label={t('maintenanceMessage')} value={values.maintenance.message} maxLength={300} onChange={(e) => edit('maintenance', 'message', e.target.value)} />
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
  // "Qo‘shimcha" holds the build box: a refusal of the release part opens it, so the box it may be about is seen.
  const more = useRef<HTMLDetailsElement>(null)
  const refusedRelease = errors.release !== undefined
  useEffect(() => {
    if (refusedRelease && more.current) more.current.open = true
    // Only a new try opens it: typing in a box after the admin closed it does not.
    // eslint-disable-next-line react-hooks/exhaustive-deps -- refusedRelease is read at the try, on purpose
  }, [ctx.tries])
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
              <TextArea label={t('releaseNotes')} value={values.release.releaseNotes} maxLength={500} rows={2} onChange={(e) => edit('release', 'releaseNotes', e.target.value)} />
            </div>
            <details ref={more} className="group">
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
      {ctx.storesAt === null && <FormError message={errors.stores ?? null} />}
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
  const missing = forceUpdateNeeds(v, values.release.latestVersion).map((need) => t(`needs.${need}`))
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
            {ctx.storesAt === platform && <FormError message={errors.stores ?? null} />}
          </div>
          <div className="flex flex-col gap-3 rounded-xl bg-secondary/40 p-3">
            <Switch label={t('forceUpdate')} hint={t('forceUpdateHint')} checked={v.forceUpdate} onChange={(on) => edit(platform, 'forceUpdate', on)} />
            {!v.forceUpdate && policy.minimumVersion !== null && v.minimumVersion === ctx.saved[platform].minimumVersion && <MinimumKept version={policy.minimumVersion} />}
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
          {!policy.forceUpdate && policy.minimumVersion !== null && <MinimumKept version={policy.minimumVersion} />}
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

/** A minimum still saved while force update is off: it does nothing until force update is on again. */
function MinimumKept({ version }: { version: string }) {
  const t = useTranslations('admin.settings')
  return <p className="text-sm text-muted-foreground">{t('minimumKept', { version })}</p>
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
