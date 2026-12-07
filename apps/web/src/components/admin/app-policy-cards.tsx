'use client'

import { useId, useState, type ComponentProps, type FormEvent, type ReactNode } from 'react'
import { useTranslations } from 'next-intl'
import { Smartphone, ToggleRight, Wrench } from 'lucide-react'
import { adminSend, errorText } from '@/lib/admin/api'
import {
  isoFromTashkentInput,
  maintenanceConfirmation,
  offeredVersion,
  PLATFORM_NAMES,
  platformConfirmation,
  tashkentInputValue,
} from '@/lib/admin/app-policy'
import { settingLabel } from '@/lib/admin/audit'
import { tashkentDateTime } from '@/lib/admin/format'
import { MAINTENANCE_STATE_LABELS, POLICY_STATE_LABELS, RELEASE_STATUS_LABELS, type MaintenanceState, type ReleaseStatus } from '@/lib/admin/labels'
import type { AdminAppPolicyEffective, AdminFeatureSettings, AdminMaintenanceSettings, AdminMobileAppSettings, AdminSettings, Platform } from '@/lib/admin/types'
import { Dialog } from './dialog'
import { Card, Field, FormDone, FormError, Pill, PrimaryButton, type PillTone } from './ui'

/**
 * The mobile app's cards of Tizim sozlamalari (docs/plan/P0-app-policy.md): "Mobil ilova" (the released version, common
 * to both platforms, and each platform's policy) and "Texnik tanaffus". A Super Admin saves each part on its own (PUT
 * /settings/mobile-app, /mobile-app/android, /mobile-app/ios, /maintenance); a save that can stop users is confirmed
 * first. An Admin sees the values only. "Amalda" is what the server uses now, which may differ from what is saved.
 */

/** The parts of the settings a save answers with that these cards show. */
export type PolicyParts = Pick<AdminSettings, 'mobileApp' | 'maintenance' | 'effective' | 'features'>
type Saved = (parts: Partial<PolicyParts>) => void

const STATUS_TONE: Record<ReleaseStatus, PillTone> = { not_released: 'muted', in_review: 'warning', rolling_out: 'primary', released: 'success' }
const MAINTENANCE_TONE: Record<MaintenanceState, PillTone> = { off: 'muted', scheduled: 'warning', active: 'danger', ended: 'muted' }

/** A text box's value as the API takes it: trimmed, and empty clears it. */
const orNull = (text: string) => (text.trim() === '' ? null : text.trim())

function TextArea({ label, hint, ...input }: { label: string; hint?: string } & ComponentProps<'textarea'>) {
  const id = useId()
  const hintId = hint ? `${id}-hint` : undefined
  return (
    <div className="flex flex-col gap-1.5">
      <label htmlFor={id} className="text-sm font-medium">
        {label}
      </label>
      <textarea
        id={id}
        rows={3}
        className="w-full rounded-lg border border-input bg-card px-3 py-2.5 text-base outline-none transition-[box-shadow] focus-visible:border-ring focus-visible:ring-[3px] focus-visible:ring-ring/30 disabled:opacity-60"
        {...input}
        aria-describedby={[hintId, input['aria-describedby']].filter(Boolean).join(' ') || undefined}
      />
      {hint && (
        <p id={hintId} className="text-sm text-muted-foreground">
          {hint}
        </p>
      )}
    </div>
  )
}

function Switch({ label, hint, checked, onChange }: { label: string; hint?: string; checked: boolean; onChange: (checked: boolean) => void }) {
  const id = useId()
  return (
    <div className="flex flex-col gap-1.5">
      <label htmlFor={id} className="flex min-h-11 cursor-pointer items-center gap-3 text-sm font-medium">
        <input id={id} type="checkbox" role="switch" checked={checked} onChange={(e) => onChange(e.target.checked)} className="size-5 accent-[var(--primary)]" aria-describedby={hint ? `${id}-hint` : undefined} />
        {label}
      </label>
      {hint && (
        <p id={`${id}-hint`} className="text-sm text-muted-foreground">
          {hint}
        </p>
      )}
    </div>
  )
}

function Select<T extends string>({ label, value, options, onChange }: { label: string; value: T; options: Record<T, string>; onChange: (v: T) => void }) {
  const id = useId()
  return (
    <div className="flex flex-col gap-1.5">
      <label htmlFor={id} className="text-sm font-medium">
        {label}
      </label>
      <select
        id={id}
        value={value}
        onChange={(e) => onChange(e.target.value as T)}
        className="h-11 w-full rounded-lg border border-input bg-card px-3 text-base outline-none focus-visible:border-ring focus-visible:ring-[3px] focus-visible:ring-ring/30 disabled:opacity-60"
      >
        {(Object.keys(options) as T[]).map((k) => (
          <option key={k} value={k}>
            {options[k]}
          </option>
        ))}
      </select>
    </div>
  )
}

/** One value as an Admin reads it. */
function Row({ label, children }: { label: string; children: ReactNode }) {
  return (
    <div className="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1 border-b border-border/70 py-2.5 last:border-0">
      <dt className="text-muted-foreground">{label}</dt>
      <dd className="min-w-0 font-semibold [overflow-wrap:anywhere]">{children}</dd>
    </div>
  )
}

function NotSet() {
  const t = useTranslations('admin.settings')
  return <span className="font-normal text-muted-foreground">{t('notSet')}</span>
}

/** "Amalda": what the server applies now. */
function InForce({ children, tone }: { children: ReactNode; tone: PillTone }) {
  const t = useTranslations('admin.settings')
  return (
    <p className="flex flex-wrap items-center gap-2 text-sm">
      <span className="font-medium text-muted-foreground">{t('inForce')}:</span>
      <Pill tone={tone} className="whitespace-normal">
        {children}
      </Pill>
    </p>
  )
}

/**
 * A form part's save: its busy state, its refusal and success, and the confirmation it may need first. `save` sends it
 * and returns the parts to take; `confirmation` says what the admin must confirm, or null.
 */
function useSave(onSaved: Saved) {
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState(false)
  const [pending, setPending] = useState<{ text: string; send: Send; then: () => void } | null>(null)
  /** Sends now; `then` runs when the save succeeded (the form drops what was typed). */
  const run = async (send: Send, then: () => void = () => {}) => {
    setBusy(true)
    setError(null)
    setDone(false)
    try {
      onSaved(await send())
      setDone(true)
      then()
    } catch (err) {
      setError(errorText(err))
    } finally {
      setBusy(false)
      setPending(null)
    }
  }
  /** Sends, after the admin confirms when there is something to confirm. */
  const submit = (confirmation: string | null, send: Send, then: () => void) => {
    if (confirmation === null) void run(send, then)
    else setPending({ text: confirmation, send, then })
  }
  const refuse = (message: string) => {
    setDone(false)
    setError(message)
  }
  const reset = () => {
    setDone(false)
    setError(null)
  }
  return { busy, error, done, pending, submit, run, refuse, reset, cancel: () => setPending(null) }
}

type Send = () => Promise<Partial<PolicyParts>>

function ConfirmDialog({ save }: { save: ReturnType<typeof useSave> }) {
  const t = useTranslations('admin.settings')
  return (
    <Dialog open={save.pending !== null} title={t('confirmTitle')} tone="danger" busy={save.busy} onClose={save.cancel}>
      <p className="text-[15px]">{save.pending?.text}</p>
      <div className="flex flex-wrap justify-end gap-2">
        <PrimaryButton type="button" variant="outline" onClick={save.cancel} disabled={save.busy}>
          {t('cancel')}
        </PrimaryButton>
        <PrimaryButton type="button" variant="destructive" disabled={save.busy} onClick={() => save.pending && void save.run(save.pending.send, save.pending.then)}>
          {t('confirm')}
        </PrimaryButton>
      </div>
    </Dialog>
  )
}

function SaveRow({ save, errorId }: { save: ReturnType<typeof useSave>; errorId: string }) {
  const t = useTranslations('admin.settings')
  return (
    <>
      <FormError id={errorId} message={save.error} />
      <FormDone message={save.done ? t('saved') : null} />
      <div>
        <PrimaryButton type="submit" disabled={save.busy}>
          {t('save')}
        </PrimaryButton>
      </div>
      <ConfirmDialog save={save} />
    </>
  )
}

/** The put of a part: the answer holds every setting; only the parts this save changes are taken from it. */
async function put(path: string, body: unknown, parts: (keyof PolicyParts)[]): Promise<Partial<PolicyParts>> {
  const answer = await adminSend<AdminSettings>('PUT', `/settings/${path}`, body)
  return Object.fromEntries(parts.map((p) => [p, answer[p]]))
}

function CommonPart({ app, editable, onSaved }: { app: AdminMobileAppSettings; editable: boolean; onSaved: Saved }) {
  const t = useTranslations('admin.settings')
  const saved = { latestVersion: app.latestVersion ?? '', latestBuild: app.latestBuild === null ? '' : String(app.latestBuild), releaseNotes: app.releaseNotes ?? '' }
  const [draft, setDraft] = useState<typeof saved | null>(null)
  const values = draft ?? saved
  const save = useSave(onSaved)
  const errorId = useId()
  const edit = (key: keyof typeof saved, value: string) => {
    setDraft({ ...values, [key]: value })
    save.reset()
  }
  const submit = (e: FormEvent) => {
    e.preventDefault()
    // Digits only (spaces allowed); the server checks the range. The contract takes only a number or null.
    const build = values.latestBuild.replace(/\s/g, '')
    if (build !== '' && !/^\d+$/.test(build)) {
      save.refuse(t('buildInvalid'))
      return
    }
    const body = { latestVersion: orNull(values.latestVersion), latestBuild: build === '' ? null : Number(build), releaseNotes: orNull(values.releaseNotes) }
    save.submit(null, () => put('mobile-app', body, ['mobileApp', 'effective']), () => setDraft(null))
  }
  return (
    <section aria-labelledby={`${errorId}-title`} className="flex flex-col gap-3 rounded-2xl bg-secondary/40 p-4">
      <h3 id={`${errorId}-title`} className="font-bold">
        {t('common')}
      </h3>
      <p className="text-sm text-muted-foreground">{t('commonNote')}</p>
      {editable ? (
        <form onSubmit={submit} noValidate className="flex flex-col gap-4">
          <dl>
            <Row label={t('appName')}>Lookly</Row>
          </dl>
          <fieldset disabled={save.busy} className="grid min-w-0 grid-cols-1 gap-4 sm:grid-cols-2">
            <Field label={t('latestVersion')} hint={t('latestVersionHint')} value={values.latestVersion} maxLength={14} inputMode="decimal" autoComplete="off" spellCheck={false} onChange={(e) => edit('latestVersion', e.target.value)} />
            <Field label={t('latestBuild')} hint={t('latestBuildHint')} value={values.latestBuild} maxLength={11} inputMode="numeric" autoComplete="off" onChange={(e) => edit('latestBuild', e.target.value)} />
            <div className="sm:col-span-2">
              <TextArea label={t('releaseNotes')} hint={t('releaseNotesHint')} value={values.releaseNotes} maxLength={500} onChange={(e) => edit('releaseNotes', e.target.value)} />
            </div>
          </fieldset>
          <SaveRow save={save} errorId={errorId} />
        </form>
      ) : (
        <dl className="flex flex-col">
          <Row label={t('appName')}>Lookly</Row>
          <Row label={t('latestVersion')}>{app.latestVersion ?? <NotSet />}</Row>
          <Row label={t('latestBuild')}>{app.latestBuild ?? <NotSet />}</Row>
          <Row label={t('releaseNotes')}>{app.releaseNotes ? <span className="whitespace-pre-line font-normal">{app.releaseNotes}</span> : <NotSet />}</Row>
        </dl>
      )}
    </section>
  )
}

function StoreLink({ platform, url, matches }: { platform: Platform; url: string | null; matches: boolean }) {
  const t = useTranslations('admin.settings')
  return (
    <div className="flex flex-col gap-1 text-sm">
      <span className="font-medium">{t('storeLink')}</span>
      {url === null ? <NotSet /> : <span className="[overflow-wrap:anywhere]">{url}</span>}
      {url !== null && !matches && <span className="font-semibold text-warning">{t('storeLinkCheck')}</span>}
      <a href="#stores" className="w-fit font-medium text-primary underline-offset-4 hover:underline" aria-label={`${PLATFORM_NAMES[platform]}: ${t('storeLinkEdit')}`}>
        {t('storeLinkEdit')}
      </a>
    </div>
  )
}

function PlatformPart({ platform, app, editable, onSaved }: { platform: Platform; app: AdminMobileAppSettings; editable: boolean; onSaved: Saved }) {
  const t = useTranslations('admin.settings')
  const policy = app[platform]
  const saved = { minimumVersion: policy.minimumVersion ?? '', forceUpdate: policy.forceUpdate, status: policy.status }
  const [draft, setDraft] = useState<typeof saved | null>(null)
  const values = draft ?? saved
  const save = useSave(onSaved)
  const errorId = useId()
  const name = PLATFORM_NAMES[platform]
  const offered = offeredVersion(app, platform)
  const edit = <K extends keyof typeof saved>(key: K, value: (typeof saved)[K]) => {
    setDraft({ ...values, [key]: value })
    save.reset()
  }
  const submit = (e: FormEvent) => {
    e.preventDefault()
    const body = { minimumVersion: orNull(values.minimumVersion), forceUpdate: values.forceUpdate, status: values.status }
    save.submit(platformConfirmation(platform, policy, body), () => put(`mobile-app/${platform}`, body, ['mobileApp', 'effective']), () => setDraft(null))
  }
  const inForce = (
    <InForce tone={policy.enforcedMinimum ? 'warning' : 'muted'}>
      {policy.enforcedMinimum ? t('inForceBlocks', { version: policy.enforcedMinimum }) : t('inForceNone')}
    </InForce>
  )
  return (
    <section aria-labelledby={`${errorId}-title`} className="flex min-w-0 flex-col gap-3 rounded-2xl border border-border/70 p-4">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h3 id={`${errorId}-title`} className="font-bold">
          {name}
        </h3>
        <Pill tone={STATUS_TONE[policy.status]}>{RELEASE_STATUS_LABELS[policy.status]}</Pill>
      </div>
      {editable ? (
        <form
          onSubmit={submit}
          noValidate
          className="flex flex-col gap-4"
        >
          <fieldset disabled={save.busy} className="flex min-w-0 flex-col gap-4">
            <Select label={t('status')} value={values.status} options={RELEASE_STATUS_LABELS} onChange={(v) => edit('status', v)} />
            <Field label={t('minimumVersion')} hint={t('minimumVersionHint')} value={values.minimumVersion} maxLength={14} inputMode="decimal" autoComplete="off" spellCheck={false} onChange={(e) => edit('minimumVersion', e.target.value)} />
            <Switch label={t('forceUpdate')} hint={t('forceUpdateHint')} checked={values.forceUpdate} onChange={(v) => edit('forceUpdate', v)} />
          </fieldset>
          <dl>
            <Row label={t('offered')}>{offered ?? <span className="font-normal text-muted-foreground">{t('offeredNone')}</span>}</Row>
          </dl>
          <StoreLink platform={platform} url={policy.storeUrl} matches={policy.storeUrlMatchesApp} />
          {inForce}
          <SaveRow save={save} errorId={errorId} />
        </form>
      ) : (
        <>
          <dl className="flex flex-col">
            <Row label={t('status')}>{RELEASE_STATUS_LABELS[policy.status]}</Row>
            <Row label={t('minimumVersion')}>{policy.minimumVersion ?? <NotSet />}</Row>
            <Row label={t('forceUpdate')}>{policy.forceUpdate ? t('on') : t('off')}</Row>
            <Row label={t('offered')}>{offered ?? <span className="font-normal text-muted-foreground">{t('offeredNone')}</span>}</Row>
          </dl>
          <StoreLink platform={platform} url={policy.storeUrl} matches={policy.storeUrlMatchesApp} />
          {inForce}
        </>
      )}
    </section>
  )
}

/** The policy's state as the server uses it, with what is ignored. */
function EffectiveLine({ effective }: { effective: AdminAppPolicyEffective }) {
  const t = useTranslations('admin.settings')
  return (
    <div className="flex flex-col gap-1">
      <InForce tone={effective.policy === 'ok' ? 'success' : 'danger'}>{POLICY_STATE_LABELS[effective.policy]}</InForce>
      {effective.invalidKeys.length > 0 && <p className="text-sm font-medium text-warning">{t('invalidKeys', { keys: effective.invalidKeys.map(settingLabel).join(', ') })}</p>}
    </div>
  )
}

export function MobileAppCard({ app, effective, editable, onSaved }: { app: AdminMobileAppSettings; effective: AdminAppPolicyEffective; editable: boolean; onSaved: Saved }) {
  const t = useTranslations('admin.settings')
  return (
    <div id="mobile-app" className="scroll-mt-24 xl:col-span-2">
      <Card title={t('mobileApp')} icon={Smartphone}>
        <div className="-mt-1 flex flex-wrap items-center gap-2" data-testid="mobile-app-summary">
          {(['android', 'ios'] as const).map((p) => {
            const offered = offeredVersion(app, p)
            return (
              <Pill key={p} tone={STATUS_TONE[app[p].status]} className="whitespace-normal">
                {PLATFORM_NAMES[p]}: {RELEASE_STATUS_LABELS[app[p].status]}
                {offered && ` · ${offered}`}
              </Pill>
            )
          })}
        </div>
        <EffectiveLine effective={effective} />
        <CommonPart app={app} editable={editable} onSaved={onSaved} />
        <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
          <PlatformPart platform="android" app={app} editable={editable} onSaved={onSaved} />
          <PlatformPart platform="ios" app={app} editable={editable} onSaved={onSaved} />
        </div>
        {app.legacyMinimumVersion && <p className="text-sm text-muted-foreground">{t('legacyMinimum', { version: app.legacyMinimumVersion })}</p>}
      </Card>
    </div>
  )
}

export function MaintenanceCard({ maintenance, effective, editable, onSaved }: { maintenance: AdminMaintenanceSettings; effective: AdminAppPolicyEffective; editable: boolean; onSaved: Saved }) {
  const t = useTranslations('admin.settings')
  const saved = { enabled: maintenance.enabled, message: maintenance.message ?? '', startsAt: tashkentInputValue(maintenance.startsAt), endsAt: tashkentInputValue(maintenance.endsAt) }
  const [draft, setDraft] = useState<typeof saved | null>(null)
  const values = draft ?? saved
  const save = useSave(onSaved)
  const errorId = useId()
  const edit = <K extends keyof typeof saved>(key: K, value: (typeof saved)[K]) => {
    setDraft({ ...values, [key]: value })
    save.reset()
  }
  const submit = (e: FormEvent) => {
    e.preventDefault()
    let startsAt: string | null
    let endsAt: string | null
    try {
      startsAt = isoFromTashkentInput(values.startsAt)
      endsAt = isoFromTashkentInput(values.endsAt)
    } catch (err) {
      save.refuse(errorText(err))
      return
    }
    const body = { enabled: values.enabled, message: orNull(values.message), startsAt, endsAt }
    save.submit(maintenanceConfirmation(maintenance, body, new Date()), () => put('maintenance', body, ['maintenance', 'effective']), () => setDraft(null))
  }
  const state = (
    <div className="flex flex-wrap items-center gap-2" data-testid="maintenance-state">
      <Pill tone={MAINTENANCE_TONE[maintenance.state]}>{MAINTENANCE_STATE_LABELS[maintenance.state]}</Pill>
      {maintenance.startsAt && maintenance.state === 'scheduled' && <span className="text-sm text-muted-foreground">{tashkentDateTime(maintenance.startsAt)}</span>}
    </div>
  )
  const inForce = <InForce tone={effective.maintenanceActive ? 'danger' : 'muted'}>{effective.maintenanceActive ? t('maintenanceActive') : t('maintenanceInactive')}</InForce>
  return (
    <div id="maintenance" className="scroll-mt-24">
      <Card title={t('maintenance')} icon={Wrench}>
        <p className="-mt-2 text-sm text-muted-foreground">{t('maintenanceNote')}</p>
        {state}
        {inForce}
        {editable ? (
          <form
            onSubmit={submit}
            noValidate
            className="flex flex-col gap-4"
          >
            <fieldset disabled={save.busy} className="flex min-w-0 flex-col gap-4">
              <Switch label={t('maintenanceEnabled')} checked={values.enabled} onChange={(v) => edit('enabled', v)} />
              <TextArea label={t('maintenanceMessage')} hint={t('maintenanceMessageHint')} value={values.message} maxLength={300} onChange={(e) => edit('message', e.target.value)} />
              <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
                <Field label={t('startsAt')} hint={t('startsAtHint')} type="datetime-local" value={values.startsAt} onChange={(e) => edit('startsAt', e.target.value)} />
                <Field label={t('endsAt')} hint={t('endsAtHint')} type="datetime-local" value={values.endsAt} onChange={(e) => edit('endsAt', e.target.value)} />
              </div>
            </fieldset>
            <SaveRow save={save} errorId={errorId} />
          </form>
        ) : (
          <dl className="flex flex-col">
            <Row label={t('maintenanceEnabled')}>{maintenance.enabled ? t('on') : t('off')}</Row>
            <Row label={t('maintenanceMessage')}>{maintenance.message ?? <NotSet />}</Row>
            <Row label={t('startsAt')}>{maintenance.startsAt ? tashkentDateTime(maintenance.startsAt) : <NotSet />}</Row>
            <Row label={t('endsAt')}>{maintenance.endsAt ? tashkentDateTime(maintenance.endsAt) : <NotSet />}</Row>
          </dl>
        )}
      </Card>
    </div>
  )
}

const FEATURES = ['stylist', 'colorProfile', 'visionAi', 'outfitAi', 'smsSignIn'] as const
type FeatureKey = (typeof FEATURES)[number]

/**
 * Funksiyalar (P1.4, docs/plan/P1-admin-insights.md; SMS sign-in, docs/plan/B9.md): five switches, the same for every
 * platform. Turning one off asks first, naming what users lose; an AI switch says what keeps working. Turning SMS
 * sign-in on asks too, since every code is a paid SMS. The server's own AI switch, and whether the server has an SMS
 * provider, is shown beside its switch: the feature works only when both are on.
 */
export function FeaturesCard({ features, editable, onSaved }: { features: AdminFeatureSettings; editable: boolean; onSaved: Saved }) {
  const t = useTranslations('admin.settings')
  const saved = { stylist: features.stylist, colorProfile: features.colorProfile, visionAi: features.visionAi, outfitAi: features.outfitAi, smsSignIn: features.smsSignIn }
  const [draft, setDraft] = useState<typeof saved | null>(null)
  const values = draft ?? saved
  const save = useSave(onSaved)
  const errorId = useId()
  const edit = (key: FeatureKey, value: boolean) => {
    setDraft({ ...values, [key]: value })
    save.reset()
  }
  // What the server itself lacks for the feature to work, or null.
  const serverOff = (key: FeatureKey): string | null => {
    if (key === 'smsSignIn') return features.serverSms ? null : t('serverSmsOff')
    return key !== 'colorProfile' && !features.serverAi[key] ? t('serverAiOff') : null
  }
  const submit = (e: FormEvent) => {
    e.preventDefault()
    const notes = [...FEATURES.filter((k) => saved[k] && !values[k]).map((k) => t(`featureOff.${k}`)), ...(!saved.smsSignIn && values.smsSignIn ? [t('featureOn.smsSignIn')] : [])]
    const confirmation = notes.length === 0 ? null : notes.join(' ')
    save.submit(confirmation, () => put('features', values, ['features', 'effective']), () => setDraft(null))
  }
  return (
    <div id="features" className="scroll-mt-24">
      <Card title={t('features')} icon={ToggleRight}>
        <p className="-mt-2 text-sm text-muted-foreground">{t('featuresNote')}</p>
        {editable ? (
          <form onSubmit={submit} noValidate className="flex flex-col gap-4">
            <fieldset disabled={save.busy} className="flex min-w-0 flex-col gap-4">
              {FEATURES.map((k) => (
                <Switch key={k} label={t(`feature.${k}`)} hint={[t(`featureHint.${k}`), serverOff(k)].filter(Boolean).join(' ')} checked={values[k]} onChange={(v) => edit(k, v)} />
              ))}
            </fieldset>
            <SaveRow save={save} errorId={errorId} />
          </form>
        ) : (
          <dl className="flex flex-col">
            {FEATURES.map((k) => (
              <Row key={k} label={t(`feature.${k}`)}>
                {features[k] ? t('on') : t('off')}
                {serverOff(k) && <span className="block text-sm font-normal text-muted-foreground">{serverOff(k)}</span>}
              </Row>
            ))}
          </dl>
        )}
      </Card>
    </div>
  )
}
