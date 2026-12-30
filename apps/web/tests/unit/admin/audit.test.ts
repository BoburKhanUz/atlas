import { describe, expect, it } from 'vitest'
import { actorName, auditDetails, rangeError, settingLabel } from '@/lib/admin/audit'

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
  it('a report opened or marked reviewed: its kind in Uzbek and its id (docs/plan/R4.md: Audit); an unknown kind as sent', () => {
    // the details apps/api/internal/admin/aireports.go records: the report's id and kind
    expect(auditDetails('ai_report.opened', { id: 'r42', kind: 'stylist_answer' })).toEqual(['Turi: Stilist javobi', 'Shikoyat: r42'])
    expect(auditDetails('ai_report.reviewed', { id: 'r43', kind: 'color_profile' })).toEqual(['Turi: Rang profili', 'Shikoyat: r43'])
    expect(auditDetails('ai_report.opened', { id: 'r44', kind: 'new_kind' })).toEqual(['Turi: new_kind', 'Shikoyat: r44'])
  })
  it('Premium ended and the subscriptions list read: in Uzbek (docs/plan/B11.md: Admin)', () => {
    // the details apps/api/internal/admin/subscriptions.go records
    expect(auditDetails('user.premium_ended', { reason: 'Click orqali qaytarildi', grants: 2 })).toEqual(['Sabab: Click orqali qaytarildi', 'Tugatilgan to‘lovlar: 2'])
    expect(auditDetails('subscriptions.listed', { page: 1, source: null, state: null })).toEqual(['Sahifa: 1'])
    expect(auditDetails('subscriptions.listed', { page: 2, source: 'payme', state: 'trial' })).toEqual(['Manba: Payme', 'Holat: Bepul sinov', 'Sahifa: 2'])
    expect(auditDetails('user.subscription_viewed', {})).toEqual([])
  })
  it('a bot connected in place of another: the earlier one', () => {
    expect(auditDetails('telegram.connected', { replaced: '@old_bot' })).toEqual(['Oldingi bot: @old_bot'])
    expect(auditDetails('telegram.connected', {})).toEqual([])
  })
  it('the SMS service: the daily limit, and the number a test SMS went to', () => {
    expect(auditDetails('payments.way_connected', { test: true })).toEqual(['Sinov to‘lovlari'])
    expect(auditDetails('payments.way_connected', { test: false })).toEqual(['Haqiqiy to‘lovlar'])
    expect(auditDetails('payments.way_connected', {})).toEqual([])
    expect(auditDetails('sms.connected', { perDay: 50 })).toEqual(['Kunlik chegara: 50'])
    expect(auditDetails('sms.limit_changed', { perDay: 200, oldPerDay: 50 })).toEqual(['Kunlik chegara: 200', 'Oldingisi: 50'])
    expect(auditDetails('sms.test_message_sent', { phone: '+99890*****67' })).toEqual(['Raqam: +99890*****67'])
    expect(auditDetails('sms.test_message_sent', { phone: '+99890*****67', outcome: 'unknown' })).toEqual(['Raqam: +99890*****67', 'Natijasi noma’lum: SMS borgan bo‘lishi mumkin'])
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
    expect(settingLabel('app.android.forceUpdate')).toBe('Android: majburiy yangilash')
    expect(settingLabel('app.ios.minimumVersion')).toBe('iOS: minimal versiya')
    expect(settingLabel('maintenance.enabled')).toBe('Texnik tanaffus')
    // Every key Obuna va to‘lovlar saves (apps/api/internal/appsettings/billing.go) has its name.
    for (const key of ['payments.audience', 'payments.testAccounts', 'payments.enabled', 'payments.price.monthly', 'payments.price.yearly', 'tier.free.wardrobeItems', 'premium.only.calendar']) expect(settingLabel(key)).not.toBe(key)
    for (const tier of ['free', 'premium'])
      for (const kind of ['stylist_chat', 'outfit_explanation', 'clothing_analysis', 'color_analysis']) expect(settingLabel(`tier.${tier}.${kind}`)).not.toBe(`tier.${tier}.${kind}`)
    for (const f of ['colorProfile', 'wardrobeInsights', 'unlimitedWardrobe', 'calendar']) expect(settingLabel(`premium.only.${f}`)).not.toBe(`premium.only.${f}`)
    for (const key of ['features.telegramNotifications', 'telegram.notify.newSignIn', 'telegram.notify.premium', 'telegram.notify.morningOutfit', 'telegram.notify.garmentAnalysis']) expect(settingLabel(key)).not.toBe(key)
    expect(settingLabel('feature.x')).toBe('feature.x')
  })
})

describe('who made an entry', () => {
  it('an admin by name, else by e-mail; the server command; the server; an address that is no admin’s', () => {
    expect(actorName({ kind: 'admin', id: 'a1', name: 'Dilnoza', email: 'd@example.test' })).toBe('Dilnoza')
    expect(actorName({ kind: 'admin', id: 'a1', name: null, email: 'd@example.test' })).toBe('d@example.test')
    expect(actorName({ kind: 'command', id: null, name: null, email: 'server command' })).toBe('Server buyrug‘i')
    expect(actorName({ kind: 'server', id: null, name: null, email: 'server' })).toBe('Server (avtomatik)')
    expect(actorName({ kind: 'unknown', id: null, name: null, email: 'guess@example.test' })).toBe('guess@example.test (noma’lum)')
  })
})

describe('a date range for the audit log', () => {
  it('both real days, "Gacha" not before "Dan", at most 731 days apart', () => {
    expect(rangeError('2026-12-01', '2026-12-01')).toBeNull()
    expect(rangeError('2024-12-01', '2026-12-02')).toBeNull() // 731 days (2025 has 365, 2026-12-02 is 366 more)
    expect(rangeError('2024-12-01', '2026-12-03')).toBe('datesTooLong') // 732
    expect(rangeError('2026-12-05', '2026-12-04')).toBe('datesOrder')
  })
  it('a missing, malformed or impossible day is no day', () => {
    expect(rangeError('', '2026-12-01')).toBe('datesMissing')
    expect(rangeError('2026-12-01', '')).toBe('datesMissing')
    expect(rangeError('2026-2-1', '2026-12-01')).toBe('datesMissing')
    expect(rangeError('2026-02-30', '2026-03-05')).toBe('datesMissing') // not rolled over to 2 March
    expect(rangeError('2026-01-01', '2026-13-01')).toBe('datesMissing')
    expect(rangeError('2028-02-29', '2028-03-01')).toBeNull() // a leap day
  })
})
