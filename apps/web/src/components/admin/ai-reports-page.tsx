'use client'

import Link from 'next/link'
import { useRouter, useSearchParams } from 'next/navigation'
import { useTranslations } from 'next-intl'
import { accountName, formatCount, tashkentDateTime } from '@/lib/admin/format'
import { AI_REPORT_KIND_LABELS, AI_REPORT_REASON_LABELS, type AiReportKind } from '@/lib/admin/labels'
import type { AdminAiReportList } from '@/lib/admin/types'
import { cn } from '@/lib/utils'
import { FilterSelect, Nobody, Pager, lastPage, pageOf, pick, useListAddress } from './list'
import { AiReportStatus } from './ai-report-content'
import { AdminPage } from './shell'
import { CARD, LoadError, PrimaryButton, Skeleton } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * Shikoyatlar (docs/plan/R4.md: The list): the users' reports of AI content, filtered by Holat (Ochiq by default,
 * Ko‘rib chiqilgan, Hammasi) and Turi, 25 a page, newest first. The list carries no content and no note; a row
 * opens the report. The filters and the page are in the address, so a reload or a link keeps them.
 */

const STATUSES = ['open', 'reviewed', 'all'] as const
type Status = (typeof STATUSES)[number]
const KINDS = Object.keys(AI_REPORT_KIND_LABELS) as AiReportKind[]
const ANY_KIND = 'all'

const PAGE_SIZE = 25

function useFilters() {
  const params = useSearchParams()
  return {
    status: pick<Status>(params.get('status'), STATUSES),
    kind: pick<AiReportKind | typeof ANY_KIND>(params.get('kind'), [ANY_KIND, ...KINDS]),
    page: pageOf(params.get('page')),
  }
}

function AiReportsTable({ list }: { list: AdminAiReportList }) {
  const t = useTranslations('admin.reports')
  const router = useRouter()
  const columns = ['createdAt', 'kind', 'reason', 'note', 'user', 'status'] as const
  return (
    // A table wider than a narrow screen scrolls inside its card, not the page; the region takes the focus so a keyboard can scroll it.
    <div role="region" aria-label={t('title')} tabIndex={0} className="overflow-x-auto rounded-[20px] outline-none focus-visible:ring-[3px] focus-visible:ring-ring/30">
      <table aria-label={t('title')} className="w-full min-w-[56rem] border-collapse text-left text-[15px]">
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
          {list.reports.map((r) => {
            const href = `/admin/reports/${encodeURIComponent(r.id)}`
            return (
              // The kind is the row's link (keyboard and screen readers); a click anywhere on the row does the same.
              <tr key={r.id} onClick={() => router.push(href)} className="cursor-pointer border-b border-border/70 last:border-0 hover:bg-secondary/50">
                <td className="whitespace-nowrap px-4 py-3 tabular-nums">{tashkentDateTime(r.createdAt)}</td>
                <td className="whitespace-nowrap px-4 py-3 font-semibold">
                  <Link href={href} onClick={(e) => e.stopPropagation()} className="text-primary hover:underline">
                    {AI_REPORT_KIND_LABELS[r.kind]}
                  </Link>
                </td>
                <td className="px-4 py-3">{AI_REPORT_REASON_LABELS[r.reason]}</td>
                <td className={cn('px-4 py-3', !r.hasNote && 'text-muted-foreground')}>{r.hasNote ? t('noteYes') : t('noteNo')}</td>
                <td className="max-w-[18rem] px-4 py-3 [overflow-wrap:anywhere]">{accountName(r.user)}</td>
                <td className="px-4 py-3">
                  <AiReportStatus status={r.status} reviewedAt={r.reviewedAt} />
                </td>
              </tr>
            )
          })}
        </tbody>
      </table>
    </div>
  )
}

function Results({ path, status, onPage }: { path: string; status: Status; onPage: (page: number) => void }) {
  const t = useTranslations('admin.reports')
  const tErr = useTranslations('admin.errors')
  const tl = useTranslations('admin.list')
  const { result, retry } = useAdminData<AdminAiReportList>(path, { remember: true })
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
      <h2 className="px-1 text-[17px] font-bold tracking-tight">{t('count', { status: t(`statuses.${status}`), count: formatCount(list.total) })}</h2>
      <div className={CARD}>
        {list.reports.length === 0 && list.total > 0 ? (
          // A page past the last one (the list got shorter since, or an old link): the reports are on an earlier page.
          <Nobody>
            <p className="font-semibold">{t('pastEnd', { total: formatCount(list.total) })}</p>
            <PrimaryButton type="button" variant="outline" onClick={() => onPage(lastPage(list.total, PAGE_SIZE))}>
              {tl('lastPage')}
            </PrimaryButton>
          </Nobody>
        ) : list.reports.length === 0 ? (
          <Nobody>
            <p className="font-semibold">{t(`none.${status}`)}</p>
          </Nobody>
        ) : (
          <AiReportsTable list={list} />
        )}
      </div>
      <Pager page={list.page} pageSize={PAGE_SIZE} shown={list.reports.length} total={list.total} onPage={onPage} />
    </>
  )
}

export function AiReportsPage() {
  const t = useTranslations('admin.reports')
  const f = useFilters()
  const go = useListAddress({ status: 'open', kind: ANY_KIND })

  const query = new URLSearchParams()
  query.set('status', f.status)
  if (f.kind !== ANY_KIND) query.set('kind', f.kind)
  query.set('page', String(f.page))

  return (
    <AdminPage title={t('title')}>
      <div className={cn(CARD, 'grid grid-cols-1 gap-4 p-5 sm:grid-cols-2 lg:w-fit lg:min-w-[32rem]')}>
        <FilterSelect label={t('status')} value={f.status} onChange={(v) => go({ status: v })} options={STATUSES.map((s) => ({ value: s, label: t(`statuses.${s}`) }))} />
        <FilterSelect
          label={t('kind')}
          value={f.kind}
          onChange={(v) => go({ kind: v })}
          options={[{ value: ANY_KIND, label: t('anyKind') }, ...KINDS.map((k) => ({ value: k, label: AI_REPORT_KIND_LABELS[k] }))]}
        />
      </div>
      <Results path={`/ai-reports?${query.toString()}`} status={f.status} onPage={(page) => go({ page: String(page) })} />
    </AdminPage>
  )
}
