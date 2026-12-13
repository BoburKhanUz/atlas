import { readFileSync } from 'fs'
import path from 'path'
import { describe, expect, it } from 'vitest'
import {
  ADMIN_STATUS_LABELS,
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
  TWO_FACTOR_LABELS,
  USER_STATUS_LABELS,
} from '@/lib/admin/labels'

// Every value the contract can send has its Uzbek label, so a new value without one fails here.
const contract = JSON.parse(readFileSync(path.resolve(__dirname, '../../../../../docs/api/openapi.json'), 'utf8'))
const schemas = contract.components.schemas
const enumOf = (name: string): string[] => schemas[name].enum

describe('the panel names every value the contract sends', () => {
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
  })
  it('AI parts, in the order of the charts', () => {
    expect(Object.keys(AI_PART_LABELS)).toEqual(schemas.AdminAiPart.properties.feature.enum)
    expect(Object.values(AI_PART_LABELS)).toEqual(['Kiyim tahlili', 'Obraz tushuntirishi', 'Stilist suhbati', 'Rang tahlili'])
  })
  it('scheduled jobs, as docs/plan/B8.md words them', () => {
    expect(JOB_LABELS).toEqual({ maintenance_cleanup: 'Eski yozuvlarni tozalash', storage_sweep: 'Keraksiz rasmlarni tozalash', ai_budget_check: 'AI byudjetini tekshirish', wardrobe_remove_rejected_uploads: 'Kiyim deb tanilmagan rasmlarni o‘chirish', stylist_end_abandoned_answers: 'Javobsiz qolgan stilist xabarlari va kiyim tanlovlarini yakunlash' })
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
    expect(BLOCK_REASON_LABELS).toEqual({ spam: 'Spam', abuse: 'Qoidabuzarlik', security: 'Xavfsizlik', other: 'Boshqa' })
    expect(Object.keys(BLOCK_REASON_LABELS)).toEqual(schemas.AdminBlockRequest.properties.reason.enum)
    expect(CLIENT_LABELS).toEqual({ mobile: 'Ilova', web: 'Veb' })
    expect(Object.keys(CLIENT_LABELS)).toEqual(schemas.AdminUserCard.properties.user.properties.lastClient.anyOf[0].enum)
  })
})
