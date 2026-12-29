'use client'

import { useId, useState, type FormEvent } from 'react'
import Link from 'next/link'
import { useSearchParams } from 'next/navigation'
import { useTranslations } from 'next-intl'
import { BadgeCheck, CreditCard, Crown, FlaskConical, Gauge, ListChecks, Users, Wallet } from 'lucide-react'
import { adminGet, adminSend, errorText } from '@/lib/admin/api'
import { accountName, formatCount, tashkentDate } from '@/lib/admin/format'
import { GRANT_STATE_LABELS, POLICY_STATE_LABELS, PREMIUM_FEATURE_LABELS, SUBSCRIPTION_PLAN_LABELS, SUBSCRIPTION_SOURCE_LABELS, type GrantState, type PremiumFeature, type SubscriptionSource } from '@/lib/admin/labels'
import { LIMIT_KINDS, limitsDraft, limitsRequest, somToTiyin, tiyinToSomText, type LimitsDraft } from '@/lib/admin/payments'
import { formatSom } from '@/lib/format'
import type { AdminPayments, AdminPaymentsResponse, AdminPremiumOnly, AdminSubscriptionList, PaymentsAudience } from '@/lib/admin/types'
import { cn } from '@/lib/utils'
import { Dialog } from './dialog'
import { FilterSelect, Nobody, Pager, pageOf, pick, useListAddress } from './list'
import { Row, Switch } from './settings-fields'
import { AdminPage, useAdmin } from './shell'
import { CARD, Card, Field, FormError, LoadError, Notice, Note, Pill, PrimaryButton, Skeleton } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * Obuna va to‘lovlar (docs/plan/B11.md): whom payments are on for, the
 * test accounts, the website's prices, the daily limits of each tier, which features are Premium-only,
 * the payment ways the server has keys for, and the list of subscriptions.
 * Each card is saved on its own (a PUT the API checks and audits); an Admin
 * sees the values, a Super Admin changes them. Turning payments on asks
 * first: from then on the app shows Premium to the accounts chosen.
 */

const FEATURES = Object.keys(PREMIUM_FEATURE_LABELS) as PremiumFeature[]
const STATES = ['all', ...(Object.keys(GRANT_STATE_LABELS) as GrantState[])] as const
const SOURCES = ['all', ...(Object.keys(SUBSCRIPTION_SOURCE_LABELS) as SubscriptionSource[])] as const
const PAGE_SIZE = 25
const AUDIENCES: PaymentsAudience[] = ['off', 'listed', 'everyone']
const AUDIENCE_TONES = { off: 'muted', listed: 'warning', everyone: 'success' } as const

type Notice = { tone: 'done' | 'refused'; text: string } | null

function Tile({ label, value }: { label: string; value: number }) {
  return (
    <div className="flex flex-col gap-1 rounded-2xl bg-secondary/60 p-4">
      <dt className="text-sm text-muted-foreground">{label}</dt>
      <dd className="text-2xl font-extrabold tracking-tight tabular-nums">{formatCount(value)}</dd>
    </div>
  )
}

type CardProps = { payments: AdminPayments; editable: boolean; onSaved: (p: AdminPayments, text: string) => void }

/** Whom payments are on for: nobody, the test accounts, everyone. Turning them on, for anybody, asks first. */
function AudienceCard({ payments, editable, onSaved }: CardProps) {
  const t = useTranslations('admin.payments')
  // Picked and not saved yet; without it the form follows what is in force, whichever card's save brought it.
  const [draft, setDraft] = useState<PaymentsAudience | null>(null)
  const choice = draft ?? payments.audience
  const [asking, setAsking] = useState(false)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const pricesSaved = payments.monthlyTiyin !== null && payments.yearlyTiyin !== null
  // What was saved but cannot hold: everyone on a staging server, or a price that is gone.
  const heldBack = payments.audienceStored !== payments.audience
  // From everyone to the test accounts sales stop for the rest: that is not turning payments on.
  const narrowing = payments.audience === 'everyone' && choice === 'listed'
  const send = async () => {
    setBusy(true)
    setError(null)
    try {
      const answer = await adminSend<AdminPaymentsResponse>('PUT', '/payments/audience', { audience: choice })
      setAsking(false)
      setDraft(null)
      onSaved(answer.payments, t(`audienceSaved.${choice}`))
    } catch (err) {
      setError(errorText(err))
    }
    setBusy(false)
  }
  const submit = (e: FormEvent) => {
    e.preventDefault()
    setError(null)
    if (choice === 'off') void send()
    else setAsking(true)
  }
  return (
    <Card title={t('switchTitle')} icon={CreditCard}>
      <div className="flex flex-wrap items-center gap-2">
        <Pill tone={AUDIENCE_TONES[payments.audience]} testId="payments-state">
          {t(`audienceState.${payments.audience}`)}
        </Pill>
        {payments.policy !== 'ok' && <Pill tone="warning">{POLICY_STATE_LABELS[payments.policy]}</Pill>}
      </div>
      {heldBack && <Note>{t('audienceHeldBack', { audience: t(`audience.${payments.audienceStored}`) })}</Note>}
      {editable && (
        <form onSubmit={submit} className="flex flex-col gap-4">
          <fieldset className="flex flex-col gap-2">
            <legend className="mb-1 text-sm font-medium">{t('audienceLegend')}</legend>
            {AUDIENCES.map((a) => (
              <label key={a} className="flex min-h-11 cursor-pointer items-start gap-3 rounded-xl border border-border px-3 py-2.5 has-checked:border-primary has-checked:bg-secondary has-disabled:cursor-not-allowed has-disabled:opacity-60">
                <input
                  type="radio"
                  name="payments-audience"
                  value={a}
                  checked={choice === a}
                  disabled={busy || (a !== 'off' && !pricesSaved)}
                  onChange={() => setDraft(a)}
                  className="mt-1 size-4 shrink-0 accent-primary"
                />
                <span className="flex flex-col">
                  <span className="text-[15px] font-medium">{t(`audience.${a}`)}</span>
                  <span className="text-sm text-muted-foreground">{t(`audienceHint.${a}`)}</span>
                </span>
              </label>
            ))}
          </fieldset>
          {!pricesSaved && <Note>{t('pricesFirst')}</Note>}
          {!asking && <FormError message={error} />}
          <div>
            <PrimaryButton type="submit" disabled={busy || (choice === payments.audience && !heldBack)}>
              {t('save')}
            </PrimaryButton>
          </div>
        </form>
      )}
      <Note>{t('switchHint')}</Note>
      <Dialog open={asking} title={t(narrowing ? 'confirmNarrowTitle' : choice === 'everyone' ? 'confirmTitle' : 'confirmListedTitle')} busy={busy} onClose={() => setAsking(false)}>
        <div className="flex flex-col gap-4">
          <p className="text-[15px] text-muted-foreground">{choice === 'everyone' ? t('confirmText') : t(narrowing ? 'confirmNarrowText' : 'confirmListedText', { count: payments.testAccounts.length })}</p>
          {choice === 'everyone' && <p className="rounded-xl bg-warning-soft px-3 py-2.5 text-sm font-medium text-warning">{t('confirmOldApps')}</p>}
          <FormError message={error} />
          <div className="flex justify-end gap-2">
            <PrimaryButton variant="outline" type="button" onClick={() => setAsking(false)} disabled={busy}>
              {t('cancel')}
            </PrimaryButton>
            <PrimaryButton type="button" onClick={send} disabled={busy}>
              {t(narrowing ? 'confirmNarrow' : 'confirm')}
            </PrimaryButton>
          </div>
        </div>
      </Dialog>
    </Card>
  )
}

/** The test accounts: the stores' reviewers and the owner's own. The API takes the whole list, so a change is made to the list as it is now: another admin may have changed it since this page was opened. */
function TestAccountsCard({ payments, editable, onSaved }: CardProps) {
  const t = useTranslations('admin.payments')
  const errorId = useId()
  const [id, setId] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const accounts = payments.testAccounts
  const save = async (change: (ids: string[]) => string[], text: string) => {
    setBusy(true)
    setError(null)
    try {
      const now = await adminGet<AdminPaymentsResponse>('/payments')
      const userIds = change(now.payments.testAccounts.map((a) => a.id))
      const answer = await adminSend<AdminPaymentsResponse>('PUT', '/payments/test-accounts', { userIds })
      setId('')
      onSaved(answer.payments, text)
    } catch (err) {
      setError(errorText(err))
    }
    setBusy(false)
  }
  const add = (e: FormEvent) => {
    e.preventDefault()
    const value = id.trim()
    if (value) void save((ids) => [...ids, value], t('testAccountAdded'))
    else setError(t('testAccountEmpty'))
  }
  return (
    <Card title={t('testAccountsTitle')} icon={FlaskConical}>
      <p className="text-sm text-muted-foreground">{t('testAccountsText')}</p>
      {accounts.length === 0 ? (
        <p className="text-sm text-muted-foreground">{t('testAccountsNone')}</p>
      ) : (
        <ul aria-label={t('testAccountsTitle')} className="flex flex-col">
          {accounts.map((a) => (
            <li key={a.id} className="flex items-center justify-between gap-3 border-b border-border/70 py-2 last:border-0">
              <div className="flex min-w-0 flex-col">
                {a.contact === null ? (
                  <span className="font-semibold text-destructive">{t('testAccountGone')}</span>
                ) : (
                  <Link href={`/admin/users/${encodeURIComponent(a.id)}`} className="font-semibold text-primary [overflow-wrap:anywhere] hover:underline">
                    {a.contact || t('testAccountNoContact')}
                  </Link>
                )}
                <span className="text-sm text-muted-foreground [overflow-wrap:anywhere]">{a.id}</span>
              </div>
              {editable && (
                <PrimaryButton
                  type="button"
                  variant="outline"
                  disabled={busy}
                  aria-label={t('testAccountRemoveLabel', { account: a.contact || a.id })}
                  onClick={() =>
                    save(
                      (ids) => ids.filter((x) => x !== a.id),
                      t('testAccountRemoved'),
                    )
                  }
                >
                  {t('testAccountRemove')}
                </PrimaryButton>
              )}
            </li>
          ))}
        </ul>
      )}
      {editable && (
        <form onSubmit={add} className="flex flex-col gap-3" noValidate>
          <Field label={t('testAccountId')} hint={t('testAccountIdHint')} autoComplete="off" autoCapitalize="none" spellCheck={false} value={id} onChange={(e) => setId(e.target.value)} aria-invalid={error !== null} aria-describedby={error ? errorId : undefined} />
          <div>
            <PrimaryButton type="submit" disabled={busy}>
              {t('testAccountAdd')}
            </PrimaryButton>
          </div>
        </form>
      )}
      <FormError message={error} id={errorId} />
      <Note>{t('testAccountsNote')}</Note>
    </Card>
  )
}

function PricesCard({ payments, editable, onSaved }: CardProps) {
  const t = useTranslations('admin.payments')
  const [monthly, setMonthly] = useState(tiyinToSomText(payments.monthlyTiyin))
  const [yearly, setYearly] = useState(tiyinToSomText(payments.yearlyTiyin))
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  if (!editable) {
    return (
      <Card title={t('pricesTitle')} icon={Wallet}>
        <dl>
          <Row label={t('monthly')}>{payments.monthlyTiyin === null ? t('notSet') : formatSom(payments.monthlyTiyin)}</Row>
          <Row label={t('yearly')}>{payments.yearlyTiyin === null ? t('notSet') : formatSom(payments.yearlyTiyin)}</Row>
        </dl>
      </Card>
    )
  }
  const submit = async (e: FormEvent) => {
    e.preventDefault()
    const m = somToTiyin(monthly)
    const y = somToTiyin(yearly)
    if (m === null || y === null) {
      setError(t('priceRange'))
      return
    }
    setBusy(true)
    setError(null)
    try {
      const answer = await adminSend<AdminPaymentsResponse>('PUT', '/payments/prices', { monthlyTiyin: m, yearlyTiyin: y })
      onSaved(answer.payments, t('pricesSaved'))
    } catch (err) {
      setError(errorText(err))
    }
    setBusy(false)
  }
  return (
    <Card title={t('pricesTitle')} icon={Wallet}>
      <form onSubmit={submit} className="flex flex-col gap-4" noValidate>
        <div className="grid gap-4 sm:grid-cols-2">
          <Field label={t('monthlySom')} inputMode="numeric" value={monthly} onChange={(e) => setMonthly(e.target.value)} hint={t('priceHint')} />
          <Field label={t('yearlySom')} inputMode="numeric" value={yearly} onChange={(e) => setYearly(e.target.value)} />
        </div>
        <FormError message={error} />
        <div>
          <PrimaryButton type="submit" disabled={busy}>
            {t('save')}
          </PrimaryButton>
        </div>
      </form>
    </Card>
  )
}

function LimitsCard({ payments, editable, onSaved }: CardProps) {
  const t = useTranslations('admin.payments')
  const [draft, setDraft] = useState<LimitsDraft>(() => limitsDraft(payments.limits, payments.freeWardrobeItems))
  const [wrong, setWrong] = useState<string[]>([])
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const submit = async (e: FormEvent) => {
    e.preventDefault()
    const request = limitsRequest(draft)
    if ('wrong' in request) {
      setWrong(request.wrong)
      setError(t('limitsRange'))
      return
    }
    setWrong([])
    setBusy(true)
    setError(null)
    try {
      const answer = await adminSend<AdminPaymentsResponse>('PUT', '/payments/limits', request.body)
      onSaved(answer.payments, t('limitsSaved'))
    } catch (err) {
      setError(errorText(err))
    }
    setBusy(false)
  }
  const cell = (tier: 'free' | 'premium', kind: (typeof LIMIT_KINDS)[number]) =>
    editable ? (
      <input
        aria-label={`${t(`tier.${tier}`)}: ${t(`kinds.${kind}`)}`}
        aria-invalid={wrong.includes(`${tier}.${kind}`) || undefined}
        inputMode="numeric"
        value={draft[tier][kind]}
        onChange={(e) => setDraft((d) => ({ ...d, [tier]: { ...d[tier], [kind]: e.target.value } }))}
        className="h-11 w-24 rounded-lg border border-input bg-card px-3 text-right text-base tabular-nums outline-none focus-visible:border-ring focus-visible:ring-[3px] focus-visible:ring-ring/30 aria-invalid:border-destructive"
      />
    ) : (
      <span className="tabular-nums">{formatCount(payments.limits[tier][kind])}</span>
    )
  return (
    <Card title={t('limitsTitle')} icon={Gauge}>
      <form onSubmit={submit} className="flex flex-col gap-4" noValidate>
        <div className="overflow-x-auto">
          <table aria-label={t('limitsTitle')} className="w-full min-w-[28rem] border-collapse text-left text-[15px]">
            <thead>
              <tr className="border-b border-border/70 text-sm text-muted-foreground">
                <th scope="col" className="py-2 pr-4 font-semibold">
                  {t('limitKind')}
                </th>
                <th scope="col" className="px-4 py-2 text-right font-semibold">
                  {t('tier.free')}
                </th>
                <th scope="col" className="py-2 pl-4 text-right font-semibold">
                  {t('tier.premium')}
                </th>
              </tr>
            </thead>
            <tbody>
              {LIMIT_KINDS.map((kind) => (
                <tr key={kind} className="border-b border-border/70 last:border-0">
                  <th scope="row" className="py-2 pr-4 font-medium">
                    {t(`kinds.${kind}`)}
                  </th>
                  <td className="px-4 py-2 text-right">{cell('free', kind)}</td>
                  <td className="py-2 pl-4 text-right">{cell('premium', kind)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        {editable ? (
          <Field
            label={t('freeWardrobe')}
            hint={t('freeWardrobeHint')}
            inputMode="numeric"
            aria-invalid={wrong.includes('freeWardrobeItems') || undefined}
            value={draft.freeWardrobeItems}
            onChange={(e) => setDraft((d) => ({ ...d, freeWardrobeItems: e.target.value }))}
          />
        ) : (
          <dl>
            <Row label={t('freeWardrobe')}>{formatCount(payments.freeWardrobeItems)}</Row>
          </dl>
        )}
        <Note>{t('limitsNote')}</Note>
        <FormError message={error} />
        {editable && (
          <div>
            <PrimaryButton type="submit" disabled={busy}>
              {t('save')}
            </PrimaryButton>
          </div>
        )}
      </form>
    </Card>
  )
}

function FeaturesCard({ payments, editable, onSaved }: CardProps) {
  const t = useTranslations('admin.payments')
  const [draft, setDraft] = useState<AdminPremiumOnly>(payments.premiumOnly)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const submit = async (e: FormEvent) => {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      const answer = await adminSend<AdminPaymentsResponse>('PUT', '/payments/features', draft)
      onSaved(answer.payments, t('featuresSaved'))
    } catch (err) {
      setError(errorText(err))
    }
    setBusy(false)
  }
  return (
    <Card title={t('featuresTitle')} icon={Crown}>
      <form onSubmit={submit} className="flex flex-col gap-2">
        {FEATURES.map((f) =>
          editable ? (
            <Switch key={f} label={PREMIUM_FEATURE_LABELS[f]} checked={draft[f]} disabled={busy} onChange={(on) => setDraft((d) => ({ ...d, [f]: on }))} />
          ) : (
            <dl key={f}>
              <Row label={PREMIUM_FEATURE_LABELS[f]}>{payments.premiumOnly[f] ? t('premiumOnly') : t('forEveryone')}</Row>
            </dl>
          ),
        )}
        <Note>{t('featuresNote')}</Note>
        <FormError message={error} />
        {editable && (
          <div>
            <PrimaryButton type="submit" disabled={busy}>
              {t('save')}
            </PrimaryButton>
          </div>
        )}
      </form>
    </Card>
  )
}

function ProvidersCard({ payments }: { payments: AdminPayments }) {
  const t = useTranslations('admin.payments')
  const ways = [
    ['click', 'Click'],
    ['payme', 'Payme'],
    ['googlePlay', 'Google Play'],
    ['appStore', 'App Store'],
  ] as const
  return (
    <Card title={t('providersTitle')} icon={BadgeCheck}>
      <dl>
        {ways.map(([key, name]) => (
          <Row key={key} label={name}>
            <Pill tone={payments.providers[key] ? 'success' : 'muted'}>{payments.providers[key] ? t('connected') : t('noKeys')}</Pill>
          </Row>
        ))}
      </dl>
      <Note>{t('providersNote')}</Note>
    </Card>
  )
}

function Subscriptions() {
  const t = useTranslations('admin.payments')
  const params = useSearchParams()
  const go = useListAddress({ state: 'all', source: 'all' })
  const state = pick(params.get('state'), STATES)
  const source = pick(params.get('source'), SOURCES)
  const page = pageOf(params.get('page'))
  const query = new URLSearchParams()
  if (state !== 'all') query.set('state', state)
  if (source !== 'all') query.set('source', source)
  if (page > 1) query.set('page', String(page))
  const qs = query.toString()
  const { result, retry } = useAdminData<AdminSubscriptionList>(`/subscriptions${qs ? `?${qs}` : ''}`, { remember: true })
  return (
    <section aria-labelledby="subscriptions-title" className={cn(CARD, 'flex flex-col gap-4 p-5')}>
      <div className="flex items-center gap-2.5">
        <ListChecks aria-hidden className="size-6 text-primary" strokeWidth={1.75} />
        <h2 id="subscriptions-title" className="text-[17px] font-bold tracking-tight">
          {t('listTitle')}
        </h2>
      </div>
      <div className="grid gap-3 sm:grid-cols-2 lg:max-w-xl">
        <FilterSelect label={t('stateFilter')} value={state} options={STATES.map((s) => ({ value: s, label: s === 'all' ? t('all') : GRANT_STATE_LABELS[s] }))} onChange={(v) => go({ state: v })} />
        <FilterSelect label={t('sourceFilter')} value={source} options={SOURCES.map((s) => ({ value: s, label: s === 'all' ? t('all') : SUBSCRIPTION_SOURCE_LABELS[s] }))} onChange={(v) => go({ source: v })} />
      </div>
      {result.state === 'loading' && <Skeleton className="h-40" />}
      {result.state === 'error' && <LoadError message={result.message} onRetry={retry} />}
      {result.state === 'ready' && result.data.subscriptions.length === 0 && (
        <Nobody>
          <p className="text-muted-foreground">{t('none')}</p>
        </Nobody>
      )}
      {result.state === 'ready' && result.data.subscriptions.length > 0 && (
        <div role="region" aria-label={t('listTitle')} tabIndex={0} className="overflow-x-auto outline-none focus-visible:ring-[3px] focus-visible:ring-ring/30">
          <table aria-label={t('listTitle')} className="w-full min-w-[48rem] border-collapse text-left text-[15px]">
            <thead>
              <tr className="border-b border-border/70 text-sm text-muted-foreground">
                {(['user', 'source', 'plan', 'state', 'starts', 'ends', 'autoRenew'] as const).map((c) => (
                  <th key={c} scope="col" className="px-3 py-3 font-semibold">
                    {t(`columns.${c}`)}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {result.data.subscriptions.map((s) => (
                <tr key={s.id} className="border-b border-border/70 last:border-0">
                  <td className="max-w-[16rem] px-3 py-3 font-semibold [overflow-wrap:anywhere]">
                    <Link href={`/admin/users/${encodeURIComponent(s.userId)}`} className="text-primary hover:underline">
                      {accountName({ id: s.userId, email: s.email, phone: s.phone })}
                    </Link>
                  </td>
                  <td className="px-3 py-3">{SUBSCRIPTION_SOURCE_LABELS[s.source]}</td>
                  <td className="px-3 py-3">{SUBSCRIPTION_PLAN_LABELS[s.plan]}</td>
                  <td className="px-3 py-3">
                    <Pill tone={s.state === 'active' || s.state === 'trial' ? 'success' : s.state === 'refunded' ? 'danger' : 'muted'}>{GRANT_STATE_LABELS[s.state]}</Pill>
                    {s.test && (
                      <Pill tone="warning" className="ml-1.5">
                        {t('test')}
                      </Pill>
                    )}
                  </td>
                  <td className="whitespace-nowrap px-3 py-3">{tashkentDate(s.startsAt)}</td>
                  <td className="whitespace-nowrap px-3 py-3">{tashkentDate(s.endsAt)}</td>
                  <td className="px-3 py-3">{s.autoRenew ? t('yes') : t('no')}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {result.state === 'ready' && (
        <Pager page={page} pageSize={PAGE_SIZE} shown={result.data.subscriptions.length} total={result.data.total} onPage={(p) => go({ page: String(p) })} />
      )}
    </section>
  )
}

function Body({ payments, update }: { payments: AdminPayments; update: (p: AdminPayments) => void }) {
  const t = useTranslations('admin.payments')
  const admin = useAdmin()
  const editable = admin.role === 'super_admin'
  const [notice, setNotice] = useState<Notice>(null)
  // A saved card's own answer is the page's new state; the cards keep their boxes.
  const saved = (p: AdminPayments, text: string) => {
    update(p)
    setNotice({ tone: 'done', text })
  }
  return (
    <>
      <Notice notice={notice} />
      <Card title={t('countsTitle')} icon={Users}>
        <dl className="grid grid-cols-1 gap-3 sm:grid-cols-3">
          <Tile label={t('premiumUsers')} value={payments.counts.premiumUsers} />
          <Tile label={t('trialUsers')} value={payments.counts.trialUsers} />
          <Tile label={t('refunded')} value={payments.counts.refunded} />
        </dl>
      </Card>
      <div className="grid grid-cols-1 gap-4 xl:grid-cols-2">
        <AudienceCard payments={payments} editable={editable} onSaved={saved} />
        <TestAccountsCard payments={payments} editable={editable} onSaved={saved} />
        <PricesCard payments={payments} editable={editable} onSaved={saved} />
        <LimitsCard payments={payments} editable={editable} onSaved={saved} />
        <div className="flex flex-col gap-4">
          <FeaturesCard payments={payments} editable={editable} onSaved={saved} />
          <ProvidersCard payments={payments} />
        </div>
      </div>
      <Subscriptions />
    </>
  )
}

export function PaymentsPage() {
  const t = useTranslations('admin.payments')
  const tErr = useTranslations('admin.errors')
  const { result, retry, update } = useAdminData<AdminPaymentsResponse>('/payments')
  return (
    <AdminPage title={t('title')} subtitle={t('subtitle', { days: result.state === 'ready' ? result.data.payments.trialDays : 7 })} withSearch={false}>
      {result.state === 'loading' && (
        <div aria-busy="true" className="flex flex-col gap-4">
          <p className="sr-only">{tErr('loading')}</p>
          <Skeleton className="h-32 rounded-[20px]" />
          <Skeleton className="h-72 rounded-[20px]" />
        </div>
      )}
      {result.state === 'error' && <LoadError message={result.message} onRetry={retry} />}
      {result.state === 'ready' && <Body payments={result.data.payments} update={(p) => update(() => ({ payments: p }))} />}
    </AdminPage>
  )
}
