import type { AdminTelegram, AdminTelegramNotifications, AdminTelegramSignIn } from './types'

/** Signing in through the bot (docs/plan/TG-telegram-bot.md, TG2 design): the main switch, and the iPhones' own. */
export const SIGN_IN_SWITCHES = ['enabled', 'ios'] as const
export type SignInSwitch = (typeof SIGN_IN_SWITCHES)[number]

/** PUT /telegram/sign-in: both switches as they stand, with `key` turned to `on`. */
export function signInRequest(signIn: AdminTelegramSignIn, key: SignInSwitch, on: boolean): Record<SignInSwitch, boolean> {
  return { enabled: signIn.enabled, ios: signIn.ios, [key]: on }
}

/** Nothing is turned on without a bot (the server refuses it too); what is on can always be turned off. */
export function signInLocked({ bot, signIn }: AdminTelegram, key: SignInSwitch): boolean {
  return bot === null && !signIn[key]
}

/** Why the app is offered neither the sign-in nor the notifications whatever the switches say, or null. */
export function botTrouble({ bot, signIn }: AdminTelegram): 'NoBot' | 'NotWorking' | null {
  if (bot === null) return 'NoBot'
  return signIn.working ? null : 'NotWorking'
}

/** The bot's notifications (TG3 design): the main switch, and one for each kind. */
export const NOTICE_SWITCHES = ['enabled', 'newSignIn', 'premium', 'morningOutfit', 'garmentAnalysis'] as const
export type NoticeSwitch = (typeof NOTICE_SWITCHES)[number]

export const noticeOn = (n: AdminTelegramNotifications, key: NoticeSwitch): boolean => (key === 'enabled' ? n.enabled : n.kinds[key])

/** PUT /telegram/notifications: every switch as it stands, with `key` turned to `on`. */
export function noticesRequest({ enabled, kinds }: AdminTelegramNotifications, key: NoticeSwitch, on: boolean): Pick<AdminTelegramNotifications, 'enabled' | 'kinds'> {
  return key === 'enabled' ? { enabled: on, kinds } : { enabled, kinds: { ...kinds, [key]: on } }
}

/** As signInLocked. */
export const noticeLocked = ({ bot, notifications }: AdminTelegram, key: NoticeSwitch): boolean => bot === null && !noticeOn(notifications, key)
