import type { AdminTelegram, AdminTelegramSignIn } from './types'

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

/** The admin.settings.bot message saying why the app is not offered the sign-in whatever the switches say, or null. */
export function signInTrouble({ bot, signIn }: AdminTelegram): 'signInNoBot' | 'signInNotWorking' | null {
  if (bot === null) return 'signInNoBot'
  return signIn.working ? null : 'signInNotWorking'
}
