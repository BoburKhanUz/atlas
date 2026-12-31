import { readFileSync } from 'fs'
import path from 'path'
import { describe, expect, it } from 'vitest'
import { confirmMessage, FEATURES, featuresRequest, serverLack, smsWorks, switchLocked } from '@/lib/admin/features'
import type { AdminFeatureSettings } from '@/lib/admin/types'

// Funksiyalar (P1.4; SMS sign-in, docs/plan/B9.md; the e-mail code, docs/plan/B9-email.md; the buying advisor,
// docs/plan/BA2.md): which switches the panel
// shows, what a save sends, what the server itself lacks, and which turns ask first.
const contract = JSON.parse(readFileSync(path.resolve(__dirname, '../../../../../docs/api/openapi.json'), 'utf8'))
const schemas = contract.components.schemas

const features = (over: Partial<AdminFeatureSettings> = {}): AdminFeatureSettings => ({
  stylist: true,
  colorProfile: true,
  visionAi: true,
  outfitAi: true,
  smsSignIn: false,
  emailVerification: false,
  buyingAdvisor: false,
  demoSignIn: false,
  serverAi: { stylist: true, visionAi: true, outfitAi: true },
  serverSms: true,
  serverMail: true,
  serverColorProfile: true,
  ...over,
})

describe('the switches', () => {
  it('are every switch the contract lets the owner save, the buying advisor after the AI, then SMS sign-in and the e-mail code, the store reviewers\' sign-in last', () => {
    expect([...FEATURES]).toEqual(['stylist', 'colorProfile', 'visionAi', 'outfitAi', 'buyingAdvisor', 'smsSignIn', 'emailVerification', 'demoSignIn'])
    expect([...FEATURES].sort()).toEqual(Object.keys(schemas.AdminFeatureSettingsRequest.properties).sort())
  })

  it('the settings type names every field the contract serves', () => {
    expect(Object.keys(features()).sort()).toEqual(Object.keys(schemas.AdminFeatureSettings.properties).sort())
  })
})

describe('a save', () => {
  it('sends all eight switches as they are, with the one turned', () => {
    expect(featuresRequest(features(), 'emailVerification', true)).toEqual({
      stylist: true,
      colorProfile: true,
      visionAi: true,
      outfitAi: true,
      buyingAdvisor: false,
      smsSignIn: false,
      emailVerification: true,
      demoSignIn: false,
    })
    expect(featuresRequest(features({ emailVerification: true, smsSignIn: true }), 'stylist', false)).toEqual({
      stylist: false,
      colorProfile: true,
      visionAi: true,
      outfitAi: true,
      buyingAdvisor: false,
      smsSignIn: true,
      emailVerification: true,
      demoSignIn: false,
    })
    expect(featuresRequest(features(), 'buyingAdvisor', true).buyingAdvisor).toBe(true)
    expect(featuresRequest(features(), 'demoSignIn', true).demoSignIn).toBe(true)
  })

  it('never sends the read-only server fields', () => {
    const body = featuresRequest(features(), 'smsSignIn', true)
    expect(Object.keys(body).sort()).toEqual(Object.keys(schemas.AdminFeatureSettingsRequest.properties).sort())
  })
})

describe('what the server itself lacks', () => {
  it('no mail: the e-mail code says so, and nothing else does', () => {
    const f = features({ serverMail: false })
    expect(serverLack(f, 'emailVerification')).toBe('serverMailOff')
    for (const k of FEATURES.filter((k) => k !== 'emailVerification')) expect(serverLack(f, k), k).toBeNull()
  })

  it('mail configured: no note under the e-mail code', () => {
    expect(serverLack(features(), 'emailVerification')).toBeNull()
  })

  it('no SMS provider: the SMS switch; an AI switch off on the server: its three AI features, not the colour profile', () => {
    expect(serverLack(features({ serverSms: false }), 'smsSignIn')).toBe('serverSmsOff')
    // A code reaches a phone only with both the switch and a provider.
    expect([true, false].flatMap((smsSignIn) => [true, false].map((serverSms) => smsWorks(features({ smsSignIn, serverSms }))))).toEqual([true, false, false, false])
    expect(serverLack(features({ serverSms: false }), 'emailVerification')).toBeNull()
    const noAi = features({ serverAi: { stylist: false, visionAi: false, outfitAi: false } })
    expect(FEATURES.map((k) => serverLack(noAi, k))).toEqual(['serverAiOff', null, 'serverAiOff', 'serverAiOff', 'serverAiOff', null, null, null])
  })

  it('the buying advisor needs the server’s vision AI, and only that', () => {
    expect(serverLack(features({ serverAi: { stylist: true, visionAi: false, outfitAi: true } }), 'buyingAdvisor')).toBe('serverAiOff')
    expect(serverLack(features({ serverAi: { stylist: false, visionAi: true, outfitAi: false } }), 'buyingAdvisor')).toBeNull()
  })
})

describe('the colour profile (off until the legal review; owner decision of 2026-12-28)', () => {
  it('says so while the server’s own flag does not allow it, and cannot be turned on', () => {
    const f = features({ serverColorProfile: false, colorProfile: false })
    expect(serverLack(f, 'colorProfile')).toBe('serverColorProfileOff')
    expect(switchLocked(f, 'colorProfile')).toBe(true)
    for (const k of FEATURES.filter((k) => k !== 'colorProfile')) {
      expect(serverLack(f, k), k).toBeNull()
      expect(switchLocked(f, k), k).toBe(false)
    }
  })

  it('once on it can always be turned off, and with the flag it can be turned either way', () => {
    expect(switchLocked(features({ serverColorProfile: false, colorProfile: true }), 'colorProfile')).toBe(false)
    expect(switchLocked(features({ colorProfile: false }), 'colorProfile')).toBe(false)
    expect(serverLack(features(), 'colorProfile')).toBeNull()
  })
})

describe('a switch that cannot be turned', () => {
  it('the e-mail code cannot be turned on while the server cannot send mail', () => {
    expect(switchLocked(features({ serverMail: false }), 'emailVerification')).toBe(true)
  })

  it('but once on it can always be turned off, mail or not', () => {
    expect(switchLocked(features({ serverMail: false, emailVerification: true }), 'emailVerification')).toBe(false)
  })

  it('with mail, and every other switch whatever the server lacks, can be turned', () => {
    expect(switchLocked(features(), 'emailVerification')).toBe(false)
    const lacking = features({ serverMail: false, serverSms: false, serverAi: { stylist: false, visionAi: false, outfitAi: false } })
    for (const k of FEATURES.filter((k) => k !== 'emailVerification')) expect(switchLocked(lacking, k), k).toBe(false)
  })
})

describe('which turns ask first', () => {
  it('turning any switch off names what users lose', () => {
    for (const k of FEATURES) expect(confirmMessage(k, false), k).toBe(`featureOff.${k}`)
  })

  it('turning on asks only for SMS sign-in (paid SMS), the e-mail code (older apps cannot register), the buying advisor (paid AI), the colour profile (the legal review) and the store reviewers\' sign-in (everybody sees it)', () => {
    expect(confirmMessage('colorProfile', true)).toBe('featureOn.colorProfile')
    expect(confirmMessage('smsSignIn', true)).toBe('featureOn.smsSignIn')
    expect(confirmMessage('emailVerification', true)).toBe('featureOn.emailVerification')
    expect(confirmMessage('buyingAdvisor', true)).toBe('featureOn.buyingAdvisor')
    expect(confirmMessage('demoSignIn', true)).toBe('featureOn.demoSignIn')
    for (const k of ['stylist', 'visionAi', 'outfitAi'] as const) expect(confirmMessage(k, true), k).toBeNull()
  })
})
