import { readFileSync } from 'node:fs'
import path from 'node:path'
import { afterEach, describe, expect, it, vi } from 'vitest'
import uz from '../../../messages/uz.json'
import { ApiError } from '@/lib/api-client'
import { PREMIUM_FEATURES, currentUser, orderIdOf, perMonth, requestCode, safePaymentUrl, signInWays, signOut, startCheckout, verifyCode } from '@/lib/premium'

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
  it('sends the browser only to a payment way’s own https page', () => {
    expect(safePaymentUrl('https://my.click.uz/services/pay?service_id=1&amount=49000.00')).toBe('https://my.click.uz/services/pay?service_id=1&amount=49000.00')
    expect(safePaymentUrl('https://checkout.paycom.uz/bT0xMjM=')).toBe('https://checkout.paycom.uz/bT0xMjM=')
    expect(safePaymentUrl('https://payx.uz/pay/1f2e')).toBe('https://payx.uz/pay/1f2e')
    for (const bad of ['http://payx.uz/pay/1', 'https://backend.payx.uz/pay/1', 'http://my.click.uz/services/pay', 'https://evil.example/pay', 'javascript:alert(1)', 'https://my.click.uz.evil.example/', 'not a url']) expect(safePaymentUrl(bad)).toBeNull()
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
  it('the ways to sign in are the server’s, the number first; the password is always there', async () => {
    const answered = (features: unknown) => vi.stubGlobal('fetch', vi.fn(async () => json(200, { features })))
    answered({ smsSignIn: true, emailSignIn: true })
    expect(await signInWays()).toEqual(['phone', 'email', 'password'])
    answered({ smsSignIn: false, emailSignIn: true })
    expect(await signInWays()).toEqual(['email', 'password'])
    answered(undefined)
    expect(await signInWays()).toEqual(['password'])
    vi.stubGlobal('fetch', vi.fn(async () => json(500, { error: 'x', code: 'INTERNAL' })))
    expect(await signInWays()).toEqual(['password'])
    vi.stubGlobal('fetch', vi.fn(async () => Promise.reject(new TypeError('offline'))))
    expect(await signInWays()).toEqual(['password'])
  })
  it('a code is asked for and tried at the way’s own address; a refusal is the server’s words', async () => {
    const calls: string[] = []
    vi.stubGlobal(
      'fetch',
      vi.fn(async (path: string, init: RequestInit) => {
        calls.push(`${init.method} ${path} ${init.body}`)
        return path.endsWith('/code') ? json(200, { phone: '+998901234567', expiresInSeconds: 300, resendAfterSeconds: 60 }) : json(400, { error: 'Kod noto‘g‘ri', code: 'PHONE_CODE_INVALID' })
      }),
    )
    expect(await requestCode('phone', '+998901234567')).toEqual({ to: '+998901234567', resendAfterSeconds: 60 })
    await expect(verifyCode('phone', '+998901234567', '123456')).rejects.toMatchObject({ message: 'Kod noto‘g‘ri', code: 'PHONE_CODE_INVALID' })
    expect(calls).toEqual(['POST /api/v1/auth/phone/code {"phone":"+998901234567"}', 'POST /api/v1/auth/phone/verify {"phone":"+998901234567","code":"123456"}'])
  })
})
