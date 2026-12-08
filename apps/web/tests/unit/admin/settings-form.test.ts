import { describe, expect, it } from 'vitest'
import { AdminApiError } from '@/lib/admin/api'
import { forceUpdateNeeds, storeRefusalPlatform, orNull, PART_ORDER, partOfField, partRequest, savedValues, wholeNumber, type Values } from '@/lib/admin/settings-form'
import type { AdminSettings } from '@/lib/admin/types'

const MESSAGES = { buildInvalid: 'build?', budgetInvalid: 'budget?' }

const platform = { status: 'released', minimumVersion: '', forceUpdate: false, storeUrl: '' } as const
const values = (over: Partial<Values> = {}): Values => ({
  support: { email: '', telegram: '', faqUrl: '' },
  budget: { budget: '' },
  maintenance: { enabled: false, message: '', startsAt: '', endsAt: '' },
  release: { latestVersion: '', latestBuild: '', releaseNotes: '' },
  android: { ...platform },
  ios: { ...platform },
  ...over,
})

describe('a text box as the API takes it', () => {
  it('trims, and an empty or blank box is null', () => {
    expect(orNull('  a@b.uz ')).toBe('a@b.uz')
    expect(orNull('')).toBeNull()
    expect(orNull('   ')).toBeNull()
  })

  it('reads a whole number with spaces between thousands; empty is null; anything else is refused with the given words', () => {
    expect(wholeNumber('1 500', 'no')).toBe(1500)
    expect(wholeNumber(' 0 ', 'no')).toBe(0)
    expect(wholeNumber('', 'no')).toBeNull()
    expect(wholeNumber('  ', 'no')).toBeNull()
    for (const text of ['12.5', '50$', '-3', '1e3', '١٢']) expect(() => wholeNumber(text, 'no'), text).toThrow('no')
  })
})

describe('the saved settings as the boxes hold them', () => {
  it('writes none as an empty box, numbers as text and times in Tashkent time; the store links go to their platform', () => {
    const s = {
      support: { email: 'help@lookly.uz', telegram: null, faqUrl: null },
      aiBudget: { monthlyBudgetUsd: 1500 },
      maintenance: { enabled: true, message: 'Tez orada', startsAt: '2026-12-10T21:00:00Z', endsAt: null, state: 'scheduled' },
      mobileApp: {
        latestVersion: '1.2.0',
        latestBuild: null,
        releaseNotes: null,
        android: { status: 'released', minimumVersion: '1.0.0', forceUpdate: true },
        ios: { status: 'in_review', minimumVersion: null, forceUpdate: false },
      },
      stores: { googlePlay: 'https://play.google.com/store/apps/details?id=uz.lookly.app', appStore: null },
    } as unknown as AdminSettings
    expect(savedValues(s)).toEqual({
      support: { email: 'help@lookly.uz', telegram: '', faqUrl: '' },
      budget: { budget: '1500' },
      maintenance: { enabled: true, message: 'Tez orada', startsAt: '11.12.2026 02:00', endsAt: '' },
      release: { latestVersion: '1.2.0', latestBuild: '', releaseNotes: '' },
      android: { status: 'released', minimumVersion: '1.0.0', forceUpdate: true, storeUrl: 'https://play.google.com/store/apps/details?id=uz.lookly.app' },
      ios: { status: 'in_review', minimumVersion: '', forceUpdate: false, storeUrl: '' },
    })
  })
})

describe('the request each part sends', () => {
  it('the two store links are one PUT; an empty link is null', () => {
    const v = values({ android: { ...platform, storeUrl: ' https://play.google.com/x ' } })
    expect(partRequest('stores', v, MESSAGES)).toEqual({ path: 'stores', body: { googlePlay: 'https://play.google.com/x', appStore: null }, taken: ['stores', 'mobileApp', 'effective'] })
  })

  it('the release sends the build as a number, and refuses a build that is no whole number', () => {
    const v = values({ release: { latestVersion: '1.2.0', latestBuild: '1 042', releaseNotes: '  ' } })
    expect(partRequest('release', v, MESSAGES)).toEqual({ path: 'mobile-app', body: { latestVersion: '1.2.0', latestBuild: 1042, releaseNotes: null }, taken: ['mobileApp', 'effective'] })
    expect(() => partRequest('release', values({ release: { latestVersion: '', latestBuild: '12a', releaseNotes: '' } }), MESSAGES)).toThrow('build?')
  })

  it('each platform sends its own minimum, force update and status, not its store link', () => {
    const v = values({ ios: { status: 'rolling_out', minimumVersion: '1.1.0', forceUpdate: true, storeUrl: 'https://apps.apple.com/x' } })
    expect(partRequest('ios', v, MESSAGES)).toEqual({ path: 'mobile-app/ios', body: { minimumVersion: '1.1.0', forceUpdate: true, status: 'rolling_out' }, taken: ['mobileApp', 'effective'] })
    expect(partRequest('android', v, MESSAGES).body).toEqual({ minimumVersion: null, forceUpdate: false, status: 'released' })
  })

  it('maintenance sends its times in UTC and refuses a time in another form', () => {
    const v = values({ maintenance: { enabled: true, message: 'Yangilanmoqda', startsAt: '11.12.2026 02:00', endsAt: '' } })
    expect(partRequest('maintenance', v, MESSAGES)).toEqual({
      path: 'maintenance',
      body: { enabled: true, message: 'Yangilanmoqda', startsAt: '2026-12-10T21:00:00.000Z', endsAt: null },
      taken: ['maintenance', 'effective'],
    })
    expect(() => partRequest('maintenance', values({ maintenance: { enabled: true, message: 'x', startsAt: 'ertaga', endsAt: '' } }), MESSAGES)).toThrow('kk.oo.yyyy ss:dd')
  })

  it('support and the budget', () => {
    const v = values({ support: { email: 'a@b.uz', telegram: '', faqUrl: '' }, budget: { budget: '2 000' } })
    expect(partRequest('support', v, MESSAGES)).toEqual({ path: 'support', body: { email: 'a@b.uz', telegram: null, faqUrl: null }, taken: ['support'] })
    expect(partRequest('budget', v, MESSAGES)).toEqual({ path: 'ai-budget', body: { monthlyBudgetUsd: 2000 }, taken: ['aiBudget'] })
    expect(() => partRequest('budget', values({ budget: { budget: '50$' } }), MESSAGES)).toThrow('budget?')
  })
})

describe('the part a box belongs to', () => {
  it('a store link is the stores part, the other platform boxes their platform', () => {
    expect(partOfField('android', 'storeUrl')).toBe('stores')
    expect(partOfField('ios', 'storeUrl')).toBe('stores')
    expect(partOfField('ios', 'minimumVersion')).toBe('ios')
    expect(partOfField('release', 'latestBuild')).toBe('release')
    expect(partOfField('budget', 'budget')).toBe('budget')
  })

  it('a store link is sent before the force update it allows, the version before a minimum', () => {
    expect(PART_ORDER.indexOf('stores')).toBeLessThan(PART_ORDER.indexOf('android'))
    expect(PART_ORDER.indexOf('release')).toBeLessThan(PART_ORDER.indexOf('ios'))
  })
})

describe('what force update still needs', () => {
  it('nothing while it is off', () => {
    expect(forceUpdateNeeds({ status: 'not_released', minimumVersion: '', forceUpdate: false, storeUrl: '' }, '')).toEqual([])
  })

  it('each missing piece, in the order the admin fills them', () => {
    expect(forceUpdateNeeds({ status: 'in_review', minimumVersion: ' ', forceUpdate: true, storeUrl: '' }, '')).toEqual(['released', 'store', 'latest', 'minimum'])
    expect(forceUpdateNeeds({ status: 'released', minimumVersion: '1.0.0', forceUpdate: true, storeUrl: 'https://play.google.com/x' }, '1.2.0')).toEqual([])
    expect(forceUpdateNeeds({ status: 'released', minimumVersion: '1.0.0', forceUpdate: true, storeUrl: 'https://play.google.com/x' }, '  ')).toEqual(['latest'])
  })
})

describe('the platform a refused store-link save is about', () => {
  const refusal = (...paths: string[]) => new AdminApiError('x', 'VALIDATION_ERROR', 400, paths.map((path) => ({ path, message: 'x' })))
  it('the link the server names; neither when it names both, none, or the error is not the server\'s', () => {
    expect(storeRefusalPlatform(refusal('googlePlay'))).toBe('android')
    expect(storeRefusalPlatform(refusal('appStore', 'appStore'))).toBe('ios')
    expect(storeRefusalPlatform(refusal('googlePlay', 'appStore'))).toBeNull()
    expect(storeRefusalPlatform(refusal())).toBeNull()
    expect(storeRefusalPlatform(new Error('network'))).toBeNull()
  })
})
