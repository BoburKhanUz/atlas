/**
 * The panel's Uzbek names of the values the admin API sends (the contract's
 * enums; tests/unit/admin/labels.test.ts checks that none is missing).
 */
export const ROLE_LABELS = { super_admin: 'Super Admin', admin: 'Admin' } as const
export type AdminRole = keyof typeof ROLE_LABELS

/** The five AI parts, in the order of the charts (AdminAiCentre.parts). */
export const AI_PART_LABELS = {
  clothing_analysis: 'Kiyim tahlili',
  outfit_explanation: 'Obraz tushuntirishi',
  stylist_chat: 'Stilist suhbati',
  color_analysis: 'Rang tahlili',
  purchase_check: 'Xarid maslahati',
} as const
export type AiPart = keyof typeof AI_PART_LABELS

/** Why an AI call failed (apps/api/internal/ai/errors.go, the record's errorCode); a code not listed is shown as sent. */
export const AI_ERROR_LABELS: Record<string, string> = {
  timeout: 'Vaqt tugadi',
  network: 'Tarmoq xatosi',
  rate_limited: 'So‘rovlar chegarasi',
  unavailable: 'Provayder ishlamayapti',
  auth: 'Kalit rad etildi',
  config: 'Server sozlamasi xato',
  invalid_request: 'Noto‘g‘ri so‘rov',
  malformed_response: 'Javob noto‘g‘ri shaklda',
  content_filtered: 'Kontent filtri',
  cancelled: 'Bekor qilindi',
  provider_error: 'Provayder xatosi',
  // apps/api/internal/ai/client.go: a failure that is not the provider's (the server's own).
  error: 'Ichki xato',
  // The record has no error code (P1.2's error types name it so).
  unknown: 'Noma’lum',
}

/** Who answers a part (AdminAiRoute.provider): the colour analysis is the app's own (its model is the analysis' version). */
export const AI_PROVIDER_LABELS: Record<string, string> = {
  openai: 'OpenAI',
  gemini: 'Gemini',
  mock: 'Sinov (mock)',
  deterministic: 'Ilovaning o‘zi',
}

/** A code's label, or the code as sent when the panel has none (never one of Object's own properties). */
export const labelOf = (labels: Record<string, string>, code: string): string => (Object.hasOwn(labels, code) ? labels[code] : code)

/** The scheduled jobs (AdminStatusJob.kind), as docs/plan/B8.md: Tizim holati words them. */
export const JOB_LABELS = {
  maintenance_cleanup: 'Eski yozuvlarni tozalash',
  storage_sweep: 'Keraksiz rasmlarni tozalash',
  ai_budget_check: 'AI byudjetini tekshirish',
  wardrobe_remove_rejected_uploads: 'Kiyim deb tanilmagan rasmlarni o‘chirish',
  stylist_end_abandoned_answers: 'Javobsiz qolgan stilist xabarlari va kiyim tanlovlarini yakunlash',
  telegram_webhook_check: 'Telegram bot aloqasini tekshirish',
  telegram_notices: 'Telegram bildirishnomalarini yuborish',
  payx_check: 'PayX to‘lovlarini tekshirish',
} as const
export type JobKind = keyof typeof JOB_LABELS

export const STATUS_STATE_LABELS = { ok: 'Ishlayapti', slow: 'Sekin', down: 'Ishlamayapti', unknown: 'Ma’lumot yo‘q' } as const
export type StatusState = keyof typeof STATUS_STATE_LABELS

export const AUDIT_ACTION_LABELS = {
  'admin.created_by_command': 'Admin server buyrug‘i bilan yaratildi',
  'admin.reset_by_command': 'Admin server buyrug‘i bilan tiklandi',
  'admin.signed_in': 'Tizimga kirdi',
  'admin.sign_in_failed': 'Kirish muvaffaqiyatsiz',
  'admin.signed_out': 'Tizimdan chiqdi',
  'admin.2fa_set': 'Autentifikator ulandi',
  'admin.password_changed': 'Parol o‘zgartirildi',
  'admin.role_changed': 'Admin roli o‘zgartirildi',
  'admin.disabled': 'Admin o‘chirildi',
  'admin.enabled': 'Admin yoqildi',
  'admin.2fa_reset': 'Admin 2FA qayta o‘rnatildi',
  'admin.added': 'Admin qo‘shildi',
  'admin.invite_resent': 'Taklif qayta yuborildi',
  'admin.invite_accepted': 'Taklif qabul qilindi',
  'ai.budget_warning_sent': 'AI byudjeti ogohlantirishi yuborildi',
  'setting.changed': 'Sozlama o‘zgartirildi',
  'user.blocked': 'Foydalanuvchi bloklandi',
  'user.unblocked': 'Foydalanuvchi blokdan chiqarildi',
  'user.deleted': 'Foydalanuvchi hisobi o‘chirildi',
  'user.card_opened': 'Foydalanuvchi kartasi ochildi',
  'ai_report.opened': 'Shikoyat ko‘rildi',
  'ai_report.reviewed': 'Shikoyat ko‘rib chiqildi',
  'user.subscription_viewed': 'Foydalanuvchi obunasi ko‘rildi',
  'subscriptions.listed': 'Obunalar ro‘yxati ko‘rildi',
  'telegram.connected': 'Telegram bot ulandi',
  'telegram.disconnected': 'Telegram bot uzildi',
  'telegram.test_link_made': 'Bot sinov chati uchun havola olindi',
  'telegram.test_message_sent': 'Bot sinov xabari yuborildi',
  'sms.connected': 'SMS xizmati ulandi',
  'sms.limit_changed': 'SMS kunlik chegarasi o‘zgartirildi',
  'sms.disconnected': 'SMS xizmati uzildi',
  'sms.test_message_sent': 'Sinov SMS yuborildi',
  'payments.way_connected': 'To‘lov usuli ulandi',
  'payments.way_disconnected': 'To‘lov usuli uzildi',
  'user.premium_ended': 'Foydalanuvchi Premiumi tugatildi',
} as const
export type AuditAction = keyof typeof AUDIT_ACTION_LABELS

/** An admin's state on Adminlar (AdminAccount.status). */
export const ADMIN_STATUS_LABELS = { active: 'Faol', disabled: 'O‘chirilgan', invited: 'Taklif yuborilgan' } as const
export type AdminStatus = keyof typeof ADMIN_STATUS_LABELS

/** Whether an admin's authenticator is set (AdminAccount.twoFactor). */
export const TWO_FACTOR_LABELS = { enabled: 'Yoqilgan', pending: 'Kutilmoqda' } as const
export type TwoFactorState = keyof typeof TWO_FACTOR_LABELS

export const USER_STATUS_LABELS = { active: 'Faol', blocked: 'Bloklangan' } as const
export type UserStatus = keyof typeof USER_STATUS_LABELS

/** The reasons of a block, in the dialog's order (AdminBlockRequest.reason). */
export const BLOCK_REASON_LABELS = { spam: 'Spam', abuse: 'Qoidabuzarlik', security: 'Xavfsizlik', underage: '18 yoshga to‘lmagan', other: 'Boshqa' } as const
export type BlockReason = keyof typeof BLOCK_REASON_LABELS

/** The kind of client of a user's last session (ilova / veb). */
export const CLIENT_LABELS = { mobile: 'Ilova', web: 'Veb' } as const
export type ClientKind = keyof typeof CLIENT_LABELS

/** A platform's release state of the released version (AdminAppReleaseStatus), in the panel's order. */
export const RELEASE_STATUS_LABELS = {
  not_released: 'Chiqarilmagan',
  in_review: 'Ko‘rib chiqilmoqda',
  rolling_out: 'Bosqichma-bosqich chiqarilmoqda',
  released: 'Chiqarilgan',
} as const
export type ReleaseStatus = keyof typeof RELEASE_STATUS_LABELS

/** The maintenance mode as saved, at this moment (AdminMaintenanceSettings.state). */
export const MAINTENANCE_STATE_LABELS = { off: 'O‘chiq', scheduled: 'Rejalashtirilgan', active: 'Faol', ended: 'Tugagan' } as const
export type MaintenanceState = keyof typeof MAINTENANCE_STATE_LABELS

/** Whether the policy the server uses is the saved one (AdminAppPolicyEffective.policy). */
export const POLICY_STATE_LABELS = {
  ok: 'Siyosat ishlayapti',
  stale: 'Sozlamalar o‘qilmadi: oxirgi to‘g‘ri qiymat ishlatilmoqda',
  unavailable: 'Sozlamalar o‘qilmadi: hech qanday siyosat qo‘llanmayapti',
} as const
export type PolicyState = keyof typeof POLICY_STATE_LABELS

/** What an AI content report names (AiReportKind, docs/plan/R4.md), in the contract's order. */
export const AI_REPORT_KIND_LABELS = {
  stylist_answer: 'Stilist javobi',
  outfit_choice: 'Stilist tanlovi',
  saved_outfit: 'Saqlangan obraz',
  color_profile: 'Rang profili',
} as const
export type AiReportKind = keyof typeof AI_REPORT_KIND_LABELS

/** The reason the user picked (AiReportReason), in the app's sheet's order (owner decision 2). */
export const AI_REPORT_REASON_LABELS = {
  offensive: 'Haqoratli yoki noo‘rin',
  dangerous: 'Xavfli maslahat',
  wrong: 'Noto‘g‘ri yoki ma’nosiz',
  other: 'Boshqa',
} as const
export type AiReportReason = keyof typeof AI_REPORT_REASON_LABELS

/** A report's state (AdminAiReportStatus). */
export const AI_REPORT_STATUS_LABELS = { open: 'Ochiq', reviewed: 'Ko‘rib chiqildi' } as const
export type AiReportState = keyof typeof AI_REPORT_STATUS_LABELS

/** Where a saved outfit's explanation came from (AdminAiReportSavedOutfit.source). */
export const AI_REPORT_SOURCE_LABELS = { stylist_answer: 'Stilist javobidan', outfit_choice: 'Stilist tanlovidan' } as const
export type AiReportSource = keyof typeof AI_REPORT_SOURCE_LABELS

/**
 * The colour profile's values as the app names them (apps/mobile, ProfileLabels; apps/api/internal/color). The report
 * shows them; a value not listed here is shown as sent.
 */
export const SEASON_LABELS: Record<string, string> = { spring: 'Bahor', summer: 'Yoz', autumn: 'Kuz', winter: 'Qish' }
export const UNDERTONE_LABELS: Record<string, string> = {
  warm: 'Iliq',
  neutral_warm: 'Neytral-iliq',
  neutral: 'Neytral',
  neutral_cool: 'Neytral-sovuq',
  cool: 'Sovuq',
  unknown: 'Aniqlanmadi',
}
export const CONTRAST_LABELS: Record<string, string> = { low: 'Past', medium: 'O‘rta', high: 'Yuqori' }
export const SKIN_TONE_LABELS: Record<string, string> = { light: 'Och', medium: 'O‘rta', tan: 'Qoramtir', deep: 'To‘q' }

/** Premium (B11): a user's state on the user card (SubscriptionState). */
export const SUBSCRIPTION_STATE_LABELS = {
  none: 'Obuna bo‘lmagan',
  trial: 'Bepul sinov',
  active: 'Faol',
  expired: 'Muddati tugagan',
  refunded: 'Qaytarilgan',
} as const
export type SubscriptionState = keyof typeof SUBSCRIPTION_STATE_LABELS

/** A grant's state in Obunalar (AdminSubscriptionState). */
export const GRANT_STATE_LABELS = {
  trial: 'Bepul sinov',
  active: 'Faol',
  expired: 'Muddati tugagan',
  refunded: 'Qaytarilgan',
} as const
export type GrantState = keyof typeof GRANT_STATE_LABELS

/** What gave the Premium (SubscriptionSource). */
export const SUBSCRIPTION_SOURCE_LABELS = {
  trial: 'Bepul sinov',
  click: 'Click',
  payme: 'Payme',
  payx: 'PayX',
  google_play: 'Google Play',
  app_store: 'App Store',
} as const
export type SubscriptionSource = keyof typeof SUBSCRIPTION_SOURCE_LABELS

export const SUBSCRIPTION_PLAN_LABELS = { trial: '7 kun', monthly: 'Oylik', yearly: 'Yillik' } as const
export type SubscriptionPlan = keyof typeof SUBSCRIPTION_PLAN_LABELS

/** A subscription's history (AdminSubscriptionEvent.kind). */
export const SUBSCRIPTION_EVENT_LABELS = {
  trial_started: 'Bepul sinov boshlandi',
  purchased: 'Sotib olindi',
  renewed: 'Yangilandi',
  expired: 'Muddati tugadi',
  refunded: 'Pul qaytarildi',
  revoked: 'Bekor qilindi',
  restored: 'Tiklandi',
  renewal_off: 'Avtomatik yangilash o‘chirildi',
  renewal_on: 'Avtomatik yangilash yoqildi',
} as const
export type SubscriptionEventKind = keyof typeof SUBSCRIPTION_EVENT_LABELS

/** The features the panel can make Premium-only (PremiumFeature). */
export const PREMIUM_FEATURE_LABELS = {
  colorProfile: 'Rang profili',
  wardrobeInsights: 'Garderob balansi va maslahatlar',
  unlimitedWardrobe: 'Cheksiz garderob',
  calendar: 'Obrazlar kalendari',
  buyingAdvisor: 'Xarid maslahati',
} as const
export type PremiumFeature = keyof typeof PREMIUM_FEATURE_LABELS
