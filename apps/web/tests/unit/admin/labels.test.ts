import { readFileSync } from 'fs'
import path from 'path'
import { describe, expect, it } from 'vitest'
import {
  ADMIN_STATUS_LABELS,
  AI_REPORT_KIND_LABELS,
  AI_REPORT_REASON_LABELS,
  AI_REPORT_SOURCE_LABELS,
  AI_REPORT_STATUS_LABELS,
  AUDIT_ACTION_LABELS,
  AI_ERROR_LABELS,
  AI_PART_LABELS,
  AI_PROVIDER_LABELS,
  BLOCK_REASON_LABELS,
  CLIENT_LABELS,
  JOB_LABELS,
  labelOf,
  MAINTENANCE_STATE_LABELS,
  POLICY_STATE_LABELS,
  RELEASE_STATUS_LABELS,
  STATUS_STATE_LABELS,
  ROLE_LABELS,
  GRANT_STATE_LABELS,
  PREMIUM_FEATURE_LABELS,
  SUBSCRIPTION_EVENT_LABELS,
  SUBSCRIPTION_PLAN_LABELS,
  SUBSCRIPTION_SOURCE_LABELS,
  SUBSCRIPTION_STATE_LABELS,
  TWO_FACTOR_LABELS,
  USER_STATUS_LABELS,
} from '@/lib/admin/labels'

// Every value the contract can send has its Uzbek label, so a new value without one fails here.
const contract = JSON.parse(readFileSync(path.resolve(__dirname, '../../../../../docs/api/openapi.json'), 'utf8'))
const schemas = contract.components.schemas
const enumOf = (name: string): string[] => schemas[name].enum

describe('the panel names every value the contract sends', () => {
  it('Premium (B11): states, sources, plans, history and the Premium-only features', () => {
    expect(Object.keys(SUBSCRIPTION_STATE_LABELS)).toEqual(enumOf('SubscriptionState'))
    expect(Object.keys(GRANT_STATE_LABELS)).toEqual(enumOf('AdminSubscriptionState'))
    expect(Object.keys(SUBSCRIPTION_SOURCE_LABELS)).toEqual(enumOf('SubscriptionSource'))
    expect(Object.keys(SUBSCRIPTION_PLAN_LABELS)).toEqual(enumOf('SubscriptionPlan'))
    expect(Object.keys(SUBSCRIPTION_EVENT_LABELS)).toEqual(schemas.AdminSubscriptionEvent.properties.kind.enum)
    expect(Object.keys(PREMIUM_FEATURE_LABELS)).toEqual(enumOf('PremiumFeature'))
    expect(Object.keys(PREMIUM_FEATURE_LABELS)).toEqual(Object.keys(schemas.AdminPremiumOnly.properties))
  })
  it('AI failure kinds: every kind the Go provider layer records (apps/api/internal/ai/errors.go)', () => {
    const source = readFileSync(path.resolve(__dirname, '../../../../api/internal/ai/errors.go'), 'utf8')
    const kinds = [...source.matchAll(/^\s+\w+\s+Kind = "([a-z_]+)"/gm)].map((m) => m[1])
    expect(kinds.length).toBeGreaterThan(5)
    // and the plain "error" of a failure that is not the provider's (client.go: Outcome "error")
    expect(readFileSync(path.resolve(__dirname, '../../../../api/internal/ai/client.go'), 'utf8')).toContain('record.Outcome = "error"')
    // and "unknown", what the AI centre's error types call a failure recorded without a code (admin_ai.sql: AdminAiErrorCodes)
    expect(readFileSync(path.resolve(__dirname, '../../../../api/internal/store/queries/admin_ai.sql'), 'utf8')).toContain(`COALESCE(r."errorCode", 'unknown')`)
    expect(Object.keys(AI_ERROR_LABELS).sort()).toEqual([...kinds, 'error', 'unknown'].sort())
    expect(AI_ERROR_LABELS.timeout).toBe('Vaqt tugadi')
  })
  it('a code with no label is shown as sent, even one named like an object property', () => {
    expect(labelOf(AI_ERROR_LABELS, 'timeout')).toBe('Vaqt tugadi')
    expect(labelOf(AI_ERROR_LABELS, 'new_kind')).toBe('new_kind')
    expect(labelOf(AI_ERROR_LABELS, 'constructor')).toBe('constructor')
  })
  it('AI providers: the ones a part can use, as AdminAiRoute.provider lists them', () => {
    // "openai, gemini, mock, or deterministic for the colour analysis …": the lower-case words before "for"
    const listed = schemas.AdminAiRoute.properties.provider.description
      .split(' for ')[0]
      .match(/[a-z]+/g)
      .filter((w: string) => w !== 'or')
    expect(Object.keys(AI_PROVIDER_LABELS).sort()).toEqual([...listed].sort())
    expect(AI_PROVIDER_LABELS.deterministic).toBe('Ilovaning o‘zi')
  })
  it('an admin’s state and authenticator on Adminlar (AdminAccount)', () => {
    expect(Object.keys(ADMIN_STATUS_LABELS).sort()).toEqual([...schemas.AdminAccount.properties.status.enum].sort())
    expect(Object.keys(TWO_FACTOR_LABELS).sort()).toEqual([...schemas.AdminAccount.properties.twoFactor.enum].sort())
    expect(ADMIN_STATUS_LABELS).toEqual({ active: 'Faol', disabled: 'O‘chirilgan', invited: 'Taklif yuborilgan' })
  })
  it('the mobile app’s release states, maintenance states and policy states (docs/plan/P0-app-policy.md)', () => {
    expect(Object.keys(RELEASE_STATUS_LABELS)).toEqual(enumOf('AdminAppReleaseStatus'))
    expect(Object.keys(MAINTENANCE_STATE_LABELS)).toEqual(schemas.AdminMaintenanceSettings.properties.state.enum)
    expect(Object.keys(POLICY_STATE_LABELS)).toEqual(schemas.AdminAppPolicyEffective.properties.policy.enum)
    expect(Object.keys(POLICY_STATE_LABELS)).toEqual(schemas.AdminSystemStatus.properties.appPolicy.properties.policy.enum)
    expect(RELEASE_STATUS_LABELS.released).toBe('Chiqarilgan')
  })
  it('audit actions', () => {
    expect(Object.keys(AUDIT_ACTION_LABELS).sort()).toEqual([...enumOf('AdminAuditAction')].sort())
    // Shikoyatlar (docs/plan/R4.md: Audit)
    expect(AUDIT_ACTION_LABELS['ai_report.opened']).toBe('Shikoyat ko‘rildi')
    expect(AUDIT_ACTION_LABELS['ai_report.reviewed']).toBe('Shikoyat ko‘rib chiqildi')
    // Obuna (docs/plan/B11.md: Admin)
    expect(AUDIT_ACTION_LABELS['user.subscription_viewed']).toBe('Foydalanuvchi obunasi ko‘rildi')
    expect(AUDIT_ACTION_LABELS['subscriptions.listed']).toBe('Obunalar ro‘yxati ko‘rildi')
    expect(AUDIT_ACTION_LABELS['user.premium_ended']).toBe('Foydalanuvchi Premiumi tugatildi')
  })
  it('AI content reports: kinds, reasons (in the sheet’s order), statuses and a saved outfit’s source (docs/plan/R4.md)', () => {
    expect(AI_REPORT_KIND_LABELS).toEqual({ stylist_answer: 'Stilist javobi', outfit_choice: 'Stilist tanlovi', saved_outfit: 'Saqlangan obraz', color_profile: 'Rang profili' })
    expect(Object.keys(AI_REPORT_KIND_LABELS)).toEqual(enumOf('AiReportKind'))
    expect(Object.values(AI_REPORT_REASON_LABELS)).toEqual(['Haqoratli yoki noo‘rin', 'Xavfli maslahat', 'Noto‘g‘ri yoki ma’nosiz', 'Boshqa'])
    expect(Object.keys(AI_REPORT_REASON_LABELS)).toEqual(enumOf('AiReportReason'))
    expect(AI_REPORT_STATUS_LABELS).toEqual({ open: 'Ochiq', reviewed: 'Ko‘rib chiqildi' })
    expect(Object.keys(AI_REPORT_STATUS_LABELS)).toEqual(enumOf('AdminAiReportStatus'))
    expect(AI_REPORT_SOURCE_LABELS).toEqual({ stylist_answer: 'Stilist javobidan', outfit_choice: 'Stilist tanlovidan' })
    expect(Object.keys(AI_REPORT_SOURCE_LABELS)).toEqual(schemas.AdminAiReportSavedOutfit.properties.source.enum)
    // the content's shapes are one per kind, in the kinds' order
    expect(schemas.AdminAiReportContent.oneOf.map((s: { $ref: string }) => schemas[s.$ref.split('/').pop()!].properties.kind.const)).toEqual(enumOf('AiReportKind'))
  })
  it('AI parts, in the order of the charts', () => {
    expect(Object.keys(AI_PART_LABELS)).toEqual(schemas.AdminAiPart.properties.feature.enum)
    expect(Object.values(AI_PART_LABELS)).toEqual(['Kiyim tahlili', 'Obraz tushuntirishi', 'Stilist suhbati', 'Rang tahlili', 'Xarid maslahati'])
  })
  it('scheduled jobs, as docs/plan/B8.md words them', () => {
    expect(JOB_LABELS).toEqual({ maintenance_cleanup: 'Eski yozuvlarni tozalash', storage_sweep: 'Keraksiz rasmlarni tozalash', ai_budget_check: 'AI byudjetini tekshirish', wardrobe_remove_rejected_uploads: 'Kiyim deb tanilmagan rasmlarni o‘chirish', stylist_end_abandoned_answers: 'Javobsiz qolgan stilist xabarlari va kiyim tanlovlarini yakunlash', telegram_webhook_check: 'Telegram bot aloqasini tekshirish', telegram_notices: 'Telegram bildirishnomalarini yuborish', payx_check: 'PayX to‘lovlarini tekshirish' })
    expect(Object.keys(JOB_LABELS).sort()).toEqual([...schemas.AdminStatusJob.properties.kind.enum].sort())
  })
  it('status states and roles', () => {
    expect(STATUS_STATE_LABELS).toEqual({ ok: 'Ishlayapti', slow: 'Sekin', down: 'Ishlamayapti', unknown: 'Ma’lumot yo‘q' })
    expect(Object.keys(STATUS_STATE_LABELS).sort()).toEqual([...enumOf('AdminStatusState')].sort())
    expect(ROLE_LABELS).toEqual({ super_admin: 'Super Admin', admin: 'Admin' })
    expect(Object.keys(ROLE_LABELS).sort()).toEqual([...enumOf('AdminRole')].sort())
  })
  it('users: status, block reasons (in the dialog’s order) and the kind of client', () => {
    expect(USER_STATUS_LABELS).toEqual({ active: 'Faol', blocked: 'Bloklangan' })
    expect(Object.keys(USER_STATUS_LABELS).sort()).toEqual([...enumOf('AdminUserStatus')].sort())
    expect(BLOCK_REASON_LABELS).toEqual({ spam: 'Spam', abuse: 'Qoidabuzarlik', security: 'Xavfsizlik', underage: '18 yoshga to‘lmagan', other: 'Boshqa' })
    expect(Object.keys(BLOCK_REASON_LABELS)).toEqual(schemas.AdminBlockRequest.properties.reason.enum)
    expect(CLIENT_LABELS).toEqual({ mobile: 'Ilova', web: 'Veb' })
    expect(Object.keys(CLIENT_LABELS)).toEqual(schemas.AdminUserCard.properties.user.properties.lastClient.anyOf[0].enum)
  })
})
