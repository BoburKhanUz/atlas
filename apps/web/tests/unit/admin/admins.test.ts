import { describe, expect, it } from 'vitest'
import { actionsFor, inviteState } from '@/lib/admin/admins'
import type { AdminAccount } from '@/lib/admin/types'

const admin = (over: Partial<AdminAccount>): AdminAccount => ({
  id: 'a1',
  email: 'a@example.test',
  name: 'A',
  role: 'admin',
  twoFactor: 'enabled',
  lastLoginAt: null,
  status: 'active',
  inviteExpiresAt: null,
  ...over,
})

describe('the actions an admin’s state allows', () => {
  it('active with an authenticator: role, 2FA reset, disable', () => {
    expect(actionsFor(admin({}))).toEqual(['role', 'reset', 'disable'])
  })
  it('active, authenticator not set yet (after a reset): role, disable', () => {
    expect(actionsFor(admin({ twoFactor: 'pending' }))).toEqual(['role', 'disable'])
  })
  it('invited: role, the invite again, disable', () => {
    expect(actionsFor(admin({ status: 'invited', twoFactor: 'pending' }))).toEqual(['role', 'invite', 'disable'])
  })
  it('disabled with an authenticator: role, 2FA reset, enable (never disable, never the invite)', () => {
    expect(actionsFor(admin({ status: 'disabled' }))).toEqual(['role', 'reset', 'enable'])
  })
  it('disabled before accepting the invite: role, enable', () => {
    expect(actionsFor(admin({ status: 'disabled', twoFactor: 'pending' }))).toEqual(['role', 'enable'])
  })
})

describe('an invited admin’s link', () => {
  const now = Date.parse('2026-12-05T12:00:00Z')
  it('working until its time', () => {
    expect(inviteState(admin({ status: 'invited', inviteExpiresAt: '2026-12-06T09:30:00Z' }), now)).toEqual({ kind: 'until', at: '2026-12-06T09:30:00Z' })
  })
  it('expired at its time exactly and after', () => {
    expect(inviteState(admin({ status: 'invited', inviteExpiresAt: '2026-12-05T12:00:00Z' }), now)).toEqual({ kind: 'expired' })
    expect(inviteState(admin({ status: 'invited', inviteExpiresAt: '2026-12-04T12:00:00Z' }), now)).toEqual({ kind: 'expired' })
  })
  it('none (not made yet, not sent, or ended by disabling)', () => {
    expect(inviteState(admin({ status: 'invited', inviteExpiresAt: null }), now)).toEqual({ kind: 'none' })
  })
  it('nothing to say of an admin not invited', () => {
    expect(inviteState(admin({ status: 'active', inviteExpiresAt: '2026-12-06T09:30:00Z' }), now)).toBeNull()
    expect(inviteState(admin({ status: 'disabled' }), now)).toBeNull()
  })
})
