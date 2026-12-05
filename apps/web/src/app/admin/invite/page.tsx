import type { Metadata } from 'next'
import { InviteScreen } from '@/components/admin/auth-screens'

export const metadata: Metadata = { title: 'Taklif' }

export default function AdminInvitePage() {
  return <InviteScreen />
}
