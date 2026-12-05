/**
 * The admin API's answers the panel reads (docs/api/openapi.json, the
 * Admin* schemas), written out by hand: the browser suite checks every
 * answer the pages receive against the contract (e2e/fixtures.ts).
 */
import type { CatalogColor, Category, Occasion } from './catalog'
import type { AiPart, AdminRole, AuditAction, BlockReason, ClientKind, JobKind, StatusState, UserStatus } from './labels'

export type Period = 'today' | '7d' | '30d'

export type AdminProfile = { id: string; email: string; name: string; role: AdminRole; twoFactor: boolean }
export type AdminMeResponse = { admin: AdminProfile }

export type AdminEnrolment = { key: string; uri: string }
export type AdminSignInStep = { step: 'code' | 'enrol'; enrolment?: AdminEnrolment }

export type PeriodCount = { current: number; previous: number }

export type AiFigures = {
  calls: number
  failures: number
  failureShare: number | null
  avgLatencyMs: number | null
  inputTokens: number
  outputTokens: number
  costUsd: number | null
}

export type AiBudget = { month: string; costUsd: number | null; budgetUsd: number | null; share: number | null }

export type DashboardBucket = { start: string; newUsers: number; aiCalls: { feature: AiPart; calls: number }[] }

export type AdminDashboard = {
  period: { key: Period; from: string; to: string }
  users: { total: number; newUsers: PeriodCount; active: PeriodCount }
  ai: { current: AiFigures; previous: AiFigures }
  series: { unit: 'hour' | 'day'; buckets: DashboardBucket[] }
  budget: AiBudget
  corrections: { analysedItems: number; correctedItems: number; correctedShare: number | null }
  activity: { itemsAdded: number; candidatesShown: number; savedOutfits: number; stylistMessages: number }
}

export type AdminSystemStatus = {
  checkedAt: string
  api: { state: StatusState; version: string; startedAt: string }
  database: { state: StatusState; pingMs: number | null }
  worker: { state: StatusState; leaderUntil: string | null }
  storage: { state: StatusState; checkMs: number | null; checkedAt: string }
  openai: { state: StatusState; calls: number; failed: number; medianMs: number | null }
  jobs: { kind: JobKind; intervalMinutes: number; lastSuccessAt: string | null; state: StatusState }[]
  queue: { waiting: number; retrying: number; failed24h: number }
  versions: { server: string; schema: number; minAppVersion: string | null }
}

export type AuditEntry = {
  id: number
  at: string
  actor: { kind: 'admin' | 'command' | 'server' | 'unknown'; id: string | null; name: string | null; email: string }
  action: AuditAction
  target: { type: 'user' | 'admin' | 'setting'; id: string | null; label: string | null } | null
  details: Record<string, unknown>
  ip: string | null
}

/** Tizim sozlamalari as served: a value not set, or stored in a form that is not valid, is null. */
export type AdminSettings = {
  support: { email: string | null; telegram: string | null; faqUrl: string | null }
  stores: { googlePlay: string | null; appStore: string | null }
  aiBudget: { monthlyBudgetUsd: number | null }
}

export type AdminAuditList = {
  entries: AuditEntry[]
  page: number
  pageSize: 50
  total: number
  admins: { id: string; name: string; email: string }[]
}

export type AdminUserRow = {
  id: string
  email: string
  name: string | null
  createdAt: string
  lastActiveAt: string | null
  items: number
  savedOutfits: number
  status: UserStatus
}

export type AdminUserList = { users: AdminUserRow[]; page: number; pageSize: 25; total: number }

export type AdminUserBlock = { at: string; by: string | null; reason: BlockReason; note: string | null }

export type AdminUserCard = {
  user: { id: string; email: string; name: string | null; createdAt: string; lastActiveAt: string | null; lastClient: ClientKind | null; status: UserStatus }
  counts: { items: number; savedOutfits: number; candidatesShown: number; conversations: number; colorProfile: boolean }
  aiUse: { feature: AiPart; today: number; dailyLimit: number; last30Days: number }[]
  block: AdminUserBlock | null
}

/** GET /wardrobe: counts and shares only, never a user, a picture or an item. */
export type AdminWardrobeStatistics = {
  period: { key: Period; from: string; to: string }
  items: { total: number; owners: number; averagePerOwner: number | null; added: PeriodCount }
  categories: { category: Category; items: number; share: number | null }[]
  colors: { itemsWithColor: number; top: { color: CatalogColor; items: number; share: number | null }[]; other: { items: number; share: number | null } }
  corrections: { category: Category; analysedItems: number; correctedItems: number; correctedShare: number | null }[]
  series: { unit: 'hour' | 'day'; buckets: { start: string; itemsAdded: number }[] }
}

/** GET /outfits: counts and shares only. */
export type AdminOutfitStatistics = {
  period: { key: Period; from: string; to: string }
  candidates: PeriodCount
  savedOutfits: PeriodCount
  savedShare: number | null
  likedShare: number | null
  feedback: { liked: number; disliked: number; saved: number; rejected: number }
  occasions: { byOccasion: { occasion: Occasion; candidates: number }[]; withoutOccasion: number }
  series: { unit: 'hour' | 'day'; buckets: { start: string; candidates: number; savedOutfits: number }[] }
}
