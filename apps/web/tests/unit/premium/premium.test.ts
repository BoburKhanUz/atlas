import { readFileSync } from 'node:fs'
import path from 'node:path'
import { afterEach, describe, expect, it, vi } from 'vitest'
import uz from '../../../messages/uz.json'
import { ApiError } from '@/lib/api-client'
import { PREMIUM_FEATURES, currentUser, orderIdOf, perMonth, safePaymentUrl, signOut, startCheckout } from '@/lib/premium'

const contract = JSON.parse(readFileSync(path.resolve(__dirname, '../../../../../docs/api/openapi.json'), 'utf8'))

const json = (status: number, body: unknown) => new Response(body === null ? null : JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } })

afterEach(() => vi.unstubAllGlobals())

describe('the website’s Premium checkout', () => {
  it('names every Premium feature the contract can send (the offer lists the plans’ premiumFeatures)', () => {
    const sent: string[] = contract.components.schemas.PremiumFeature.enum
    expect([...PREMIUM_FEATURES]).toEqual(sent)
    const labels = uz.premium.features as Record<string, string>
    for (const f of sent) expect(labels[f], f).toMatch(/\S/)
    expect(Object.keys(labels)).toEqual(sent)
  })
  it('sends the browser only to Click’s or Payme’s https page', () => {
    expect(safePaymentUrl('https://my.click.uz/services/pay?service_id=1&amount=49000.00')).toBe('https://my.click.uz/services/pay?service_id=1&amount=49000.00')
    expect(safePaymentUrl('https://checkout.paycom.uz/bT0xMjM=')).toBe('https://checkout.paycom.uz/bT0xMjM=')
    for (const bad of ['http://my.click.uz/services/pay', 'https://evil.example/pay', 'javascript:alert(1)', 'https://my.click.uz.evil.example/', 'not a url']) expect(safePaymentUrl(bad)).toBeNull()
  })
  it('the yearly price a month, rounded down to a whole so‘m', () => {
    expect(perMonth(49_000_000)).toBe(4_083_300)
  })
  it('the return page reads only an order id of the server’s shape', () => {
    expect(orderIdOf('cteh29jqcc0fgu98iiokay2hf')).toBe('cteh29jqcc0fgu98iiokay2hf')
    for (const bad of [null, '', 'x', '../../etc', 'cTEH29jqcc0fgu98iiokay2hf', 'cteh29jqcc0fgu98iiokay2hf0']) expect(orderIdOf(bad)).toBeNull()
  })
  it('signing out: done, or already signed out, or a refusal the page shows', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => json(204, null)))
    await expect(signOut()).resolves.toBeUndefined()
    vi.stubGlobal('fetch', vi.fn(async () => json(401, { error: 'Avval tizimga kiring.', code: 'UNAUTHORIZED' })))
    await expect(signOut()).resolves.toBeUndefined()
    vi.stubGlobal('fetch', vi.fn(async () => json(500, { error: 'Xatolik yuz berdi.', code: 'INTERNAL_ERROR' })))
    await expect(signOut()).rejects.toMatchObject({ code: 'INTERNAL_ERROR' })
    vi.stubGlobal('fetch', vi.fn(async () => Promise.reject(new TypeError('offline'))))
    await expect(signOut()).rejects.toMatchObject({ code: 'NETWORK_ERROR' })
  })
  it('an ended access cookie is renewed once and the call sent again; still refused means signed out', async () => {
    const calls: string[] = []
    const answers = [json(401, { error: 'x', code: 'UNAUTHORIZED' }), json(200, { ok: true }), json(201, { order: { id: 'c1' }, paymentUrl: 'https://my.click.uz/services/pay' })]
    vi.stubGlobal(
      'fetch',
      vi.fn(async (path: string, init: RequestInit) => {
        calls.push(`${init.method} ${path} ${init.credentials}`)
        return answers.shift()!
      }),
    )
    const got = await startCheckout('monthly', 'click')
    expect(got.paymentUrl).toBe('https://my.click.uz/services/pay')
    expect(calls).toEqual(['POST /api/v1/billing/checkout same-origin', 'POST /api/v1/auth/refresh same-origin', 'POST /api/v1/billing/checkout same-origin'])

    vi.stubGlobal('fetch', vi.fn(async () => json(401, { error: 'Avval tizimga kiring.', code: 'UNAUTHORIZED' })))
    expect(await currentUser()).toBeNull()
    await expect(startCheckout('yearly', 'payme')).rejects.toBeInstanceOf(ApiError)
  })
})
