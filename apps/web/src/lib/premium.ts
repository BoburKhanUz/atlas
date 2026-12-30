/**
 * The website's Premium checkout (docs/plan/B11.md, ADR 0018): the plans,
 * the signed-in user (the Go server's HttpOnly cookies, same origin), an
 * order, and the order's state on the return page. Every call goes to the
 * Go API on this origin; the page never sees a token.
 *
 * Errors are thrown as ApiError with the server's Uzbek message and code.
 */
import { createTranslator } from 'next-intl'
import uzMessages from '../../messages/uz.json'
import { ApiError } from './api-client'

const tErrors = createTranslator({ locale: 'uz', messages: uzMessages, namespace: 'errors' })

export type Plan = 'monthly' | 'yearly'
export type Provider = 'click' | 'payme' | 'payx'
export const PROVIDER_NAMES: Record<Provider, string> = { click: 'Click', payme: 'Payme', payx: 'PayX' }
/** The features the admin panel can make Premium-only, in the contract's order (PremiumFeature). */
export const PREMIUM_FEATURES = ['colorProfile', 'wardrobeInsights', 'unlimitedWardrobe', 'calendar', 'buyingAdvisor'] as const
export type PremiumFeature = (typeof PREMIUM_FEATURES)[number]
export type Limits = {
  stylistChat: number
  outfitExplanation: number
  clothingAnalysis: number
  colorAnalysis: number
  purchaseCheck: number
  wardrobeItems: number | null
}

export type BillingPlans = {
  enabled: boolean
  monthlyTiyin: number | null
  yearlyTiyin: number | null
  trialDays: number
  premiumFeatures: PremiumFeature[]
  premiumLimits: Limits | null
  providers: Provider[]
}

export type OrderState = 'pending' | 'paid' | 'cancelled' | 'expired'
export type PaymentOrder = {
  id: string
  plan: Plan
  provider: Provider
  amountTiyin: number
  state: OrderState
  createdAt: string
  paidAt: string | null
  premiumEndsAt: string | null
}

/** consentRequired: the account has no birth date or accepted texts yet, which only the app asks for: it cannot buy. */
export type SignedInUser = { email: string | null; phone: string | null; consentRequired: boolean; ageStatus?: 'ok' | 'missing' | 'under_age' }

async function body(res: Response): Promise<unknown> {
  const text = await res.text()
  if (!text) return null
  try {
    return JSON.parse(text)
  } catch {
    return null
  }
}

function refusal(res: Response, data: unknown): ApiError {
  const obj = data && typeof data === 'object' ? (data as Record<string, unknown>) : null
  const message = (typeof obj?.error === 'string' && obj.error) || tErrors('request', { status: res.status })
  const code = (typeof obj?.code === 'string' && obj.code) || `HTTP_${res.status}`
  return new ApiError(message, code)
}

async function send(method: 'GET' | 'POST', path: string, json?: unknown): Promise<Response> {
  try {
    return await fetch(path, {
      method,
      credentials: 'same-origin',
      cache: 'no-store',
      headers: json === undefined ? undefined : { 'Content-Type': 'application/json' },
      body: json === undefined ? undefined : JSON.stringify(json),
    })
  } catch {
    throw new ApiError(tErrors('network'), 'NETWORK_ERROR')
  }
}

/**
 * A signed-in call: an ended access cookie (15 minutes) is renewed once with
 * the refresh cookie and the call is sent again. 401 after that: not signed in.
 */
async function signedIn<T>(method: 'GET' | 'POST', path: string, json?: unknown): Promise<T> {
  let res = await send(method, path, json)
  if (res.status === 401) {
    const renewed = await send('POST', '/api/v1/auth/refresh')
    if (renewed.ok) res = await send(method, path, json)
  }
  const data = await body(res)
  if (!res.ok) throw refusal(res, data)
  return data as T
}

export async function fetchPlans(): Promise<BillingPlans> {
  const res = await send('GET', '/api/v1/billing/plans')
  const data = await body(res)
  if (!res.ok) throw refusal(res, data)
  return data as BillingPlans
}

/** The signed-in user, or null when nobody is signed in on this browser. */
export async function currentUser(): Promise<SignedInUser | null> {
  try {
    const me = await signedIn<{ user: Pick<SignedInUser, 'email' | 'phone'> } & Pick<SignedInUser, 'consentRequired' | 'ageStatus'>>('GET', '/api/v1/auth/me')
    return { email: me.user.email, phone: me.user.phone, consentRequired: me.consentRequired, ageStatus: me.ageStatus }
  } catch (err) {
    if (err instanceof ApiError && (err.code === 'UNAUTHORIZED' || err.code === 'HTTP_401')) return null
    throw err
  }
}

export async function signIn(email: string, password: string): Promise<void> {
  const res = await send('POST', '/api/v1/auth/login', { email, password })
  if (!res.ok) throw refusal(res, await body(res))
}

/** The ways to sign in with a code, and the ways the page offers in all. */
export type CodeWay = 'phone' | 'email'
export type SignInWay = CodeWay | 'password'
/** Where a code went, as the server stores it, and when a new one can be asked for. */
export type SentCode = { to: string; resendAfterSeconds: number }

/**
 * The ways to sign in the server has on now, the first one offered first: by SMS, by an e-mailed code, and always with
 * a password. When the server does not say, the password alone is left.
 */
export async function signInWays(): Promise<SignInWay[]> {
  let on: { smsSignIn?: boolean; emailSignIn?: boolean } | undefined
  try {
    const res = await send('GET', '/api/v1/app/version')
    if (res.ok) on = ((await body(res)) as { features?: typeof on } | null)?.features
  } catch {
    // The sign-in itself says what is wrong with the network.
  }
  return [...(on?.smsSignIn ? (['phone'] as const) : []), ...(on?.emailSignIn ? (['email'] as const) : []), 'password']
}

/** Asks for a code to the number or the address. The answer is the same whether or not it has an account. */
export async function requestCode(way: CodeWay, to: string): Promise<SentCode> {
  const res = await send('POST', `/api/v1/auth/${way}/code`, { [way]: to })
  const data = await body(res)
  if (!res.ok) throw refusal(res, data)
  const sent = data as { phone?: string; email?: string; resendAfterSeconds: number }
  return { to: sent[way] ?? to, resendAfterSeconds: sent.resendAfterSeconds }
}

/** Signs in with the code; a number or an address without an account gets one, to be finished in the app. */
export async function verifyCode(way: CodeWay, to: string, code: string): Promise<void> {
  const res = await send('POST', `/api/v1/auth/${way}/verify`, { [way]: to, code })
  if (!res.ok) throw refusal(res, await body(res))
}

/** Signs out; already signed out (401) counts as done, any other refusal is thrown. */
export async function signOut(): Promise<void> {
  const res = await send('POST', '/api/v1/auth/logout')
  if (!res.ok && res.status !== 401) throw refusal(res, await body(res))
}

export async function startCheckout(plan: Plan, provider: Provider): Promise<{ order: PaymentOrder; paymentUrl: string }> {
  return signedIn('POST', '/api/v1/billing/checkout', { plan, provider })
}

export async function fetchOrder(id: string): Promise<PaymentOrder> {
  const answer = await signedIn<{ order: PaymentOrder }>('GET', `/api/v1/billing/orders/${encodeURIComponent(id)}`)
  return answer.order
}

/** The providers' pages the browser may be sent to (the server's links; anything else is refused). */
const PAYMENT_HOSTS = new Set(['my.click.uz', 'checkout.paycom.uz', 'test.paycom.uz', 'checkout.test.paycom.uz', 'payx.uz'])

/** The payment link when it is an https link to Click's, Payme's or PayX's page, else null. */
export function safePaymentUrl(link: string): string | null {
  try {
    const url = new URL(link)
    return url.protocol === 'https:' && PAYMENT_HOSTS.has(url.hostname) ? url.toString() : null
  } catch {
    return null
  }
}

/** A yearly price as so‘m a month, rounded down: what the yearly plan costs per month. */
export function perMonth(yearlyTiyin: number): number {
  return Math.floor(yearlyTiyin / 12 / 100) * 100
}

/** The return page's order id: the server's ids are a "c" and 24 lower-case letters or digits. */
export function orderIdOf(value: string | null): string | null {
  return value && /^c[a-z0-9]{24}$/.test(value) ? value : null
}
