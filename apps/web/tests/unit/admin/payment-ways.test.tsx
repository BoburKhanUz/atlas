import { readFileSync } from 'node:fs'
import path from 'node:path'
import { NextIntlClientProvider } from 'next-intl'
import { renderToStaticMarkup } from 'react-dom/server'
import { describe, expect, it } from 'vitest'
import messages from '../../../messages/uz.json'
import { PaymentWaysCard } from '@/components/admin/payment-ways'
import { WAY_FIELDS, callbackAddresses, connectBody } from '@/lib/admin/payment-ways'
import type { AdminPayments, AdminPaymentWay, PaymentWay } from '@/lib/admin/types'

// Obuna va to‘lovlar → To‘lov usullari (docs/plan/PX-payment-keys.md).
const contract = JSON.parse(readFileSync(path.resolve(__dirname, '../../../../../docs/api/openapi.json'), 'utf8'))
const none: AdminPaymentWay = { source: 'none', ready: false, test: false, connectable: true, connectedAt: null }
const panel: AdminPaymentWay = { source: 'panel', ready: true, test: false, connectable: true, connectedAt: '2026-12-30T10:00:00Z' }
const draw = (keys: Partial<Record<PaymentWay, AdminPaymentWay>>, editable = true) => {
  const payments = { providers: { click: false, payme: false, payx: false, googlePlay: false, appStore: false }, keys: { click: none, payme: none, payx: none, ...keys } } as AdminPayments
  return renderToStaticMarkup(
    <NextIntlClientProvider locale="uz" messages={messages} timeZone="Asia/Tashkent">
      <PaymentWaysCard payments={payments} editable={editable} onSaved={() => {}} />
    </NextIntlClientProvider>,
  )
}

describe('the payment ways', () => {
  it('not connected: each of the three can be connected, and none disconnected', () => {
    const html = draw({})
    expect(html.match(/Kalitlar yo‘q/g)).toHaveLength(5)
    for (const way of ['Click', 'Payme', 'PayX']) expect(html).toContain(`${way}: kalitlarni ulash`)
    expect(html).not.toContain('uzish"')
  })
  it('connected here: since when, whether its payments are tests, replacing and disconnecting', () => {
    const html = draw({ payx: { ...panel, test: true }, payme: panel })
    for (const text of ['Sinov rejimida ulangan', '>Ulangan<', '30.12.2026', 'PayX: kalitlarni almashtirish', 'PayX: uzish']) expect(html).toContain(text)
  })
  it('keys that can no longer take payments are to be entered again', () => {
    const html = draw({ payx: { ...panel, ready: false } })
    expect(html).toContain('Ishlamayapti')
    expect(html).toContain('Ularni qayta kiriting')
  })
  it('the server’s own keys can be stood in for, not disconnected', () => {
    const html = draw({ payme: { ...panel, source: 'server', connectedAt: null } })
    expect(html).toContain('serverning o‘z sozlamasida')
    expect(html).toContain('Payme: kalitlarni ulash')
    expect(html).not.toContain('Payme: uzish')
  })
  it('a way this server may not take cannot be connected, only taken off', () => {
    expect(draw({ click: { ...none, connectable: false } })).not.toContain('Click: kalitlarni ulash')
    expect(draw({ click: { ...none, connectable: false } })).toContain('sinov serverida ulanmaydi')
    expect(draw({ click: { ...panel, ready: false, connectable: false } })).toContain('Click: uzish')
  })
  it('an Admin sees them and changes nothing', () => {
    const html = draw({ payx: panel }, false)
    expect(html).toContain('faqat Super Admin')
    expect(html).not.toContain('<button')
  })
})

describe('the keys as sent', () => {
  it('are the contract’s fields, the optional ones marked', () => {
    for (const [way, schema] of [['click', 'AdminClickKeysRequest'], ['payme', 'AdminPaymeKeysRequest'], ['payx', 'AdminPayXKeysRequest']] as const) {
      const { properties, required } = contract.components.schemas[schema]
      expect(WAY_FIELDS[way].map((f) => f.name).sort(), way).toEqual(Object.keys(properties).filter((k) => k !== 'code').sort())
      expect(WAY_FIELDS[way].filter((f) => !f.optional).map((f) => f.name).sort(), way).toEqual(required.filter((k: string) => k !== 'code').sort())
    }
  })
  it('without the spaces of a copy; nothing while one is missing', () => {
    expect(connectBody('payme', { merchantId: ' 5e730e8e0b852a417aa49ceb ', key: 'k' })).toEqual({ merchantId: '5e730e8e0b852a417aa49ceb', key: 'k' })
    expect(connectBody('payme', { merchantId: '5e73', key: '  ' })).toBeNull()
    expect(connectBody('payx', { token: 't', webhookSecret: ' ' })).toEqual({ token: 't' })
  })
  it('each way calls back its own route', () => {
    for (const [way, paths] of [['click', ['click/prepare', 'click/complete']], ['payme', ['payme']], ['payx', ['payx']]] as const) {
      expect(callbackAddresses(way, 'https://lookly.uz')).toEqual(paths.map((p) => `https://lookly.uz/api/v1/payments/${p}`))
      for (const p of paths) expect(contract.paths[`/api/v1/payments/${p}`].post).toBeDefined()
    }
  })
})
