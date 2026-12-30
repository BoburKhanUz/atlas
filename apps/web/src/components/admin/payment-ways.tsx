'use client'

import { useState } from 'react'
import { useTranslations } from 'next-intl'
import { BadgeCheck } from 'lucide-react'
import { tashkentDate } from '@/lib/admin/format'
import { WAY_FIELDS, WAY_NAMES, WAYS, callbackAddresses, connectBody } from '@/lib/admin/payment-ways'
import type { AdminPayments, AdminPaymentsResponse, AdminPaymentWay, PaymentWay } from '@/lib/admin/types'
import { CodeForm, useSend, type CodeDialogProps } from './code-form'
import { Dialog } from './dialog'
import { Card, Field, Note, Pill, PrimaryButton } from './ui'

/**
 * Obuna va to‘lovlar → To‘lov usullari (docs/plan/PX-payment-keys.md). A Super Admin connects Click, Payme and PayX with
 * the keys of their cabinets, confirmed with the authenticator's code, replaces the keys and disconnects a way; an
 * Admin sees the state only. Connecting a way never turns payments on. The keys go to the server once and never come
 * back; the page forgets them when the dialog closes. The stores' keys are the server's own.
 */

type Asked = { kind: 'connect' | 'disconnect'; way: PaymentWay } | null
type Props = { payments: AdminPayments; editable: boolean; onSaved: (p: AdminPayments, text: string) => void }

function wayPill({ source, ready, test }: AdminPaymentWay): { tone: 'success' | 'warning' | 'danger' | 'muted'; text: 'connected' | 'connectedTest' | 'broken' | 'noKeys' } {
  if (source === 'none') return { tone: 'muted', text: 'noKeys' }
  if (!ready) return { tone: 'danger', text: 'broken' }
  return test ? { tone: 'warning', text: 'connectedTest' } : { tone: 'success', text: 'connected' }
}

export function PaymentWaysCard({ payments, editable, onSaved }: Props) {
  const t = useTranslations('admin.payments')
  const [asked, setAsked] = useState<Asked>(null)
  const dialogProps = (kind: 'connect' | 'disconnect', way: PaymentWay): CodeDialogProps<AdminPaymentsResponse> => ({
    open: asked?.kind === kind && asked.way === way,
    onClose: () => setAsked(null),
    onDone: (next) => onSaved(next.payments, t(kind === 'connect' ? 'ways.doneConnected' : 'ways.doneDisconnected', { way: WAY_NAMES[way] })),
  })
  return (
    <Card title={t('providersTitle')} icon={BadgeCheck}>
      <ul className="flex flex-col">
        {WAYS.map((way) => {
          const state = payments.keys[way]
          const pill = wayPill(state)
          const here = state.source === 'panel'
          return (
            <li key={way} aria-label={WAY_NAMES[way]} className="flex flex-col gap-2 border-b border-border/70 py-3">
              <div className="flex flex-wrap items-center justify-between gap-x-4 gap-y-1">
                <span className="font-semibold">{WAY_NAMES[way]}</span>
                <Pill tone={pill.tone}>{t(pill.text)}</Pill>
              </div>
              {state.connectedAt && <p className="text-sm text-muted-foreground">{t('ways.connectedAt', { date: tashkentDate(state.connectedAt) })}</p>}
              {state.source === 'server' && <p className="text-sm text-muted-foreground">{t('ways.fromServer')}</p>}
              {here && !state.ready && <p className="text-sm text-muted-foreground">{t('ways.lostKey')}</p>}
              {!state.connectable && <p className="text-sm text-muted-foreground">{t('ways.notHere', { way: WAY_NAMES[way] })}</p>}
              {editable && (state.connectable || here) && (
                <div className="flex flex-wrap gap-2">
                  {state.connectable && (
                    <PrimaryButton type="button" variant="outline" aria-label={t(here ? 'ways.replaceOf' : 'ways.connectOf', { way: WAY_NAMES[way] })} onClick={() => setAsked({ kind: 'connect', way })}>
                      {t(here ? 'ways.replace' : 'ways.connect')}
                    </PrimaryButton>
                  )}
                  {here && (
                    <PrimaryButton type="button" variant="destructive" aria-label={t('ways.disconnectOf', { way: WAY_NAMES[way] })} onClick={() => setAsked({ kind: 'disconnect', way })}>
                      {t('ways.disconnect')}
                    </PrimaryButton>
                  )}
                </div>
              )}
            </li>
          )
        })}
        {(['googlePlay', 'appStore'] as const).map((store) => (
          <li key={store} className="flex flex-wrap items-center justify-between gap-x-4 gap-y-1 border-b border-border/70 py-3 last:border-0">
            <span className="font-semibold">{store === 'googlePlay' ? 'Google Play' : 'App Store'}</span>
            <Pill tone={payments.providers[store] ? 'success' : 'muted'}>{payments.providers[store] ? t('connected') : t('noKeys')}</Pill>
          </li>
        ))}
      </ul>
      <Note>{t('providersNote')}</Note>
      {!editable && <Note>{t('ways.readOnly')}</Note>}
      {editable &&
        WAYS.map((way) => (
          <div key={way} className="contents">
            <ConnectDialog way={way} replaces={payments.keys[way].source === 'panel'} inUse={payments.keys[way].source !== 'none'} {...dialogProps('connect', way)} />
            <DisconnectDialog way={way} {...dialogProps('disconnect', way)} />
          </div>
        ))}
    </Card>
  )
}

type WayDialog = CodeDialogProps<AdminPaymentsResponse> & { way: PaymentWay }

/** replaces: the panel's keys are changed; inUse: some keys, the panel's or the server's, work now. */
function ConnectDialog({ open, way, replaces, inUse, onClose, onDone }: WayDialog & { replaces: boolean; inUse: boolean }) {
  const t = useTranslations('admin.payments.ways')
  const { busy, error, close, send } = useSend(onClose, onDone)
  const title = t(replaces ? 'replaceOf' : 'connectOf', { way: WAY_NAMES[way] })
  return (
    <Dialog open={open} title={title} busy={busy} onClose={close}>
      <ConnectForm way={way} replaces={replaces} inUse={inUse} busy={busy} error={error} onCancel={close} onSubmit={(body) => void send('PUT', `/payments/keys/${way}`, body)} />
    </Dialog>
  )
}

function ConnectForm({
  way,
  replaces,
  inUse,
  busy,
  error,
  onCancel,
  onSubmit,
}: {
  way: PaymentWay
  replaces: boolean
  inUse: boolean
  busy: boolean
  error: string | null
  onCancel: () => void
  onSubmit: (body: Record<string, string>) => void
}) {
  const t = useTranslations('admin.payments.ways')
  const [typed, setTyped] = useState<Record<string, string>>({})
  const body = connectBody(way, typed)
  return (
    <CodeForm ready={body !== null} busy={busy} error={error} submitLabel={t(busy ? 'connecting' : replaces ? 'replace' : 'connect')} onCancel={onCancel} onSubmit={(code) => body && onSubmit({ ...body, code })}>
      <p className="text-[15px] text-muted-foreground">{t(`intro.${way}`)}</p>
      {inUse && <p className="rounded-xl bg-warning-soft px-3 py-2.5 text-[15px] text-warning">{t('replaceIntro')}</p>}
      {WAY_FIELDS[way].map(({ name, secret, text }) => (
        <Field
          key={name}
          label={t(`fields.${text}`)}
          hint={t(`hints.${text}`)}
          type={secret ? 'password' : 'text'}
          autoComplete={secret ? 'new-password' : 'off'}
          spellCheck={false}
          value={typed[name] ?? ''}
          onChange={(e) => setTyped((now) => ({ ...now, [name]: e.target.value }))}
        />
      ))}
      <div className="flex flex-col gap-1.5 rounded-xl bg-secondary/60 px-3 py-2.5 text-sm">
        <p>{t(`address.${way}`)}</p>
        {callbackAddresses(way, window.location.origin).map((address) => (
          <code key={address} className="select-all font-semibold [overflow-wrap:anywhere]">
            {address}
          </code>
        ))}
      </div>
    </CodeForm>
  )
}

function DisconnectDialog({ open, way, onClose, onDone }: WayDialog) {
  const t = useTranslations('admin.payments.ways')
  const { busy, error, close, send } = useSend(onClose, onDone)
  return (
    <Dialog open={open} title={t('disconnectOf', { way: WAY_NAMES[way] })} tone="danger" busy={busy} onClose={close}>
      <CodeForm ready busy={busy} error={error} tone="destructive" submitLabel={t(busy ? 'disconnecting' : 'disconnect')} onCancel={close} onSubmit={(code) => void send('POST', '/payments/keys/disconnect', { provider: way, code })}>
        <p className="rounded-xl bg-destructive-soft px-3 py-2.5 text-[15px] font-medium text-destructive">{t('disconnectIntro')}</p>
      </CodeForm>
    </Dialog>
  )
}
