'use client'

import type { ReactNode } from 'react'
import { useTranslations } from 'next-intl'
import { COLORS, OCCASION_LABELS } from '@/lib/admin/catalog'
import { formatPercent, tashkentDateTime } from '@/lib/admin/format'
import { AI_REPORT_SOURCE_LABELS, AI_REPORT_STATUS_LABELS, CONTRAST_LABELS, SEASON_LABELS, SKIN_TONE_LABELS, UNDERTONE_LABELS, labelOf, type AiReportState } from '@/lib/admin/labels'
import type { AdminAiReportContent } from '@/lib/admin/types'
import { Note, Pill } from './ui'

/**
 * What the user reported, as Shikoyatlar shows it (docs/plan/R4.md: A report): one layout per kind. Every text the
 * server copied is shown as plain text with its line breaks kept: React escapes it, so a tag, markdown or an address
 * in it is never an element or a link. Each such text, and each value shown as sent, is isolated in its own direction
 * (<bdi dir="auto">), so a bidi control in it (U+202E) cannot reorder the labels around it.
 */

const COLOR_LABELS: Record<string, string> = Object.fromEntries(Object.entries(COLORS).map(([id, c]) => [id, c.label]))

/** A text the user or the stylist wrote (or a value as sent), isolated in its own direction. */
function Written({ children }: { children: string }) {
  return <bdi dir="auto">{children}</bdi>
}

/** A text the user or the stylist wrote: a quoted block, its line breaks kept, long words wrapped. */
function Quoted({ label, children }: { label: string; children: ReactNode }) {
  return (
    <div className="flex flex-col gap-1.5">
      <dt className="text-sm font-semibold text-muted-foreground">{label}</dt>
      <dd className="whitespace-pre-wrap rounded-2xl bg-secondary/60 px-4 py-3 text-[15px] leading-relaxed [overflow-wrap:anywhere]">{children}</dd>
    </div>
  )
}

/** A short value beside its name, in a <dl>. */
export function Line({ label, children }: { label: string; children: ReactNode }) {
  return (
    <div className="flex flex-col gap-0.5 border-b border-border/70 py-2.5 last:border-0 sm:flex-row sm:items-baseline sm:justify-between sm:gap-4">
      <dt className="shrink-0 text-muted-foreground">{label}</dt>
      <dd className="min-w-0 whitespace-pre-wrap font-semibold [overflow-wrap:anywhere] sm:text-right">{children}</dd>
    </div>
  )
}

function Muted({ children }: { children: ReactNode }) {
  return <span className="font-normal text-muted-foreground">{children}</span>
}

function ColorProfile({ content }: { content: Extract<AdminAiReportContent, { kind: 'color_profile' }> }) {
  const t = useTranslations('admin.report')
  const unknown = <Muted>{t('color.unknown')}</Muted>
  const value = (labels: Record<string, string>, v: string | null) => (v === null ? unknown : <Written>{labelOf(labels, v)}</Written>)
  const colors = (list: string[]) => (list.length === 0 ? <Muted>{t('color.none')}</Muted> : <Written>{list.map((c) => labelOf(COLOR_LABELS, c)).join(', ')}</Written>)
  return (
    <div className="flex flex-col gap-3">
      <dl>
        <Line label={t('color.season')}>{value(SEASON_LABELS, content.season)}</Line>
        <Line label={t('color.secondarySeason')}>{value(SEASON_LABELS, content.secondarySeason)}</Line>
        <Line label={t('color.undertone')}>{value(UNDERTONE_LABELS, content.undertone)}</Line>
        <Line label={t('color.contrast')}>{value(CONTRAST_LABELS, content.contrastLevel)}</Line>
        <Line label={t('color.skinTone')}>{value(SKIN_TONE_LABELS, content.skinTone)}</Line>
        <Line label={t('color.hairColor')}>{value(COLOR_LABELS, content.hairColor)}</Line>
        <Line label={t('color.eyeColor')}>{value(COLOR_LABELS, content.eyeColor)}</Line>
        <Line label={t('color.recommended')}>{colors(content.recommendedColors)}</Line>
        <Line label={t('color.neutral')}>{colors(content.neutralColors)}</Line>
        <Line label={t('color.caution')}>{colors(content.cautionColors)}</Line>
        <Line label={t('color.confidence')}>{content.confidence === null ? unknown : formatPercent(content.confidence)}</Line>
        <Line label={t('color.analyzedAt')}>{tashkentDateTime(content.analyzedAt)}</Line>
      </dl>
      <Note>{t('colorNote')}</Note>
    </div>
  )
}

export function AiReportContent({ content }: { content: AdminAiReportContent }) {
  const t = useTranslations('admin.report')
  switch (content.kind) {
    case 'stylist_answer':
      return (
        <dl className="flex flex-col gap-4">
          <Quoted label={t('question')}>{content.question === null ? <Muted>{t('noQuestion')}</Muted> : <Written>{content.question}</Written>}</Quoted>
          <Quoted label={t('answer')}>
            <Written>{content.answer}</Written>
          </Quoted>
          <Line label={t('answeredAt')}>{tashkentDateTime(content.answeredAt)}</Line>
        </dl>
      )
    case 'outfit_choice':
      return (
        // The quoted text and the short values are two lists: a <dl> holds each <dt>/<dd> group one level down, never deeper.
        <div className="flex flex-col gap-4">
          <dl>
            <Quoted label={t('choiceExplanation')}>
              <Written>{content.explanation}</Written>
            </Quoted>
          </dl>
          <dl>
            <Line label={t('occasion')}>{content.occasion === null ? <Muted>{t('noOccasion')}</Muted> : <Written>{labelOf(OCCASION_LABELS, content.occasion)}</Written>}</Line>
            <Line label={t('generatedAt')}>{tashkentDateTime(content.generatedAt)}</Line>
          </dl>
        </div>
      )
    case 'saved_outfit':
      return (
        <div className="flex flex-col gap-4">
          <dl className="flex flex-col gap-4">
            {content.question !== null && (
              <Quoted label={t('question')}>
                <Written>{content.question}</Written>
              </Quoted>
            )}
            <Quoted label={t('outfitExplanation')}>
              <Written>{content.explanation}</Written>
            </Quoted>
          </dl>
          <dl>
            <Line label={t('outfitName')}>{content.name === null ? <Muted>{t('noName')}</Muted> : <Written>{content.name}</Written>}</Line>
            <Line label={t('source')}>{AI_REPORT_SOURCE_LABELS[content.source]}</Line>
          </dl>
        </div>
      )
    case 'color_profile':
      return <ColorProfile content={content} />
  }
}

/** A report's state: Ochiq, or Ko‘rib chiqildi with its date (Tashkent time). */
export function AiReportStatus({ status, reviewedAt }: { status: AiReportState; reviewedAt: string | null }) {
  return (
    <span className="inline-flex flex-wrap items-center gap-x-2 gap-y-1">
      <Pill tone={status === 'open' ? 'warning' : 'success'}>{AI_REPORT_STATUS_LABELS[status]}</Pill>
      {status === 'reviewed' && reviewedAt && <span className="whitespace-nowrap text-sm text-muted-foreground">{tashkentDateTime(reviewedAt)}</span>}
    </span>
  )
}

/** The user's note ("Izoh yo‘q" when none): plain text, line breaks kept, isolated in its own direction. */
export function AiReportNote({ note }: { note: string | null }) {
  const t = useTranslations('admin.report')
  if (note === null) return <Muted>{t('noNote')}</Muted>
  return (
    <span className="block max-w-[32rem] text-left font-normal">
      <Written>{note}</Written>
    </span>
  )
}
