/**
 * The mobile app's version policy and maintenance mode as Tizim sozlamalari
 * edits them (docs/plan/P0-app-policy.md): the version rule the server uses,
 * the version a platform offers, the confirmations before a save that can
 * stop users, and the Tashkent-time boxes.
 */
import { tashkentDateTime } from './format'
import type { AdminMaintenanceSettings, AdminMobileAppSettings, AdminPlatformPolicy, Platform } from './types'

const VERSION = /^(0|[1-9]\d{0,3})\.(0|[1-9]\d{0,3})\.(0|[1-9]\d{0,3})$/

/** A version as the server takes it: x.y.z, each part 0–9999, no build number (appversion.ParseMinimum). */
export function isVersion(s: string): boolean {
  return VERSION.test(s)
}

/** Negative, zero or positive as a comes before, with or after b (both valid versions). */
export function compareVersions(a: string, b: string): number {
  const pa = a.split('.').map(Number)
  const pb = b.split('.').map(Number)
  for (let i = 0; i < 3; i++) if (pa[i] !== pb[i]) return pa[i] - pb[i]
  return 0
}

export const PLATFORM_NAMES: Record<Platform, string> = { android: 'Android', ios: 'iOS' }
const OTHER: Record<Platform, Platform> = { android: 'ios', ios: 'android' }

/** The released version offered on the platform: only while its status is released (the server's rule). */
export function offeredVersion(app: AdminMobileAppSettings, platform: Platform): string | null {
  return app[platform].status === 'released' ? app.latestVersion : null
}

/**
 * The confirmation a platform save needs (docs/plan/P0-app-policy.md: Admin panel UI, the confirmation dialog): turning force update on, or raising the minimum while it is on, refuses
 * the apps below the minimum. null when nothing more is refused than before.
 */
export function platformConfirmation(platform: Platform, saved: AdminPlatformPolicy, next: { minimumVersion: string | null; forceUpdate: boolean }): string | null {
  const minimum = next.minimumVersion
  if (!next.forceUpdate || minimum === null || !isVersion(minimum)) return null
  const raised = !saved.forceUpdate || saved.minimumVersion === null || !isVersion(saved.minimumVersion) || compareVersions(minimum, saved.minimumVersion) > 0
  if (!raised) return null
  return `${minimum} dan eski ${PLATFORM_NAMES[platform]} ilovalar ishlamay qoladi. ${PLATFORM_NAMES[OTHER[platform]]}’ga ta’sir qilmaydi.`
}

/**
 * The confirmation a maintenance save needs (docs/plan/P0-app-policy.md: Admin panel UI, the confirmation dialog): turning it on, or moving its times while it is on. null when it is
 * turned off or kept as saved.
 */
export function maintenanceConfirmation(saved: AdminMaintenanceSettings, next: { enabled: boolean; startsAt: string | null; endsAt: string | null }, now: Date): string | null {
  if (!next.enabled) return null
  const same = (a: string | null, b: string | null) => (a === null || b === null ? a === b : Date.parse(a) === Date.parse(b))
  if (saved.enabled && same(saved.startsAt, next.startsAt) && same(saved.endsAt, next.endsAt)) return null
  const start = next.startsAt !== null && Date.parse(next.startsAt) > now.getTime() ? `${tashkentDateTime(next.startsAt)} dan` : 'hozir'
  const end = next.endsAt === null ? 'Tanaffus siz o‘chirmaguningizcha davom etadi.' : `Tanaffus ${tashkentDateTime(next.endsAt)} da o‘zi tugaydi.`
  return `Mobil ilova ${start} texnik tanaffusga o‘tadi: foydalanuvchilar ilovadan foydalana olmaydi. Admin panel va sayt ishlayveradi. ${end}`
}

const TASHKENT_OFFSET_MS = 5 * 60 * 60 * 1000
const two = (n: number) => String(n).padStart(2, '0')

/** A stored time in Tashkent time in the ISO form ("2026-12-11T02:00"), the step tashkentTextValue writes from; '' for none. */
export function tashkentInputValue(iso: string | null): string {
  if (iso === null) return ''
  const d = new Date(Date.parse(iso) + TASHKENT_OFFSET_MS)
  return `${d.getUTCFullYear()}-${two(d.getUTCMonth() + 1)}-${two(d.getUTCDate())}T${two(d.getUTCHours())}:${two(d.getUTCMinutes())}`
}

const INPUT = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})$/

/** A Tashkent time in the ISO form as the API takes it (UTC), the step isoFromTashkentText reads through; null for ''. Throws for anything else. */
export function isoFromTashkentInput(value: string): string | null {
  if (value === '') return null
  const m = INPUT.exec(value)
  if (!m) throw new Error('Vaqt to‘liq sana va vaqt bo‘lsin')
  const [year, month, day, hour, minute] = m.slice(1).map(Number)
  const iso = new Date(Date.UTC(year, month - 1, day, hour, minute) - TASHKENT_OFFSET_MS).toISOString()
  // A day or hour that does not exist (31 February, 25:00) would roll over into another time: refused.
  if (tashkentInputValue(iso) !== value) throw new Error('Vaqt to‘liq sana va vaqt bo‘lsin')
  return iso
}

const TEXT_FORM = 'Vaqtni kk.oo.yyyy ss:dd ko‘rinishida yozing, masalan 25.12.2026 02:00'
const TEXT = /^(\d{1,2})\.(\d{1,2})\.(\d{4}) +(\d{1,2}):(\d{2})$/

/** A stored time as the panel writes it, in Tashkent time ("11.12.2026 02:00"); '' for none. */
export function tashkentTextValue(iso: string | null): string {
  const input = INPUT.exec(tashkentInputValue(iso))
  return input === null ? '' : `${input[3]}.${input[2]}.${input[1]} ${input[4]}:${input[5]}`
}

/** A Tashkent time as typed (kk.oo.yyyy ss:dd) as the API takes it (UTC); null for an empty box. Throws for anything else. */
export function isoFromTashkentText(text: string): string | null {
  const t = text.trim()
  if (t === '') return null
  const m = TEXT.exec(t)
  if (!m) throw new Error(TEXT_FORM)
  const [day, month, year, hour] = [m[1], m[2], m[3], m[4]].map(Number)
  try {
    return isoFromTashkentInput(`${year}-${two(month)}-${two(day)}T${two(hour)}:${m[5]}`)
  } catch {
    throw new Error(TEXT_FORM)
  }
}
