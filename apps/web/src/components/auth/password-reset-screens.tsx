'use client'

import { useState } from 'react'
import { useSearchParams } from 'next/navigation'
import { useLocale, useTranslations } from 'next-intl'
import { Button } from '@/components/ui/button'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import { defaultLocale, isAppLocale, type AppLocale } from '@/i18n/config'
import { ApiError, postJson } from '@/lib/api-client'
import { isAcceptableNewPassword, MIN_NEW_PASSWORD } from '@/lib/new-password'
import { routes } from '@/lib/routes'

function Card({ title, description, children }: { title: string; description?: string; children: React.ReactNode }) {
  return (
    <div className="min-h-screen bg-background flex flex-col">
      <main className="flex-1 flex flex-col items-center justify-center px-6 py-12 max-w-md mx-auto w-full">
        <div className="surface-card p-6 w-full">
          <h1 className="display-md text-foreground mb-2">{title}</h1>
          {description && <p className="text-sm text-muted-foreground leading-relaxed mb-6">{description}</p>}
          {children}
        </div>
      </main>
    </div>
  )
}

function Notice({ tone, children }: { tone: 'error' | 'success'; children: React.ReactNode }) {
  const style =
    tone === 'error'
      ? 'text-destructive bg-destructive/5 border-destructive/20'
      : 'text-foreground bg-primary/5 border-primary/20'
  return (
    <div role={tone === 'error' ? 'alert' : 'status'} className={`text-sm border rounded-lg px-3 py-2 ${style}`}>
      {children}
    </div>
  )
}

/**
 * The link home: a full page load, not a client-side navigation, because
 * without `lang` the home page is Uzbek, and a client-side navigation would keep
 * the root layout (its `<html lang>` and messages) in this page's language.
 */
function HomeLink({ className, children }: { className: string; children: React.ReactNode }) {
  return (
    <a href={routes.home()} className={className}>
      {children}
    </a>
  )
}

/**
 * /reset-password?token=…[&lang=en|ru]: the page an e-mailed link opens; sets
 * a new password. It speaks the link's language (src/i18n/config.ts) and asks
 * the server for it. The Go server signs every session of the account out;
 * the user signs in again in the phone app.
 */
export function ResetPasswordScreen() {
  const current = useLocale()
  const locale: AppLocale = isAppLocale(current) ? current : defaultLocale
  const t = useTranslations('passwordReset')
  const tAuth = useTranslations('auth')
  const tErrors = useTranslations('errors')
  const token = useSearchParams().get('token')
  const [password, setPassword] = useState('')
  const [confirm, setConfirm] = useState('')
  const [busy, setBusy] = useState(false)
  const [done, setDone] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [invalid, setInvalid] = useState(!token)

  async function submit(e: React.FormEvent) {
    e.preventDefault()
    if (busy || !token) return
    setError(null)
    const problem = !isAcceptableNewPassword(password) ? t('weakPassword') : password !== confirm ? t('mismatch') : null
    if (problem) {
      setError(problem)
      return
    }
    setBusy(true)
    try {
      await postJson('/api/v1/auth/password/reset', { token, password }, locale)
      // The link is spent: keep it out of the history (its language stays).
      window.history.replaceState(null, '', locale === defaultLocale ? '/reset-password' : `/reset-password?lang=${locale}`)
      setDone(true)
    } catch (err) {
      if (err instanceof ApiError && err.code === 'RESET_TOKEN_INVALID') setInvalid(true)
      else setError(err instanceof ApiError ? err.message : tErrors('network'))
    }
    setBusy(false)
  }

  if (done) {
    return (
      <Card title={t('savedTitle')}>
        <div className="space-y-4">
          <Notice tone="success">{t('saved')}</Notice>
          <HomeLink className="inline-flex items-center justify-center w-full h-11 rounded-md bg-primary text-primary-foreground text-base font-medium hover:bg-primary/90">
            {t('toHome')}
          </HomeLink>
        </div>
      </Card>
    )
  }

  if (invalid) {
    return (
      <Card title={t('resetTitle')}>
        <div className="space-y-4">
          <Notice tone="error">{t('invalidLink')}</Notice>
          <HomeLink className="block text-center text-sm font-medium text-foreground underline underline-offset-2">{t('toHome')}</HomeLink>
        </div>
      </Card>
    )
  }

  return (
    <Card title={t('resetTitle')} description={t('resetDescription')}>
      {/* noValidate: the checks below say what is wrong in the page's language; the browser's own would block them. */}
      <form onSubmit={submit} noValidate className="space-y-4">
        <div className="space-y-2">
          <Label htmlFor="password" className="text-sm font-medium">
            {t('newPasswordLabel')}
          </Label>
          <Input
            id="password"
            type="password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            className="h-11"
            autoComplete="new-password"
            required
            minLength={MIN_NEW_PASSWORD}
          />
          <p className="text-xs text-muted-foreground">{tAuth('passwordHint')}</p>
        </div>
        <div className="space-y-2">
          <Label htmlFor="confirm" className="text-sm font-medium">
            {t('confirmPasswordLabel')}
          </Label>
          <Input
            id="confirm"
            type="password"
            value={confirm}
            onChange={(e) => setConfirm(e.target.value)}
            className="h-11"
            autoComplete="new-password"
            required
          />
        </div>
        {error && <Notice tone="error">{error}</Notice>}
        <Button type="submit" disabled={busy} className="w-full h-11 text-base font-medium">
          {busy ? tAuth('busy') : t('save')}
        </Button>
      </form>
    </Card>
  )
}
