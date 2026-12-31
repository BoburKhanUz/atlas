import { NextIntlClientProvider } from 'next-intl'
import { renderToStaticMarkup } from 'react-dom/server'
import { describe, expect, it } from 'vitest'
import messages from '../../../messages/uz.json'
import { SmsCards } from '@/components/admin/sms-gateway'
import { smsPerDay } from '@/lib/admin/sms'
import type { AdminFeatureSettings, AdminSms } from '@/lib/admin/types'

// The SMS tab as drawn for each state of the gateway (docs/plan/SP-sms-panel.md).
const features = (serverSms: boolean): AdminFeatureSettings => ({
  stylist: true,
  colorProfile: false,
  visionAi: true,
  outfitAi: true,
  smsSignIn: false,
  demoSignIn: false,
  emailVerification: false,
  buyingAdvisor: false,
  serverAi: { stylist: true, visionAi: true, outfitAi: true },
  serverSms,
  serverMail: true,
  serverColorProfile: false,
})
const draw = (state: AdminSms, editable = true) =>
  renderToStaticMarkup(
    <NextIntlClientProvider locale="uz" messages={messages} timeZone="Asia/Tashkent">
      <SmsCards state={state} features={features(state.ready)} editable={editable} onSaved={() => {}} onState={() => {}} />
    </NextIntlClientProvider>,
  )
const panel: AdminSms = { source: 'panel', ready: true, perDay: 50, connectedAt: '2026-12-30T10:00:00Z' }

describe('the SMS service', () => {
  it('not connected: only connecting is offered, and no test SMS', () => {
    const html = draw({ source: 'none', ready: false, perDay: null, connectedAt: null })
    expect(html).toContain('Ulanmagan')
    expect(html).toContain('Kalitni ulash')
    expect(html).not.toContain('Uzish')
    expect(html).not.toContain('Sinov SMS')
  })
  it('connected here: the limit, the test SMS, replacing and disconnecting; one switch, SMS sign-in’s', () => {
    const html = draw(panel)
    for (const text of ['Ulangan', '50 ta SMS', '30.12.2026', 'Kalitni almashtirish', 'Chegarani o‘zgartirish', 'Uzish', 'Sinov SMS yuborish']) expect(html).toContain(text)
    expect(html.match(/role="switch"/g)).toHaveLength(1)
  })
  it('a key the server cannot open: said, and nothing to test', () => {
    const html = draw({ ...panel, ready: false })
    expect(html).toContain('Ishlamayapti')
    expect(html).toContain('Kalitni qayta kiriting')
    expect(html).not.toContain('Sinov SMS yuborish')
  })
  it('the server’s own provider: can be tested and replaced by one here, not disconnected', () => {
    const html = draw({ source: 'server', ready: true, perDay: 1000, connectedAt: null })
    for (const text of ['serverning o‘z sozlamasi', 'Kalitni ulash', 'Sinov SMS yuborish']) expect(html).toContain(text)
    expect(html).not.toContain('Uzish')
  })
  it('an Admin sees it and changes nothing', () => {
    const html = draw(panel, false)
    expect(html).toContain('50 ta SMS')
    expect(html).toContain('faqat Super Admin')
    expect(html).not.toContain('<button')
    expect(html).not.toContain('role="switch"')
  })
})

describe('a typed daily limit', () => {
  it.each([['1', 1], ['50', 50], ['0050', 50], ['1000000', 1_000_000], ['', null], ['0', null], ['1000001', null], ['12a', null], ['-1', null], ['1.5', null]])('%s is %s', (typed, want) => {
    expect(smsPerDay(typed)).toBe(want)
  })
})
