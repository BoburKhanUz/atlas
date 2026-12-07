'use client'

import { useEffect, useId, useState, type FormEvent, type HTMLInputTypeAttribute } from 'react'
import { useTranslations } from 'next-intl'
import { Headset, Store, Wallet, type LucideIcon } from 'lucide-react'
import { adminSend, errorText } from '@/lib/admin/api'
import { formatUsd } from '@/lib/admin/format'
import type { AdminSettings } from '@/lib/admin/types'
import { FeaturesCard, MaintenanceCard, MobileAppCard } from './app-policy-cards'
import { AdminPage, useAdmin } from './shell'
import { Card, Field, FormDone, FormError, LoadError, PrimaryButton, Skeleton } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * Tizim sozlamalari (docs/plan/B8.md: Page map, stories 22 and 23): the
 * support contacts, the landing page's store links and the monthly AI
 * budget, from GET /settings; and the mobile app's version policy and
 * maintenance mode (docs/plan/P0-app-policy.md, app-policy-cards.tsx). A
 * Super Admin saves each group whole (PUT /settings/support, /stores,
 * /ai-budget, …; the server checks each value and audits each change); an
 * Admin sees the values and no "Saqlash".
 */

type FieldDef = { key: string; label: string; hint?: string; type?: HTMLInputTypeAttribute; inputMode?: 'email' | 'url' | 'numeric' | 'text'; max: number }

/** A text box's value as the API takes it: trimmed, and empty clears it. */
const orNull = (text: string) => (text.trim() === '' ? null : text.trim())

function Group({
  id,
  title,
  icon,
  note,
  fields,
  saved,
  shown,
  editable,
  save,
}: {
  id: string
  title: string
  icon: LucideIcon
  note?: string
  fields: FieldDef[]
  /** The values as saved, as the boxes show them ('' when not set). */
  saved: Record<string, string>
  /** A saved value as an Admin reads it. */
  shown: (key: string, value: string) => string
  editable: boolean
  /** Sends the group; throws the refusal to show. */
  save: (values: Record<string, string>) => Promise<void>
}) {
  const t = useTranslations('admin.settings')
  // What is typed, until a save succeeds (the boxes then show the saved values again).
  const [draft, setDraft] = useState<Record<string, string> | null>(null)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState(false)
  const values = draft ?? saved
  const errorId = useId()

  const submit = async (e: FormEvent) => {
    e.preventDefault()
    setBusy(true)
    setError(null)
    setDone(false)
    try {
      await save(values)
      setDraft(null)
      setDone(true)
    } catch (err) {
      setError(errorText(err))
    } finally {
      setBusy(false)
    }
  }

  return (
    <div id={id} className="scroll-mt-24">
      <Card title={title} icon={icon}>
        {note && <p className="-mt-2 text-sm text-muted-foreground">{note}</p>}
        {editable ? (
          <form onSubmit={submit} noValidate className="flex flex-col gap-4">
            {/* Not editable while the save runs: its answer replaces the boxes' values. */}
            <fieldset disabled={busy} className="flex min-w-0 flex-col gap-4">
              {fields.map((s) => (
                <Field
                  key={s.key}
                  label={s.label}
                  hint={s.hint}
                  type={s.type ?? 'text'}
                  inputMode={s.inputMode}
                  maxLength={s.max}
                  autoComplete="off"
                  spellCheck={false}
                  value={values[s.key]}
                  // The server names the value it refuses; a group of one box can mark it.
                  aria-invalid={(error !== null && fields.length === 1) || undefined}
                  aria-describedby={error ? errorId : undefined}
                  onChange={(e) => {
                    setDraft({ ...values, [s.key]: e.target.value })
                    setDone(false)
                    setError(null)
                  }}
                />
              ))}
            </fieldset>
            <FormError id={errorId} message={error} />
            <FormDone message={done ? t('saved') : null} />
            <div>
              <PrimaryButton type="submit" disabled={busy}>
                {t('save')}
              </PrimaryButton>
            </div>
          </form>
        ) : (
          <dl className="flex flex-col">
            {fields.map((s) => (
              <div key={s.key} className="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1 border-b border-border/70 py-2.5 last:border-0">
                <dt className="text-muted-foreground">{s.label}</dt>
                <dd className="min-w-0 font-semibold [overflow-wrap:anywhere]">
                  {saved[s.key] === '' ? <span className="font-normal text-muted-foreground">{t('notSet')}</span> : shown(s.key, saved[s.key])}
                </dd>
              </div>
            ))}
          </dl>
        )}
      </Card>
    </div>
  )
}

type GroupKey = keyof AdminSettings

function Groups({ settings, onSaved }: { settings: AdminSettings; onSaved: (parts: Partial<AdminSettings>) => void }) {
  const t = useTranslations('admin.settings')
  const editable = useAdmin().role === 'super_admin'
  // Each answer holds every setting, but only the groups the save changes are taken from it: answers to two saves can
  // arrive in either order. A store link is shown on the mobile app's card too.
  const put = async (path: string, groups: GroupKey[], body: unknown) => {
    const answer = await adminSend<AdminSettings>('PUT', `/settings/${path}`, body)
    onSaved(Object.fromEntries(groups.map((g) => [g, answer[g]])))
  }
  const { support, stores, aiBudget } = settings
  // A link to a group (the dashboard's to #ai-budget) arrives before the groups are drawn: go to it once they are.
  useEffect(() => {
    const id = window.location.hash.slice(1)
    if (id) document.getElementById(id)?.scrollIntoView()
  }, [])
  return (
    <div className="grid grid-cols-1 gap-4 xl:grid-cols-2">
      <MobileAppCard app={settings.mobileApp} effective={settings.effective} editable={editable} onSaved={onSaved} />
      <Group
        id="support"
        title={t('support')}
        icon={Headset}
        editable={editable}
        fields={[
          { key: 'email', label: t('email'), type: 'email', inputMode: 'email', max: 254 },
          { key: 'telegram', label: t('telegram'), hint: t('telegramHint'), max: 33 },
          { key: 'faqUrl', label: t('faqUrl'), hint: t('urlHint'), type: 'url', inputMode: 'url', max: 2048 },
        ]}
        saved={{ email: support.email ?? '', telegram: support.telegram ?? '', faqUrl: support.faqUrl ?? '' }}
        shown={(key, value) => (key === 'telegram' ? `@${value}` : value)}
        save={(v) => put('support', ['support'], { email: orNull(v.email), telegram: orNull(v.telegram), faqUrl: orNull(v.faqUrl) })}
      />
      <Group
        id="stores"
        title={t('stores')}
        icon={Store}
        note={t('storesNote')}
        editable={editable}
        fields={[
          { key: 'googlePlay', label: t('googlePlay'), hint: t('googlePlayHint'), type: 'url', inputMode: 'url', max: 2048 },
          { key: 'appStore', label: t('appStore'), hint: t('appStoreHint'), type: 'url', inputMode: 'url', max: 2048 },
        ]}
        saved={{ googlePlay: stores.googlePlay ?? '', appStore: stores.appStore ?? '' }}
        shown={(_, value) => value}
        save={(v) => put('stores', ['stores', 'mobileApp', 'effective'], { googlePlay: orNull(v.googlePlay), appStore: orNull(v.appStore) })}
      />
      <Group
        id="ai-budget"
        title={t('budget')}
        icon={Wallet}
        note={t('budgetNote')}
        editable={editable}
        fields={[{ key: 'budget', label: t('monthlyBudget'), hint: t('budgetHint'), inputMode: 'numeric', max: 12 }]}
        saved={{ budget: aiBudget.monthlyBudgetUsd === null ? '' : String(aiBudget.monthlyBudgetUsd) }}
        shown={(_, value) => formatUsd(Number(value))}
        save={async (v) => {
          // Digits only, spaces between thousands allowed ("1 500"); the server checks the range. The words are the server's
          // (admin_rules.go msgSettingBudget): the contract takes only a number or null, so another text is stopped here.
          const text = v.budget.replace(/\s/g, '')
          if (text !== '' && !/^\d+$/.test(text)) throw new Error(t('budgetInvalid'))
          await put('ai-budget', ['aiBudget'], { monthlyBudgetUsd: text === '' ? null : Number(text) })
        }}
      />
      <MaintenanceCard maintenance={settings.maintenance} effective={settings.effective} editable={editable} onSaved={onSaved} />
      <FeaturesCard features={settings.features} editable={editable} onSaved={onSaved} />
    </div>
  )
}

export function SettingsPage() {
  const t = useTranslations('admin')
  const { result, retry, update } = useAdminData<AdminSettings>('/settings')
  return (
    <AdminPage title={t('settings.title')}>
      {result.state === 'ready' ? (
        <Groups settings={result.data} onSaved={(parts) => update((s) => ({ ...s, ...parts }))} />
      ) : result.state === 'error' ? (
        <LoadError message={result.message} onRetry={retry} />
      ) : (
        <div aria-busy="true" className="grid grid-cols-1 gap-4 xl:grid-cols-2">
          <p className="sr-only">{t('errors.loading')}</p>
          {[0, 1, 2].map((i) => (
            <Skeleton key={i} className="h-72 rounded-[20px]" />
          ))}
        </div>
      )}
    </AdminPage>
  )
}
