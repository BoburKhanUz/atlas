/**
 * The panel's Uzbek names of the values the admin API sends (the contract's
 * enums; tests/unit/admin/labels.test.ts checks that none is missing).
 */
export const ROLE_LABELS = { super_admin: 'Super Admin', admin: 'Admin' } as const
export type AdminRole = keyof typeof ROLE_LABELS

/** The four AI parts, in the order of the charts (AdminAiCentre.parts). */
export const AI_PART_LABELS = {
  clothing_analysis: 'Kiyim tahlili',
  outfit_explanation: 'Obraz tushuntirishi',
  stylist_chat: 'Stilist suhbati',
  color_analysis: 'Rang tahlili',
} as const
export type AiPart = keyof typeof AI_PART_LABELS

/** The scheduled jobs (AdminStatusJob.kind), as docs/plan/B8.md: Tizim holati words them. */
export const JOB_LABELS = {
  maintenance_cleanup: 'Eski yozuvlarni tozalash',
  storage_sweep: 'Keraksiz rasmlarni tozalash',
  ai_budget_check: 'AI byudjetini tekshirish',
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
} as const
export type AuditAction = keyof typeof AUDIT_ACTION_LABELS

export const USER_STATUS_LABELS = { active: 'Faol', blocked: 'Bloklangan' } as const
export type UserStatus = keyof typeof USER_STATUS_LABELS

/** The reasons of a block, in the dialog's order (AdminBlockRequest.reason). */
export const BLOCK_REASON_LABELS = { spam: 'Spam', abuse: 'Qoidabuzarlik', security: 'Xavfsizlik', other: 'Boshqa' } as const
export type BlockReason = keyof typeof BLOCK_REASON_LABELS

/** The kind of client of a user's last session (ilova / veb). */
export const CLIENT_LABELS = { mobile: 'Ilova', web: 'Veb' } as const
export type ClientKind = keyof typeof CLIENT_LABELS
