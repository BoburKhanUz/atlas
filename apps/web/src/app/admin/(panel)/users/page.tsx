import type { Metadata } from 'next'
import { Suspense } from 'react'
import { UsersPage } from '@/components/admin/users-page'

export const metadata: Metadata = { title: 'Foydalanuvchilar' }

export default function AdminUsersRoute() {
  return (
    <Suspense>
      <UsersPage />
    </Suspense>
  )
}
