import type { Metadata } from 'next'
import { Suspense } from 'react'
import { ClientErrorsPage } from '@/components/admin/client-errors-page'

export const metadata: Metadata = { title: 'Xatoliklar' }

export default function AdminClientErrorsRoute() {
  return (
    <Suspense>
      <ClientErrorsPage />
    </Suspense>
  )
}
