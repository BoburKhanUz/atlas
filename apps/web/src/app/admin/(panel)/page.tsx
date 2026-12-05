import type { Metadata } from 'next'
import { Suspense } from 'react'
import { DashboardPage } from '@/components/admin/dashboard-page'

export const metadata: Metadata = { title: 'Boshqaruv paneli' }

export default function AdminDashboardRoute() {
  return (
    <Suspense>
      <DashboardPage />
    </Suspense>
  )
}
