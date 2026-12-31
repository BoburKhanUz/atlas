/**
 * The admin API's answers the panel reads (docs/api/openapi.json, the
 * Admin* schemas), written out by hand: the browser suite checks every
 * answer the pages receive against the contract (e2e/fixtures.ts).
 */
import type { CatalogColor, Category, Occasion } from './catalog'
import type {
  AiPart,
  AiReportKind,
  AiReportReason,
  AiReportSource,
  AiReportState,
  AdminRole,
  AdminStatus,
  AuditAction,
  BlockReason,
  ClientKind,
  GrantState,
  JobKind,
  MaintenanceState,
  PolicyState,
  ReleaseStatus,
  StatusState,
  SubscriptionEventKind,
  SubscriptionPlan,
  SubscriptionSource,
  SubscriptionState,
  TwoFactorState,
  UserStatus,
} from './labels'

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
  worker: { state: StatusState; leaderUntil: string | null; beatAt: string | null }
  storage: { state: StatusState; checkMs: number | null; checkedAt: string }
  openai: { state: StatusState; calls: number; failed: number; medianMs: number | null }
  jobs: { kind: JobKind; intervalMinutes: number; lastSuccessAt: string | null; state: StatusState }[]
  queue: { waiting: number; retrying: number; failed24h: number }
  versions: { server: string; schema: number; minAppVersion: string | null; android: string | null; ios: string | null }
  appPolicy: { state: StatusState; policy: PolicyState; since: string | null; invalidKeys: string[] }
}

export type AuditEntry = {
  id: number
  at: string
  actor: { kind: 'admin' | 'command' | 'server' | 'unknown'; id: string | null; name: string | null; email: string }
  action: AuditAction
  target: { type: 'user' | 'admin' | 'setting' | 'telegram_bot' | 'sms_gateway' | 'payment_way'; id: string | null; label: string | null } | null
  details: Record<string, unknown>
  ip: string | null
}

/** An admin as Adminlar shows it (GET /admins; each action answers the admin the same way). */
export type AdminAccount = {
  id: string
  email: string
  name: string
  role: AdminRole
  twoFactor: TwoFactorState
  lastLoginAt: string | null
  status: AdminStatus
  inviteExpiresAt: string | null
}

/** AI markazi (GET /ai?period): the period's figures, per part and per model, the last failures, the budget and the server's AI settings. */
export type AdminAiCentre = {
  period: { key: Period; from: string; to: string }
  totals: AiFigures
  previous: AiFigures
  parts: { feature: AiPart; figures: AiFigures }[]
  models: { provider: string; model: string; figures: AiFigures }[]
  recentFailures: { at: string; feature: AiPart; provider: string; model: string; outcome: 'timeout' | 'error'; errorCode: string; latencyMs: number }[]
  latency: { feature: AiPart; calls: number; p50Ms: number | null; p95Ms: number | null }[]
  errorCodes: { feature: AiPart; outcome: 'timeout' | 'error'; errorCode: string; calls: number }[]
  budget: AiBudget
  settings: {
    routes: { feature: AiPart; provider: string; model: string }[]
    keys: { provider: string; set: boolean }[]
    promptVersions: { stylist: string; clothingAnalysis: string; outfitRanking: string; outfitEngine: string; colorAnalysis: string }
    /** premiumLimit: only while payments are on for everyone (B11); limit is then the free tier's. */
    dailyLimits: { feature: AiPart; limit: number; premiumLimit?: number }[]
  }
}

/** Tizim sozlamalari as served: a value not set, or stored in a form that is not valid, is null. */
export type AdminSettings = {
  support: { email: string | null; telegram: string | null; faqUrl: string | null }
  stores: { googlePlay: string | null; appStore: string | null }
  aiBudget: { monthlyBudgetUsd: number | null }
  mobileApp: AdminMobileAppSettings
  maintenance: AdminMaintenanceSettings
  effective: AdminAppPolicyEffective
  features: AdminFeatureSettings
}

/**
 * Funksiyalar (P1.4): the owner's switches, the server's own AI switches (read only), and SMS sign-in (B9): off until
 * turned on, and working only when the server also has an SMS provider (serverSms, read only). The e-mail code at
 * registration (emailVerification, docs/plan/B9-email.md) is likewise off until turned on, and works only while the
 * server can send mail (serverMail, read only). The buying advisor (buyingAdvisor, docs/plan/BA2.md) is off until turned
 * on, and checks garments only while the vision AI is on. The colour profile (colorProfile) is off until turned on, and
 * works only while the server's own flag allows it (serverColorProfile, read only).
 */
export type AdminFeatureSettings = {
  stylist: boolean
  colorProfile: boolean
  visionAi: boolean
  outfitAi: boolean
  smsSignIn: boolean
  demoSignIn: boolean
  emailVerification: boolean
  buyingAdvisor: boolean
  serverAi: { stylist: boolean; visionAi: boolean; outfitAi: boolean }
  serverSms: boolean
  serverMail: boolean
  serverColorProfile: boolean
}

export type Platform = 'android' | 'ios'

/** One platform's update policy (docs/plan/P0-app-policy.md); the store link is the landing page's, read-only here. */
export type AdminPlatformPolicy = {
  minimumVersion: string | null
  forceUpdate: boolean
  status: ReleaseStatus
  storeUrl: string | null
  storeUrlMatchesApp: boolean
  enforcedMinimum: string | null
}

export type AdminMobileAppSettings = {
  latestVersion: string | null
  latestBuild: number | null
  releaseNotes: string | null
  android: AdminPlatformPolicy
  ios: AdminPlatformPolicy
  legacyMinimumVersion: string | null
}

export type AdminMaintenanceSettings = { enabled: boolean; message: string | null; startsAt: string | null; endsAt: string | null; state: MaintenanceState }

/** Amalda: what the server uses now. */
export type AdminAppPolicyEffective = { policy: PolicyState; since: string | null; maintenanceActive: boolean; invalidKeys: string[] }

export type AdminAuditList = {
  entries: AuditEntry[]
  page: number
  pageSize: 50
  total: number
  admins: { id: string; name: string; email: string }[]
}

/** A user of the list: a phone-only account (B9) has no e-mail; phone is +998 and 9 digits, or null. */
export type AdminUserRow = {
  id: string
  email: string | null
  phone: string | null
  name: string | null
  createdAt: string
  lastActiveAt: string | null
  items: number
  savedOutfits: number
  status: UserStatus
  /** A store reviewers' demo account (RV): no statistics count it, and it cannot buy. */
  demo: boolean
}

export type AdminUserList = { users: AdminUserRow[]; page: number; pageSize: 25; total: number }

export type AdminUserBlock = { at: string; by: string | null; reason: BlockReason; note: string | null }

export type AdminUserCard = {
  user: { id: string; email: string | null; phone: string | null; name: string | null; createdAt: string; lastActiveAt: string | null; lastClient: ClientKind | null; status: UserStatus }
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

/** A weekly sign-up cohort's day N: null until day N has ended for every member. */
export type RetentionDay = { users: number | null; share: number | null }

export type FunnelStepId = 'registered' | 'profile' | 'wardrobe' | 'outfit' | 'saved' | 'stylist'

/** Analitika (docs/plan/P1-admin-insights.md): the last 30 Tashkent days; counts and shares only. */
export type AdminAnalytics = {
  from: string
  to: string
  activeUsers: { today: number; week: number; month: number; stickiness: number | null }
  days: { day: string; active: number; newUsers: number }[]
  retention: { from: string; to: string; size: number; day1: RetentionDay; day7: RetentionDay; day30: RetentionDay }[]
  clients: { web: number; mobile: number }
  funnel: { step: FunnelStepId; users: number; share: number | null }[]
  /** Xarid maslahati (docs/plan/BA2.md): the checks of the last 7 days only, as a check is kept 7 days. */
  purchaseChecks: {
    days: { day: string; checks: number; ready: number; added: number }[]
    checks: number
    ready: number
    added: number
    /** added over ready; null when nothing was analysed. */
    addedShare: number | null
  }
}

export type ClientPlatform = 'android' | 'ios' | 'web'

/** Xatoliklar (docs/plan/P1-admin-insights.md): the stored client error reports of a period. */
export type AdminClientErrors = {
  period: { key: Period; from: string; to: string }
  reports: { current: number; previous: number }
  fatal: number
  platforms: { platform: ClientPlatform; reports: number }[]
  appVersions: { appVersion: string; reports: number }[]
  series: { unit: 'hour' | 'day'; buckets: { start: string; reports: number }[] }
  groups: { platform: ClientPlatform; kind: string; errorType: string; message: string; reports: number; fatal: number; lastAt: string; appVersion: string }[]
}

/** The reporting user of an AI content report (docs/plan/R4.md): a phone-only account has no e-mail. */
export type AdminAiReportUser = { id: string; email: string | null; phone: string | null }

/** A report in Shikoyatlar (GET /ai-reports): no content and no note. */
export type AdminAiReportRow = {
  id: string
  kind: AiReportKind
  reason: AiReportReason
  hasNote: boolean
  createdAt: string
  status: AiReportState
  reviewedAt: string | null
  user: AdminAiReportUser
}

export type AdminAiReportList = { reports: AdminAiReportRow[]; page: number; pageSize: 25; total: number }

export type AdminAiReportReview = { at: string; by: string | null }

/** What the user reported, copied by the server when the report was stored: one shape per kind. */
export type AdminAiReportContent =
  | { kind: 'stylist_answer'; answer: string; answeredAt: string; question: string | null }
  | { kind: 'outfit_choice'; explanation: string; occasion: string | null; generatedAt: string }
  | { kind: 'saved_outfit'; explanation: string; name: string | null; source: AiReportSource; question: string | null }
  | {
      kind: 'color_profile'
      season: string | null
      secondarySeason: string | null
      undertone: string | null
      contrastLevel: string | null
      skinTone: string | null
      hairColor: string | null
      eyeColor: string | null
      recommendedColors: string[]
      neutralColors: string[]
      cautionColors: string[]
      confidence: number | null
      analyzedAt: string
    }

/** One report with its content (GET /ai-reports/{id}, audited). */
export type AdminAiReport = AdminAiReportRow & { note: string | null; content: AdminAiReportContent; review: AdminAiReportReview | null }

/** The answer of "Ko‘rib chiqildi" (POST /ai-reports/{id}/review): the row and the first review, no content. */
export type AdminAiReportReviewResponse = { report: AdminAiReportRow; review: AdminAiReportReview }

/** Premium (B11): one tier's daily AI limits. */
export type AdminTierLimits = { stylistChat: number; outfitExplanation: number; clothingAnalysis: number; colorAnalysis: number; purchaseCheck: number }
export type AdminPremiumOnly = { colorProfile: boolean; wardrobeInsights: boolean; unlimitedWardrobe: boolean; calendar: boolean; buyingAdvisor: boolean }

/** Whom payments are on for: nobody, the test accounts, everyone (ADR 0023). */
export type PaymentsAudience = 'off' | 'listed' | 'everyone'
/** contact is masked; null: the account no longer exists. */
export type AdminPaymentsTestAccount = { id: string; contact: string | null }

/** The website's payment ways, whose keys are connected in the panel (docs/plan/PX-payment-keys.md). */
export type PaymentWay = 'click' | 'payme' | 'payx'
/** source: by whom it is connected; ready: whether it can be paid with; connectable: whether this server may take it at all. */
export type AdminPaymentWay = { source: 'none' | 'panel' | 'server'; ready: boolean; test: boolean; connectable: boolean; connectedAt: string | null }

/** GET /payments: the payments' settings as saved, the payment ways the server has keys for, the counts. */
export type AdminPayments = {
  /** Whom payments are on for now; audienceStored is what was saved (staging never sells to everyone). */
  audience: PaymentsAudience
  audienceStored: PaymentsAudience
  testAccounts: AdminPaymentsTestAccount[]
  monthlyTiyin: number | null
  yearlyTiyin: number | null
  trialDays: number
  limits: { free: AdminTierLimits; premium: AdminTierLimits }
  freeWardrobeItems: number
  premiumOnly: AdminPremiumOnly
  providers: { click: boolean; payme: boolean; payx: boolean; googlePlay: boolean; appStore: boolean }
  keys: Record<PaymentWay, AdminPaymentWay>
  counts: { premiumUsers: number; trialUsers: number; refunded: number }
  policy: PolicyState
}
export type AdminPaymentsResponse = { payments: AdminPayments }

export type AdminSubscriptionRow = {
  id: string
  userId: string
  email: string | null
  phone: string | null
  source: SubscriptionSource
  plan: SubscriptionPlan
  state: GrantState
  startsAt: string
  endsAt: string
  autoRenew: boolean
  /** A store's test purchase: no money was paid. */
  test: boolean
  updatedAt: string
}
export type AdminSubscriptionList = { subscriptions: AdminSubscriptionRow[]; page: number; pageSize: number; total: number }

/** GET /users/{id}/subscription: the user card's Obuna. */
export type AdminUserSubscription = {
  premium: boolean
  state: SubscriptionState
  source: SubscriptionSource | null
  plan: SubscriptionPlan | null
  endsAt: string | null
  autoRenew: boolean
  trialUsed: boolean
  test: boolean
  events: { kind: SubscriptionEventKind; source: SubscriptionSource; endsAt: string | null; at: string; test: boolean }[]
}

/** The Telegram bot (docs/plan/TG-telegram-bot.md); the token is in no answer. */
export type AdminTelegramBot = {
  username: string
  name: string
  connectedAt: string
  lastUpdateAt: string | null
  testChat: string | null
  /** A test link waits to be opened. */
  testLink: boolean
}

/** Signing in to the app through the bot: the switches, whether the bot works, and how many accounts are linked. */
export type AdminTelegramSignIn = { enabled: boolean; ios: boolean; working: boolean; linkedAccounts: number }

/** The bot's notifications to the users who linked their Telegram; blockedAccounts of them blocked the bot. */
export type AdminTelegramNotifications = {
  enabled: boolean
  kinds: { newSignIn: boolean; premium: boolean; morningOutfit: boolean; garmentAnalysis: boolean }
  blockedAccounts: number
}

export type AdminTelegram = { available: boolean; bot: AdminTelegramBot | null; signIn: AdminTelegramSignIn; notifications: AdminTelegramNotifications }

/** How Telegram sees the bot's webhook, asked from Telegram. */
export type AdminTelegramWebhook = {
  tokenValid: boolean
  ours: boolean
  pendingUpdates: number
  lastErrorAt: string | null
  lastErrorMessage: string | null
}

export type AdminTelegramTestLink = { url: string }

/**
 * What sends the SMS (docs/plan/SP-sms-panel.md): the gateway connected in the panel, or the provider of the server's
 * own settings; its key is in no answer.
 */
export type AdminSms = { source: 'none' | 'panel' | 'server'; ready: boolean; perDay: number | null; connectedAt: string | null }
