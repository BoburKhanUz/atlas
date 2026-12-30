'use client'

import { useState, type FormEvent, type ReactNode } from 'react'
import Link from 'next/link'
import { useTranslations } from 'next-intl'
import { Ban, BarChart3, CircleCheck, Crown, Sparkles, Trash2, UserRound, type LucideIcon } from 'lucide-react'
import { WAYS } from '@/lib/admin/payment-ways'
import { AdminApiError, adminSend, errorText } from '@/lib/admin/api'
import { accountName, formatCount, formatPhone, normalizeUzPhone, tashkentDateTime } from '@/lib/admin/format'
import {
  AI_PART_LABELS,
  BLOCK_REASON_LABELS,
  CLIENT_LABELS,
  SUBSCRIPTION_EVENT_LABELS,
  SUBSCRIPTION_PLAN_LABELS,
  SUBSCRIPTION_SOURCE_LABELS,
  SUBSCRIPTION_STATE_LABELS,
  USER_STATUS_LABELS,
  type BlockReason,
} from '@/lib/admin/labels'
import type { AdminUserBlock, AdminUserCard, AdminUserSubscription } from '@/lib/admin/types'
import { cn } from '@/lib/utils'
import { Dialog } from './dialog'
import { AdminPage, useAdmin } from './shell'
import { CARD, Card, Field, FormError, LoadError, Notice, Pill, PrimaryButton, Skeleton } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * Foydalanuvchi kartasi (docs/plan/B8.md: Page map, stories 10–14): what an
 * admin may see of a user, and the actions on the account. Never pictures,
 * clothes, outfits' contents, messages, the colour profile's result, birth
 * date, password or session details: the API sends none of them. Opening the
 * card is audited by the API. Bloklash and Blokdan chiqarish are any admin's
 * (decision D7); Hisobni o‘chirish is the Super Admin's, with the user's
 * e-mail typed and the authenticator's code (decision D6).
 */

const NOTE_MAX = 500
const REASONS = Object.keys(BLOCK_REASON_LABELS) as BlockReason[]

function Line({ label, children }: { label: string; children: ReactNode }) {
  return (
    <div className="flex items-center justify-between gap-4 border-b border-border/70 py-2.5 last:border-0">
      <dt className="text-muted-foreground">{label}</dt>
      <dd className="text-right font-semibold">{children}</dd>
    </div>
  )
}

function Tile({ icon: Icon, label, children }: { icon?: LucideIcon; label: string; children: ReactNode }) {
  return (
    <div className="flex flex-col gap-1 rounded-2xl bg-secondary/60 p-4">
      <dt className="flex items-center gap-2 text-sm text-muted-foreground">
        {Icon && <Icon aria-hidden className="size-4" />}
        {label}
      </dt>
      <dd className="text-2xl font-extrabold tracking-tight">{children}</dd>
    </div>
  )
}

/** Sources of a Premium paid on the website: the only one an admin may end (a store refunds its own). */
const WEBSITE_SOURCES = new Set<string>(WAYS)

/** Obuna (B11): the user's Premium and its history; loaded on its own, so the card shows without it. */
function SubscriptionCard({ userId, onNotice }: { userId: string; onNotice: (n: { tone: 'done' | 'refused'; text: string } | null) => void }) {
  const t = useTranslations('admin.user')
  const admin = useAdmin()
  const { result, retry, update } = useAdminData<{ subscription: AdminUserSubscription }>(`/users/${encodeURIComponent(userId)}/subscription`)
  const [ending, setEnding] = useState(false)
  const canEnd = (s: AdminUserSubscription) => admin.role === 'super_admin' && s.premium && s.source !== null && WEBSITE_SOURCES.has(s.source)
  const ended = (o: Outcome<AdminUserSubscription>) => {
    setEnding(false)
    if ('conflict' in o) {
      onNotice({ tone: 'refused', text: o.conflict })
      retry()
      return
    }
    update(() => ({ subscription: o.done }))
    onNotice({ tone: 'done', text: t('endPremiumDone') })
  }
  return (
    <Card title={t('subscription')} icon={Crown}>
      {result.state === 'loading' && <Skeleton className="h-24" />}
      {result.state === 'error' && <LoadError message={result.message} onRetry={retry} />}
      {result.state === 'ready' && (
        <>
          <dl>
            <Line label={t('subscriptionState')}>
              <Pill tone={result.data.subscription.premium ? 'success' : result.data.subscription.state === 'refunded' ? 'danger' : 'muted'}>
                {SUBSCRIPTION_STATE_LABELS[result.data.subscription.state]}
              </Pill>
              {result.data.subscription.test && (
                <Pill tone="warning" className="ml-1.5">
                  {t('subscriptionTest')}
                </Pill>
              )}
            </Line>
            {result.data.subscription.source && <Line label={t('subscriptionSource')}>{SUBSCRIPTION_SOURCE_LABELS[result.data.subscription.source]}</Line>}
            {result.data.subscription.plan && <Line label={t('subscriptionPlan')}>{SUBSCRIPTION_PLAN_LABELS[result.data.subscription.plan]}</Line>}
            {result.data.subscription.endsAt && <Line label={t('subscriptionEnds')}>{tashkentDateTime(result.data.subscription.endsAt)}</Line>}
            <Line label={t('subscriptionAutoRenew')}>{result.data.subscription.autoRenew ? t('yes') : t('no')}</Line>
            <Line label={t('trialUsed')}>{result.data.subscription.trialUsed ? t('trialUsedYes') : t('trialUsedNo')}</Line>
          </dl>
          <h3 className="text-[15px] font-bold">{t('subscriptionHistory')}</h3>
          {result.data.subscription.events.length === 0 ? (
            <p className="text-sm text-muted-foreground">{t('subscriptionNoHistory')}</p>
          ) : (
            <ol className="flex flex-col">
              {result.data.subscription.events.map((e, i) => (
                <li key={`${e.at}-${i}`} className="flex flex-wrap items-baseline justify-between gap-x-4 border-b border-border/70 py-2 last:border-0">
                  <span className="font-medium">
                    {SUBSCRIPTION_EVENT_LABELS[e.kind]} · {SUBSCRIPTION_SOURCE_LABELS[e.source]}
                    {e.test && (
                      <Pill tone="warning" className="ml-1.5">
                        {t('subscriptionTest')}
                      </Pill>
                    )}
                  </span>
                  <span className="text-sm text-muted-foreground tabular-nums">{tashkentDateTime(e.at)}</span>
                </li>
              ))}
            </ol>
          )}
          {canEnd(result.data.subscription) && (
            <div>
              <PrimaryButton
                type="button"
                variant="destructive"
                onClick={() => {
                  onNotice(null)
                  setEnding(true)
                }}
              >
                {t('endPremium')}
              </PrimaryButton>
            </div>
          )}
        </>
      )}
      {admin.role === 'super_admin' && <EndPremiumDialog userId={userId} open={ending} onClose={() => setEnding(false)} onOutcome={ended} />}
    </Card>
  )
}

/** Premiumni hozir tugatish (B11): the Super Admin ends a website-paid Premium refunded outside the system, with a reason. */
function EndPremiumDialog({ userId, open, onClose, onOutcome }: { userId: string; open: boolean; onClose: () => void; onOutcome: (o: Outcome<AdminUserSubscription>) => void }) {
  const t = useTranslations('admin.user')
  const [reason, setReason] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const close = () => {
    setReason('')
    setError(null)
    onClose()
  }
  const submit = async (e: FormEvent) => {
    e.preventDefault()
    if (!reason.trim() || busy) return
    setBusy(true)
    setError(null)
    try {
      const answer = await adminSend<{ subscription: AdminUserSubscription }>('POST', `/users/${encodeURIComponent(userId)}/subscription/end`, { reason: reason.trim() })
      setBusy(false)
      close()
      onOutcome({ done: answer.subscription })
    } catch (err) {
      setBusy(false)
      // Nothing left to end (ended meanwhile, or not paid on the website): the card says so and reads again.
      if (err instanceof AdminApiError && err.status === 409) {
        close()
        onOutcome({ conflict: err.message })
      } else setError(errorText(err))
    }
  }
  return (
    <Dialog open={open} title={t('endPremiumTitle')} tone="danger" busy={busy} onClose={close}>
      <form onSubmit={submit} className="flex flex-col gap-4">
        <p className="text-[15px] text-muted-foreground">{t('endPremiumIntro')}</p>
        <div className="flex flex-col gap-1.5">
          <label htmlFor="end-premium-reason" className="text-sm font-medium">
            {t('endPremiumReason')}
          </label>
          <textarea
            id="end-premium-reason"
            value={reason}
            required
            maxLength={NOTE_MAX}
            rows={3}
            onChange={(e) => setReason(e.target.value.slice(0, NOTE_MAX))}
            aria-describedby="end-premium-reason-count"
            className="w-full rounded-lg border border-input bg-card px-3 py-2 text-base outline-none focus-visible:border-ring focus-visible:ring-[3px] focus-visible:ring-ring/30"
          />
          <p id="end-premium-reason-count" className="text-right text-sm text-muted-foreground">
            {t('noteCount', { count: reason.length })}
          </p>
        </div>
        <FormError message={error} />
        <div className="flex flex-wrap justify-end gap-2">
          <PrimaryButton type="button" variant="outline" onClick={close} disabled={busy}>
            {t('cancel')}
          </PrimaryButton>
          <PrimaryButton type="submit" variant="destructive" disabled={!reason.trim() || busy}>
            {t('endPremiumAction')}
          </PrimaryButton>
        </div>
      </form>
    </Dialog>
  )
}

/** What an action tells the card: its own answer, or a 409 (the state changed meanwhile) to show on the card. */
type Outcome<T> = { done: T } | { conflict: string }

function BlockDialog({ userId, open, onClose, onOutcome }: { userId: string; open: boolean; onClose: () => void; onOutcome: (o: Outcome<AdminUserBlock>) => void }) {
  const t = useTranslations('admin.user')
  const [reason, setReason] = useState<BlockReason | null>(null)
  const [note, setNote] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const close = () => {
    setReason(null)
    setNote('')
    setError(null)
    onClose()
  }
  const submit = async (e: FormEvent) => {
    e.preventDefault()
    if (!reason) return
    setBusy(true)
    setError(null)
    try {
      const trimmed = note.trim()
      const answer = await adminSend<{ block: AdminUserBlock }>('POST', `/users/${encodeURIComponent(userId)}/block`, { reason, note: trimmed === '' ? null : trimmed })
      setBusy(false)
      close()
      onOutcome({ done: answer.block })
    } catch (err) {
      setBusy(false)
      // Already blocked (by another admin meanwhile): the card says so and shows the block that is there.
      if (err instanceof AdminApiError && err.status === 409) {
        close()
        onOutcome({ conflict: err.message })
      } else setError(errorText(err))
    }
  }
  return (
    <Dialog open={open} title={t('blockTitle')} busy={busy} onClose={close}>
      <form onSubmit={submit} className="flex flex-col gap-4">
        <p className="text-[15px] text-muted-foreground">{t('blockIntro')}</p>
        <fieldset role="radiogroup" aria-label={t('reason')} className="flex flex-col gap-2">
          <legend className="mb-1 text-sm font-medium">{t('reason')}</legend>
          <div className="grid grid-cols-2 gap-2">
            {REASONS.map((r) => (
              <label
                key={r}
                className={cn(
                  'flex min-h-11 cursor-pointer items-center gap-2.5 rounded-xl border px-3 text-[15px] font-medium',
                  reason === r ? 'border-primary bg-secondary text-primary' : 'border-border hover:bg-secondary/60',
                )}
              >
                <input type="radio" name="reason" value={r} checked={reason === r} onChange={() => setReason(r)} className="size-4 accent-primary" />
                {BLOCK_REASON_LABELS[r]}
              </label>
            ))}
          </div>
        </fieldset>
        <div className="flex flex-col gap-1.5">
          <label htmlFor="block-note" className="text-sm font-medium">
            {t('noteLabel')}
          </label>
          <textarea
            id="block-note"
            value={note}
            maxLength={NOTE_MAX}
            rows={3}
            onChange={(e) => setNote(e.target.value.slice(0, NOTE_MAX))}
            aria-describedby="block-note-count"
            className="w-full rounded-lg border border-input bg-card px-3 py-2 text-base outline-none focus-visible:border-ring focus-visible:ring-[3px] focus-visible:ring-ring/30"
          />
          <p id="block-note-count" className="text-right text-sm text-muted-foreground">
            {t('noteCount', { count: note.length })}
          </p>
        </div>
        <FormError message={error} />
        <div className="flex flex-wrap justify-end gap-2">
          <PrimaryButton type="button" variant="outline" onClick={close} disabled={busy}>
            {t('cancel')}
          </PrimaryButton>
          <PrimaryButton type="submit" variant="destructive" disabled={!reason || busy}>
            {t('blockAction')}
          </PrimaryButton>
        </div>
      </form>
    </Dialog>
  )
}

function UnblockDialog({ userId, open, onClose, onOutcome }: { userId: string; open: boolean; onClose: () => void; onOutcome: (o: Outcome<null>) => void }) {
  const t = useTranslations('admin.user')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const close = () => {
    setError(null)
    onClose()
  }
  const confirm = async () => {
    setBusy(true)
    setError(null)
    try {
      await adminSend('POST', `/users/${encodeURIComponent(userId)}/unblock`)
      setBusy(false)
      close()
      onOutcome({ done: null })
    } catch (err) {
      setBusy(false)
      // Not blocked any more (another admin lifted it): the card says so and shows that.
      if (err instanceof AdminApiError && err.status === 409) {
        close()
        onOutcome({ conflict: err.message })
      } else setError(errorText(err))
    }
  }
  return (
    <Dialog open={open} title={t('unblockTitle')} busy={busy} onClose={close}>
      <p className="text-[15px] text-muted-foreground">{t('unblockIntro')}</p>
      <FormError message={error} />
      <div className="flex flex-wrap justify-end gap-2">
        <PrimaryButton type="button" variant="outline" onClick={close} disabled={busy}>
          {t('cancel')}
        </PrimaryButton>
        <PrimaryButton type="button" onClick={confirm} disabled={busy}>
          {t('unblockAction')}
        </PrimaryButton>
      </div>
    </Dialog>
  )
}

/** What the Super Admin types to confirm a deletion: the e-mail, or for a phone-only account (B9) the number. */
type DeleteConfirmation = { email: string } | { phone: string }

function DeleteDialog({ userId, confirm, open, onClose, onDeleted }: { userId: string; confirm: DeleteConfirmation; open: boolean; onClose: () => void; onDeleted: () => void }) {
  const t = useTranslations('admin.user')
  const [typed, setTyped] = useState('')
  const [code, setCode] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  // The same check the server makes (the e-mail trimmed, in any case; the number as typed, read as +998 and 9 digits);
  // the server checks it again. Either goes in the request's "email".
  const matches = 'email' in confirm ? typed.trim().toLowerCase() === confirm.email.toLowerCase() : normalizeUzPhone(typed) === confirm.phone
  const field =
    'email' in confirm
      ? { label: t('deleteEmail'), hint: t('deleteEmailHint', { email: confirm.email }) }
      : { label: t('deletePhone'), hint: t('deletePhoneHint', { phone: formatPhone(confirm.phone) }) }
  const close = () => {
    setTyped('')
    setCode('')
    setError(null)
    onClose()
  }
  const submit = async (e: FormEvent) => {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      await adminSend('POST', `/users/${encodeURIComponent(userId)}/delete`, { email: typed.trim(), code })
      close()
      onDeleted()
    } catch (err) {
      setError(errorText(err))
    } finally {
      setBusy(false)
    }
  }
  return (
    <Dialog open={open} title={t('deleteTitle')} tone="danger" busy={busy} onClose={close}>
      <form onSubmit={submit} className="flex flex-col gap-4">
        <p className="rounded-xl bg-destructive-soft px-3 py-2.5 text-[15px] font-medium text-destructive">{t('deleteIntro')}</p>
        <Field label={field.label} hint={field.hint} value={typed} onChange={(e) => setTyped(e.target.value)} autoComplete="off" spellCheck={false} maxLength={254} />
        <Field
          label={t('deleteCode')}
          hint={t('deleteCodeHint')}
          value={code}
          onChange={(e) => setCode(e.target.value.replace(/\D/g, '').slice(0, 6))}
          inputMode="numeric"
          autoComplete="one-time-code"
          maxLength={6}
        />
        <FormError message={error} />
        <div className="flex flex-wrap justify-end gap-2">
          <PrimaryButton type="button" variant="outline" onClick={close} disabled={busy}>
            {t('cancel')}
          </PrimaryButton>
          <PrimaryButton type="submit" variant="destructive" disabled={!matches || code.length !== 6 || busy}>
            {t('deleteAction')}
          </PrimaryButton>
        </div>
      </form>
    </Dialog>
  )
}

function CardBody({ card, update, reload }: { card: AdminUserCard; update: (change: (c: AdminUserCard) => AdminUserCard) => void; reload: () => void }) {
  const t = useTranslations('admin.user')
  const admin = useAdmin()
  const [dialog, setDialog] = useState<'block' | 'unblock' | 'delete' | null>(null)
  const [notice, setNotice] = useState<{ tone: 'done' | 'refused'; text: string } | null>(null)
  const [deleted, setDeleted] = useState(false)
  const { user, counts, aiUse, block } = card
  const unknown = <span className="font-normal text-muted-foreground">{t('unknown')}</span>
  const action = 'inline-flex min-h-11 items-center gap-2 rounded-full px-5 text-[15px] font-semibold transition-colors'
  const open = (which: 'block' | 'unblock' | 'delete') => {
    setNotice(null)
    setDialog(which)
  }
  // The answer of an action updates the card (each reading of the card is audited); a 409 reads the card again to show what is there.
  const blocked = (o: Outcome<AdminUserBlock>) => {
    setDialog(null)
    if ('conflict' in o) {
      setNotice({ tone: 'refused', text: o.conflict })
      reload()
      return
    }
    update((c) => ({ ...c, user: { ...c.user, status: 'blocked' }, block: o.done }))
    setNotice({ tone: 'done', text: t('blockedDone') })
  }
  const unblocked = (o: Outcome<null>) => {
    setDialog(null)
    if ('conflict' in o) {
      setNotice({ tone: 'refused', text: o.conflict })
      reload()
      return
    }
    update((c) => ({ ...c, user: { ...c.user, status: 'active' }, block: null }))
    setNotice({ tone: 'done', text: t('unblockedDone') })
  }

  if (deleted) {
    return (
      <AdminPage title={accountName(user)} back={{ href: '/admin/users', label: t('back') }}>
        <div className={cn(CARD, 'flex flex-col gap-4 p-6')}>
          <Notice notice={{ tone: 'done', text: t('deleted') }} />
          <p className="text-[15px] text-muted-foreground">{t('deletedHint')}</p>
          <Link href="/admin/users" className="inline-flex h-11 w-fit items-center justify-center rounded-lg bg-primary px-5 text-base font-medium text-primary-foreground hover:bg-primary/90">
            {t('backToList')}
          </Link>
        </div>
      </AdminPage>
    )
  }

  return (
    <AdminPage
      title={accountName(user)}
      back={{ href: '/admin/users', label: t('back') }}
      subtitle={
        <span className="flex flex-wrap items-center gap-2">
          {user.name ?? t('noName')}
          <Pill tone={user.status === 'active' ? 'success' : 'danger'}>{USER_STATUS_LABELS[user.status]}</Pill>
        </span>
      }
      aside={
        <div className="flex flex-wrap gap-2">
          {/* One button that changes with the state: the dialog gives the focus back to it after the action. */}
          <button
            type="button"
            onClick={() => open(block ? 'unblock' : 'block')}
            className={cn(action, block ? 'border border-border/70 bg-card hover:bg-secondary' : 'border border-destructive/40 bg-card text-destructive hover:bg-destructive-soft')}
          >
            {block ? <CircleCheck aria-hidden className="size-5" /> : <Ban aria-hidden className="size-5" />}
            {block ? t('unblockAction') : t('blockAction')}
          </button>
          {admin.role === 'super_admin' && (
            <button type="button" onClick={() => open('delete')} className={cn(action, 'bg-destructive text-white hover:bg-destructive/90')}>
              <Trash2 aria-hidden className="size-5" />
              {t('deleteAction')}
            </button>
          )}
        </div>
      }
    >
      <Notice notice={notice} />
      {block && (
        <Card title={t('block')} icon={Ban} className="border-destructive/30 bg-destructive-soft">
          <dl>
            <Line label={t('blockedAt')}>{tashkentDateTime(block.at)}</Line>
            <Line label={t('blockedBy')}>{block.by ?? <span className="font-normal text-muted-foreground">{t('blockedByGone')}</span>}</Line>
            <Line label={t('reason')}>{BLOCK_REASON_LABELS[block.reason]}</Line>
            {block.note && (
              <Line label={t('note')}>
                <span className="block max-w-[32rem] whitespace-pre-wrap text-left font-normal [overflow-wrap:anywhere]">{block.note}</span>
              </Line>
            )}
          </dl>
        </Card>
      )}
      <div className="grid grid-cols-1 gap-4 xl:grid-cols-[2fr_3fr]">
        <Card title={t('account')} icon={UserRound}>
          <dl>
            <Line label={t('id')}>
              <span className="select-all [overflow-wrap:anywhere]">{user.id}</span>
            </Line>
            <Line label={t('joined')}>{tashkentDateTime(user.createdAt)}</Line>
            <Line label={t('lastActive')}>{user.lastActiveAt ? tashkentDateTime(user.lastActiveAt) : unknown}</Line>
            <Line label={t('lastClient')}>{user.lastClient ? CLIENT_LABELS[user.lastClient] : unknown}</Line>
            {user.email !== null && user.phone !== null && <Line label={t('phone')}>{formatPhone(user.phone)}</Line>}
          </dl>
        </Card>
        <Card title={t('counts')} icon={BarChart3}>
          <dl className="grid grid-cols-2 gap-3 sm:grid-cols-3">
            <Tile label={t('items')}>{formatCount(counts.items)}</Tile>
            <Tile label={t('savedOutfits')}>{formatCount(counts.savedOutfits)}</Tile>
            <Tile label={t('candidates')}>{formatCount(counts.candidatesShown)}</Tile>
            <Tile label={t('conversations')}>{formatCount(counts.conversations)}</Tile>
            <Tile label={t('colorProfile')}>{counts.colorProfile ? t('yes') : t('no')}</Tile>
          </dl>
        </Card>
      </div>
      <SubscriptionCard userId={user.id} onNotice={setNotice} />
      <Card title={t('aiUse')} icon={Sparkles}>
        <div className="overflow-x-auto">
          <table aria-label={t('aiUse')} className="w-full min-w-[32rem] border-collapse text-left text-[15px]">
            <thead>
              <tr className="border-b border-border/70 text-sm text-muted-foreground">
                <th scope="col" className="py-2 pr-4 font-semibold">
                  {t('aiPart')}
                </th>
                <th scope="col" className="px-4 py-2 text-right font-semibold">
                  {t('aiToday')}
                </th>
                <th scope="col" className="px-4 py-2 text-right font-semibold">
                  {t('aiLimit')}
                </th>
                <th scope="col" className="py-2 pl-4 text-right font-semibold">
                  {t('ai30')}
                </th>
              </tr>
            </thead>
            <tbody>
              {aiUse.map((u) => (
                <tr key={u.feature} className="border-b border-border/70 last:border-0">
                  <td className="py-2.5 pr-4 font-medium">{AI_PART_LABELS[u.feature]}</td>
                  <td className={cn('px-4 py-2.5 text-right tabular-nums', u.today >= u.dailyLimit && 'font-bold text-warning')}>{formatCount(u.today)}</td>
                  <td className="px-4 py-2.5 text-right tabular-nums text-muted-foreground">{formatCount(u.dailyLimit)}</td>
                  <td className="py-2.5 pl-4 text-right tabular-nums">{formatCount(u.last30Days)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </Card>
      <BlockDialog userId={user.id} open={dialog === 'block'} onClose={() => setDialog(null)} onOutcome={blocked} />
      <UnblockDialog userId={user.id} open={dialog === 'unblock'} onClose={() => setDialog(null)} onOutcome={unblocked} />
      {admin.role === 'super_admin' && (
        <DeleteDialog
          userId={user.id}
          confirm={user.email !== null ? { email: user.email } : { phone: user.phone ?? '' }}
          open={dialog === 'delete'}
          onClose={() => setDialog(null)}
          onDeleted={() => {
            setDialog(null)
            setDeleted(true)
          }}
        />
      )}
    </AdminPage>
  )
}

/** The card's frame while it loads; also the route's loading.tsx, so a row opens it at once. */
export function UserCardLoading() {
  const t = useTranslations('admin.user')
  const tErr = useTranslations('admin.errors')
  return (
    <AdminPage title={t('title')} back={{ href: '/admin/users', label: t('back') }}>
      <div aria-busy="true" className="flex flex-col gap-4">
        <p className="sr-only">{tErr('loading')}</p>
        <Skeleton className="h-40 rounded-[20px]" />
        <Skeleton className="h-56 rounded-[20px]" />
      </div>
    </AdminPage>
  )
}

export function UserCardPage({ id }: { id: string }) {
  const t = useTranslations('admin.user')
  const { result, retry, reload, update } = useAdminData<AdminUserCard>(`/users/${encodeURIComponent(id)}`)
  if (result.state === 'ready') return <CardBody card={result.data} update={update} reload={reload} />
  if (result.state === 'loading') return <UserCardLoading />
  return (
    <AdminPage title={t('title')} back={{ href: '/admin/users', label: t('back') }}>
      {/* An unknown (or deleted) user: trying again cannot find it, the way back is above. */}
      <LoadError message={result.message} onRetry={result.status === 404 ? undefined : retry} />
    </AdminPage>
  )
}
