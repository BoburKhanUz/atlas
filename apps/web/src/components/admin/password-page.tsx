'use client'

import { useState, type FormEvent } from 'react'
import { useTranslations } from 'next-intl'
import { adminSend } from '@/lib/admin/api'
import { cn } from '@/lib/utils'
import { AdminPage } from './shell'
import { CARD, Field, FormDone, FormError, PrimaryButton } from './ui'

/**
 * Parolni o‘zgartirish (docs/plan/B8.md, story 7): the current password, the
 * new one twice and an authenticator code. The server checks the rule and
 * ends the admin's other sessions.
 */
export function PasswordPage() {
  const t = useTranslations('admin.password')
  const tErr = useTranslations('admin.errors')
  const [current, setCurrent] = useState('')
  const [next, setNext] = useState('')
  const [repeat, setRepeat] = useState('')
  const [code, setCode] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [done, setDone] = useState(false)
  const [busy, setBusy] = useState(false)

  async function submit(e: FormEvent) {
    e.preventDefault()
    setDone(false)
    if (next !== repeat) return setError(tErr('passwordsDiffer'))
    const six = code.replace(/\s+/g, '')
    if (!/^\d{6}$/.test(six)) return setError(tErr('codeFormat'))
    setBusy(true)
    setError(null)
    try {
      await adminSend('POST', '/me/password', { currentPassword: current, newPassword: next, code: six })
      setCurrent('')
      setNext('')
      setRepeat('')
      setCode('')
      setDone(true)
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err))
    } finally {
      setBusy(false)
    }
  }

  return (
    <AdminPage title={t('title')}>
      <form onSubmit={submit} className={cn(CARD, 'flex max-w-lg flex-col gap-4 p-6')} noValidate>
        <p className="text-sm text-muted-foreground">{t('intro')}</p>
        <Field label={t('current')} name="current-password" type="password" autoComplete="current-password" required value={current} onChange={(e) => setCurrent(e.target.value)} />
        <Field label={t('new')} name="new-password" type="password" autoComplete="new-password" required value={next} onChange={(e) => setNext(e.target.value)} />
        <Field label={t('repeat')} name="repeat-password" type="password" autoComplete="new-password" required value={repeat} onChange={(e) => setRepeat(e.target.value)} />
        <Field label={t('code')} name="code" inputMode="numeric" autoComplete="one-time-code" maxLength={7} required value={code} onChange={(e) => setCode(e.target.value)} />
        <FormError message={error} />
        <FormDone message={done ? t('done') : null} />
        <PrimaryButton type="submit" disabled={busy} className="self-start">
          {t('submit')}
        </PrimaryButton>
      </form>
    </AdminPage>
  )
}
