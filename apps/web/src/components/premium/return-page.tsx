'use client'

import { useEffect, useState } from 'react'
import Link from 'next/link'
import { useSearchParams } from 'next/navigation'
import { useTranslations } from 'next-intl'
import { CircleCheck, Clock, CircleX } from 'lucide-react'
import { ApiError } from '@/lib/api-client'
import { tashkentDate } from '@/lib/format'
import { fetchOrder, orderIdOf, type PaymentOrder } from '@/lib/premium'
import { routes } from '@/lib/routes'
import { PremiumShell, SignOutButton } from './premium-page'
import { Alert } from './sign-in-form'

/**
 * lookly.uz/premium/return?order=…: where Click and Payme send the user back, and where
 * "back" from PayX leads.
 * The order's state is the server's (paid only once the provider confirmed
 * it to the server, never from the address): it is asked again every few
 * seconds while it is pending, for up to two minutes.
 */

const EVERY_MS = 3000
const TRIES = 40

type Shown = { state: 'loading' } | { state: 'order'; order: PaymentOrder } | { state: 'error'; message: string; signedOut: boolean }

export function ReturnPage() {
  const t = useTranslations('premium.return')
  const tErrors = useTranslations('errors')
  const id = orderIdOf(useSearchParams().get('order'))
  const [shown, setShown] = useState<Shown>(id ? { state: 'loading' } : { state: 'error', message: t('noOrder'), signedOut: false })
  const [tries, setTries] = useState(0)
  const [signOutError, setSignOutError] = useState<string | null>(null)
  useEffect(() => {
    if (!id) return
    let alive = true
    const timer = setTimeout(
      () => {
        fetchOrder(id).then(
          (order) => {
            if (!alive) return
            setShown({ state: 'order', order })
            if (order.state === 'pending' && tries < TRIES) setTries((n) => n + 1)
          },
          (err) => {
            if (!alive) return
            const signedOut = err instanceof ApiError && err.code === 'UNAUTHORIZED'
            setShown({ state: 'error', message: signedOut ? t('signedOut') : err instanceof ApiError ? err.message : tErrors('network'), signedOut })
          },
        )
      },
      tries === 0 ? 0 : EVERY_MS,
    )
    return () => {
      alive = false
      clearTimeout(timer)
    }
  }, [id, tries, t, tErrors])

  return (
    <PremiumShell>
      <h1 className="display-md pt-4">{t('title')}</h1>
      {shown.state === 'loading' && (
        <p role="status" className="text-muted-foreground">
          {t('checking')}
        </p>
      )}
      {shown.state === 'error' && (
        <section role="alert" className="surface-card flex flex-col gap-3 p-6">
          <p>{shown.message}</p>
          <Link href={routes.premium()} className="font-semibold text-primary hover:underline">
            {t('back')}
          </Link>
        </section>
      )}
      {shown.state === 'order' && (
        <section role="status" className="surface-card flex flex-col gap-3 p-6">
          {shown.order.state === 'paid' && (
            <>
              <p className="flex items-center gap-2 text-xl font-bold text-primary">
                <CircleCheck aria-hidden className="size-6" />
                {t('paid')}
              </p>
              {shown.order.premiumEndsAt && <p>{t('until', { date: tashkentDate(shown.order.premiumEndsAt) })}</p>}
              <p className="text-muted-foreground">{t('openApp')}</p>
            </>
          )}
          {shown.order.state === 'pending' && (
            <>
              <p className="flex items-center gap-2 text-xl font-bold">
                <Clock aria-hidden className="size-6" />
                {t('pending')}
              </p>
              <p className="text-muted-foreground">{tries >= TRIES ? t('pendingLong') : t('pendingText')}</p>
            </>
          )}
          {(shown.order.state === 'cancelled' || shown.order.state === 'expired') && (
            <>
              <p className="flex items-center gap-2 text-xl font-bold text-destructive">
                <CircleX aria-hidden className="size-6" />
                {t(shown.order.state)}
              </p>
              <Link href={routes.premium()} className="font-semibold text-primary hover:underline">
                {t('again')}
              </Link>
            </>
          )}
        </section>
      )}
      {(shown.state === 'order' || (shown.state === 'error' && !shown.signedOut && id !== null)) && <SignOutButton user={null} onError={setSignOutError} onSignedOut={() => window.location.assign(routes.premium())} />}
      {signOutError && <Alert>{signOutError}</Alert>}
    </PremiumShell>
  )
}
