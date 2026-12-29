'use client'

import { useEffect, useRef, useState } from 'react'
import Link from 'next/link'
import { useTranslations } from 'next-intl'
import { CircleCheck, Flag, MessageSquareText, ShieldAlert, UserRound } from 'lucide-react'
import { AdminApiError, adminSend, errorText } from '@/lib/admin/api'
import { accountName, tashkentDateTime } from '@/lib/admin/format'
import { AI_REPORT_KIND_LABELS, AI_REPORT_REASON_LABELS } from '@/lib/admin/labels'
import type { AdminAiReport, AdminAiReportReviewResponse } from '@/lib/admin/types'
import { Line, AiReportContent, AiReportNote, AiReportStatus } from './ai-report-content'
import { AdminPage, useAdmin } from './shell'
import { Card, LoadError, Notice, PrimaryButton, Skeleton } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * One report (docs/plan/R4.md: A report): the named exception to the panel's rule that no admin page shows a user's
 * messages or colour profile. It shows what the user chose to send for review, as it was when reported; each opening
 * is audited by the API (ai_report.opened), so the page reads it once and updates it from the review's own answer.
 * "Ko‘rib chiqildi" is either role's; a report another admin marked first keeps (and shows) their mark.
 */

/** The content card's title: an answer, an explanation (of a choice or a saved outfit), or the colour profile's result. */
const CONTENT_TITLES = { stylist_answer: 'content', outfit_choice: 'contentExplanation', saved_outfit: 'contentExplanation', color_profile: 'contentColor' } as const

function AiReportBody({ report, update }: { report: AdminAiReport; update: (change: (r: AdminAiReport) => AdminAiReport) => void }) {
  const t = useTranslations('admin.report')
  const admin = useAdmin()
  const [busy, setBusy] = useState(false)
  const [notice, setNotice] = useState<{ tone: 'done' | 'refused'; text: string } | null>(null)
  const mark = useRef<HTMLParagraphElement>(null)
  const [focusMark, setFocusMark] = useState(false)
  // A 404 to the review: the report is gone meanwhile (deleted with its account); there is nothing left to mark.
  const [gone, setGone] = useState(false)

  // The button goes away with the review: the focus moves to the mark that takes its place.
  useEffect(() => {
    if (focusMark && report.review) {
      mark.current?.focus()
      setFocusMark(false)
    }
  }, [focusMark, report.review])

  const review = async () => {
    setBusy(true)
    setNotice(null)
    try {
      const answer = await adminSend<AdminAiReportReviewResponse>('POST', `/ai-reports/${encodeURIComponent(report.id)}/review`)
      update((r) => ({ ...r, ...answer.report, review: answer.review }))
      // A review by someone else (or an admin gone since) was there first: nothing changed, and the page says whose it is.
      setNotice({ tone: 'done', text: answer.review.by === admin.email ? t('reviewDone') : t('reviewedBefore') })
      setFocusMark(true)
    } catch (err) {
      if (err instanceof AdminApiError && err.status === 404) setGone(true)
      setNotice({ tone: 'refused', text: errorText(err) })
    } finally {
      setBusy(false)
    }
  }

  return (
    <AdminPage
      title={t('title')}
      back={{ href: '/admin/reports', label: t('back') }}
      subtitle={
        <span className="flex flex-wrap items-center gap-2">
          {AI_REPORT_KIND_LABELS[report.kind]}
          <AiReportStatus status={report.status} reviewedAt={null} />
        </span>
      }
      aside={
        report.review === null &&
        !gone && (
          <div className="flex flex-wrap gap-2">
            <PrimaryButton type="button" onClick={review} disabled={busy} aria-busy={busy || undefined}>
              <CircleCheck aria-hidden className="size-5" />
              {t('reviewAction')}
            </PrimaryButton>
          </div>
        )
      }
    >
      <p className="flex items-start gap-2.5 rounded-xl border border-primary/20 bg-secondary px-4 py-3 font-semibold text-primary">
        <ShieldAlert aria-hidden className="mt-0.5 size-5 shrink-0" />
        {t('privacy')}
      </p>
      <Notice notice={notice} />
      {report.review && (
        <p ref={mark} tabIndex={-1} className="flex items-start gap-2.5 rounded-xl bg-success-soft px-4 py-3 font-semibold text-success outline-none focus-visible:ring-[3px] focus-visible:ring-ring/30">
          <CircleCheck aria-hidden className="mt-0.5 size-5 shrink-0" />
          <span className="[overflow-wrap:anywhere]">{t('reviewed', { date: tashkentDateTime(report.review.at), admin: report.review.by ?? t('reviewedByGone') })}</span>
        </p>
      )}
      <div className="grid grid-cols-1 gap-4 xl:grid-cols-[2fr_3fr]">
        <Card title={t('details')} icon={Flag}>
          <dl>
            <Line label={t('kind')}>{AI_REPORT_KIND_LABELS[report.kind]}</Line>
            <Line label={t('createdAt')}>{tashkentDateTime(report.createdAt)}</Line>
            <Line label={t('reason')}>{AI_REPORT_REASON_LABELS[report.reason]}</Line>
            <Line label={t('note')}><AiReportNote note={report.note} /></Line>
            <Line label={t('user')}>
              <bdi dir="auto">{accountName(report.user)}</bdi>
            </Line>
          </dl>
          <Link
            href={`/admin/users/${encodeURIComponent(report.user.id)}`}
            className="inline-flex min-h-11 w-fit items-center gap-2 rounded-full border border-border/70 bg-card px-5 text-[15px] font-semibold text-primary hover:bg-secondary"
          >
            <UserRound aria-hidden className="size-5" />
            {t('openUser')}
          </Link>
        </Card>
        <Card title={t(CONTENT_TITLES[report.content.kind])} icon={MessageSquareText}>
          <AiReportContent content={report.content} />
        </Card>
      </div>
    </AdminPage>
  )
}

/** The report's frame while it loads; also the route's loading.tsx, so a row opens it at once. */
export function AiReportLoading() {
  const t = useTranslations('admin.report')
  const tErr = useTranslations('admin.errors')
  return (
    <AdminPage title={t('title')} back={{ href: '/admin/reports', label: t('back') }}>
      <div aria-busy="true" className="flex flex-col gap-4">
        <p className="sr-only">{tErr('loading')}</p>
        <Skeleton className="h-12 rounded-xl" />
        <Skeleton className="h-64 rounded-[20px]" />
      </div>
    </AdminPage>
  )
}

export function AiReportPage({ id }: { id: string }) {
  const t = useTranslations('admin.report')
  const { result, retry, update } = useAdminData<AdminAiReport>(`/ai-reports/${encodeURIComponent(id)}`)
  if (result.state === 'ready') return <AiReportBody report={result.data} update={update} />
  if (result.state === 'loading') return <AiReportLoading />
  return (
    <AdminPage title={t('title')} back={{ href: '/admin/reports', label: t('back') }}>
      {/* An unknown report (or one deleted with its account): trying again cannot find it, the way back is above. */}
      <LoadError message={result.message} onRetry={result.status === 404 ? undefined : retry} />
    </AdminPage>
  )
}
