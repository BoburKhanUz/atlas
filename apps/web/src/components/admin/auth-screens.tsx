'use client'

import { useEffect, useState, useSyncExternalStore, type FormEvent, type ReactNode } from 'react'
import Link from 'next/link'
import { useRouter, useSearchParams } from 'next/navigation'
import { useTranslations } from 'next-intl'
import { AdminApiError, adminSend } from '@/lib/admin/api'
import { returnPath } from '@/lib/admin/return-path'
import type { AdminEnrolment, AdminMeResponse, AdminSignInStep } from '@/lib/admin/types'
import { QrCode } from './qr-code'
import { Field, FormError, PrimaryButton } from './ui'

/**
 * The panel's sign-in (docs/plan/B8.md: Kirish, stories 2–6) and the invite
 * page (decision D2). The Go admin API keeps the sign-in's state in its
 * HttpOnly cookie; these screens only show the step it answered.
 */

const messageOf = (e: unknown) => (e instanceof Error ? e.message : String(e))

/** The centred frame of the sign-in and invite pages. */
function AuthFrame({ title, intro, children }: { title: string; intro?: string; children: ReactNode }) {
  const t = useTranslations('admin.signIn')
  return (
    <main className="flex min-h-screen items-center justify-center bg-background px-4 py-10">
      <div className="surface-card w-full max-w-md p-6 sm:p-8">
        <p className="mb-6 flex items-center gap-2">
          <span className="text-2xl font-extrabold tracking-tight text-primary">Lookly</span>
          <span className="rounded-md bg-secondary px-2 py-0.5 text-sm font-semibold text-primary">{t('subtitle')}</span>
        </p>
        <h1 className="text-2xl font-bold tracking-tight">{title}</h1>
        {intro && <p className="mt-2 text-sm text-muted-foreground">{intro}</p>}
        <div className="mt-6">{children}</div>
      </div>
    </main>
  )
}

/** The 6-digit code as typed: spaces dropped; null when it is not six digits. */
function sixDigits(value: string): string | null {
  const code = value.replace(/\s+/g, '')
  return /^\d{6}$/.test(code) ? code : null
}

/** A code field: digits, the phone's one-time-code suggestion, six at most. */
function CodeField({ label, value, onChange }: { label: string; value: string; onChange: (v: string) => void }) {
  return (
    <Field
      label={label}
      name="code"
      inputMode="numeric"
      autoComplete="one-time-code"
      maxLength={7}
      required
      value={value}
      onChange={(e) => onChange(e.target.value)}
    />
  )
}

/** The text key in groups of four, easier to type into an authenticator. */
const grouped = (key: string) => key.replace(/(.{4})(?=.)/g, '$1 ')

/** Adding the authenticator: the QR code, the text key, the first code. */
function EnrolStep({ enrolment, busy, error, onConfirm }: { enrolment: AdminEnrolment; busy: boolean; error: string | null; onConfirm: (code: string) => void }) {
  const t = useTranslations('admin.enrol')
  const tErr = useTranslations('admin.errors')
  const [code, setCode] = useState('')
  const [local, setLocal] = useState<string | null>(null)
  function submit(e: FormEvent) {
    e.preventDefault()
    const six = sixDigits(code)
    if (!six) return setLocal(tErr('codeFormat'))
    setLocal(null)
    onConfirm(six)
  }
  return (
    <form onSubmit={submit} className="flex flex-col gap-5" noValidate>
      <ol className="list-decimal space-y-1 pl-5 text-sm text-muted-foreground">
        <li>{t('step1')}</li>
        <li>{t('step2')}</li>
        <li>{t('step3')}</li>
      </ol>
      <div className="flex justify-center rounded-xl border border-border bg-card p-3">
        <QrCode uri={enrolment.uri} label={t('qrLabel')} />
      </div>
      <div>
        <p className="text-sm font-medium">{t('keyLabel')}</p>
        <p data-testid="admin-enrolment-key" className="mt-1 select-all break-all rounded-lg bg-secondary px-3 py-2 font-mono text-sm tracking-wider">
          {grouped(enrolment.key)}
        </p>
      </div>
      <CodeField label={t('codeLabel')} value={code} onChange={setCode} />
      <FormError message={local ?? error} />
      <PrimaryButton type="submit" disabled={busy}>
        {t('confirm')}
      </PrimaryButton>
    </form>
  )
}

/** The code step and the enrolment step both end in POST /auth/code. */
async function confirmCode(code: string): Promise<AdminMeResponse> {
  return adminSend<AdminMeResponse>('POST', '/auth/code', { code })
}

type Step = { kind: 'password' } | { kind: 'code' } | { kind: 'enrol'; enrolment: AdminEnrolment }

export function SignInScreen() {
  const t = useTranslations('admin.signIn')
  const tEnrol = useTranslations('admin.enrol')
  const tErr = useTranslations('admin.errors')
  const router = useRouter()
  const params = useSearchParams()
  const ended = params.get('ended') === '1'
  const next = returnPath(params.get('next'))

  const [step, setStep] = useState<Step>({ kind: 'password' })
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [code, setCode] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  async function signIn(e: FormEvent) {
    e.preventDefault()
    setBusy(true)
    setError(null)
    try {
      const answer = await adminSend<AdminSignInStep>('POST', '/auth/login', { email: email.trim(), password })
      setPassword('')
      setStep(answer.step === 'enrol' && answer.enrolment ? { kind: 'enrol', enrolment: answer.enrolment } : { kind: 'code' })
    } catch (err) {
      setError(messageOf(err))
    } finally {
      setBusy(false)
    }
  }

  async function confirm(six: string) {
    setBusy(true)
    setError(null)
    try {
      await confirmCode(six)
      router.replace(next)
    } catch (err) {
      // A wrong code stays on the step; an ended sign-in (5 wrong codes, 5 minutes) starts over.
      if (err instanceof AdminApiError && err.status === 401) {
        setStep({ kind: 'password' })
        setCode('')
      }
      setError(messageOf(err))
      setBusy(false)
    }
  }

  // Back to the password step, for another account: the e-mail stays typed, the code goes.
  function startOver() {
    setStep({ kind: 'password' })
    setCode('')
    setError(null)
  }

  if (step.kind === 'enrol') {
    return (
      <AuthFrame title={tEnrol('title')} intro={tEnrol('intro')}>
        <EnrolStep enrolment={step.enrolment} busy={busy} error={error} onConfirm={confirm} />
      </AuthFrame>
    )
  }

  if (step.kind === 'code') {
    const submit = (e: FormEvent) => {
      e.preventDefault()
      const six = sixDigits(code)
      if (!six) return setError(tErr('codeFormat'))
      void confirm(six)
    }
    return (
      <AuthFrame title={t('codeTitle')} intro={t('codeHint')}>
        <form onSubmit={submit} className="flex flex-col gap-5" noValidate>
          <CodeField label={t('codeLabel')} value={code} onChange={setCode} />
          <FormError message={error} />
          <PrimaryButton type="submit" disabled={busy}>
            {t('confirm')}
          </PrimaryButton>
          <button type="button" onClick={startOver} disabled={busy} className="min-h-11 text-sm font-medium text-primary hover:underline disabled:opacity-60">
            {t('startOver')}
          </button>
        </form>
      </AuthFrame>
    )
  }

  return (
    <AuthFrame title={t('title')}>
      {ended && (
        <p role="status" className="mb-5 rounded-lg bg-warning-soft px-3 py-2 text-sm font-medium text-warning">
          {tErr('sessionEnded')}
        </p>
      )}
      <form onSubmit={signIn} className="flex flex-col gap-4">
        <Field label={t('email')} name="email" type="email" autoComplete="username" required value={email} onChange={(e) => setEmail(e.target.value)} />
        <Field label={t('password')} name="password" type="password" autoComplete="current-password" required value={password} onChange={(e) => setPassword(e.target.value)} />
        <FormError message={error} />
        <PrimaryButton type="submit" disabled={busy}>
          {t('submit')}
        </PrimaryButton>
      </form>
    </AuthFrame>
  )
}

/**
 * The address's fragment: read on the client (a server never sees a fragment) when the page opens, and again when only
 * the fragment changes (a re-sent link pasted into a tab already on this page).
 */
const opened: { hash: string | null } = { hash: null }
const openedHash = () => (opened.hash ??= window.location.hash)
function onFragment(notify: () => void) {
  const changed = () => {
    if (!window.location.hash) return
    opened.hash = window.location.hash
    notify()
  }
  window.addEventListener('hashchange', changed)
  return () => window.removeEventListener('hashchange', changed)
}

/** The token of the invite link, read from the fragment and then taken out of the address bar; undefined until the page runs in the browser. */
function useInviteToken(): string | null | undefined {
  const hash = useSyncExternalStore(onFragment, openedHash, () => undefined)
  useEffect(() => {
    if (window.location.hash) window.history.replaceState(null, '', window.location.pathname)
  }, [hash])
  useEffect(
    () => () => {
      opened.hash = null
    },
    [],
  )
  if (hash === undefined) return undefined
  return new URLSearchParams(hash.slice(1)).get('token') || null
}

/** The way out of an invite that cannot go on: an admin whose password is already set signs in from the sign-in page. */
function SignInLink() {
  const t = useTranslations('admin.invite')
  return (
    <Link href="/admin/login" className="mt-4 inline-flex min-h-11 items-center text-sm font-medium text-primary hover:underline">
      {t('toSignIn')}
    </Link>
  )
}

export function InviteScreen() {
  const token = useInviteToken()
  // A new link starts the page over.
  return <InviteSteps key={token ?? String(token)} token={token} />
}

function InviteSteps({ token }: { token: string | null | undefined }) {
  const t = useTranslations('admin.invite')
  const tEnrol = useTranslations('admin.enrol')
  const tErr = useTranslations('admin.errors')
  const router = useRouter()
  const [password, setPassword] = useState('')
  const [repeat, setRepeat] = useState('')
  const [enrolment, setEnrolment] = useState<AdminEnrolment | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [refused, setRefused] = useState(false)
  const [ended, setEnded] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  async function setNewPassword(e: FormEvent) {
    e.preventDefault()
    if (password !== repeat) return setError(tErr('passwordsDiffer'))
    setBusy(true)
    setError(null)
    setRefused(false)
    try {
      const answer = await adminSend<AdminSignInStep>('POST', '/auth/invite', { token, password })
      setPassword('')
      setRepeat('')
      setEnrolment(answer.enrolment ?? null)
    } catch (err) {
      setError(messageOf(err))
      // A used or expired link: the password may already be set.
      setRefused(err instanceof AdminApiError && err.status === 404)
    } finally {
      setBusy(false)
    }
  }

  async function confirm(six: string) {
    setBusy(true)
    setError(null)
    try {
      await confirmCode(six)
      router.replace('/admin')
    } catch (err) {
      // The sign-in this page started has ended (5 wrong codes, 5 minutes): the reason stays, with the way to sign in.
      if (err instanceof AdminApiError && err.status === 401) setEnded(messageOf(err))
      else setError(messageOf(err))
      setBusy(false)
    }
  }

  if (ended) {
    return (
      <AuthFrame title={tEnrol('title')}>
        <FormError message={ended} />
        <SignInLink />
      </AuthFrame>
    )
  }

  if (enrolment) {
    return (
      <AuthFrame title={tEnrol('title')} intro={tEnrol('intro')}>
        <EnrolStep enrolment={enrolment} busy={busy} error={error} onConfirm={confirm} />
      </AuthFrame>
    )
  }

  return (
    <AuthFrame title={t('title')} intro={token ? t('intro') : undefined}>
      {token === null && (
        <>
          <FormError message={tErr('inviteInvalid')} />
          <SignInLink />
        </>
      )}
      {token && (
        <form onSubmit={setNewPassword} className="flex flex-col gap-4">
          <Field label={t('password')} hint={t('rule')} name="new-password" type="password" autoComplete="new-password" required value={password} onChange={(e) => setPassword(e.target.value)} />
          <Field label={t('repeat')} name="repeat-password" type="password" autoComplete="new-password" required value={repeat} onChange={(e) => setRepeat(e.target.value)} />
          <FormError message={error} />
          <PrimaryButton type="submit" disabled={busy}>
            {t('submit')}
          </PrimaryButton>
        </form>
      )}
      {token && refused && <SignInLink />}
    </AuthFrame>
  )
}
