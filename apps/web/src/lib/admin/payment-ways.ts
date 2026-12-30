import type { PaymentWay } from './types'

/** The website's payment ways as the panel connects them (docs/plan/PX-payment-keys.md). */
export const WAYS = ['click', 'payme', 'payx'] as const satisfies readonly PaymentWay[]
export const WAY_NAMES: Record<PaymentWay, string> = { click: 'Click', payme: 'Payme', payx: 'PayX' }

type WayField = { name: string; secret: boolean; optional?: true; text: 'clickService' | 'clickMerchant' | 'clickSecret' | 'paymeMerchant' | 'paymeKey' | 'payxToken' | 'payxWebhook' }

/** What each way's cabinet gives: the request's field, whether it is a secret, and its words in messages/uz.json. */
export const WAY_FIELDS: Record<PaymentWay, WayField[]> = {
  click: [
    { name: 'serviceId', secret: false, text: 'clickService' },
    { name: 'merchantId', secret: false, text: 'clickMerchant' },
    { name: 'secretKey', secret: true, text: 'clickSecret' },
  ],
  payme: [
    { name: 'merchantId', secret: false, text: 'paymeMerchant' },
    { name: 'key', secret: true, text: 'paymeKey' },
  ],
  payx: [
    { name: 'token', secret: true, text: 'payxToken' },
    { name: 'webhookSecret', secret: true, optional: true, text: 'payxWebhook' },
  ],
}

/** The typed keys as the request sends them, without the spaces a copy brings, or null while one is missing. */
export function connectBody(way: PaymentWay, typed: Record<string, string>): Record<string, string> | null {
  const body: Record<string, string> = {}
  for (const { name, optional } of WAY_FIELDS[way]) {
    const value = (typed[name] ?? '').trim()
    if (value) body[name] = value
    else if (!optional) return null
  }
  return body
}

/** The addresses of this site the way's cabinet calls, as it asks for them. */
export function callbackAddresses(way: PaymentWay, origin: string): string[] {
  const paths = way === 'click' ? ['click/prepare', 'click/complete'] : [way]
  return paths.map((path) => `${origin}/api/v1/payments/${path}`)
}
