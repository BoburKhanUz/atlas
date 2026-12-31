import { createTranslator } from 'next-intl'
import uzMessages from '../../../messages/uz.json'
import { formatUsd, monthName } from './format'
import { AI_REPORT_KIND_LABELS, BLOCK_REASON_LABELS, GRANT_STATE_LABELS, ROLE_LABELS, SUBSCRIPTION_SOURCE_LABELS, type AuditAction } from './labels'
import type { AuditEntry } from './types'

/**
 * The audit log's Tafsilot and Obyekt in Uzbek (docs/plan/B8.md: Audit
 * jurnali). The details are what apps/api/internal/admin records for each
 * action; a key the panel does not know yet is shown as sent, so a newer
 * server never hides a detail.
 */

const tDashboard = createTranslator({ locale: 'uz', messages: uzMessages, namespace: 'admin.dashboard' })

/** Who made an entry, as So‘nggi amallar and Audit jurnali name them: an admin by name (else e-mail), the server command, the server itself, or an address that is no admin's. */
export function actorName(a: AuditEntry['actor']): string {
  if (a.kind === 'admin') return a.name ?? a.email
  if (a.kind === 'command') return tDashboard('actorCommand')
  if (a.kind === 'server') return tDashboard('actorServer')
  return tDashboard('actorUnknown', { email: a.email })
}

const DATE = /^\d{4}-\d{2}-\d{2}$/
const DAY_MS = 86_400_000
/** The longest date range the audit log is asked for (the API's limit, B8.7b). */
export const MAX_AUDIT_DAYS = 731

/** A calendar day's midnight (UTC) in milliseconds; null for anything but a real YYYY-MM-DD day (2026-02-30 is none). */
function dayOf(text: string): number | null {
  if (!DATE.test(text)) return null
  const ms = Date.parse(`${text}T00:00:00Z`)
  return Number.isNaN(ms) || new Date(ms).toISOString().slice(0, 10) !== text ? null : ms
}

/** A date range's mistake as the API would refuse it, or null: both days needed, "Gacha" not before "Dan", at most 731 days apart. */
export function rangeError(from: string, to: string): 'datesMissing' | 'datesOrder' | 'datesTooLong' | null {
  const start = dayOf(from)
  const end = dayOf(to)
  if (start === null || end === null) return 'datesMissing'
  const days = (end - start) / DAY_MS
  if (days < 0) return 'datesOrder'
  if (days > MAX_AUDIT_DAYS) return 'datesTooLong'
  return null
}

const SIGN_IN_FAILURE: Record<string, string> = {
  unknown_or_disabled: 'Bunday faol admin yo‘q',
  password: 'Parol noto‘g‘ri',
  codes: 'Kod noto‘g‘ri',
}

/** The settings, named as Tizim sozlamalari names them. */
const SETTING_LABELS: Record<string, string> = {
  'support.email': 'Qo‘llab-quvvatlash e-mail',
  'support.telegram': 'Telegram',
  'support.faqUrl': 'Savol-javob havolasi',
  'store.googlePlayUrl': 'Google Play havolasi',
  'store.appStoreUrl': 'App Store havolasi',
  'ai.monthlyBudgetUsd': 'AI byudjeti',
  'app.latestVersion': 'Joriy versiya',
  'app.latestBuild': 'Build raqami',
  'app.releaseNotes': 'Yangilanish izohi',
  'app.android.minimumVersion': 'Android: minimal versiya',
  'app.android.forceUpdate': 'Android: majburiy yangilash',
  'app.android.status': 'Android: holat',
  'app.ios.minimumVersion': 'iOS: minimal versiya',
  'app.ios.forceUpdate': 'iOS: majburiy yangilash',
  'app.ios.status': 'iOS: holat',
  'maintenance.enabled': 'Texnik tanaffus',
  'maintenance.message': 'Texnik tanaffus: xabar',
  'maintenance.startsAt': 'Texnik tanaffus: boshlanish',
  'maintenance.endsAt': 'Texnik tanaffus: tugash',
  'features.stylist': 'Stilist suhbati',
  'features.colorProfile': 'Rang profili',
  'features.visionAi': 'Kiyim tahlilida AI',
  'features.outfitAi': 'Obraz izohlarida AI',
  'features.smsSignIn': 'SMS orqali kirish',
  'features.emailVerification': 'Emailni kod bilan tasdiqlash',
  'features.buyingAdvisor': 'Xarid maslahati',
  'features.demoSignIn': 'Do‘kon tekshiruvchilari uchun kirish',
  'features.telegramSignIn': 'Telegram orqali kirish',
  'features.telegramSignInIos': 'Telegram orqali kirish: iPhone',
  'features.telegramNotifications': 'Telegram bildirishnomalari',
  'telegram.notify.newSignIn': 'Telegram bildirishnomalari: yangi kirish',
  'telegram.notify.premium': 'Telegram bildirishnomalari: Premium va to‘lov',
  'telegram.notify.morningOutfit': 'Telegram bildirishnomalari: ertalabki obraz',
  'telegram.notify.garmentAnalysis': 'Telegram bildirishnomalari: kiyim tahlili',
  // Obuna va to‘lovlar (B11).
  'payments.audience': 'To‘lovlar kim uchun',
  'payments.testAccounts': 'Sinov hisoblari',
  'payments.enabled': 'To‘lovlar', // the on/off switch before the audience; its entries stay in the log
  'payments.price.monthly': 'Oylik narx (tiyin)',
  'payments.price.yearly': 'Yillik narx (tiyin)',
  'tier.free.stylist_chat': 'Bepul: stilist suhbati',
  'tier.free.outfit_explanation': 'Bepul: obraz tushuntirishi',
  'tier.free.clothing_analysis': 'Bepul: kiyim tahlili',
  'tier.free.color_analysis': 'Bepul: rang tahlili',
  'tier.free.purchase_check': 'Bepul: xarid maslahati',
  'tier.free.wardrobeItems': 'Bepul garderob chegarasi',
  'tier.premium.stylist_chat': 'Premium: stilist suhbati',
  'tier.premium.outfit_explanation': 'Premium: obraz tushuntirishi',
  'tier.premium.clothing_analysis': 'Premium: kiyim tahlili',
  'tier.premium.color_analysis': 'Premium: rang tahlili',
  'tier.premium.purchase_check': 'Premium: xarid maslahati',
  'premium.only.colorProfile': 'Faqat Premium: rang profili',
  'premium.only.wardrobeInsights': 'Faqat Premium: garderob balansi',
  'premium.only.unlimitedWardrobe': 'Faqat Premium: cheksiz garderob',
  'premium.only.calendar': 'Faqat Premium: kalendar',
  'premium.only.buyingAdvisor': 'Faqat Premium: xarid maslahati',
}

export function settingLabel(key: string): string {
  return SETTING_LABELS[key] ?? key
}

const label = <T extends Record<string, string>>(labels: T, value: unknown): string => (typeof value === 'string' && value in labels ? labels[value as keyof T] : String(value))
const shown = (value: unknown): string => (typeof value === 'string' ? value : JSON.stringify(value))
const orUnset = (value: unknown): string => (value === null || value === undefined ? 'belgilanmagan' : shown(value))

export function auditDetails(action: AuditAction, details: Record<string, unknown>): string[] {
  const lines: string[] = []
  const rest = { ...details }
  const take = (key: string) => {
    const value = rest[key]
    delete rest[key]
    return value
  }

  if (action === 'admin.sign_in_failed' && 'reason' in rest) lines.push(label(SIGN_IN_FAILURE, take('reason')))
  if (action === 'user.blocked' && 'reason' in rest) lines.push(`Sabab: ${label(BLOCK_REASON_LABELS, take('reason'))}`)
  if (action === 'ai_report.opened' || action === 'ai_report.reviewed') {
    if ('kind' in rest) lines.push(`Turi: ${label(AI_REPORT_KIND_LABELS, take('kind'))}`)
    if ('id' in rest) lines.push(`Shikoyat: ${shown(take('id'))}`)
  }
  if (action === 'user.premium_ended') {
    if ('reason' in rest) lines.push(`Sabab: ${shown(take('reason'))}`)
    if ('grants' in rest) lines.push(`Tugatilgan to‘lovlar: ${shown(take('grants'))}`)
  }
  if (action === 'telegram.connected' && 'replaced' in rest) lines.push(`Oldingi bot: ${shown(take('replaced'))}`)
  if (action === 'sms.connected' || action === 'sms.limit_changed') {
    if ('perDay' in rest) lines.push(`Kunlik chegara: ${shown(take('perDay'))}`)
    if ('oldPerDay' in rest) lines.push(`Oldingisi: ${shown(take('oldPerDay'))}`)
  }
  if (action === 'sms.test_message_sent') {
    if ('phone' in rest) lines.push(`Raqam: ${shown(take('phone'))}`)
    if (rest.outcome === 'unknown') {
      take('outcome')
      lines.push('Natijasi noma’lum: SMS borgan bo‘lishi mumkin')
    }
  }
  if (action === 'payments.way_connected' && typeof rest.test === 'boolean') lines.push(take('test') ? 'Sinov to‘lovlari' : 'Haqiqiy to‘lovlar')
  if (action === 'subscriptions.listed') {
    const page = take('page')
    const source = take('source')
    const state = take('state')
    if (source !== null && source !== undefined) lines.push(`Manba: ${label(SUBSCRIPTION_SOURCE_LABELS, source)}`)
    if (state !== null && state !== undefined) lines.push(`Holat: ${label(GRANT_STATE_LABELS, state)}`)
    if (page !== undefined) lines.push(`Sahifa: ${shown(page)}`)
  }
  if ('note' in rest) {
    const note = take('note')
    if (note !== null) lines.push(`Izoh: ${shown(note)}`)
  }
  if ('from' in rest && 'to' in rest) lines.push(`${label(ROLE_LABELS, take('from'))} → ${label(ROLE_LABELS, take('to'))}`)
  if ('role' in rest) lines.push(`Rol: ${label(ROLE_LABELS, take('role'))}`)
  if (action === 'setting.changed' && 'old' in rest && 'new' in rest) lines.push(`${orUnset(take('old'))} → ${orUnset(take('new'))}`)
  if (action === 'ai.budget_warning_sent' && ['month', 'threshold', 'costUsd', 'budgetUsd'].every((k) => k in rest)) {
    const month = take('month')
    const threshold = take('threshold')
    const cost = take('costUsd')
    const budget = take('budgetUsd')
    const name = monthName(String(month))
    lines.push(`${name.charAt(0).toUpperCase()}${name.slice(1)}: ${shown(threshold)}% (${formatUsd(Number(cost))} / ${formatUsd(Number(budget))})`)
  }
  if ('sessionsEnded' in rest) lines.push(`Tugatilgan seanslar: ${shown(take('sessionsEnded'))}`)
  for (const [key, value] of Object.entries(rest)) lines.push(`${key}: ${shown(value)}`)
  return lines
}
