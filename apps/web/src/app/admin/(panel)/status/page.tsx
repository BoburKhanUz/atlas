import type { Metadata } from 'next'
import { Suspense } from 'react'
import { StatusPage } from '@/components/admin/status-page'

export const metadata: Metadata = { title: 'Tizim holati' }

export default function AdminStatusRoute() {
  return (
    <Suspense>
      <StatusPage />
    </Suspense>
  )
}
