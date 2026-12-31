import type { AdminFeatureSettings } from './types'

/**
 * Funksiyalar (P1.4, docs/plan/P1-admin-insights.md; SMS sign-in, docs/plan/B9.md; the e-mail code at registration,
 * docs/plan/B9-email.md; the buying advisor, docs/plan/BA2.md; the store reviewers' sign-in,
 * docs/plan/RV-store-reviewers.md): the owner's switches, in the order the panel shows them.
 */
export const FEATURES = ['stylist', 'colorProfile', 'visionAi', 'outfitAi', 'buyingAdvisor', 'smsSignIn', 'emailVerification', 'demoSignIn'] as const
export type FeatureKey = (typeof FEATURES)[number]

/** PUT /settings/features: every switch as it stands, with `key` turned to `on`. */
export function featuresRequest(features: AdminFeatureSettings, key: FeatureKey, on: boolean): Record<FeatureKey, boolean> {
  const body = Object.fromEntries(FEATURES.map((k) => [k, features[k]])) as Record<FeatureKey, boolean>
  body[key] = on
  return body
}

/** The admin.settings message naming what the server itself lacks for the feature to work, or null. */
export function serverLack(features: AdminFeatureSettings, key: FeatureKey): 'serverSmsOff' | 'serverMailOff' | 'serverColorProfileOff' | 'serverAiOff' | null {
  switch (key) {
    case 'smsSignIn':
      return features.serverSms ? null : 'serverSmsOff'
    case 'emailVerification':
      return features.serverMail ? null : 'serverMailOff'
    case 'colorProfile':
      return features.serverColorProfile ? null : 'serverColorProfileOff'
    case 'buyingAdvisor':
      // A check is the vision AI's analysis of a photo: none without it.
      return features.serverAi.visionAi ? null : 'serverAiOff'
    case 'demoSignIn':
      return null
    default:
      return features.serverAi[key] ? null : 'serverAiOff'
  }
}

/** Whether a code by SMS reaches anybody: the switch is on and the server has a provider. */
export const smsWorks = (features: AdminFeatureSettings) => features.smsSignIn && features.serverSms

/**
 * The e-mail code cannot be turned on while the server cannot send mail: no code could reach anyone; nor the colour
 * profile while the server's own flag does not allow it. Once on, either can always be turned off.
 */
export function switchLocked(features: AdminFeatureSettings, key: FeatureKey): boolean {
  if (features[key]) return false
  return (key === 'emailVerification' && !features.serverMail) || (key === 'colorProfile' && !features.serverColorProfile)
}

/**
 * The admin.settings message a turn asks to confirm, or null to save at once: turning any switch off names what users
 * lose; turning SMS sign-in on names the paid SMS, turning the e-mail code on the older apps that cannot register, and
 * turning the buying advisor on the paid AI analysis every check is, turning the colour profile on the legal review
 * it waits for, and turning the store reviewers' sign-in on who it is for.
 */
export function confirmMessage(
  key: FeatureKey,
  on: boolean,
): `featureOff.${FeatureKey}` | 'featureOn.smsSignIn' | 'featureOn.emailVerification' | 'featureOn.buyingAdvisor' | 'featureOn.colorProfile' | 'featureOn.demoSignIn' | null {
  if (!on) return `featureOff.${key}`
  if (key === 'smsSignIn' || key === 'emailVerification' || key === 'buyingAdvisor' || key === 'colorProfile' || key === 'demoSignIn') return `featureOn.${key}`
  return null
}
