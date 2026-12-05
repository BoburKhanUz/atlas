/**
 * The rules of Adminlar's rows (docs/plan/B8.md: Adminlar), apart from the
 * page so they are tested on their own. The server checks each action again:
 * these only decide what the panel offers and says.
 */
import type { AdminAccount } from './types'

export type AdminAction = 'role' | 'invite' | 'reset' | 'disable' | 'enable'

/**
 * The actions an admin's state allows, in the dialog's order (apps/api/internal/admin: a role in any state; the invite
 * again only while invited, which means no password and not disabled; the 2FA reset only with an authenticator set;
 * enable for a disabled admin, disable for any other).
 */
export function actionsFor(a: AdminAccount): AdminAction[] {
  const list: AdminAction[] = ['role']
  if (a.status === 'invited') list.push('invite')
  if (a.twoFactor === 'enabled') list.push('reset')
  list.push(a.status === 'disabled' ? 'enable' : 'disable')
  return list
}

/**
 * What the row says of an invited admin's link at `now` (ms): working until a time, expired, or none (null: the worker
 * has not made it yet, its e-mail could not be sent, or disabling the admin ended it). Null for an admin not invited.
 */
export function inviteState(a: AdminAccount, now: number): { kind: 'until'; at: string } | { kind: 'expired' } | { kind: 'none' } | null {
  if (a.status !== 'invited') return null
  if (a.inviteExpiresAt === null) return { kind: 'none' }
  return Date.parse(a.inviteExpiresAt) <= now ? { kind: 'expired' } : { kind: 'until', at: a.inviteExpiresAt }
}
