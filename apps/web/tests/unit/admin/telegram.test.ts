import { readFileSync } from 'fs'
import path from 'path'
import { describe, expect, it } from 'vitest'
import { botTrouble, NOTICE_SWITCHES, noticeLocked, noticesRequest, SIGN_IN_SWITCHES, signInLocked, signInRequest } from '@/lib/admin/telegram'
import type { AdminTelegram } from '@/lib/admin/types'

const bot = { username: 'lookly_bot', name: 'Lookly', connectedAt: '2026-12-29T10:00:00Z', lastUpdateAt: null, testChat: null, testLink: false }
const state = (connected: boolean, signIn: Partial<AdminTelegram['signIn']> = {}): AdminTelegram => ({
  available: true,
  bot: connected ? bot : null,
  signIn: { enabled: false, ios: false, working: connected, linkedAccounts: 0, ...signIn },
  notifications: { enabled: false, kinds: { newSignIn: false, premium: true, morningOutfit: false, garmentAnalysis: false }, blockedAccounts: 2 },
})

const contract = JSON.parse(readFileSync(path.resolve(__dirname, '../../../../../docs/api/openapi.json'), 'utf8'))

describe('signing in through the Telegram bot', () => {
  it('has every switch of the contract', () => {
    expect([...SIGN_IN_SWITCHES].sort()).toEqual(Object.keys(contract.components.schemas.AdminTelegramSignInRequest.properties).sort())
  })

  it('sends both switches, the turned one changed, and nothing else', () => {
    const { signIn } = state(true, { enabled: true, linkedAccounts: 7 })
    expect(signInRequest(signIn, 'ios', true)).toEqual({ enabled: true, ios: true })
    expect(signInRequest(signIn, 'enabled', false)).toEqual({ enabled: false, ios: false })
  })

  it('turns nothing on without a bot, and off always', () => {
    const none = state(false, { enabled: true })
    expect([signInLocked(none, 'enabled'), signInLocked(none, 'ios')]).toEqual([false, true])
    const connected = state(true, { working: false })
    expect([signInLocked(connected, 'enabled'), signInLocked(connected, 'ios')]).toEqual([false, false])
  })

  it('says why the app is not offered it', () => {
    expect(botTrouble(state(false))).toBe('NoBot')
    expect(botTrouble(state(true, { working: false }))).toBe('NotWorking')
    expect(botTrouble(state(true))).toBeNull()
  })
})

describe('the bot’s notifications', () => {
  const { notifications } = state(true)
  it('has every switch of the contract', () => {
    const schemas = contract.components.schemas
    expect(Object.keys(schemas.AdminTelegramNotificationsRequest.properties)).toEqual(['enabled', 'kinds'])
    expect([...NOTICE_SWITCHES].sort()).toEqual(['enabled', ...Object.keys(schemas.TelegramNoticeKinds.properties)].sort())
  })

  it('sends all of them, the turned one changed, and nothing else', () => {
    expect(noticesRequest(notifications, 'enabled', true)).toEqual({ enabled: true, kinds: { newSignIn: false, premium: true, morningOutfit: false, garmentAnalysis: false } })
    expect(noticesRequest(notifications, 'morningOutfit', true)).toEqual({ enabled: false, kinds: { newSignIn: false, premium: true, morningOutfit: true, garmentAnalysis: false } })
  })

  it('turns nothing on without a bot, and off always', () => {
    expect(NOTICE_SWITCHES.map((key) => noticeLocked(state(false), key))).toEqual([true, true, false, true, true])
    expect(NOTICE_SWITCHES.some((key) => noticeLocked(state(true, { working: false }), key))).toBe(false)
  })
})
