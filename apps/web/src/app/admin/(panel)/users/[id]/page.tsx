import type { Metadata } from 'next'
import { UserCardPage } from '@/components/admin/user-card-page'

export const metadata: Metadata = { title: 'Foydalanuvchi kartasi' }

export default async function AdminUserCardRoute({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params
  return <UserCardPage id={decodeURIComponent(id)} />
}
