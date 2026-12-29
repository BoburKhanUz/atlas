import { readFileSync } from 'fs'
import path from 'path'
import { describe, expect, it } from 'vitest'
import { SIGN_IN_SWITCHES, signInLocked, signInRequest, signInTrouble } from '@/lib/admin/telegram'
import type { AdminTelegram } from '@/lib/admin/types'

const bot = { username: 'lookly_bot', name: 'Lookly', connectedAt: '2026-12-29T10:00:00Z', lastUpdateAt: null, testChat: null, testLink: false }
const state = (connected: boolean, signIn: Partial<AdminTelegram['signIn']> = {}): AdminTelegram => ({
  available: true,
  bot: connected ? bot : null,
  signIn: { enabled: false, ios: false, working: connected, linkedAccounts: 0, ...signIn },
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
    expect(signInTrouble(state(false))).toBe('signInNoBot')
    expect(signInTrouble(state(true, { working: false }))).toBe('signInNotWorking')
    expect(signInTrouble(state(true))).toBeNull()
  })
})
