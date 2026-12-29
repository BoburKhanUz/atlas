'use client'

import { useId, type ReactNode } from 'react'
import { useTranslations } from 'next-intl'
import { Boxes, CircleCheck, Clock, Coins, Cpu, Gauge, KeyRound, Layers, ListOrdered, Settings2, Sparkles, TriangleAlert, Wallet } from 'lucide-react'
import { formatCount, formatPercent, formatSeconds, formatUsd, tashkentDateTime, tashkentDay } from '@/lib/admin/format'
import { AI_ERROR_LABELS, AI_PART_LABELS, AI_PROVIDER_LABELS, labelOf } from '@/lib/admin/labels'
import type { AdminAiCentre, AiFigures } from '@/lib/admin/types'
import { cn } from '@/lib/utils'
import { BudgetCard } from './budget-card'
import { ChangePill, Kpi } from './kpi'
import { AdminPage, useAdmin, usePeriod } from './shell'
import { Card, LoadError, NoData, Pill, Skeleton } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * AI markazi (docs/plan/B8.md: Page map, B8.4): the period's AI calls, tokens,
 * cost, failure share and average time, per part and per model; the last 20
 * failed calls (no user, no prompt, no answer: the API sends none); each
 * part's speed and the period's error types (P1.2,
 * docs/plan/P1-admin-insights.md); the budget; and the server's AI settings,
 * read only. One answer (GET
 * /ai?period) fills every card.
 */

const provider = (p: string) => labelOf(AI_PROVIDER_LABELS, p)

function Kpis({ c }: { c: AdminAiCentre }) {
  const t = useTranslations('admin.ai')
  const td = useTranslations('admin.dashboard')
  const { totals: now, previous: before } = c
  // No call in either period: no figure is measured (the server sends 0 tokens and a cost of 0 for none).
  const none = now.calls === 0 && before.calls === 0
  const cost = (f: AiFigures) => (f.costUsd === null ? td('costUnknown') : formatUsd(f.costUsd))
  const tokens = (f: AiFigures) => `${formatCount(f.inputTokens)} / ${formatCount(f.outputTokens)}`
  return (
    <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3 wide:grid-cols-5">
      <Kpi
        iconAboveWide
        title={t('calls')}
        icon={Sparkles}
        empty={none}
        value={formatCount(now.calls)}
        change={<ChangePill current={now.calls} previous={before.calls} tone="primary" />}
        caption={td('previous', { value: formatCount(before.calls) })}
      />
      <Kpi iconAboveWide title={t('tokens')} icon={Coins} empty={none} value={tokens(now)} caption={td('previous', { value: tokens(before) })} />
      <Kpi iconAboveWide title={t('cost')} icon={Wallet} empty={none} value={cost(now)} caption={now.costUsd === null ? td('costUnknownHint') : td('previous', { value: cost(before) })} />
      <Kpi
        iconAboveWide
        title={t('failureShare')}
        icon={TriangleAlert}
        empty={now.failureShare === null}
        value={now.failureShare === null ? null : formatPercent(now.failureShare)}
        caption={t('failureCount', { failures: formatCount(now.failures) })}
      />
      <Kpi
        iconAboveWide
        title={t('avgLatency')}
        icon={Clock}
        className="sm:col-span-2 lg:col-span-1"
        empty={now.avgLatencyMs === null}
        value={now.avgLatencyMs === null ? null : formatSeconds(now.avgLatencyMs)}
        caption={before.avgLatencyMs === null ? undefined : td('previous', { value: formatSeconds(before.avgLatencyMs) })}
      />
    </div>
  )
}

/** A table wider than a narrow screen scrolls inside its card; the group takes the focus so a keyboard can scroll it (a group, not a region: the card is the region of that name). */
function Scroll({ label, children }: { label: string; children: ReactNode }) {
  return (
    <div role="group" aria-label={label} tabIndex={0} className="-mx-1 overflow-x-auto px-1 outline-none focus-visible:ring-[3px] focus-visible:ring-ring/30">
      {children}
    </div>
  )
}

const TH = 'py-2 pr-4 font-semibold last:pr-0'
const TD = 'py-2.5 pr-4 last:pr-0'

/** One row per part or model: calls, failures (with their share), average time, tokens in / out, cost. */
function FiguresTable({ title, first, rows }: { title: string; first: string; rows: { key: string; label: ReactNode; figures: AiFigures }[] }) {
  const t = useTranslations('admin.ai')
  const td = useTranslations('admin.dashboard')
  const none = <NoData className="justify-end text-sm" />
  return (
    <Scroll label={title}>
      <table className="w-full min-w-[44rem] border-collapse text-left text-[15px]">
        <caption className="sr-only">{title}</caption>
        <thead>
          <tr className="border-b border-border/70 text-sm text-muted-foreground">
            <th scope="col" className={TH}>
              {first}
            </th>
            {(['calls', 'failures', 'avgTime', 'tokens', 'cost'] as const).map((c) => (
              <th key={c} scope="col" className={cn(TH, 'text-right')}>
                {t(`columns.${c}`)}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {rows.map(({ key, label, figures: f }) => (
            <tr key={key} className="border-b border-border/70 last:border-0">
              <th scope="row" className={cn(TD, 'font-semibold')}>
                {label}
              </th>
              <td className={cn(TD, 'text-right tabular-nums')}>{formatCount(f.calls)}</td>
              <td className={cn(TD, 'whitespace-nowrap text-right tabular-nums')}>
                {formatCount(f.failures)}
                {f.failureShare !== null && <span className="text-sm text-muted-foreground"> ({formatPercent(f.failureShare)})</span>}
              </td>
              <td className={cn(TD, 'text-right tabular-nums')}>{f.avgLatencyMs === null ? none : formatSeconds(f.avgLatencyMs)}</td>
              <td className={cn(TD, 'whitespace-nowrap text-right tabular-nums')}>
                {formatCount(f.inputTokens)} / {formatCount(f.outputTokens)}
              </td>
              <td className={cn(TD, 'whitespace-nowrap text-right tabular-nums')}>{f.calls === 0 ? none : f.costUsd === null ? td('costUnknown') : formatUsd(f.costUsd)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </Scroll>
  )
}

function Parts({ c }: { c: AdminAiCentre }) {
  const t = useTranslations('admin.ai')
  return (
    <Card title={t('parts')} icon={Layers}>
      <FiguresTable title={t('parts')} first={t('columns.part')} rows={c.parts.map((p) => ({ key: p.feature, label: AI_PART_LABELS[p.feature], figures: p.figures }))} />
    </Card>
  )
}

const ModelName = ({ p, model }: { p: string; model: string }) => (
  <span className="flex flex-col">
    <span>{model || '—'}</span>
    <span className="text-sm font-normal text-muted-foreground">{provider(p)}</span>
  </span>
)

function Models({ c }: { c: AdminAiCentre }) {
  const t = useTranslations('admin.ai')
  return (
    <Card title={t('models')} icon={Cpu}>
      {c.models.length === 0 ? (
        <NoData className="text-base" />
      ) : (
        <FiguresTable
          title={t('models')}
          first={t('columns.model')}
          rows={c.models.map((m) => ({ key: `${m.provider}/${m.model}`, label: <ModelName p={m.provider} model={m.model} />, figures: m.figures }))}
        />
      )}
    </Card>
  )
}

function Failures({ c }: { c: AdminAiCentre }) {
  const t = useTranslations('admin.ai')
  return (
    <Card title={t('recentFailures')} icon={TriangleAlert}>
      <p className="-mt-2 text-sm text-muted-foreground">{t('recentNote')}</p>
      {c.recentFailures.length === 0 ? (
        <p className="flex items-center gap-2 font-semibold text-success">
          <CircleCheck aria-hidden className="size-5" />
          {t('noFailures')}
        </p>
      ) : (
        <Scroll label={t('recentFailures')}>
          <table className="w-full min-w-[44rem] border-collapse text-left text-[15px]">
            <caption className="sr-only">{t('recentFailures')}</caption>
            <thead>
              <tr className="border-b border-border/70 text-sm text-muted-foreground">
                {(['at', 'part', 'model', 'code', 'duration'] as const).map((col) => (
                  <th key={col} scope="col" className={cn(TH, col === 'duration' && 'text-right')}>
                    {t(`columns.${col}`)}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {c.recentFailures.map((f, i) => (
                <tr key={`${f.at}-${i}`} className="border-b border-border/70 align-top last:border-0">
                  <td className={cn(TD, 'whitespace-nowrap')}>{tashkentDateTime(f.at)}</td>
                  <td className={TD}>{AI_PART_LABELS[f.feature]}</td>
                  <td className={TD}>
                    <ModelName p={f.provider} model={f.model} />
                  </td>
                  <td className={TD}>
                    <span className="flex flex-col">
                      <span>{labelOf(AI_ERROR_LABELS, f.errorCode)}</span>
                      <code className="text-sm text-muted-foreground">{f.errorCode}</code>
                    </span>
                  </td>
                  <td className={cn(TD, 'text-right tabular-nums')}>{formatSeconds(f.latencyMs)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </Scroll>
      )}
    </Card>
  )
}

/** P1.2: each part's median and 95th percentile time of its successful calls. */
function Speed({ c }: { c: AdminAiCentre }) {
  const t = useTranslations('admin.ai')
  const none = <NoData className="justify-end text-sm" />
  return (
    <Card title={t('speed')} icon={Gauge}>
      <p className="-mt-2 text-sm text-muted-foreground">{t('speedNote')}</p>
      {c.latency.every((l) => l.calls === 0) ? (
        <NoData className="text-base" />
      ) : (
        <Scroll label={t('speed')}>
          <table className="w-full min-w-[26rem] border-collapse text-left text-[15px]">
            <caption className="sr-only">{t('speed')}</caption>
            <thead>
              <tr className="border-b border-border/70 text-sm text-muted-foreground">
                <th scope="col" className={TH}>
                  {t('columns.part')}
                </th>
                {(['calls', 'p50', 'p95'] as const).map((col) => (
                  <th key={col} scope="col" className={cn(TH, 'text-right')}>
                    {t(`columns.${col}`)}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {c.latency.map((l) => (
                <tr key={l.feature} className="border-b border-border/70 last:border-0">
                  <th scope="row" className={cn(TD, 'font-normal')}>
                    {AI_PART_LABELS[l.feature]}
                  </th>
                  <td className={cn(TD, 'text-right tabular-nums')}>{formatCount(l.calls)}</td>
                  <td className={cn(TD, 'text-right tabular-nums')}>{l.p50Ms === null ? none : formatSeconds(l.p50Ms)}</td>
                  <td className={cn(TD, 'text-right tabular-nums')}>{l.p95Ms === null ? none : formatSeconds(l.p95Ms)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </Scroll>
      )}
    </Card>
  )
}

/** P1.2: the period's failed calls per part, outcome and error code, most frequent first. */
function ErrorCodes({ c }: { c: AdminAiCentre }) {
  const t = useTranslations('admin.ai')
  return (
    <Card title={t('errorCodes')} icon={ListOrdered}>
      <p className="-mt-2 text-sm text-muted-foreground">{t('errorCodesNote')}</p>
      {c.errorCodes.length === 0 ? (
        <p className="flex items-center gap-2 font-semibold text-success">
          <CircleCheck aria-hidden className="size-5" />
          {t('noErrors')}
        </p>
      ) : (
        <Scroll label={t('errorCodes')}>
          <table className="w-full min-w-[30rem] border-collapse text-left text-[15px]">
            <caption className="sr-only">{t('errorCodes')}</caption>
            <thead>
              <tr className="border-b border-border/70 text-sm text-muted-foreground">
                {(['part', 'outcome', 'code', 'calls'] as const).map((col) => (
                  <th key={col} scope="col" className={cn(TH, col === 'calls' && 'text-right')}>
                    {t(`columns.${col}`)}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {c.errorCodes.map((e) => (
                <tr key={`${e.feature}/${e.outcome}/${e.errorCode}`} className="border-b border-border/70 align-top last:border-0">
                  <td className={TD}>{AI_PART_LABELS[e.feature]}</td>
                  <td className={TD}>{t(`outcome.${e.outcome}`)}</td>
                  <td className={TD}>
                    <span className="flex flex-col">
                      <span>{labelOf(AI_ERROR_LABELS, e.errorCode)}</span>
                      <code className="text-sm text-muted-foreground">{e.errorCode}</code>
                    </span>
                  </td>
                  <td className={cn(TD, 'text-right tabular-nums font-bold')}>{formatCount(e.calls)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </Scroll>
      )}
    </Card>
  )
}

function Section({ icon: Icon, title, children }: { icon: typeof KeyRound; title: string; children: ReactNode }) {
  const id = useId()
  return (
    <div role="group" aria-labelledby={id} className="flex min-w-0 flex-col gap-2">
      <h3 id={id} className="flex items-center gap-2 text-[15px] font-bold">
        <Icon aria-hidden className="size-5 text-primary" strokeWidth={1.75} />
        {title}
      </h3>
      {children}
    </div>
  )
}

function Lines({ rows }: { rows: { key: string; label: string; value: ReactNode }[] }) {
  return (
    <dl className="flex flex-col">
      {rows.map((r) => (
        <div key={r.key} className="flex flex-wrap items-center justify-between gap-x-4 gap-y-1 border-b border-border/70 py-2 last:border-0">
          <dt className="text-muted-foreground">{r.label}</dt>
          <dd className="min-w-0 text-right font-semibold [overflow-wrap:anywhere]">{r.value}</dd>
        </div>
      ))}
    </dl>
  )
}

function Settings({ c }: { c: AdminAiCentre }) {
  const t = useTranslations('admin.ai')
  const { routes, keys, promptVersions, dailyLimits } = c.settings
  return (
    <Card title={t('settings')} icon={Settings2}>
      <p className="-mt-2 text-sm text-muted-foreground">{t('settingsNote')}</p>
      <div className="grid grid-cols-1 gap-6 lg:grid-cols-2">
        <Section icon={Boxes} title={t('routes')}>
          <Lines rows={routes.map((r) => ({ key: r.feature, label: AI_PART_LABELS[r.feature], value: r.model ? `${provider(r.provider)} · ${r.model}` : provider(r.provider) }))} />
        </Section>
        <Section icon={KeyRound} title={t('keys')}>
          {keys.length === 0 ? (
            <p className="text-muted-foreground">{t('noKeys')}</p>
          ) : (
            <Lines
              rows={keys.map((k) => ({
                key: k.provider,
                label: provider(k.provider),
                value: <Pill tone={k.set ? 'success' : 'warning'}>{t(k.set ? 'keySet' : 'keyMissing')}</Pill>,
              }))}
            />
          )}
        </Section>
        <Section icon={Sparkles} title={t('prompts')}>
          <Lines
            rows={(['stylist', 'clothingAnalysis', 'outfitRanking', 'outfitEngine', 'colorAnalysis'] as const).map((k) => ({
              key: k,
              label: t(`prompt.${k}`),
              value: <code className="text-sm">{promptVersions[k]}</code>,
            }))}
          />
        </Section>
        <Section icon={Clock} title={t('limits')}>
          <Lines
            rows={dailyLimits.map((l) => ({
              key: l.feature,
              label: AI_PART_LABELS[l.feature],
              // While payments are on (B11), both tiers' limits.
              value: l.premiumLimit === undefined ? t('limitValue', { limit: formatCount(l.limit) }) : t('limitTiers', { free: formatCount(l.limit), premium: formatCount(l.premiumLimit) }),
            }))}
          />
        </Section>
      </div>
    </Card>
  )
}

export function AiCentrePage() {
  const t = useTranslations('admin')
  const period = usePeriod()
  const superAdmin = useAdmin().role === 'super_admin'
  const { result, retry } = useAdminData<AdminAiCentre>(`/ai?period=${period}`, { remember: true })
  return (
    <AdminPage title={t('ai.title')} subtitle={tashkentDay(new Date())} withPeriod>
      {result.state === 'loading' && (
        <div aria-busy="true" className="flex flex-col gap-4">
          <p className="sr-only">{t('errors.loading')}</p>
          <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 wide:grid-cols-5">
            {[0, 1, 2, 3, 4].map((i) => (
              <Skeleton key={i} className="h-36 rounded-[20px]" />
            ))}
          </div>
          <Skeleton className="h-72 rounded-[20px]" />
        </div>
      )}
      {result.state === 'error' && <LoadError message={result.message} onRetry={retry} />}
      {result.state === 'ready' && (
        <>
          <Kpis c={result.data} />
          {/* Each table takes the full width: at 1280 and 1440 px its six columns fit without scrolling (beside the budget they would not). */}
          <Parts c={result.data} />
          <BudgetCard budget={result.data.budget} canChange={superAdmin} />
          <Models c={result.data} />
          <div className="grid grid-cols-1 gap-4 xl:grid-cols-2">
            <Speed c={result.data} />
            <ErrorCodes c={result.data} />
          </div>
          <Failures c={result.data} />
          <Settings c={result.data} />
        </>
      )}
    </AdminPage>
  )
}
