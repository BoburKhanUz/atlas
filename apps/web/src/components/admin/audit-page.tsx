'use client'

import { useState, type FormEvent } from 'react'
import Link from 'next/link'
import { useSearchParams } from 'next/navigation'
import { useTranslations } from 'next-intl'
import { actorName, auditDetails, rangeError, settingLabel } from '@/lib/admin/audit'
import { formatCount, tashkentDateTime } from '@/lib/admin/format'
import { AUDIT_ACTION_LABELS, type AuditAction } from '@/lib/admin/labels'
import type { AdminAuditList, AuditEntry } from '@/lib/admin/types'
import { cn } from '@/lib/utils'
import { FilterSelect, Nobody, Pager, lastPage, pageOf, pick, useListAddress, useTypedText } from './list'
import { AdminPage } from './shell'
import { CARD, FormError, LoadError, PrimaryButton, Skeleton } from './ui'
import { useAdminData, type Loaded } from './use-admin-data'

/**
 * Audit jurnali (docs/plan/B8.md: Page map, B8.7b): Admin, Amal, Davr
 * (Hammasi, Bugun, 7 kun, 30 kun or a date range) and a target's e-mail
 * filter GET /audit, 50 rows a page, newest first. The filters and the page
 * are in the address, so a reload or a link keeps them.
 */

const PAGE_SIZE = 50
const PERIODS = ['all', 'today', '7d', '30d', 'custom'] as const
type Period = (typeof PERIODS)[number]
const ACTIONS = Object.keys(AUDIT_ACTION_LABELS) as AuditAction[]
const MIN_TARGET = 3

function useFilters() {
  const params = useSearchParams()
  const period = pick<Period>(params.get('period'), PERIODS)
  const from = params.get('from') ?? ''
  const to = params.get('to') ?? ''
  const target = (params.get('target') ?? '').trim()
  const action = params.get('action') ?? ''
  return {
    admin: params.get('admin') ?? '',
    action: ACTIONS.includes(action as AuditAction) ? action : '',
    // A range the API would refuse (an edited address) is read as Hammasi.
    period: period === 'custom' && rangeError(from, to) !== null ? 'all' : period,
    from,
    to,
    target,
    targetTooShort: target !== '' && target.length < MIN_TARGET,
    page: pageOf(params.get('page')),
  }
}

function TargetCell({ e }: { e: AuditEntry }) {
  const t = useTranslations('admin.audit')
  const none = <span className="text-muted-foreground">{t('noValue')}</span>
  const target = e.target
  if (!target) return none
  if (target.type === 'setting') return <>{settingLabel(target.id ?? target.label ?? '')}</>
  if (!target.label) return none
  // A deleted user has no card any more: the e-mail copied into the entry is shown as text.
  if (target.type === 'user' && target.id && e.action !== 'user.deleted') {
    return (
      <Link href={`/admin/users/${encodeURIComponent(target.id)}`} className="font-semibold text-primary hover:underline">
        {target.label}
      </Link>
    )
  }
  return <>{target.label}</>
}

function AuditTable({ list }: { list: AdminAuditList }) {
  const t = useTranslations('admin.audit')
  const columns = ['at', 'actor', 'action', 'target', 'details', 'ip'] as const
  return (
    // A table wider than a narrow screen scrolls inside its card; the region takes the focus so a keyboard can scroll it.
    <div role="region" aria-label={t('title')} tabIndex={0} className="overflow-x-auto rounded-[20px] outline-none focus-visible:ring-[3px] focus-visible:ring-ring/30">
      <table aria-label={t('title')} className="w-full min-w-[60rem] border-collapse text-left text-[15px]">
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
          {list.entries.map((e) => {
            const details = auditDetails(e.action, e.details)
            return (
              <tr key={e.id} className="border-b border-border/70 align-top last:border-0">
                <td className="whitespace-nowrap px-4 py-3">{tashkentDateTime(e.at)}</td>
                <td className={cn('max-w-[14rem] px-4 py-3 [overflow-wrap:anywhere]', e.actor.kind === 'admin' && 'font-semibold')}>{actorName(e.actor)}</td>
                {/* An action newer than this panel: its name as sent. */}
                <td className="px-4 py-3">{AUDIT_ACTION_LABELS[e.action] ?? e.action}</td>
                <td className="max-w-[16rem] px-4 py-3 [overflow-wrap:anywhere]">
                  <TargetCell e={e} />
                </td>
                <td className="max-w-[18rem] px-4 py-3 text-sm [overflow-wrap:anywhere]">
                  {details.length === 0 ? (
                    <span className="text-muted-foreground">{t('noValue')}</span>
                  ) : (
                    details.map((line, i) => (
                      <span key={i} className="block">
                        {line}
                      </span>
                    ))
                  )}
                </td>
                <td className="whitespace-nowrap px-4 py-3 text-sm tabular-nums">{e.ip ?? <span className="text-muted-foreground">{t('noValue')}</span>}</td>
              </tr>
            )
          })}
        </tbody>
      </table>
    </div>
  )
}

function Results({ result, retry, onPage }: { result: Loaded<AdminAuditList>; retry: () => void; onPage: (page: number) => void }) {
  const t = useTranslations('admin.audit')
  const tErr = useTranslations('admin.errors')
  const tl = useTranslations('admin.list')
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
        {list.entries.length === 0 && list.total > 0 ? (
          // A page past the last one (an old link): the entries are on an earlier page.
          <Nobody>
            <p className="font-semibold">{t('pastEnd', { total: formatCount(list.total) })}</p>
            <PrimaryButton type="button" variant="outline" onClick={() => onPage(lastPage(list.total, PAGE_SIZE))}>
              {tl('lastPage')}
            </PrimaryButton>
          </Nobody>
        ) : list.entries.length === 0 ? (
          <Nobody>
            <p className="font-semibold">{t('none')}</p>
          </Nobody>
        ) : (
          <AuditTable list={list} />
        )}
      </div>
      <Pager page={list.page} pageSize={PAGE_SIZE} shown={list.entries.length} total={list.total} onPage={onPage} />
    </>
  )
}

export function AuditPage() {
  const t = useTranslations('admin.audit')
  const f = useFilters()
  const go = useListAddress({ period: 'all' })
  // The dates being chosen; the address changes on "Ko‘rsatish". A range in the address shows its dates, ready to change.
  const [edited, setEdited] = useState<{ from: string; to: string; error: ReturnType<typeof rangeError> } | null>(null)
  const range = edited ?? (f.period === 'custom' ? { from: f.from, to: f.to, error: null } : null)
  const target = useTypedText(f.target)

  const choosePeriod = (p: Period) => {
    if (p === 'custom') return setEdited({ from: '', to: '', error: null })
    setEdited(null)
    go({ period: p, from: null, to: null })
  }

  const showRange = (e: FormEvent) => {
    e.preventDefault()
    if (!range) return
    const error = rangeError(range.from, range.to)
    if (error) return setEdited({ ...range, error })
    setEdited(null)
    go({ period: 'custom', from: range.from, to: range.to })
  }

  const searchTarget = (e: FormEvent) => {
    e.preventDefault()
    target.clear()
    go({ target: target.text.trim() })
  }

  const query = new URLSearchParams()
  if (f.admin) query.set('admin', f.admin)
  if (f.action) query.set('action', f.action)
  query.set('period', f.period)
  if (f.period === 'custom') {
    query.set('from', f.from)
    query.set('to', f.to)
  }
  if (f.target && !f.targetTooShort) query.set('target', f.target)
  query.set('page', String(f.page))

  // A target too short for the API is left out of the request (the page shows why instead of the rows); the admins of the
  // last answer stay in the filter while the next one loads.
  const { result, retry } = useAdminData<AdminAuditList>(`/audit?${query.toString()}`, { remember: true })
  const [admins, setAdmins] = useState<AdminAuditList['admins']>([])
  if (result.state === 'ready' && result.data.admins !== admins) setAdmins(result.data.admins)

  const shownPeriod: Period = range ? 'custom' : f.period
  // Names can repeat; the e-mail tells two admins apart.
  const adminOptions = [{ value: '', label: t('any') }, ...admins.map((a) => ({ value: a.id, label: t('adminOption', { name: a.name, email: a.email }) }))]
  if (f.admin && !admins.some((a) => a.id === f.admin)) adminOptions.push({ value: f.admin, label: f.admin })

  return (
    <AdminPage title={t('title')}>
      <div className={cn(CARD, 'flex flex-col gap-4 p-5')}>
        <div className="grid grid-cols-1 gap-4 sm:grid-cols-3">
          <FilterSelect label={t('admin')} value={f.admin} onChange={(v) => go({ admin: v })} options={adminOptions} />
          <FilterSelect
            label={t('action')}
            value={f.action}
            onChange={(v) => go({ action: v })}
            options={[{ value: '', label: t('any') }, ...ACTIONS.map((a) => ({ value: a, label: AUDIT_ACTION_LABELS[a] }))]}
          />
          <FilterSelect label={t('period')} value={shownPeriod} onChange={choosePeriod} options={PERIODS.map((p) => ({ value: p, label: t(`periods.${p}`) }))} />
        </div>
        {range && (
          <form onSubmit={showRange} noValidate className="flex flex-col gap-2">
            <div className="flex flex-wrap items-end gap-3">
              {(['from', 'to'] as const).map((k) => (
                <label key={k} className="flex flex-col gap-1.5 text-sm font-medium">
                  {t(k)}
                  <input
                    type="date"
                    value={range[k]}
                    aria-invalid={range.error !== null || undefined}
                    aria-describedby={range.error ? 'audit-range-error' : undefined}
                    onChange={(e) => setEdited({ ...range, [k]: e.target.value, error: null })}
                    className="h-11 rounded-xl border border-input bg-card px-3 text-base outline-none focus-visible:border-ring focus-visible:ring-[3px] focus-visible:ring-ring/30 aria-invalid:border-destructive"
                  />
                </label>
              ))}
              <PrimaryButton type="submit">{t('show')}</PrimaryButton>
            </div>
            <FormError id="audit-range-error" message={range.error ? t(range.error) : null} />
          </form>
        )}
        <form onSubmit={searchTarget} className="flex min-w-0 flex-col gap-1.5">
          <label htmlFor="audit-target" className="text-sm font-medium">
            {t('target')}
          </label>
          <div className="flex gap-2">
            <input
              id="audit-target"
              type="search"
              inputMode="email"
              value={target.text}
              maxLength={254}
              placeholder={t('targetPlaceholder')}
              aria-invalid={f.targetTooShort || undefined}
              aria-describedby={f.targetTooShort ? 'audit-target-short' : undefined}
              onChange={(e) => target.type(e.target.value)}
              className="h-11 min-w-0 flex-1 rounded-xl border border-input bg-card px-3 text-base outline-none focus-visible:border-ring focus-visible:ring-[3px] focus-visible:ring-ring/30 aria-invalid:border-destructive"
            />
            <PrimaryButton type="submit">{t('search')}</PrimaryButton>
          </div>
        </form>
      </div>
      {f.targetTooShort ? (
        <div className={CARD}>
          <Nobody>
            <p id="audit-target-short" role="alert" className="font-semibold text-destructive">
              {t('targetShort')}
            </p>
          </Nobody>
        </div>
      ) : (
        <Results result={result} retry={retry} onPage={(page) => go({ page: String(page) })} />
      )}
    </AdminPage>
  )
}
