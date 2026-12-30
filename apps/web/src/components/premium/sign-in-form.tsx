'use client'

import { useEffect, useState, type FormEvent, type ReactNode } from 'react'
import { useTranslations } from 'next-intl'
import { Button } from '@/components/ui/button'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import { ApiError } from '@/lib/api-client'
import { formatPhone, normalizeUzPhone } from '@/lib/format'
import { requestCode, signIn, signInWays, verifyCode, type CodeWay, type SentCode, type SignInWay } from '@/lib/premium'

/**
 * The website's sign-in, as the app's (docs/plan/AU-one-sign-in.md): the phone number or the e-mail address, then the
 * code sent to it, for the ways the server has on now; the password for the accounts that still have one.
 */

export function Alert({ children }: { children: ReactNode }) {
  return (
    <p role="alert" className="rounded-lg border border-destructive/20 bg-destructive/5 px-3 py-2 text-sm text-destructive">
      {children}
    </p>
  )
}

/** Runs a form's call: busy meanwhile, the refusal's words kept for the form. */
function useCall() {
  const tErrors = useTranslations('errors')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const call = async (action: () => Promise<void>) => {
    if (busy) return
    setBusy(true)
    setError(null)
    try {
      await action()
    } catch (err) {
      setError(err instanceof ApiError ? err.message : tErrors('network'))
    }
    setBusy(false)
  }
  return { busy, error, call }
}

const link = 'inline-flex min-h-11 items-center self-start text-sm font-semibold text-primary hover:underline disabled:text-muted-foreground disabled:no-underline'

export function SignInForm({ onSignedIn }: { onSignedIn: () => void }) {
  const t = useTranslations('premium')
  const [ways, setWays] = useState<SignInWay[] | null>(null)
  const [way, setWay] = useState<SignInWay>('password')
  // Once the visitor chose another way, its first field has the focus: the button pressed is gone.
  const [chosen, setChosen] = useState(false)
  useEffect(() => {
    let alive = true
    void signInWays().then((on) => {
      if (!alive) return
      setWays(on)
      setWay(on[0])
    })
    return () => {
      alive = false
    }
  }, [])
  return (
    <section aria-labelledby="sign-in-title" className="surface-card flex flex-col gap-4 p-6">
      <h2 id="sign-in-title" className="text-xl font-bold">
        {t('signInTitle')}
      </h2>
      {ways === null ? (
        <p role="status" className="text-muted-foreground">
          {t('loading')}
        </p>
      ) : (
        <>
          {way === 'password' ? <PasswordForm focus={chosen} onSignedIn={onSignedIn} /> : <CodeSignIn key={way} way={way} focus={chosen} onSignedIn={onSignedIn} />}
          <div className="flex flex-col">
            {ways
              .filter((other) => other !== way)
              .map((other) => (
                <button
                  key={other}
                  type="button"
                  className={link}
                  onClick={() => {
                    setChosen(true)
                    setWay(other)
                  }}
                >
                  {t(`with.${other}`)}
                </button>
              ))}
          </div>
          {!ways.includes('phone') && <p className="text-sm text-muted-foreground">{t('phoneNote')}</p>}
        </>
      )}
    </section>
  )
}

function PasswordForm({ focus, onSignedIn }: { focus: boolean; onSignedIn: () => void }) {
  const t = useTranslations('premium')
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const { busy, error, call } = useCall()
  const submit = (e: FormEvent) => {
    e.preventDefault()
    void call(async () => {
      await signIn(email.trim(), password)
      onSignedIn()
    })
  }
  return (
    <>
      <p className="text-sm text-muted-foreground">{t('signInText')}</p>
      <form onSubmit={submit} className="flex flex-col gap-4">
        <div className="flex flex-col gap-1.5">
          <Label htmlFor="premium-email">{t('email')}</Label>
          <Input id="premium-email" type="email" autoComplete="email" autoFocus={focus} required value={email} onChange={(e) => setEmail(e.target.value)} />
        </div>
        <div className="flex flex-col gap-1.5">
          <Label htmlFor="premium-password">{t('password')}</Label>
          <Input id="premium-password" type="password" autoComplete="current-password" required value={password} onChange={(e) => setPassword(e.target.value)} />
        </div>
        {error && <Alert>{error}</Alert>}
        <Button type="submit" className="h-11" disabled={busy}>
          {busy ? t('busy') : t('signIn')}
        </Button>
      </form>
    </>
  )
}

function CodeSignIn({ way, focus, onSignedIn }: { way: CodeWay; focus: boolean; onSignedIn: () => void }) {
  const t = useTranslations('premium')
  const [typed, setTyped] = useState('')
  const [sent, setSent] = useState<SentCode | null>(null)
  const [back, setBack] = useState(false)
  const { busy, error, call } = useCall()
  const phone = way === 'phone'
  const to = phone ? normalizeUzPhone(typed) : typed.trim() || null
  const submit = (e: FormEvent) => {
    e.preventDefault()
    if (to !== null) void call(async () => setSent(await requestCode(way, to)))
  }
  const other = () => {
    setBack(true)
    setSent(null)
  }
  if (sent) return <CodeStep way={way} sent={sent} onSent={setSent} onOther={other} onSignedIn={onSignedIn} />
  return (
    <>
      <p className="text-sm text-muted-foreground">{t(phone ? 'signInPhoneText' : 'signInEmailText')}</p>
      <form onSubmit={submit} className="flex flex-col gap-4">
        <div className="flex flex-col gap-1.5">
          <Label htmlFor="premium-to">{t(phone ? 'phone' : 'email')}</Label>
          <Input
            id="premium-to"
            type={phone ? 'tel' : 'email'}
            autoComplete={phone ? 'tel' : 'email'}
            autoFocus={focus || back}
            required
            maxLength={phone ? 32 : 255}
            aria-describedby={phone ? 'premium-to-hint' : undefined}
            value={typed}
            onChange={(e) => setTyped(e.target.value)}
          />
          {phone && (
            <p id="premium-to-hint" className="text-sm text-muted-foreground">
              {t('phoneHint')}
            </p>
          )}
        </div>
        {error && <Alert>{error}</Alert>}
        <Button type="submit" className="h-11" disabled={busy || to === null}>
          {busy ? t('busy') : t('getCode')}
        </Button>
      </form>
    </>
  )
}

function CodeStep({ way, sent, onSent, onOther, onSignedIn }: { way: CodeWay; sent: SentCode; onSent: (next: SentCode) => void; onOther: () => void; onSignedIn: () => void }) {
  const t = useTranslations('premium')
  const [code, setCode] = useState('')
  const [left, setLeft] = useState(sent.resendAfterSeconds)
  const { busy, error, call } = useCall()
  useEffect(() => {
    const until = Date.now() + sent.resendAfterSeconds * 1000
    const tick = () => setLeft(Math.max(0, Math.ceil((until - Date.now()) / 1000)))
    tick()
    const timer = setInterval(tick, 1000)
    return () => clearInterval(timer)
  }, [sent])
  const submit = (e: FormEvent) => {
    e.preventDefault()
    void call(async () => {
      await verifyCode(way, sent.to, code)
      onSignedIn()
    })
  }
  return (
    <>
      <p role="status" className="text-sm text-muted-foreground">
        {t('codeSent', { to: way === 'phone' ? formatPhone(sent.to) : sent.to })}
      </p>
      <form onSubmit={submit} className="flex flex-col gap-4">
        <div className="flex flex-col gap-1.5">
          <Label htmlFor="premium-code">{t('code')}</Label>
          <Input
            id="premium-code"
            inputMode="numeric"
            autoComplete="one-time-code"
            autoFocus
            required
            value={code}
            onChange={(e) => setCode(e.target.value.replace(/\D/g, '').slice(0, 6))}
          />
        </div>
        {error && <Alert>{error}</Alert>}
        <Button type="submit" className="h-11" disabled={busy || code.length !== 6}>
          {busy ? t('busy') : t('signIn')}
        </Button>
      </form>
      <div className="flex flex-wrap gap-x-6">
        <button
          type="button"
          className={link}
          disabled={busy || left > 0}
          onClick={() =>
            void call(async () => {
              setCode('')
              onSent(await requestCode(way, sent.to))
            })
          }
        >
          {left > 0 ? t('resendIn', { seconds: left }) : t('resend')}
        </button>
        <button type="button" className={link} disabled={busy} onClick={onOther}>
          {t(way === 'phone' ? 'otherPhone' : 'otherEmail')}
        </button>
      </div>
    </>
  )
}
