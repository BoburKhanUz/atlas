'use client'

import { useCallback, useEffect, useState, type FormEvent, type ReactNode } from 'react'
import { useTranslations } from 'next-intl'
import { BellRing, Bot, ExternalLink, KeyRound, Send } from 'lucide-react'
import { adminGet, adminSend, errorText } from '@/lib/admin/api'
import { tashkentDateTime } from '@/lib/admin/format'
import { botTrouble, NOTICE_SWITCHES, noticeLocked, noticeOn, noticesRequest, signInLocked, signInRequest, SIGN_IN_SWITCHES, type NoticeSwitch, type SignInSwitch } from '@/lib/admin/telegram'
import type { AdminTelegram, AdminTelegramBot, AdminTelegramTestLink, AdminTelegramWebhook } from '@/lib/admin/types'
import { Dialog } from './dialog'
import { Row, Switch } from './settings-fields'
import { Card, Field, FormDone, FormError, LoadError, Note, Notice, Pill, PrimaryButton, Skeleton } from './ui'
import { useAdminData } from './use-admin-data'

/**
 * Tizim sozlamalari → Telegram bot (docs/plan/TG-telegram-bot.md, ADR 0026). A Super Admin connects the bot with the
 * name and token BotFather gave, confirmed with the authenticator's code, sends a test message to their own chat,
 * replaces the token and disconnects the bot, offers signing in to the app through it (TG2) and chooses the messages it
 * sends to the users who linked their Telegram (TG3). An Admin sees the state only. The token goes to the server once and
 * never comes back; the page forgets it when the dialog closes.
 */

/** How often the page asks whether the test link was opened, and for how long the link works. */
const LINK_POLL_MS = 3_000
const LINK_LIFE_MS = 10 * 60_000

type Told = { tone: 'done' | 'refused'; text: string } | null

/** `sms`: whether signing in by SMS works now, which decides who the sign-in through the bot can let in. */
export function TelegramBot({ editable, sms }: { editable: boolean; sms: boolean }) {
  const { result, retry, update } = useAdminData<AdminTelegram>('/telegram')
  const t = useTranslations('admin')
  const show = useCallback((next: AdminTelegram) => update(() => next), [update])
  // What Telegram just said of the bot also decides whether the app is offered the sign-in. It changes the state shown
  // when it comes and never again: a state that comes later is newer than it.
  const asked = useCallback((working: boolean) => update((s) => ({ ...s, signIn: { ...s.signIn, working } })), [update])
  if (result.state === 'error') return <LoadError message={result.message} onRetry={retry} />
  if (result.state === 'loading')
    return (
      <div aria-busy="true">
        <p className="sr-only">{t('errors.loading')}</p>
        <Skeleton className="h-72 rounded-[20px]" />
      </div>
    )
  return <Ready state={result.data} editable={editable} sms={sms} onState={show} onAsked={asked} />
}

type ReadyProps = { state: AdminTelegram; editable: boolean; sms: boolean; onState: (next: AdminTelegram) => void; onAsked: (working: boolean) => void }

function Ready({ state, editable, sms, onState, onAsked }: ReadyProps) {
  const t = useTranslations('admin.settings.bot')
  const [dialog, setDialog] = useState<'connect' | 'disconnect' | null>(null)
  const [told, setTold] = useState<Told>(null)
  const { bot, available } = state
  const open = (which: 'connect' | 'disconnect') => {
    setTold(null)
    setDialog(which)
  }
  return (
    <div className="flex flex-col gap-4">
      <Notice notice={told} />
      <div className="grid grid-cols-1 items-start gap-4 xl:grid-cols-2">
        <Card title={t('title')} icon={Bot}>
          <div className="-mt-2">
            <Pill tone={bot ? 'success' : 'muted'}>{bot ? t('connected') : t('notConnected')}</Pill>
          </div>
          {bot ? <BotFacts key={bot.connectedAt} bot={bot} onAsked={onAsked} /> : <p className="text-[15px] text-muted-foreground">{t('intro')}</p>}
          {!available && <Note>{t('unavailable')}</Note>}
          {editable ? (
            <div className="flex flex-wrap gap-2">
              <PrimaryButton type="button" variant={bot ? 'outline' : 'default'} disabled={!available} onClick={() => open('connect')}>
                {bot ? t('replace') : t('connect')}
              </PrimaryButton>
              {bot && (
                <PrimaryButton type="button" variant="destructive" onClick={() => open('disconnect')}>
                  {t('disconnect')}
                </PrimaryButton>
              )}
            </div>
          ) : (
            <Note>{t('readOnly')}</Note>
          )}
        </Card>
        <SignInCard state={state} sms={sms} editable={editable} onState={onState} />
        <NoticesCard state={state} editable={editable} onState={onState} />
        {bot && editable && <TestCard key={bot.connectedAt} bot={bot} onState={onState} />}
      </div>
      {editable && (
        <>
          <ConnectDialog
            open={dialog === 'connect'}
            username={bot?.username ?? ''}
            title={bot ? t('replace') : t('connect')}
            onClose={() => setDialog(null)}
            onDone={(next) => {
              onState(next)
              setTold({ tone: 'done', text: t('doneConnected') })
            }}
          />
          <DisconnectDialog
            open={dialog === 'disconnect'}
            onClose={() => setDialog(null)}
            onDone={(next) => {
              onState(next)
              setTold({ tone: 'done', text: t('doneDisconnected') })
            }}
          />
        </>
      )}
    </div>
  )
}

function BotFacts({ bot, onAsked }: { bot: AdminTelegramBot; onAsked: (working: boolean) => void }) {
  const t = useTranslations('admin.settings.bot')
  const quiet = (text: string) => <span className="font-normal text-muted-foreground">{text}</span>
  return (
    <div>
      <dl className="flex flex-col">
        <Row label={t('bot')}>
          <span className="block sm:text-right">{bot.name}</span>
          <span className="block text-sm font-normal text-muted-foreground sm:text-right">@{bot.username}</span>
        </Row>
        <Row label={t('connectedAt')}>{tashkentDateTime(bot.connectedAt)}</Row>
        <Row label={t('lastUpdate')}>{bot.lastUpdateAt ? tashkentDateTime(bot.lastUpdateAt) : quiet(t('noUpdate'))}</Row>
      </dl>
      <Delivery lastUpdateAt={bot.lastUpdateAt} onAsked={onAsked} />
    </div>
  )
}

/** How Telegram sees the bot: asked from Telegram, so it comes after the rest of the card. */
function Delivery({ lastUpdateAt, onAsked }: { lastUpdateAt: string | null; onAsked: (working: boolean) => void }) {
  const t = useTranslations('admin.settings.bot')
  const { result, retry } = useAdminData<AdminTelegramWebhook>('/telegram/webhook')
  const working = result.state === 'ready' ? result.data.tokenValid && result.data.ours : null
  useEffect(() => {
    if (working !== null) onAsked(working)
  }, [working, onAsked])
  if (result.state === 'loading')
    return (
      <dl className="border-t border-border/70">
        <Row label={t('delivery')}>
          <span className="font-normal text-muted-foreground">{t('checking')}</span>
        </Row>
      </dl>
    )
  if (result.state === 'error') return <LoadError className="mt-3" message={result.message} onRetry={retry} />
  const w = result.data
  // Telegram keeps the last error: with nothing waiting, or an update that came since, it is an old one.
  const failing = w.pendingUpdates > 0 && w.lastErrorAt !== null && (lastUpdateAt === null || Date.parse(lastUpdateAt) < Date.parse(w.lastErrorAt))
  const trouble = !w.tokenValid ? t('tokenInvalid') : !w.ours ? t('elsewhere') : failing ? t('notDelivered') : null
  return (
    <dl className="border-t border-border/70">
      <Row label={t('delivery')}>{trouble ? <span className="text-destructive">{trouble}</span> : <span className="text-success">{t('deliveryOk')}</span>}</Row>
      {w.pendingUpdates > 0 && <Row label={t('pending')}>{w.pendingUpdates}</Row>}
      {w.lastErrorMessage && (
        <Row label={t('lastError')}>
          {w.lastErrorMessage}
          {w.lastErrorAt && <span className="block text-sm font-normal text-muted-foreground">{tashkentDateTime(w.lastErrorAt)}</span>}
        </Row>
      )}
    </dl>
  )
}

/**
 * Signing in to the app through the bot: a switch saved as soon as it is turned, and the iPhones' own. Turning the main
 * one off asks first, naming who can no longer sign in. Nothing is turned on while no bot is connected. While SMS does
 * not work it says who can come in all the same. Exported for its test.
 */
export function SignInCard({ state, sms, editable, onState }: { state: AdminTelegram; sms: boolean; editable: boolean; onState: (next: AdminTelegram) => void }) {
  const t = useTranslations('admin.settings')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState(false)
  const [asking, setAsking] = useState(false)
  const { signIn } = state
  const trouble = botTrouble(state)
  const label = { enabled: t('bot.signInEnabled'), ios: t('bot.signInIos') }
  const hint = { enabled: t('bot.signInEnabledHint'), ios: t('bot.signInIosHint') }
  const send = async (key: SignInSwitch, on: boolean) => {
    setBusy(true)
    setError(null)
    setDone(false)
    try {
      onState(await adminSend<AdminTelegram>('PUT', '/telegram/sign-in', signInRequest(signIn, key, on)))
      setDone(true)
    } catch (err) {
      setError(errorText(err))
    } finally {
      setBusy(false)
      setAsking(false)
    }
  }
  return (
    <Card title={t('bot.signInTitle')} icon={KeyRound}>
      <p className="text-[15px] text-muted-foreground">{t('bot.signInIntro')}</p>
      {trouble && <Note>{t(`bot.signIn${trouble}`)}</Note>}
      {!sms && <Note>{t('bot.signInNoSms')}</Note>}
      {editable ? (
        <div className="flex flex-col divide-y divide-border/70">
          {SIGN_IN_SWITCHES.map((key) => (
            <div key={key} className="py-2 first:pt-0">
              <Switch
                label={label[key]}
                hint={hint[key]}
                checked={signIn[key]}
                disabled={busy || signInLocked(state, key)}
                onChange={(on) => (key === 'enabled' && !on ? setAsking(true) : void send(key, on))}
              />
            </div>
          ))}
        </div>
      ) : (
        <dl>
          {SIGN_IN_SWITCHES.map((key) => (
            <Row key={key} label={label[key]}>
              {signIn[key] ? t('on') : t('off')}
            </Row>
          ))}
        </dl>
      )}
      <dl className="border-t border-border/70">
        <Row label={t('bot.signInLinked')}>{signIn.linkedAccounts}</Row>
      </dl>
      <FormError message={error} />
      <FormDone message={done ? t('saved') : null} />
      <Dialog open={asking} title={t('confirmTitle')} tone="danger" busy={busy} onClose={() => setAsking(false)}>
        <p className="text-[15px]">{t('bot.signInOff')}</p>
        <div className="flex flex-wrap justify-end gap-2">
          <PrimaryButton type="button" variant="outline" onClick={() => setAsking(false)} disabled={busy}>
            {t('cancel')}
          </PrimaryButton>
          <PrimaryButton type="button" variant="destructive" disabled={busy} onClick={() => void send('enabled', false)}>
            {t('confirmOff')}
          </PrimaryButton>
        </div>
      </Dialog>
    </Card>
  )
}

/**
 * The messages the bot sends to the users who linked their Telegram: the main switch, which also offers linking in the
 * app, and one for each kind. Each is saved as soon as it is turned. Exported for its test.
 */
export function NoticesCard({ state, editable, onState }: { state: AdminTelegram; editable: boolean; onState: (next: AdminTelegram) => void }) {
  const t = useTranslations('admin.settings')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState(false)
  const { notifications } = state
  const trouble = botTrouble(state)
  const send = async (key: NoticeSwitch, on: boolean) => {
    setBusy(true)
    setError(null)
    setDone(false)
    try {
      onState(await adminSend<AdminTelegram>('PUT', '/telegram/notifications', noticesRequest(notifications, key, on)))
      setDone(true)
    } catch (err) {
      setError(errorText(err))
    } finally {
      setBusy(false)
    }
  }
  return (
    <Card title={t('bot.notices.title')} icon={BellRing}>
      <p className="text-[15px] text-muted-foreground">{t('bot.notices.intro')}</p>
      {trouble && <Note>{t(`bot.notices.${trouble}`)}</Note>}
      {editable ? (
        <div className="flex flex-col divide-y divide-border/70">
          {NOTICE_SWITCHES.map((key) => (
            <div key={key} className="py-2 first:pt-0">
              <Switch
                label={t(`bot.notices.${key}`)}
                hint={t(`bot.notices.${key}Hint`)}
                checked={noticeOn(notifications, key)}
                disabled={busy || noticeLocked(state, key)}
                onChange={(on) => void send(key, on)}
              />
            </div>
          ))}
        </div>
      ) : (
        <dl>
          {NOTICE_SWITCHES.map((key) => (
            <Row key={key} label={t(`bot.notices.${key}`)}>
              {noticeOn(notifications, key) ? t('on') : t('off')}
            </Row>
          ))}
        </dl>
      )}
      <dl className="border-t border-border/70">
        <Row label={t('bot.notices.blocked')}>{notifications.blockedAccounts}</Row>
      </dl>
      <FormError message={error} />
      <FormDone message={done ? t('saved') : null} />
    </Card>
  )
}

function TestCard({ bot, onState }: { bot: AdminTelegramBot; onState: (next: AdminTelegram) => void }) {
  const t = useTranslations('admin.settings.bot')
  const [link, setLink] = useState<string | null>(null)
  const [busy, setBusy] = useState<'link' | 'message' | null>(null)
  const [told, setTold] = useState<Told>(null)

  // The link is opened in Telegram, away from this page: ask until it was used, for as long as it works.
  // A question that fails is asked again at the next turn.
  useEffect(() => {
    if (!link) return
    let alive = true
    const ask = async () => {
      try {
        const next = await adminGet<AdminTelegram>('/telegram')
        if (!alive || next.bot?.testLink) return
        setLink(null)
        onState(next)
      } catch {
        // the next turn asks again
      }
    }
    const every = setInterval(() => {
      if (document.visibilityState === 'visible') void ask()
    }, LINK_POLL_MS)
    const end = setTimeout(() => void ask().then(() => alive && setLink(null)), LINK_LIFE_MS)
    return () => {
      alive = false
      clearInterval(every)
      clearTimeout(end)
    }
  }, [link, onState])

  const run = async (what: 'link' | 'message', action: () => Promise<void>) => {
    setBusy(what)
    setTold(null)
    try {
      await action()
    } catch (err) {
      setTold({ tone: 'refused', text: errorText(err) })
    } finally {
      setBusy(null)
    }
  }
  const makeLink = () =>
    run('link', async () => {
      const { url } = await adminSend<AdminTelegramTestLink>('POST', '/telegram/test-link')
      setLink(url)
    })
  const send = () =>
    run('message', async () => {
      setLink(null)
      try {
        await adminSend('POST', '/telegram/test-message')
        setTold({ tone: 'done', text: t('doneTest') })
      } catch (err) {
        // A chat that blocked the bot is unlinked by the server: show what is there now.
        await adminGet<AdminTelegram>('/telegram').then(onState, () => undefined)
        throw err
      }
    })
  return (
    <Card title={t('testTitle')} icon={Send}>
      <p className="text-[15px] text-muted-foreground">{t('testIntro')}</p>
      <dl>
        <Row label={t('testChat')}>{bot.testChat ?? <span className="font-normal text-muted-foreground">{t('noTestChat')}</span>}</Row>
      </dl>
      {link && (
        <div className="flex flex-col items-start gap-2 rounded-xl bg-secondary px-4 py-3">
          <p className="text-[15px]">{t('linkHint')}</p>
          <a href={link} target="_blank" rel="noreferrer" className="inline-flex min-h-11 items-center gap-2 font-semibold text-primary underline-offset-4 hover:underline">
            <ExternalLink aria-hidden className="size-5" />
            {t('openLink')}
          </a>
        </div>
      )}
      <Notice notice={told} />
      <div className="flex flex-wrap gap-2">
        {bot.testChat !== null && (
          <PrimaryButton type="button" disabled={busy !== null} onClick={() => void send()}>
            {busy === 'message' ? t('sending') : t('sendTest')}
          </PrimaryButton>
        )}
        <PrimaryButton type="button" variant={bot.testChat === null ? 'default' : 'outline'} disabled={busy !== null} onClick={() => void makeLink()}>
          {bot.testChat === null ? t('makeLink') : t('changeChat')}
        </PrimaryButton>
      </div>
    </Card>
  )
}

/** A dialog's form that ends in the authenticator's code; its fields are gone when it closes (the token with them). */
function CodeForm({
  ready,
  busy,
  error,
  submitLabel,
  tone,
  onSubmit,
  onCancel,
  children,
}: {
  ready: boolean
  busy: boolean
  error: string | null
  submitLabel: string
  tone?: 'destructive'
  onSubmit: (code: string) => void
  onCancel: () => void
  children: ReactNode
}) {
  const t = useTranslations('admin.settings')
  const [code, setCode] = useState('')
  const submit = (e: FormEvent) => {
    e.preventDefault()
    onSubmit(code)
  }
  return (
    <form onSubmit={submit} className="flex flex-col gap-4">
      {children}
      <Field
        label={t('bot.code')}
        hint={t('bot.codeHint')}
        value={code}
        onChange={(e) => setCode(e.target.value.replace(/\D/g, '').slice(0, 6))}
        inputMode="numeric"
        autoComplete="one-time-code"
        maxLength={6}
      />
      <FormError message={error} />
      <div className="flex flex-wrap justify-end gap-2">
        <PrimaryButton type="button" variant="outline" onClick={onCancel} disabled={busy}>
          {t('cancel')}
        </PrimaryButton>
        <PrimaryButton type="submit" variant={tone ?? 'default'} disabled={!ready || code.length !== 6 || busy}>
          {submitLabel}
        </PrimaryButton>
      </div>
    </form>
  )
}

/** Sends a dialog's request: busy meanwhile, the refusal kept for the form, the new state given on success. */
function useSend(onClose: () => void, onDone: (next: AdminTelegram) => void) {
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const close = () => {
    setError(null)
    onClose()
  }
  const send = async (method: 'PUT' | 'POST', path: string, body: unknown) => {
    setBusy(true)
    setError(null)
    try {
      const next = await adminSend<AdminTelegram>(method, path, body)
      close()
      onDone(next)
    } catch (err) {
      setError(errorText(err))
    } finally {
      setBusy(false)
    }
  }
  return { busy, error, close, send }
}

type DialogProps = { open: boolean; onClose: () => void; onDone: (next: AdminTelegram) => void }

function ConnectDialog({ open, title, username, onClose, onDone }: DialogProps & { title: string; username: string }) {
  const { busy, error, close, send } = useSend(onClose, onDone)
  return (
    <Dialog open={open} title={title} busy={busy} onClose={close}>
      <ConnectForm label={title} username={username} busy={busy} error={error} onCancel={close} onSubmit={(body) => void send('PUT', '/telegram', body)} />
    </Dialog>
  )
}

function ConnectForm({
  label,
  username,
  busy,
  error,
  onCancel,
  onSubmit,
}: {
  label: string
  username: string
  busy: boolean
  error: string | null
  onCancel: () => void
  onSubmit: (body: { username: string; token: string; code: string }) => void
}) {
  const t = useTranslations('admin.settings.bot')
  const [name, setName] = useState(username && `@${username}`)
  const [token, setToken] = useState('')
  return (
    <CodeForm
      ready={name.trim() !== '' && token.trim() !== ''}
      busy={busy}
      error={error}
      submitLabel={busy ? t('connecting') : label}
      onCancel={onCancel}
      onSubmit={(code) => onSubmit({ username: name.trim(), token: token.trim(), code })}
    >
      <Field label={t('username')} hint={t('usernameHint')} value={name} onChange={(e) => setName(e.target.value)} autoComplete="off" autoCapitalize="none" spellCheck={false} maxLength={64} />
      <Field label={t('token')} hint={t('tokenHint')} type="password" value={token} onChange={(e) => setToken(e.target.value)} autoComplete="new-password" spellCheck={false} maxLength={200} />
    </CodeForm>
  )
}

function DisconnectDialog({ open, onClose, onDone }: DialogProps) {
  const t = useTranslations('admin.settings.bot')
  const { busy, error, close, send } = useSend(onClose, onDone)
  return (
    <Dialog open={open} title={t('disconnect')} tone="danger" busy={busy} onClose={close}>
      <CodeForm
        ready
        busy={busy}
        error={error}
        tone="destructive"
        submitLabel={busy ? t('disconnecting') : t('disconnect')}
        onCancel={close}
        onSubmit={(code) => void send('POST', '/telegram/disconnect', { code })}
      >
        <p className="rounded-xl bg-destructive-soft px-3 py-2.5 text-[15px] font-medium text-destructive">{t('disconnectIntro')}</p>
      </CodeForm>
    </Dialog>
  )
}
