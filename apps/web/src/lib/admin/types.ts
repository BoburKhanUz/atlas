/**
 * The admin API's answers the panel reads (docs/api/openapi.json, the
 * Admin* schemas), written out by hand: the browser suite checks every
 * answer the pages receive against the contract (e2e/fixtures.ts).
 */
import type { AiPart, AdminRole, AuditAction, BlockReason, ClientKind, StatusState, UserStatus } from './labels'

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
  jobs: { kind: 'maintenance_cleanup' | 'storage_sweep' | 'ai_budget_check'; intervalMinutes: number; lastSuccessAt: string | null; state: StatusState }[]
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
