import { describe, expect, it } from 'vitest'
import { compareVersions, isoFromTashkentInput, isVersion, maintenanceConfirmation, offeredVersion, platformConfirmation, tashkentInputValue } from '@/lib/admin/app-policy'
import type { AdminMaintenanceSettings, AdminMobileAppSettings, AdminPlatformPolicy } from '@/lib/admin/types'

const platform = (p: Partial<AdminPlatformPolicy> = {}): AdminPlatformPolicy => ({
  minimumVersion: null,
  forceUpdate: false,
  status: 'not_released',
  storeUrl: null,
  storeUrlMatchesApp: false,
  enforcedMinimum: null,
  ...p,
})

describe('versions as the server reads them (x.y.z, each part 0–9999, no build)', () => {
  it('accepts and refuses', () => {
    for (const v of ['0.0.0', '1.2.0', '9999.9999.9999', '10.0.1']) expect(isVersion(v)).toBe(true)
    for (const v of ['1.2', '1.2.0+15', '01.2.0', '10000.0.0', '', ' 1.2.0', 'a.b.c']) expect(isVersion(v)).toBe(false)
  })
  it('compares part by part, not as text', () => {
    expect(compareVersions('1.10.0', '1.9.0')).toBeGreaterThan(0)
    expect(compareVersions('1.2.0', '1.2.0')).toBe(0)
    expect(compareVersions('0.9.9', '1.0.0')).toBeLessThan(0)
  })
})

describe('the version offered on a platform', () => {
  const app = (status: AdminPlatformPolicy['status']): AdminMobileAppSettings => ({
    latestVersion: '1.2.0',
    latestBuild: 15,
    releaseNotes: null,
    android: platform({ status }),
    ios: platform(),
    legacyMinimumVersion: null,
  })
  it('only while the platform’s status is released', () => {
    expect(offeredVersion(app('released'), 'android')).toBe('1.2.0')
    expect(offeredVersion(app('rolling_out'), 'android')).toBeNull()
    expect(offeredVersion(app('released'), 'ios')).toBeNull()
  })
})

describe('the confirmation before a platform save (docs/plan/P0-app-policy.md: Admin panel UI, the confirmation dialog)', () => {
  it('turning force update on names who is refused and the other platform', () => {
    expect(platformConfirmation('android', platform(), { minimumVersion: '1.1.0', forceUpdate: true })).toBe('1.1.0 dan eski Android ilovalar ishlamay qoladi. iOS’ga ta’sir qilmaydi.')
    expect(platformConfirmation('ios', platform(), { minimumVersion: '2.0.0', forceUpdate: true })).toBe('2.0.0 dan eski iOS ilovalar ishlamay qoladi. Android’ga ta’sir qilmaydi.')
  })
  it('raising the minimum while force update is on', () => {
    const on = platform({ forceUpdate: true, minimumVersion: '1.1.0' })
    expect(platformConfirmation('android', on, { minimumVersion: '1.2.0', forceUpdate: true })).toBe('1.2.0 dan eski Android ilovalar ishlamay qoladi. iOS’ga ta’sir qilmaydi.')
    expect(platformConfirmation('android', on, { minimumVersion: '1.10.0', forceUpdate: true })).not.toBeNull()
  })
  it('nothing to confirm: off, lowered, unchanged', () => {
    const on = platform({ forceUpdate: true, minimumVersion: '1.1.0' })
    expect(platformConfirmation('android', on, { minimumVersion: '1.1.0', forceUpdate: false })).toBeNull()
    expect(platformConfirmation('android', on, { minimumVersion: '1.0.0', forceUpdate: true })).toBeNull()
    expect(platformConfirmation('android', on, { minimumVersion: '1.1.0', forceUpdate: true })).toBeNull()
    expect(platformConfirmation('android', platform(), { minimumVersion: '1.1.0', forceUpdate: false })).toBeNull()
  })
})

describe('the confirmation before a maintenance save', () => {
  const off: AdminMaintenanceSettings = { enabled: false, message: null, startsAt: null, endsAt: null, state: 'off' }
  const now = new Date('2026-12-10T21:00:00Z')
  it('turning it on now, without an end', () => {
    expect(maintenanceConfirmation(off, { enabled: true, startsAt: null, endsAt: null }, now)).toBe(
      'Mobil ilova hozir texnik tanaffusga o‘tadi: foydalanuvchilar ilovadan foydalana olmaydi. Admin panel va sayt ishlayveradi. Tanaffus siz o‘chirmaguningizcha davom etadi.',
    )
  })
  it('scheduled, with an end, in Tashkent time', () => {
    expect(maintenanceConfirmation(off, { enabled: true, startsAt: '2026-12-10T22:00:00Z', endsAt: '2026-12-11T01:30:00Z' }, now)).toBe(
      'Mobil ilova 11.12.2026 03:00 dan texnik tanaffusga o‘tadi: foydalanuvchilar ilovadan foydalana olmaydi. Admin panel va sayt ishlayveradi. Tanaffus 11.12.2026 06:30 da o‘zi tugaydi.',
    )
  })
  it('a start already past is "now"; turning it off or keeping it as saved needs no confirmation', () => {
    expect(maintenanceConfirmation(off, { enabled: true, startsAt: '2026-12-10T20:00:00Z', endsAt: null }, now)).toContain('hozir texnik tanaffusga o‘tadi')
    const on: AdminMaintenanceSettings = { enabled: true, message: 'x', startsAt: null, endsAt: null, state: 'active' }
    expect(maintenanceConfirmation(on, { enabled: false, startsAt: null, endsAt: null }, now)).toBeNull()
    expect(maintenanceConfirmation(on, { enabled: true, startsAt: null, endsAt: null }, now)).toBeNull()
    expect(maintenanceConfirmation(on, { enabled: true, startsAt: '2026-12-11T00:00:00Z', endsAt: null }, now)).not.toBeNull()
  })
})

describe('the time boxes are Tashkent time', () => {
  it('a stored time shown in its box, and back', () => {
    expect(tashkentInputValue('2026-12-10T21:00:00Z')).toBe('2026-12-11T02:00')
    expect(tashkentInputValue(null)).toBe('')
    expect(isoFromTashkentInput('2026-12-11T02:00')).toBe('2026-12-10T21:00:00.000Z')
    expect(isoFromTashkentInput('')).toBeNull()
  })
  it('something that is not a date and time is refused', () => {
    expect(() => isoFromTashkentInput('ertaga')).toThrow()
    expect(() => isoFromTashkentInput('2026-02-31T10:00')).toThrow()
    expect(() => isoFromTashkentInput('2026-12-10T25:00')).toThrow()
  })
})
