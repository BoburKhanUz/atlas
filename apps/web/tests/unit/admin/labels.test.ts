import { readFileSync } from 'fs'
import path from 'path'
import { describe, expect, it } from 'vitest'
import {
  AUDIT_ACTION_LABELS,
  AI_ERROR_LABELS,
  AI_PART_LABELS,
  AI_PROVIDER_LABELS,
  BLOCK_REASON_LABELS,
  CLIENT_LABELS,
  JOB_LABELS,
  STATUS_STATE_LABELS,
  ROLE_LABELS,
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
    expect(Object.keys(AI_ERROR_LABELS).sort()).toEqual([...kinds].sort())
    expect(AI_ERROR_LABELS.timeout).toBe('Vaqt tugadi')
  })
  it('AI providers: the ones a part can use, as AdminAiRoute.provider lists them', () => {
    expect(AI_PROVIDER_LABELS).toEqual({ openai: 'OpenAI', gemini: 'Gemini', mock: 'Sinov (mock)', deterministic: 'Ilovaning o‘zi' })
    for (const p of Object.keys(AI_PROVIDER_LABELS)) expect(schemas.AdminAiRoute.properties.provider.description).toContain(p)
  })
  it('audit actions', () => {
    expect(Object.keys(AUDIT_ACTION_LABELS).sort()).toEqual([...enumOf('AdminAuditAction')].sort())
  })
  it('AI parts, in the order of the charts', () => {
    expect(Object.keys(AI_PART_LABELS)).toEqual(schemas.AdminAiPart.properties.feature.enum)
    expect(Object.values(AI_PART_LABELS)).toEqual(['Kiyim tahlili', 'Obraz tushuntirishi', 'Stilist suhbati', 'Rang tahlili'])
  })
  it('scheduled jobs, as docs/plan/B8.md words them', () => {
    expect(JOB_LABELS).toEqual({ maintenance_cleanup: 'Eski yozuvlarni tozalash', storage_sweep: 'Keraksiz rasmlarni tozalash', ai_budget_check: 'AI byudjetini tekshirish' })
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
