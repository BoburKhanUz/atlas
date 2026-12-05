'use client'

import { useId, type ReactNode } from 'react'
import { useTranslations } from 'next-intl'
import {
  Activity,
  ArrowDownRight,
  ArrowRight,
  ArrowUpRight,
  BarChart3,
  Bookmark,
  Clock,
  Database,
  FileText,
  Gauge,
  History,
  Image as ImageIcon,
  Info,
  Layers,
  MessageCircle,
  Server,
  ServerCog,
  SlidersHorizontal,
  Sparkles,
  SquareTerminal,
  Star,
  TriangleAlert,
  UserPlus,
  UserRound,
  Users,
  Wallet,
  type LucideIcon,
} from 'lucide-react'
import { auditTime, bucketLabel, formatChange, formatCount, formatPercent, formatSeconds, formatUsd, monthName, tashkentDay } from '@/lib/admin/format'
import { AI_PART_LABELS, AUDIT_ACTION_LABELS, STATUS_STATE_LABELS, type AiPart, type StatusState } from '@/lib/admin/labels'
import type { AdminAuditList, AdminDashboard, AdminSystemStatus, AuditEntry } from '@/lib/admin/types'
import { budgetLevel, budgetPercent, type BudgetLevel } from '@/lib/admin/budget'
import { cn } from '@/lib/utils'
import { AreaChart, StackedBarChart, type ChartSeries } from './charts'
import { AdminPage, usePeriod } from './shell'
import { CARD, Card, EmptyState, LoadError, NoData, Pill, Skeleton, type PillTone } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * Boshqaruv paneli (docs/plan/B8.md, stories 15, 18, 30), built to the
 * owner's approved design (apps/web/design/admin-dashboard-approved.webp):
 * the KPIs, the two charts, the AI cost against the budget, AI quality and
 * activity come in one answer (GET /dashboard), so one "Qayta urinish"
 * covers them; the system status and the last actions have their own
 * answers and cards.
 */

// The design's parts: deep violet, light violet, gold; Rang tahlili (a fourth call the app makes) in green.
const PART_COLORS: Record<AiPart, string> = {
  clothing_analysis: 'var(--primary)',
  outfit_explanation: 'color-mix(in srgb, var(--accent-bright) 45%, var(--card))',
  stylist_chat: 'var(--gold)',
  color_analysis: 'var(--success)',
}

const STATE_DOT: Record<StatusState, string> = {
  ok: 'bg-success',
  slow: 'bg-warning',
  down: 'bg-destructive',
  unknown: 'bg-muted-foreground',
}

const STATE_TONE: Record<StatusState, PillTone> = { ok: 'success', slow: 'warning', down: 'danger', unknown: 'muted' }

function ChangePill({ current, previous, tone }: { current: number; previous: number; tone?: PillTone }) {
  const change = formatChange(current, previous)
  if (!change) return null
  const Icon = change.direction === 'up' ? ArrowUpRight : change.direction === 'down' ? ArrowDownRight : ArrowRight
  const byDirection: PillTone = change.direction === 'up' ? 'success' : change.direction === 'down' ? 'danger' : 'muted'
  return (
    <Pill tone={tone ?? byDirection} className="px-2 text-[13px]">
      <Icon aria-hidden className="size-3.5" strokeWidth={2.5} />
      {change.text}
    </Pill>
  )
}

function Kpi({
  title,
  icon: Icon,
  empty,
  value,
  change,
  caption,
  className,
}: {
  title: string
  icon: LucideIcon
  empty: boolean
  value: ReactNode
  change?: ReactNode
  caption?: ReactNode
  className?: string
}) {
  const id = useId()
  return (
    <section aria-labelledby={id} className={cn(CARD, 'flex min-w-0 flex-col gap-3 p-5', className)}>
      {/* In the five-column row (from 1400 px) a title beside the icon would have about 100 px: the icon goes above it there. */}
      <div className="flex items-center gap-3 wide:flex-col wide:items-start">
        <span aria-hidden className="inline-flex size-12 shrink-0 items-center justify-center rounded-2xl bg-secondary text-primary">
          <Icon className="size-6" strokeWidth={1.75} />
        </span>
        <h2 id={id} className="min-w-0 text-[15px] font-semibold leading-snug">
          {title}
        </h2>
      </div>
      {empty ? (
        <NoData className="py-1.5" />
      ) : (
        <div className="flex flex-col gap-1">
          <div className="flex flex-wrap items-center gap-x-2 gap-y-1">
            <p className="text-[30px] font-extrabold leading-tight tracking-tight">{value}</p>
            {change}
          </div>
          {caption && <p className="text-[13px] text-muted-foreground">{caption}</p>}
        </div>
      )}
    </section>
  )
}

function Kpis({ d }: { d: AdminDashboard }) {
  const t = useTranslations('admin.dashboard')
  const { users, ai } = d
  const cost = ai.current.costUsd
  const noCalls = ai.current.calls === 0 && ai.previous.calls === 0
  return (
    <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3 wide:grid-cols-5">
      <Kpi title={t('totalUsers')} icon={Users} empty={users.total === 0} value={formatCount(users.total)} caption={t('inPeriod', { count: formatCount(users.newUsers.current) })} />
      <Kpi
        title={t('newUsers')}
        icon={UserPlus}
        empty={users.newUsers.current === 0 && users.newUsers.previous === 0}
        value={formatCount(users.newUsers.current)}
        change={<ChangePill {...users.newUsers} />}
        caption={t('previous', { value: formatCount(users.newUsers.previous) })}
      />
      <Kpi
        title={t('activeUsers')}
        icon={Activity}
        empty={users.active.current === 0 && users.active.previous === 0}
        value={formatCount(users.active.current)}
        change={<ChangePill {...users.active} />}
        caption={t('previous', { value: formatCount(users.active.previous) })}
      />
      <Kpi
        title={t('aiCalls')}
        icon={Sparkles}
        empty={noCalls}
        value={formatCount(ai.current.calls)}
        change={<ChangePill current={ai.current.calls} previous={ai.previous.calls} tone="primary" />}
        caption={t('previous', { value: formatCount(ai.previous.calls) })}
      />
      {/* No call in either period: no data (the server reads such a cost as 0). Story 21: a cost it cannot work out is unknown, never $0. */}
      <Kpi
        title={t('aiCost')}
        icon={Wallet}
        className="sm:col-span-2 wide:col-span-1"
        empty={noCalls}
        value={cost === null ? t('costUnknown') : formatUsd(cost)}
        change={cost !== null && ai.previous.costUsd !== null ? <ChangePill current={cost} previous={ai.previous.costUsd} tone="primary" /> : undefined}
        caption={cost === null ? t('costUnknownHint') : t('previous', { value: ai.previous.costUsd === null ? t('costUnknown') : formatUsd(ai.previous.costUsd) })}
      />
    </div>
  )
}

function Charts({ d, periodName }: { d: AdminDashboard; periodName: string }) {
  const t = useTranslations('admin.dashboard')
  const { unit, buckets } = d.series
  const usersEmpty = buckets.every((b) => b.newUsers === 0)
  const callsEmpty = buckets.every((b) => b.aiCalls.every((c) => c.calls === 0))
  const parts = Object.keys(AI_PART_LABELS) as AiPart[]
  const series: ChartSeries[] = parts.map((p) => ({ key: p, label: AI_PART_LABELS[p], color: PART_COLORS[p] }))
  const newUsersTitle = t('titleWithPeriod', { title: t('newUsers'), period: periodName })
  const aiTitle = t('titleWithPeriod', { title: t('aiCalls'), period: periodName })
  return (
    <div className="grid grid-cols-1 gap-4 xl:grid-cols-2">
      <Card title={newUsersTitle} icon={UserRound}>
        {usersEmpty ? (
          <EmptyState />
        ) : (
          <AreaChart
            title={newUsersTitle}
            label={t('newUsers')}
            color="var(--accent-bright)"
            buckets={buckets.map((b) => ({ key: b.start, label: bucketLabel(b.start, unit), values: [b.newUsers] }))}
          />
        )}
      </Card>
      <Card title={aiTitle} icon={Sparkles}>
        {callsEmpty ? (
          <EmptyState icon={Sparkles} />
        ) : (
          <StackedBarChart
            title={aiTitle}
            series={series}
            buckets={buckets.map((b) => ({ key: b.start, label: bucketLabel(b.start, unit), values: parts.map((p) => b.aiCalls.find((c) => c.feature === p)?.calls ?? 0) }))}
          />
        )}
      </Card>
    </div>
  )
}

/** A line of small print with the design's (i) before it. */
function Note({ children }: { children: ReactNode }) {
  return (
    <p className="flex items-start gap-2 text-[13px] text-muted-foreground">
      <Info aria-hidden className="mt-0.5 size-4 shrink-0" />
      <span>{children}</span>
    </p>
  )
}

function BudgetCard({ d }: { d: AdminDashboard }) {
  const t = useTranslations('admin.dashboard')
  const { budget } = d
  const percent = budgetPercent(budget.costUsd, budget.budgetUsd)
  const level = budgetLevel(budget.costUsd, budget.budgetUsd)
  const fill: Record<BudgetLevel, string> = { violet: 'bg-accent-bright', amber: 'bg-warning', red: 'bg-destructive' }
  const tone: Record<BudgetLevel, PillTone> = { violet: 'primary', amber: 'warning', red: 'danger' }
  const cost = budget.costUsd === null ? t('costUnknown') : formatUsd(budget.costUsd)
  return (
    <Card title={t('budgetTitle', { month: monthName(budget.month) })} icon={Database}>
      {budget.budgetUsd === null ? (
        <div className="flex flex-col gap-1">
          <p className="text-[32px] font-extrabold leading-tight tracking-tight">{cost}</p>
          <p className="font-semibold">{t('budgetUnset')}</p>
          <p className="text-sm text-muted-foreground">{t('budgetUnsetHint')}</p>
        </div>
      ) : (
        <div className="flex flex-col gap-3">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <p className="text-[32px] font-extrabold leading-tight tracking-tight">
              {cost}
              <span className="text-2xl font-bold text-muted-foreground"> / {formatUsd(budget.budgetUsd)}</span>
            </p>
            {level && percent !== null && (
              <Pill tone={tone[level]} className="text-base" testId="budget-share">
                {formatPercent(percent / 100)}
              </Pill>
            )}
          </div>
          {budget.costUsd === null && <p className="text-sm text-muted-foreground">{t('costUnknownHint')}</p>}
          {level && percent !== null && (
            <div className="pb-5">
              <div
                role="meter"
                aria-label={t('budgetBar')}
                aria-valuemin={0}
                aria-valuemax={100}
                aria-valuenow={Math.min(100, Math.floor(percent))}
                aria-valuetext={formatPercent(percent / 100)}
                className="relative h-3 rounded-full bg-secondary"
              >
                <div className={cn('h-full rounded-full', fill[level])} style={{ width: `${Math.min(100, percent)}%` }} />
                {[70, 90].map((mark) => (
                  <span key={mark} aria-hidden className="absolute -top-1 flex -translate-x-1/2 flex-col items-center" style={{ left: `${mark}%` }}>
                    <span className="h-5 border-l-2 border-dashed border-primary/60" />
                    <span className="mt-0.5 text-xs text-muted-foreground">{mark}%</span>
                  </span>
                ))}
              </div>
            </div>
          )}
          {(level === 'amber' || level === 'red') && (
            <p className={cn('flex items-center gap-2 rounded-xl px-3 py-2 text-sm font-semibold', level === 'red' ? 'bg-destructive-soft text-destructive' : 'bg-warning-soft text-warning')}>
              <TriangleAlert aria-hidden className="size-5 shrink-0" />
              {t(level === 'red' ? 'budgetUsed90' : 'budgetUsed70')}
            </p>
          )}
          <Note>{t('budgetWarnings')}</Note>
        </div>
      )}
    </Card>
  )
}

function Row({ icon: Icon, label, children }: { icon: LucideIcon; label: string; children: ReactNode }) {
  return (
    <div className="flex items-center gap-3 border-b border-border/70 py-2 last:border-0">
      <dt className="flex min-w-0 flex-1 items-center gap-3">
        <Icon aria-hidden className="size-5 shrink-0 text-muted-foreground" strokeWidth={1.75} />
        {label}
      </dt>
      <dd className="text-right">{children}</dd>
    </div>
  )
}

function QualityCard({ d }: { d: AdminDashboard }) {
  const t = useTranslations('admin.dashboard')
  const { failureShare, avgLatencyMs } = d.ai.current
  const { correctedShare } = d.corrections
  const none = <NoData />
  return (
    <Card title={t('quality')} icon={Star}>
      {failureShare === null && avgLatencyMs === null && correctedShare === null ? (
        <EmptyState icon={Gauge} />
      ) : (
        <>
          <dl>
            <Row icon={TriangleAlert} label={t('failures')}>
              {failureShare === null ? none : <Pill tone="primary">{formatPercent(failureShare)}</Pill>}
            </Row>
            <Row icon={Clock} label={t('avgLatency')}>
              {avgLatencyMs === null ? none : <Pill tone="primary">{formatSeconds(avgLatencyMs)}</Pill>}
            </Row>
            <Row icon={SlidersHorizontal} label={t('corrected')}>
              {correctedShare === null ? none : <Pill tone="primary">{formatPercent(correctedShare)}</Pill>}
            </Row>
          </dl>
          <Note>{t('correctedNote')}</Note>
        </>
      )}
    </Card>
  )
}

function ActivityCard({ d, periodName }: { d: AdminDashboard; periodName: string }) {
  const t = useTranslations('admin.dashboard')
  const a = d.activity
  const rows: [LucideIcon, string, number][] = [
    [ImageIcon, t('itemsAdded'), a.itemsAdded],
    [Layers, t('candidates'), a.candidatesShown],
    [Bookmark, t('savedOutfits'), a.savedOutfits],
    [MessageCircle, t('stylistMessages'), a.stylistMessages],
  ]
  return (
    <Card title={t('titleWithPeriod', { title: t('activity'), period: periodName })} icon={BarChart3}>
      {rows.every(([, , n]) => n === 0) ? (
        <EmptyState icon={Activity} />
      ) : (
        <dl>
          {rows.map(([icon, label, n]) => (
            <Row key={label} icon={icon} label={label}>
              <span className="text-lg font-bold">{formatCount(n)}</span>
            </Row>
          ))}
        </dl>
      )}
    </Card>
  )
}

function HealthCard() {
  const t = useTranslations('admin.dashboard')
  const { result, retry } = useAdminData<AdminSystemStatus>('/status')
  return (
    <Card title={t('health')} icon={ServerCog}>
      {result.state === 'loading' && <Skeleton className="h-40" />}
      {result.state === 'error' && <LoadError message={result.message} onRetry={retry} />}
      {result.state === 'ready' && (
        <ul className="flex flex-col">
          {(
            [
              [t('api'), 'api', null],
              [t('database'), 'database', result.data.database.pingMs],
              [t('worker'), 'worker', null],
              [t('storage'), 'storage', result.data.storage.checkMs],
              [t('openai'), 'openai', result.data.openai.medianMs],
            ] as const
          ).map(([label, key, ms]) => {
            const state = result.data[key].state
            return (
              <li key={key} className="grid grid-cols-[auto_1fr_auto_minmax(4.5rem,auto)] items-center gap-3 border-b border-border/70 py-2 last:border-0">
                <span aria-hidden className={cn('size-2.5 rounded-full', STATE_DOT[state])} />
                <span className="min-w-0">{label}</span>
                <Pill tone={STATE_TONE[state]}>{STATUS_STATE_LABELS[state]}</Pill>
                <span className="text-right text-sm font-medium">
                  {ms !== null && (state === 'slow' ? <Pill tone="warning">{t('ms', { value: formatCount(ms) })}</Pill> : t('ms', { value: formatCount(ms) }))}
                </span>
              </li>
            )
          })}
        </ul>
      )}
    </Card>
  )
}

/** Who made an entry, as B8.md words them: an admin by name, "Server buyrug‘i", "Server (avtomatik)", a typed e-mail with "(noma’lum)". */
function actorName(a: AuditEntry['actor'], t: ReturnType<typeof useTranslations<'admin.dashboard'>>) {
  if (a.kind === 'admin') return a.name ?? a.email
  if (a.kind === 'command') return t('actorCommand')
  if (a.kind === 'server') return t('actorServer')
  return t('actorUnknown', { email: a.email })
}

const ACTOR_ICON: Record<AuditEntry['actor']['kind'], LucideIcon> = { admin: UserRound, command: SquareTerminal, server: Server, unknown: UserRound }

function RecentCard() {
  const t = useTranslations('admin.dashboard')
  const { result, retry } = useAdminData<AdminAuditList>('/audit')
  const now = new Date()
  return (
    <Card title={t('recent')} icon={FileText}>
      {result.state === 'loading' && <Skeleton className="h-40" />}
      {result.state === 'error' && <LoadError message={result.message} onRetry={retry} />}
      {result.state === 'ready' &&
        (result.data.entries.length === 0 ? (
          <EmptyState icon={History} />
        ) : (
          <ul className="flex flex-col">
            {result.data.entries.slice(0, 5).map((e) => {
              const Icon = ACTOR_ICON[e.actor.kind]
              const actor = actorName(e.actor, t)
              const action = AUDIT_ACTION_LABELS[e.action]
              const target = e.target?.label
              // One line from 640 px (the whole line in its tooltip); on a phone the line wraps and the target takes its own line.
              return (
                <li key={e.id} className="flex items-start gap-3 border-b border-border/70 py-2 last:border-0 sm:items-center">
                  <Icon aria-hidden className="mt-0.5 size-5 shrink-0 text-muted-foreground sm:mt-0" strokeWidth={1.75} />
                  <span title={[actor, action, target].filter(Boolean).join(' · ')} className="min-w-0 flex-1 break-words sm:truncate">
                    <span className="font-semibold">{actor}</span>
                    <span> · {action}</span>
                    {target && (
                      <span className="block text-muted-foreground [overflow-wrap:anywhere] sm:inline sm:[overflow-wrap:normal]">
                        <span className="hidden sm:inline"> · </span>
                        {target}
                      </span>
                    )}
                  </span>
                  <time dateTime={e.at} className="shrink-0 text-sm text-muted-foreground">
                    {auditTime(e.at, now)}
                  </time>
                </li>
              )
            })}
          </ul>
        ))}
    </Card>
  )
}

export function DashboardPage() {
  const t = useTranslations('admin')
  const period = usePeriod()
  const { result, retry } = useAdminData<AdminDashboard>(`/dashboard?period=${period}`)
  const periodName = t(`shell.period.${period}`)
  return (
    <AdminPage title={t('dashboard.title')} subtitle={tashkentDay(new Date())} withPeriod>
      {result.state === 'loading' && (
        <div aria-busy="true" className="flex flex-col gap-4">
          <p className="sr-only">{t('errors.loading')}</p>
          <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3 wide:grid-cols-5">
            {[0, 1, 2, 3, 4].map((i) => (
              <Skeleton key={i} className="h-32 rounded-[20px]" />
            ))}
          </div>
          <Skeleton className="h-72 rounded-[20px]" />
        </div>
      )}
      {result.state === 'error' && <LoadError message={result.message} onRetry={retry} />}
      {result.state === 'ready' && (
        <>
          <Kpis d={result.data} />
          <Charts d={result.data} periodName={periodName} />
          <div className="grid grid-cols-1 gap-4 lg:grid-cols-3">
            <BudgetCard d={result.data} />
            <QualityCard d={result.data} />
            <ActivityCard d={result.data} periodName={periodName} />
          </div>
        </>
      )}
      <div className="grid grid-cols-1 gap-4 lg:grid-cols-[5fr_7fr]">
        <HealthCard />
        <RecentCard />
      </div>
    </AdminPage>
  )
}
