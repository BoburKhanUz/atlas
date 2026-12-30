'use client'

import { useState, type FormEvent, type ReactNode } from 'react'
import { useTranslations } from 'next-intl'
import { adminSend, errorText } from '@/lib/admin/api'
import { Field, FormError, PrimaryButton } from './ui'

/**
 * The dialogs of an outside service's settings (the Telegram bot, the SMS gateway): each change is confirmed with the
 * authenticator's code and answers the service's new state.
 */
export type CodeDialogProps<State> = { open: boolean; onClose: () => void; onDone: (next: State) => void }

/** A dialog's form that ends in the authenticator's code; its fields are gone when it closes (the token or key with them). */
export function CodeForm({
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
export function useSend<State>(onClose: () => void, onDone: (next: State) => void) {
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
      const next = await adminSend<State>(method, path, body)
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
