import type { Metadata } from 'next'
import { AdminsPage } from '@/components/admin/admins-page'

export const metadata: Metadata = { title: 'Adminlar' }

export default function AdminAdminsRoute() {
  return <AdminsPage />
}
