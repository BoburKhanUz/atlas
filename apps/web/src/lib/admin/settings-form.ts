import { AdminApiError } from './api'
import { isoFromTashkentText, tashkentTextValue } from './app-policy'
import type { ReleaseStatus } from './labels'
import type { AdminSettings, Platform } from './types'

/**
 * The settings page's form (docs/plan/W3.md): the values as its boxes hold them, the PUT each changed part sends, and
 * the rules read from the boxes before anything is sent. The server checks and audits every value again.
 */

type PlatformValues = { status: ReleaseStatus; minimumVersion: string; forceUpdate: boolean; storeUrl: string }

/** The editable values, as the boxes hold them. */
export type Values = {
  support: { email: string; telegram: string; faqUrl: string }
  budget: { budget: string }
  maintenance: { enabled: boolean; message: string; startsAt: string; endsAt: string }
  release: { latestVersion: string; latestBuild: string; releaseNotes: string }
  android: PlatformValues
  ios: PlatformValues
}
export type Group = keyof Values
export type Edits = { [G in Group]?: Partial<Values[G]> }

export function savedValues(s: AdminSettings): Values {
  const platform = (p: Platform): PlatformValues => ({
    status: s.mobileApp[p].status,
    minimumVersion: s.mobileApp[p].minimumVersion ?? '',
    forceUpdate: s.mobileApp[p].forceUpdate,
    storeUrl: (p === 'android' ? s.stores.googlePlay : s.stores.appStore) ?? '',
  })
  return {
    support: { email: s.support.email ?? '', telegram: s.support.telegram ?? '', faqUrl: s.support.faqUrl ?? '' },
    budget: { budget: s.aiBudget.monthlyBudgetUsd === null ? '' : String(s.aiBudget.monthlyBudgetUsd) },
    maintenance: { enabled: s.maintenance.enabled, message: s.maintenance.message ?? '', startsAt: tashkentTextValue(s.maintenance.startsAt), endsAt: tashkentTextValue(s.maintenance.endsAt) },
    release: { latestVersion: s.mobileApp.latestVersion ?? '', latestBuild: s.mobileApp.latestBuild === null ? '' : String(s.mobileApp.latestBuild), releaseNotes: s.mobileApp.releaseNotes ?? '' },
    android: platform('android'),
    ios: platform('ios'),
  }
}

/** A text box's value as the API takes it: trimmed, and empty clears it. */
export const orNull = (text: string) => (text.trim() === '' ? null : text.trim())

/** A whole number typed with spaces between thousands allowed ("1 500"), or null for an empty box; throws `message` for anything else. */
export function wholeNumber(text: string, message: string): number | null {
  const digits = text.replace(/\s/g, '')
  if (digits === '') return null
  if (!/^\d+$/.test(digits)) throw new Error(message)
  return Number(digits)
}

/** The PUTs, each with the fields it saves. A part is sent when one of its fields changed. */
export type PartKey = 'stores' | 'release' | 'android' | 'ios' | 'maintenance' | 'support' | 'budget'
export const PART_FIELDS: Record<PartKey, [Group, string[]][]> = {
  stores: [
    ['android', ['storeUrl']],
    ['ios', ['storeUrl']],
  ],
  release: [['release', ['latestVersion', 'latestBuild', 'releaseNotes']]],
  android: [['android', ['status', 'minimumVersion', 'forceUpdate']]],
  ios: [['ios', ['status', 'minimumVersion', 'forceUpdate']]],
  maintenance: [['maintenance', ['enabled', 'message', 'startsAt', 'endsAt']]],
  support: [['support', ['email', 'telegram', 'faqUrl']]],
  budget: [['budget', ['budget']]],
}
/** The order a save tries the parts in: a store link before the force update it allows, the version before a minimum. */
export const PART_ORDER: PartKey[] = ['stores', 'release', 'android', 'ios', 'maintenance', 'support', 'budget']

/** The part that saves a box. */
export function partOfField(g: Group, field: string): PartKey {
  const found = PART_ORDER.find((p) => PART_FIELDS[p].some(([pg, fields]) => pg === g && fields.includes(field)))
  if (found === undefined) throw new Error(`no part saves ${g}.${field}`)
  return found
}

/**
 * A part's PUT: its path under /api/admin/v1/settings/, its body, and the parts of the answer (which holds every
 * setting) that this PUT changes, the only ones taken from it: another save's answer may come in between.
 * Throws, with words for the admin, where a box cannot be read (a number, a time).
 */
export function partRequest(p: PartKey, v: Values, messages: { buildInvalid: string; budgetInvalid: string }): { path: string; body: unknown; taken: (keyof AdminSettings)[] } {
  switch (p) {
    case 'stores':
      return { path: 'stores', body: { googlePlay: orNull(v.android.storeUrl), appStore: orNull(v.ios.storeUrl) }, taken: ['stores', 'mobileApp', 'effective'] }
    case 'release':
      return {
        path: 'mobile-app',
        body: { latestVersion: orNull(v.release.latestVersion), latestBuild: wholeNumber(v.release.latestBuild, messages.buildInvalid), releaseNotes: orNull(v.release.releaseNotes) },
        taken: ['mobileApp', 'effective'],
      }
    case 'android':
    case 'ios':
      return { path: `mobile-app/${p}`, body: { minimumVersion: orNull(v[p].minimumVersion), forceUpdate: v[p].forceUpdate, status: v[p].status }, taken: ['mobileApp', 'effective'] }
    case 'maintenance':
      return {
        path: 'maintenance',
        body: { enabled: v.maintenance.enabled, message: orNull(v.maintenance.message), startsAt: isoFromTashkentText(v.maintenance.startsAt), endsAt: isoFromTashkentText(v.maintenance.endsAt) },
        taken: ['maintenance', 'effective'],
      }
    case 'support':
      return { path: 'support', body: { email: orNull(v.support.email), telegram: orNull(v.support.telegram), faqUrl: orNull(v.support.faqUrl) }, taken: ['support'] }
    case 'budget':
      return { path: 'ai-budget', body: { monthlyBudgetUsd: wholeNumber(v.budget.budget, messages.budgetInvalid) }, taken: ['aiBudget'] }
  }
}

export type ForceUpdateNeed = 'released' | 'store' | 'latest' | 'minimum'

/** What a platform's force update still lacks, read from the boxes as they are now (the server checks the same: P0-app-policy.md); none while it is off. */
export function forceUpdateNeeds(v: PlatformValues, latestVersion: string): ForceUpdateNeed[] {
  if (!v.forceUpdate) return []
  const out: ForceUpdateNeed[] = []
  if (v.status !== 'released') out.push('released')
  if (v.storeUrl.trim() === '') out.push('store')
  if (latestVersion.trim() === '') out.push('latest')
  if (v.minimumVersion.trim() === '') out.push('minimum')
  return out
}

/** The platform a refused store-link save is about (the server names the link: googlePlay or appStore); null when it names neither. */
export function storeRefusalPlatform(err: unknown): Platform | null {
  if (!(err instanceof AdminApiError)) return null
  const paths = new Set(err.details.map((d) => d.path))
  if (paths.has('googlePlay') && !paths.has('appStore')) return 'android'
  if (paths.has('appStore') && !paths.has('googlePlay')) return 'ios'
  return null
}
