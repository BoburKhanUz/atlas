import type { Metadata } from 'next'
import { Suspense } from 'react'
import { PaymentsPage } from '@/components/admin/payments-page'

export const metadata: Metadata = { title: 'Obuna va to‘lovlar' }

export default function AdminPaymentsRoute() {
  return (
    <Suspense>
      <PaymentsPage />
    </Suspense>
  )
}
