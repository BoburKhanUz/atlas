// The mobile app's part of Tizim sozlamalari (docs/plan/P0-app-policy.md) as the API answers it, for the specs that
// answer the settings themselves.
export type ReleaseStatus = 'not_released' | 'in_review' | 'rolling_out' | 'released'
export type PlatformPolicy = {
  minimumVersion: string | null
  forceUpdate: boolean
  status: ReleaseStatus
  storeUrl: string | null
  storeUrlMatchesApp: boolean
  enforcedMinimum: string | null
}
export type PolicyParts = {
  mobileApp: {
    latestVersion: string | null
    latestBuild: number | null
    releaseNotes: string | null
    android: PlatformPolicy
    ios: PlatformPolicy
    legacyMinimumVersion: string | null
  }
  maintenance: { enabled: boolean; message: string | null; startsAt: string | null; endsAt: string | null; state: 'off' | 'scheduled' | 'active' | 'ended' }
  effective: { policy: 'ok' | 'stale' | 'unavailable'; since: string | null; maintenanceActive: boolean; invalidKeys: string[] }
  features: { stylist: boolean; colorProfile: boolean; visionAi: boolean; outfitAi: boolean; smsSignIn: boolean; demoSignIn: boolean; emailVerification: boolean; buyingAdvisor: boolean; serverAi: { stylist: boolean; visionAi: boolean; outfitAi: boolean }; serverSms: boolean; serverMail: boolean; serverColorProfile: boolean }
}

const unsetPlatform: PlatformPolicy = { minimumVersion: null, forceUpdate: false, status: 'not_released', storeUrl: null, storeUrlMatchesApp: false, enforcedMinimum: null }

/** Nothing of the mobile app's policy set, maintenance off, the policy read, every feature switch on (P1.4) but the colour profile, SMS sign-in and the e-mail code, which are off until turned on (B9). */
export const POLICY_UNSET: PolicyParts = {
  mobileApp: { latestVersion: null, latestBuild: null, releaseNotes: null, android: unsetPlatform, ios: unsetPlatform, legacyMinimumVersion: null },
  maintenance: { enabled: false, message: null, startsAt: null, endsAt: null, state: 'off' },
  effective: { policy: 'ok', since: '2026-12-05T10:00:00Z', maintenanceActive: false, invalidKeys: [] },
  features: { stylist: true, colorProfile: false, visionAi: true, outfitAi: true, smsSignIn: false, demoSignIn: false, emailVerification: false, buyingAdvisor: false, serverAi: { stylist: true, visionAi: true, outfitAi: true }, serverSms: false, serverMail: false, serverColorProfile: false },
}
