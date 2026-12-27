'use client'

import { useEffect, useState, type FormEvent, type ReactNode } from 'react'
import Link from 'next/link'
import { useTranslations } from 'next-intl'
import { CircleCheck, Crown, LogOut } from 'lucide-react'
import { Button } from '@/components/ui/button'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import { ApiError } from '@/lib/api-client'
import { formatSom } from '@/lib/format'
import {
  currentUser,
  fetchPlans,
  perMonth,
  safePaymentUrl,
  signIn,
  signOut,
  startCheckout,
  type BillingPlans,
  type Plan,
  type Provider,
  type SignedInUser,
} from '@/lib/premium'
import { routes } from '@/lib/routes'
import { cn } from '@/lib/utils'

/**
 * lookly.uz/premium (docs/plan/B11.md, ADR 0018): Premium bought on the
 * website with Click or Payme by a user signed in with e-mail and password.
 * The phone app never links here: it sells through its store. While
 * payments are off the page says Premium is not on sale yet; while they are
 * on for the test accounts only (ADR 0023) it says so to everyone but them,
 * and /premium?signin has the sign-in form for them. The plans depend on who
 * is signed in, so they are asked again after signing in or out.
 */

type Loaded = { state: 'loading' } | { state: 'error'; message: string } | { state: 'ready'; plans: BillingPlans; user: SignedInUser | null }

export function PremiumShell({ children }: { children: ReactNode }) {
  const t = useTranslations('premium')
  return (
    <div className="min-h-screen bg-background text-foreground">
      <header className="mx-auto flex max-w-4xl items-center justify-between gap-4 px-4 py-4 sm:px-6">
        <Link href={routes.home()} className="text-3xl font-extrabold tracking-tight text-primary">
          Lookly
        </Link>
        <span className="inline-flex items-center gap-1.5 rounded-full bg-secondary px-3 py-1 text-sm font-semibold text-primary">
          <Crown aria-hidden className="size-4" />
          {t('badge')}
        </span>
      </header>
      <main className="mx-auto flex max-w-4xl flex-col gap-6 px-4 pb-16 sm:px-6">{children}</main>
    </div>
  )
}

function Alert({ children }: { children: ReactNode }) {
  return (
    <p role="alert" className="rounded-lg border border-destructive/20 bg-destructive/5 px-3 py-2 text-sm text-destructive">
      {children}
    </p>
  )
}

function SignInForm({ onSignedIn }: { onSignedIn: () => void }) {
  const t = useTranslations('premium')
  const tErrors = useTranslations('errors')
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const submit = async (e: FormEvent) => {
    e.preventDefault()
    if (busy) return
    setBusy(true)
    setError(null)
    try {
      await signIn(email.trim(), password)
      onSignedIn()
    } catch (err) {
      setError(err instanceof ApiError ? err.message : tErrors('network'))
    }
    setBusy(false)
  }
  return (
    <section aria-labelledby="sign-in-title" className="surface-card flex flex-col gap-4 p-6">
      <h2 id="sign-in-title" className="text-xl font-bold">
        {t('signInTitle')}
      </h2>
      <p className="text-sm text-muted-foreground">{t('signInText')}</p>
      <form onSubmit={submit} className="flex flex-col gap-4">
        <div className="flex flex-col gap-1.5">
          <Label htmlFor="premium-email">{t('email')}</Label>
          <Input id="premium-email" type="email" autoComplete="email" required value={email} onChange={(e) => setEmail(e.target.value)} />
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
      <p className="text-sm text-muted-foreground">{t('phoneNote')}</p>
    </section>
  )
}

function SignOutButton({ user, onError, onSignedOut }: { user: SignedInUser; onError: (message: string | null) => void; onSignedOut: () => void }) {
  const t = useTranslations('premium')
  const tErrors = useTranslations('errors')
  return (
    <button
      type="button"
      onClick={async () => {
        onError(null)
        try {
          await signOut()
          onSignedOut()
        } catch (err) {
          onError(err instanceof ApiError ? err.message : tErrors('network'))
        }
      }}
      className="inline-flex min-h-11 items-center gap-1.5 text-sm font-semibold text-muted-foreground hover:text-foreground"
    >
      <LogOut aria-hidden className="size-4" />
      {t('signOut', { account: accountOf(user) })}
    </button>
  )
}

const accountOf = (user: SignedInUser) => user.email ?? user.phone ?? ''

/** While Premium is not on sale to the caller; signInAsked: opened as /premium?signin, by a test account. */
function NotOnSale({ user, signInAsked, onChanged }: { user: SignedInUser | null; signInAsked: boolean; onChanged: () => void }) {
  const t = useTranslations('premium')
  const [error, setError] = useState<string | null>(null)
  return (
    <>
      <section className="surface-card flex flex-col gap-3 p-6">
        <h2 className="text-xl font-bold">{t('notOnSaleTitle')}</h2>
        <p className="text-muted-foreground">{t('notOnSaleText')}</p>
        {signInAsked && user && (
          <div className="flex flex-wrap items-center gap-x-4">
            <p>{t('signedInAs', { account: accountOf(user) })}</p>
            <SignOutButton user={user} onError={setError} onSignedOut={onChanged} />
          </div>
        )}
        {error && <Alert>{error}</Alert>}
        <Link href={routes.home()} className="font-semibold text-primary hover:underline">
          {t('home')}
        </Link>
      </section>
      {signInAsked && !user && <SignInForm onSignedIn={onChanged} />}
    </>
  )
}

function Checkout({ plans, user, onSignedOut }: { plans: BillingPlans; user: SignedInUser; onSignedOut: () => void }) {
  const t = useTranslations('premium')
  const tErrors = useTranslations('errors')
  const [plan, setPlan] = useState<Plan>('yearly')
  const [provider, setProvider] = useState<Provider | null>(plans.providers[0] ?? null)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const pay = async () => {
    if (!provider || busy) return
    setBusy(true)
    setError(null)
    try {
      const { paymentUrl } = await startCheckout(plan, provider)
      const link = safePaymentUrl(paymentUrl)
      if (!link) throw new ApiError(t('badLink'), 'BAD_LINK')
      window.location.assign(link)
      return
    } catch (err) {
      if (err instanceof ApiError && err.code === 'UNAUTHORIZED') onSignedOut()
      setError(err instanceof ApiError ? err.message : tErrors('network'))
    }
    setBusy(false)
  }
  const choice = (selected: boolean) =>
    cn('flex min-h-11 cursor-pointer items-start gap-3 rounded-2xl border p-4 text-left', selected ? 'border-primary bg-secondary' : 'border-border hover:bg-secondary/50')
  return (
    <section aria-labelledby="checkout-title" className="surface-card flex flex-col gap-5 p-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <h2 id="checkout-title" className="text-xl font-bold">
          {t('checkoutTitle')}
        </h2>
        <SignOutButton user={user} onError={setError} onSignedOut={onSignedOut} />
      </div>
      <fieldset className="flex flex-col gap-3">
        <legend className="mb-2 font-semibold">{t('planLegend')}</legend>
        <div className="grid gap-3 sm:grid-cols-2">
          {(['monthly', 'yearly'] as const).map((p) => {
            const price = p === 'monthly' ? plans.monthlyTiyin : plans.yearlyTiyin
            return (
              <label key={p} className={choice(plan === p)}>
                <input type="radio" name="plan" value={p} checked={plan === p} onChange={() => setPlan(p)} className="mt-1 size-4 accent-primary" />
                <span className="flex flex-col gap-1">
                  <span className="font-semibold">{t(`plans.${p}`)}</span>
                  {price !== null && <span className="text-2xl font-extrabold tracking-tight">{formatSom(price)}</span>}
                  {p === 'yearly' && price !== null && <span className="text-sm text-muted-foreground">{t('perMonth', { price: formatSom(perMonth(price)) })}</span>}
                </span>
              </label>
            )
          })}
        </div>
      </fieldset>
      <fieldset className="flex flex-col gap-3">
        <legend className="mb-2 font-semibold">{t('providerLegend')}</legend>
        {plans.providers.length === 0 ? (
          <p className="text-sm text-muted-foreground">{t('noProviders')}</p>
        ) : (
          <div className="grid gap-3 sm:grid-cols-2">
            {plans.providers.map((p) => (
              <label key={p} className={choice(provider === p)}>
                <input type="radio" name="provider" value={p} checked={provider === p} onChange={() => setProvider(p)} className="mt-1 size-4 accent-primary" />
                <span className="font-semibold">{p === 'click' ? 'Click' : 'Payme'}</span>
              </label>
            ))}
          </div>
        )}
      </fieldset>
      {error && <Alert>{error}</Alert>}
      <Button type="button" className="h-12 text-base" disabled={busy || !provider} onClick={pay}>
        {busy ? t('busy') : t('pay')}
      </Button>
      <p className="text-sm text-muted-foreground">{t('payNote')}</p>
    </section>
  )
}

function Offer({ plans }: { plans: BillingPlans }) {
  const t = useTranslations('premium')
  const limits = plans.premiumLimits
  return (
    <section aria-labelledby="offer-title" className="surface-card flex flex-col gap-4 p-6">
      <h2 id="offer-title" className="text-xl font-bold">
        {t('offerTitle')}
      </h2>
      <ul className="flex flex-col gap-2">
        {plans.premiumFeatures.map((f) => (
          <li key={f} className="flex items-start gap-2">
            <CircleCheck aria-hidden className="mt-0.5 size-5 shrink-0 text-primary" />
            {t(`features.${f}`)}
          </li>
        ))}
        {limits && (
          <li className="flex items-start gap-2">
            <CircleCheck aria-hidden className="mt-0.5 size-5 shrink-0 text-primary" />
            {t('limits', { chat: limits.stylistChat, analysis: limits.clothingAnalysis })}
          </li>
        )}
      </ul>
      <p className="text-sm text-muted-foreground">{t('trialNote', { days: plans.trialDays })}</p>
    </section>
  )
}

export function PremiumPage() {
  const t = useTranslations('premium')
  const tErrors = useTranslations('errors')
  const [loaded, setLoaded] = useState<Loaded>({ state: 'loading' })
  const [signInAsked, setSignInAsked] = useState(false)
  // Raised after signing in or out: the user and the plans are asked again.
  const [round, setRound] = useState(0)
  const reload = () => setRound((n) => n + 1)
  useEffect(() => {
    let alive = true
    const load = async () => {
      try {
        // The user first: that call renews an ended session, and the plans are answered for the signed-in user.
        const user = await currentUser()
        const plans = await fetchPlans()
        if (!alive) return
        setSignInAsked(new URLSearchParams(window.location.search).has('signin'))
        setLoaded({ state: 'ready', plans, user })
      } catch (err) {
        if (alive) setLoaded({ state: 'error', message: err instanceof ApiError ? err.message : tErrors('network') })
      }
    }
    void load()
    return () => {
      alive = false
    }
  }, [tErrors, round])
  return (
    <PremiumShell>
      <div className="flex flex-col gap-2 pt-4">
        <h1 className="display-md">{t('title')}</h1>
        <p className="text-muted-foreground">{t('subtitle')}</p>
      </div>
      {loaded.state === 'loading' && (
        <p role="status" className="text-muted-foreground">
          {t('loading')}
        </p>
      )}
      {loaded.state === 'error' && <Alert>{loaded.message}</Alert>}
      {loaded.state === 'ready' && !loaded.plans.enabled && <NotOnSale user={loaded.user} signInAsked={signInAsked} onChanged={reload} />}
      {loaded.state === 'ready' && loaded.plans.enabled && (
        <>
          <Offer plans={loaded.plans} />
          {loaded.user ? <Checkout plans={loaded.plans} user={loaded.user} onSignedOut={reload} /> : <SignInForm onSignedIn={reload} />}
        </>
      )}
    </PremiumShell>
  )
}
