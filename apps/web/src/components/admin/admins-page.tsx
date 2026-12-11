'use client'

import { useEffect, useMemo, useRef, useState, type FormEvent } from 'react'
import { useTranslations } from 'next-intl'
import { ChevronRight, KeyRound, MailPlus, Power, PowerOff, ShieldCheck, UserPlus } from 'lucide-react'
import { actionsFor, inviteState, type AdminAction } from '@/lib/admin/admins'
import { AdminApiError, adminSend, errorText } from '@/lib/admin/api'
import { tashkentDateTime } from '@/lib/admin/format'
import { ADMIN_STATUS_LABELS, ROLE_LABELS, TWO_FACTOR_LABELS, type AdminRole } from '@/lib/admin/labels'
import type { AdminAccount } from '@/lib/admin/types'
import { cn } from '@/lib/utils'
import { Dialog } from './dialog'
import { AdminPage, useAdmin } from './shell'
import { CARD, Field, FormError, LoadError, Notice, Pill, PrimaryButton, Skeleton, type PillTone } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * Adminlar (docs/plan/B8.md: Page map, B8.7d–e), the Super Admin's: every
 * admin by name with the role, the authenticator, the last sign-in and the
 * state; "Admin qo‘shish" sends an invite; each other admin's actions
 * (role, disable / enable, 2FA reset, the invite again) are confirmed in a
 * dialog that says what they do. None is offered on yourself; the server
 * refuses them too, and its refusals (the state changed meanwhile, the last
 * Super Admin) are shown as it words them. Admins are never deleted.
 */

const ROLES = Object.keys(ROLE_LABELS) as AdminRole[]
const STATUS_TONE: Record<AdminAccount['status'], PillTone> = { active: 'success', disabled: 'danger', invited: 'warning' }
const ACTION_PATH: Record<AdminAction, string> = { role: 'role', disable: 'disable', enable: 'enable', reset: '2fa-reset', invite: 'invite' }
const ACTION_ICON = { role: ShieldCheck, disable: PowerOff, enable: Power, reset: KeyRound, invite: MailPlus } as const

type PageNotice = { tone: 'done' | 'refused'; text: string }

/** Whether the component is still on screen: an answer that comes after its dialog was closed goes to the page instead. */
function useAlive() {
  const alive = useRef(true)
  useEffect(() => {
    alive.current = true
    return () => {
      alive.current = false
    }
  }, [])
  return alive
}

function RoleChoice({ value, onChange, name }: { value: AdminRole; onChange: (r: AdminRole) => void; name: string }) {
  const t = useTranslations('admin.admins')
  return (
    <fieldset className="flex flex-col gap-2">
      <legend className="mb-1 text-sm font-medium">{t('role')}</legend>
      <div className="grid grid-cols-2 gap-2">
        {ROLES.map((r) => (
          <label
            key={r}
            className={cn(
              'flex min-h-11 cursor-pointer items-center gap-2.5 rounded-xl border px-3 text-[15px] font-medium',
              value === r ? 'border-primary bg-secondary text-primary' : 'border-border hover:bg-secondary/60',
            )}
          >
            <input type="radio" name={name} value={r} checked={value === r} onChange={() => onChange(r)} className="size-4 accent-primary" />
            {ROLE_LABELS[r]}
          </label>
        ))}
      </div>
    </fieldset>
  )
}

/** Mounted afresh each time it opens (the page keys it), so nothing typed or refused before is left in it. */
function AddDialog({ open, onClose, onAdded, onLateRefusal }: { open: boolean; onClose: () => void; onAdded: (a: AdminAccount) => void; onLateRefusal: (text: string) => void }) {
  const t = useTranslations('admin.admins')
  const alive = useAlive()
  const [email, setEmail] = useState('')
  const [name, setName] = useState('')
  const [role, setRole] = useState<AdminRole>('admin')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const submit = async (e: FormEvent) => {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      const answer = await adminSend<{ admin: AdminAccount }>('POST', '/admins', { email: email.trim(), name: name.trim(), role })
      onAdded(answer.admin)
    } catch (err) {
      if (!alive.current) return onLateRefusal(errorText(err))
      setBusy(false)
      setError(errorText(err))
    }
  }
  return (
    <Dialog open={open} title={t('add')} busy={busy} onClose={onClose}>
      <form onSubmit={submit} className="flex flex-col gap-4">
        <p className="text-[15px] text-muted-foreground">{t('addIntro')}</p>
        <fieldset disabled={busy} className="flex flex-col gap-4">
          <Field label={t('email')} type="email" value={email} onChange={(e) => setEmail(e.target.value)} autoComplete="off" spellCheck={false} maxLength={254} required />
          <Field label={t('name')} value={name} onChange={(e) => setName(e.target.value)} autoComplete="off" maxLength={100} required />
          <RoleChoice value={role} onChange={setRole} name="add-role" />
        </fieldset>
        <FormError message={error} />
        <div className="flex flex-wrap justify-end gap-2">
          <PrimaryButton type="button" variant="outline" onClick={onClose} disabled={busy}>
            {t('cancel')}
          </PrimaryButton>
          <PrimaryButton type="submit" disabled={busy || email.trim() === '' || name.trim() === ''}>
            {t('addAction')}
          </PrimaryButton>
        </div>
      </form>
    </Dialog>
  )
}

/**
 * One admin's actions: first the list their state allows, then the chosen one's confirmation with what it does. `admin`
 * is the page's current row, so after a refusal (the list is read again) the steps follow the state that is there. The
 * page keys the dialog by the admin: opened for another one, it starts afresh; an answer that comes after it was closed
 * is told to the page.
 */
function ActionsDialog({
  admin,
  onClose,
  onDone,
  onConflict,
  onLateRefusal,
}: {
  admin: AdminAccount | null
  onClose: () => void
  onDone: (a: AdminAccount, action: AdminAction) => void
  onConflict: () => void
  onLateRefusal: (text: string) => void
}) {
  const t = useTranslations('admin.admins')
  const alive = useAlive()
  const [action, setAction] = useState<AdminAction | null>(null)
  const [role, setRole] = useState<AdminRole>(admin?.role ?? 'admin')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const choose = (a: AdminAction | null) => {
    setError(null)
    if (admin) setRole(admin.role)
    setAction(a)
  }
  const confirm = async (e: FormEvent) => {
    e.preventDefault()
    if (!admin || !action) return
    setBusy(true)
    setError(null)
    try {
      const answer = await adminSend<{ admin: AdminAccount }>('POST', `/admins/${encodeURIComponent(admin.id)}/${ACTION_PATH[action]}`, action === 'role' ? { role } : undefined)
      onDone(answer.admin, action)
    } catch (err) {
      if (err instanceof AdminApiError && err.status === 409) onConflict()
      if (!alive.current) return onLateRefusal(errorText(err))
      setBusy(false)
      setError(errorText(err))
    }
  }
  const title = action ? t(`${action}Title`) : (admin?.name ?? '')
  return (
    <Dialog open={admin !== null} title={title} step={action ?? 'list'} tone={action === 'disable' ? 'danger' : 'default'} busy={busy} onClose={onClose}>
      {admin && action === null && (
        <div className="flex flex-col gap-4">
          <p className="text-[15px] text-muted-foreground [overflow-wrap:anywhere]">
            {admin.email} · {ROLE_LABELS[admin.role]} · {ADMIN_STATUS_LABELS[admin.status]}
          </p>
          <FormError message={error} />
          <ul className="flex flex-col gap-2">
            {actionsFor(admin).map((a) => {
              const Icon = ACTION_ICON[a]
              return (
                <li key={a}>
                  <button
                    type="button"
                    onClick={() => choose(a)}
                    className={cn(
                      'flex min-h-12 w-full items-center gap-3 rounded-xl border border-border px-4 text-left text-[15px] font-semibold hover:bg-secondary/60',
                      a === 'disable' && 'text-destructive',
                    )}
                  >
                    <Icon aria-hidden className="size-5 shrink-0" strokeWidth={1.75} />
                    <span className="flex-1">{t(`${a}Title`)}</span>
                    <ChevronRight aria-hidden className="size-4 text-muted-foreground" />
                  </button>
                </li>
              )
            })}
          </ul>
        </div>
      )}
      {admin && action !== null && (
        <form onSubmit={confirm} className="flex flex-col gap-4">
          <p className="font-semibold [overflow-wrap:anywhere]">
            {admin.name} · {admin.email}
          </p>
          <p className={cn('text-[15px]', action === 'disable' ? 'rounded-xl bg-destructive-soft px-3 py-2.5 font-medium text-destructive' : 'text-muted-foreground')}>{t(`${action}Intro`)}</p>
          {action === 'role' && (
            <fieldset disabled={busy}>
              <RoleChoice value={role} onChange={setRole} name="change-role" />
            </fieldset>
          )}
          <FormError message={error} />
          <div className="flex flex-wrap justify-end gap-2">
            <PrimaryButton type="button" variant="outline" onClick={() => choose(null)} disabled={busy}>
              {t('back')}
            </PrimaryButton>
            <PrimaryButton type="submit" variant={action === 'disable' ? 'destructive' : 'default'} disabled={busy || (action === 'role' && role === admin.role)}>
              {action === 'role' ? t('roleAction') : t(`${action}Title`)}
            </PrimaryButton>
          </div>
        </form>
      )}
    </Dialog>
  )
}

function InviteLine({ a, now }: { a: AdminAccount; now: number }) {
  const t = useTranslations('admin.admins')
  const link = inviteState(a, now)
  if (!link) return null
  const text = link.kind === 'until' ? t('inviteUntil', { time: tashkentDateTime(link.at) }) : link.kind === 'expired' ? t('inviteExpired') : t('inviteNone')
  return <span className="text-sm text-muted-foreground">{text}</span>
}

function AdminsTable({ admins, now, selfId, onActions }: { admins: AdminAccount[]; now: number; selfId: string; onActions: (a: AdminAccount) => void }) {
  const t = useTranslations('admin.admins')
  const columns = ['name', 'email', 'role', 'twoFactor', 'lastLogin', 'status', 'actions'] as const
  return (
    // A table wider than a narrow screen scrolls inside its card, not the page; the region takes the focus so a keyboard can scroll it.
    <div role="region" aria-label={t('title')} tabIndex={0} className="overflow-x-auto rounded-[20px] outline-none focus-visible:ring-[3px] focus-visible:ring-ring/30">
      <table className="w-full min-w-[60rem] border-collapse text-left text-[15px]">
        <caption className="sr-only">{t('title')}</caption>
        <thead>
          <tr className="border-b border-border/70 text-sm text-muted-foreground">
            {columns.map((c) => (
              <th key={c} scope="col" className="px-4 py-3 font-semibold">
                {t(`columns.${c}`)}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {admins.map((a) => {
            const self = a.id === selfId
            return (
              <tr key={a.id} className="border-b border-border/70 align-middle last:border-0">
                <th scope="row" className="max-w-[16rem] px-4 py-3 font-semibold [overflow-wrap:anywhere]">
                  {a.name}
                  {self && (
                    <>
                      {' '}
                      <Pill tone="primary" className="ml-1 align-middle text-[13px]">
                        {t('you')}
                      </Pill>
                    </>
                  )}
                </th>
                <td className="max-w-[18rem] px-4 py-3 [overflow-wrap:anywhere]">{a.email}</td>
                <td className="whitespace-nowrap px-4 py-3">{ROLE_LABELS[a.role]}</td>
                <td className="px-4 py-3">
                  <Pill tone={a.twoFactor === 'enabled' ? 'success' : 'muted'}>{TWO_FACTOR_LABELS[a.twoFactor]}</Pill>
                </td>
                <td className="whitespace-nowrap px-4 py-3">{a.lastLoginAt ? tashkentDateTime(a.lastLoginAt) : <span className="text-muted-foreground">{t('never')}</span>}</td>
                <td className="px-4 py-3">
                  <span className="flex flex-col items-start gap-1">
                    <Pill tone={STATUS_TONE[a.status]}>{ADMIN_STATUS_LABELS[a.status]}</Pill>
                    <InviteLine a={a} now={now} />
                  </span>
                </td>
                <td className="px-4 py-3">
                  {self ? (
                    <span className="text-sm text-muted-foreground">{t('notOnYourself')}</span>
                  ) : (
                    <PrimaryButton type="button" variant="outline" aria-label={t('actionsFor', { name: a.name, email: a.email })} onClick={() => onActions(a)}>
                      {t('actions')}
                    </PrimaryButton>
                  )}
                </td>
              </tr>
            )
          })}
        </tbody>
      </table>
    </div>
  )
}

function Admins() {
  const t = useTranslations('admin.admins')
  const tErr = useTranslations('admin.errors')
  const me = useAdmin()
  const { result, retry, reload, update } = useAdminData<{ admins: AdminAccount[] }>('/admins')
  const [adding, setAdding] = useState<number | null>(null)
  const [actingId, setActingId] = useState<string | null>(null)
  const [notice, setNotice] = useState<PageNotice | null>(null)
  const admins = result.state === 'ready' ? result.data.admins : null
  // An invite link's "until" is judged when the list arrives (a link that ran out meanwhile reads expired after a reload).
  // eslint-disable-next-line react-hooks/exhaustive-deps -- the list's arrival is the moment to read the clock
  const now = useMemo(() => Date.now(), [admins])
  const acting = (actingId && admins?.find((a) => a.id === actingId)) || null

  const refused = (text: string) => setNotice({ tone: 'refused', text })
  const added = (a: AdminAccount) => {
    setAdding(null)
    setNotice({ tone: 'done', text: t('added', { email: a.email }) })
    // The list is the server's, by name: read it again rather than guess where the new admin goes.
    reload()
  }
  const acted = (a: AdminAccount, action: AdminAction) => {
    setActingId((id) => (id === a.id ? null : id))
    update((d) => ({ admins: d.admins.map((x) => (x.id === a.id ? a : x)) }))
    setNotice({ tone: 'done', text: t(`${action}Done`, { name: a.name, role: ROLE_LABELS[a.role] }) })
  }

  return (
    <>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="min-w-0 flex-1">
          <Notice notice={notice} />
        </div>
        <PrimaryButton
          type="button"
          onClick={() => {
            setNotice(null)
            setAdding(Date.now())
          }}
        >
          <UserPlus aria-hidden className="size-5" />
          {t('add')}
        </PrimaryButton>
      </div>
      {result.state === 'loading' && (
        <div aria-busy="true" className={cn(CARD, 'flex flex-col gap-3 p-5')}>
          <p className="sr-only">{tErr('loading')}</p>
          {[0, 1, 2, 3].map((i) => (
            <Skeleton key={i} className="h-10" />
          ))}
        </div>
      )}
      {result.state === 'error' && <LoadError message={result.message} onRetry={retry} />}
      {admins && (
        <div className={CARD}>
          <AdminsTable
            admins={admins}
            now={now}
            selfId={me.id}
            onActions={(a) => {
              setNotice(null)
              setActingId(a.id)
            }}
          />
        </div>
      )}
      <AddDialog key={adding ?? 'closed'} open={adding !== null} onClose={() => setAdding(null)} onAdded={added} onLateRefusal={refused} />
      <ActionsDialog key={actingId ?? 'closed'} admin={acting} onClose={() => setActingId(null)} onDone={acted} onConflict={reload} onLateRefusal={refused} />
    </>
  )
}

export function AdminsPage() {
  const t = useTranslations('admin.admins')
  const me = useAdmin()
  return (
    <AdminPage title={t('title')}>
      {me.role === 'super_admin' ? (
        <Admins />
      ) : (
        // The menu has no Adminlar for an Admin; an address typed by hand gets this, and the API would refuse the list anyway.
        <div className={cn(CARD, 'p-6')}>
          <p className="font-semibold">{t('superAdminOnly')}</p>
        </div>
      )}
    </AdminPage>
  )
}
