import { describe, expect, it } from 'vitest'
import { auditDetails, settingLabel } from '@/lib/admin/audit'

// The Tafsilot column (docs/plan/B8.md: Audit jurnali): the details each action records (apps/api/internal/admin), in Uzbek.
describe('an audit entry’s details', () => {
  it('a failed sign-in: why', () => {
    expect(auditDetails('admin.sign_in_failed', { reason: 'unknown_or_disabled' })).toEqual(['Bunday faol admin yo‘q'])
    expect(auditDetails('admin.sign_in_failed', { reason: 'password' })).toEqual(['Parol noto‘g‘ri'])
    expect(auditDetails('admin.sign_in_failed', { reason: 'codes' })).toEqual(['Kod noto‘g‘ri'])
  })
  it('a block: the reason, the note and the sessions ended', () => {
    expect(auditDetails('user.blocked', { reason: 'spam', note: 'Reklama yuboradi', sessionsEnded: 2 })).toEqual(['Sabab: Spam', 'Izoh: Reklama yuboradi', 'Tugatilgan seanslar: 2'])
    expect(auditDetails('user.blocked', { reason: 'other', note: null, sessionsEnded: 0 })).toEqual(['Sabab: Boshqa', 'Tugatilgan seanslar: 0'])
  })
  it('a role change, a new admin, an admin made by the server command', () => {
    expect(auditDetails('admin.role_changed', { from: 'super_admin', to: 'admin', sessionsEnded: 1 })).toEqual(['Super Admin → Admin', 'Tugatilgan seanslar: 1'])
    expect(auditDetails('admin.added', { role: 'admin' })).toEqual(['Rol: Admin'])
    expect(auditDetails('admin.created_by_command', { role: 'super_admin' })).toEqual(['Rol: Super Admin'])
  })
  it('a setting: old → new, a value not set named so', () => {
    expect(auditDetails('setting.changed', { old: null, new: 'help@lookly.uz' })).toEqual(['belgilanmagan → help@lookly.uz'])
    expect(auditDetails('setting.changed', { old: '50', new: null })).toEqual(['50 → belgilanmagan'])
  })
  it('a budget warning: the month, the threshold, the cost against the budget', () => {
    expect(auditDetails('ai.budget_warning_sent', { month: '2026-12', threshold: 70, costUsd: 35.5, budgetUsd: 50 })).toEqual(['Dekabr: 70% ($35,50 / $50,00)'])
  })
  it('nothing recorded: nothing shown; a key the panel does not know yet: as sent', () => {
    expect(auditDetails('admin.signed_in', {})).toEqual([])
    expect(auditDetails('user.deleted', { files: 3, mode: 'purge' })).toEqual(['files: 3', 'mode: purge'])
  })
})

describe('a setting’s name in the Obyekt column', () => {
  it('the settings page’s words; an unknown key as stored', () => {
    expect(settingLabel('support.email')).toBe('Qo‘llab-quvvatlash e-mail')
    expect(settingLabel('support.telegram')).toBe('Telegram')
    expect(settingLabel('support.faqUrl')).toBe('Savol-javob havolasi')
    expect(settingLabel('store.googlePlayUrl')).toBe('Google Play havolasi')
    expect(settingLabel('store.appStoreUrl')).toBe('App Store havolasi')
    expect(settingLabel('ai.monthlyBudgetUsd')).toBe('AI byudjeti')
    expect(settingLabel('feature.x')).toBe('feature.x')
  })
})
