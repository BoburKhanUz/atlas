'use client'

import { useCallback, useEffect, useRef, useState, type FormEvent } from 'react'
import { useTranslations } from 'next-intl'
import { KeyRound, MessageSquare, Send } from 'lucide-react'
import { adminSend, errorText } from '@/lib/admin/api'
import { formatPhone, normalizeUzPhone, tashkentDateTime } from '@/lib/admin/format'
import { SMS_PER_DAY_SUGGESTED, smsPerDay } from '@/lib/admin/sms'
import type { AdminFeatureSettings, AdminSettings, AdminSms } from '@/lib/admin/types'
import { CodeForm, useSend, type CodeDialogProps } from './code-form'
import { Dialog } from './dialog'
import { FeatureSwitches } from './feature-switches'
import { Row } from './settings-fields'
import { Card, Field, LoadError, Note, Notice, Pill, PrimaryButton, Skeleton } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * Tizim sozlamalari → SMS xizmati (docs/plan/SP-sms-panel.md). A Super Admin connects the SMS gateway with the key of
 * its cabinet, confirmed with the authenticator's code, sets the most SMS a day, sends a test SMS, replaces the key and
 * disconnects it, and turns signing in by SMS on and off (the same switch as on Tezkor boshqaruv). An Admin sees the
 * state only. The key goes to the server once and never comes back; the page forgets it when the dialog closes.
 */

type Told = { tone: 'done' | 'refused'; text: string } | null
type Which = 'connect' | 'limit' | 'disconnect'
type Props = { features: AdminFeatureSettings; editable: boolean; onSaved: (parts: Partial<AdminSettings>) => void }

export function SmsGateway(props: Props) {
  const { result, retry, update } = useAdminData<AdminSms>('/sms')
  const t = useTranslations('admin')
  const show = useCallback((next: AdminSms) => update(() => next), [update])
  if (result.state === 'error') return <LoadError message={result.message} onRetry={retry} />
  if (result.state === 'loading')
    return (
      <div aria-busy="true">
        <p className="sr-only">{t('errors.loading')}</p>
        <Skeleton className="h-72 rounded-[20px]" />
      </div>
    )
  return <SmsCards {...props} state={result.data} onState={show} />
}

/** Exported for its test. */
export function SmsCards({ state, features, editable, onSaved, onState }: Props & { state: AdminSms; onState: (next: AdminSms) => void }) {
  const t = useTranslations('admin.settings.sms')
  const [dialog, setDialog] = useState<Which | null>(null)
  const [told, setTold] = useState<Told>(null)
  const { source, ready, perDay, connectedAt } = state
  const here = source === 'panel'

  // Whether SMS can be sent also decides what the sign-in switch, here and on Tezkor boshqaruv, says of itself.
  const latest = useRef({ features, onSaved })
  useEffect(() => {
    latest.current = { features, onSaved }
  })
  useEffect(() => {
    const now = latest.current
    if (now.features.serverSms !== ready) now.onSaved({ features: { ...now.features, serverSms: ready } })
  }, [ready])

  const open = (which: Which) => {
    setTold(null)
    setDialog(which)
  }
  const dialogProps = (which: Which, done: string): CodeDialogProps<AdminSms> => ({
    open: dialog === which,
    onClose: () => setDialog(null),
    onDone: (next) => {
      onState(next)
      setTold({ tone: 'done', text: done })
    },
  })
  return (
    <div className="flex flex-col gap-4">
      <Notice notice={told} />
      <div className="grid grid-cols-1 items-start gap-4 xl:grid-cols-2">
        <Card title={t('title')} icon={MessageSquare}>
          <div className="-mt-2">
            <Pill tone={ready ? 'success' : source === 'none' ? 'muted' : 'danger'}>{ready ? t('connected') : source === 'none' ? t('notConnected') : t('broken')}</Pill>
          </div>
          {source === 'none' ? (
            <p className="text-[15px] text-muted-foreground">{t('intro')}</p>
          ) : (
            <dl className="flex flex-col">
              <Row label={t('source')}>{here ? 'sms.onlinegroup.uz' : t('fromServer')}</Row>
              {connectedAt && <Row label={t('connectedAt')}>{tashkentDateTime(connectedAt)}</Row>}
              {perDay !== null && <Row label={t('perDay')}>{t('perDayValue', { count: perDay })}</Row>}
            </dl>
          )}
          {here && !ready && <Note>{t('lostKey')}</Note>}
          {source === 'server' && <Note>{t('serverNote')}</Note>}
          {editable ? (
            <div className="flex flex-wrap gap-2">
              <PrimaryButton type="button" variant={here ? 'outline' : 'default'} onClick={() => open('connect')}>
                {here ? t('replace') : t('connect')}
              </PrimaryButton>
              {here && (
                <>
                  <PrimaryButton type="button" variant="outline" onClick={() => open('limit')}>
                    {t('changeLimit')}
                  </PrimaryButton>
                  <PrimaryButton type="button" variant="destructive" onClick={() => open('disconnect')}>
                    {t('disconnect')}
                  </PrimaryButton>
                </>
              )}
            </div>
          ) : (
            <Note>{t('readOnly')}</Note>
          )}
        </Card>
        <Card title={t('signInTitle')} icon={KeyRound}>
          <FeatureSwitches features={features} editable={editable} onSaved={onSaved} only={['smsSignIn']} />
        </Card>
        {ready && editable && <TestCard />}
      </div>
      {editable && (
        <>
          <GatewayDialog {...dialogProps('connect', t('doneConnected'))} title={here ? t('replace') : t('connect')} withKey perDay={here && perDay !== null ? perDay : SMS_PER_DAY_SUGGESTED} />
          <GatewayDialog {...dialogProps('limit', t('doneLimit'))} title={t('changeLimit')} withKey={false} perDay={perDay ?? SMS_PER_DAY_SUGGESTED} />
          <DisconnectDialog {...dialogProps('disconnect', t('doneDisconnected'))} />
        </>
      )}
    </div>
  )
}

/** One real SMS to a number of the admin's choice, whether signing in by SMS is on or not. */
function TestCard() {
  const t = useTranslations('admin.settings.sms')
  const [phone, setPhone] = useState('')
  const [busy, setBusy] = useState(false)
  const [told, setTold] = useState<Told>(null)
  const number = normalizeUzPhone(phone)
  const send = async (e: FormEvent) => {
    e.preventDefault()
    if (number === null) return
    setBusy(true)
    setTold(null)
    try {
      await adminSend('POST', '/sms/test-message', { phone: number })
      setTold({ tone: 'done', text: t('doneTest', { phone: formatPhone(number) }) })
    } catch (err) {
      setTold({ tone: 'refused', text: errorText(err) })
    } finally {
      setBusy(false)
    }
  }
  return (
    <Card title={t('testTitle')} icon={Send}>
      <p className="text-[15px] text-muted-foreground">{t('testIntro')}</p>
      <form onSubmit={(e) => void send(e)} className="flex flex-col gap-4">
        <Field label={t('phone')} hint={t('phoneHint')} type="tel" inputMode="tel" autoComplete="off" maxLength={32} value={phone} onChange={(e) => setPhone(e.target.value)} />
        <Notice notice={told} />
        <div>
          <PrimaryButton type="submit" disabled={number === null || busy}>
            {busy ? t('sending') : t('sendTest')}
          </PrimaryButton>
        </div>
      </form>
    </Card>
  )
}

type GatewayFormProps = { withKey: boolean; perDay: number }

/** Connecting with a key and a limit, or (withKey off) changing the limit alone. */
function GatewayDialog({ open, title, withKey, perDay, onClose, onDone }: CodeDialogProps<AdminSms> & GatewayFormProps & { title: string }) {
  const { busy, error, close, send } = useSend(onClose, onDone)
  return (
    <Dialog open={open} title={title} busy={busy} onClose={close}>
      <GatewayForm label={withKey ? title : null} withKey={withKey} perDay={perDay} busy={busy} error={error} onCancel={close} onSubmit={(body) => void send('PUT', '/sms', body)} />
    </Dialog>
  )
}

function GatewayForm({
  label,
  withKey,
  perDay,
  busy,
  error,
  onCancel,
  onSubmit,
}: GatewayFormProps & { label: string | null; busy: boolean; error: string | null; onCancel: () => void; onSubmit: (body: { key?: string; perDay: number; code: string }) => void }) {
  const t = useTranslations('admin.settings')
  const [key, setKey] = useState('')
  const [limit, setLimit] = useState(String(perDay))
  const count = smsPerDay(limit)
  return (
    <CodeForm
      ready={count !== null && (!withKey || key.trim() !== '')}
      busy={busy}
      error={error}
      submitLabel={busy ? t('saving') : (label ?? t('save'))}
      onCancel={onCancel}
      onSubmit={(code) => count !== null && onSubmit({ ...(withKey ? { key: key.trim() } : {}), perDay: count, code })}
    >
      {withKey && <Field label={t('sms.key')} hint={t('sms.keyHint')} type="password" value={key} onChange={(e) => setKey(e.target.value)} autoComplete="new-password" spellCheck={false} maxLength={200} />}
      <Field label={t('sms.perDay')} hint={t('sms.perDayHint')} inputMode="numeric" autoComplete="off" maxLength={7} value={limit} onChange={(e) => setLimit(e.target.value.replace(/\D/g, ''))} />
    </CodeForm>
  )
}

function DisconnectDialog({ open, onClose, onDone }: CodeDialogProps<AdminSms>) {
  const t = useTranslations('admin.settings.sms')
  const { busy, error, close, send } = useSend(onClose, onDone)
  return (
    <Dialog open={open} title={t('disconnect')} tone="danger" busy={busy} onClose={close}>
      <CodeForm ready busy={busy} error={error} tone="destructive" submitLabel={busy ? t('disconnecting') : t('disconnect')} onCancel={close} onSubmit={(code) => void send('POST', '/sms/disconnect', { code })}>
        <p className="rounded-xl bg-destructive-soft px-3 py-2.5 text-[15px] font-medium text-destructive">{t('disconnectIntro')}</p>
      </CodeForm>
    </Dialog>
  )
}
