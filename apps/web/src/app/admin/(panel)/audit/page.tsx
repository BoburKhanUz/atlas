import type { Metadata } from 'next'
import { Suspense } from 'react'
import { AuditPage } from '@/components/admin/audit-page'

export const metadata: Metadata = { title: 'Audit jurnali' }

export default function AdminAuditRoute() {
  return (
    <Suspense>
      <AuditPage />
    </Suspense>
  )
}
