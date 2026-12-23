import type { Metadata } from 'next'
import { Suspense } from 'react'
import { AiReportsPage } from '@/components/admin/ai-reports-page'

export const metadata: Metadata = { title: 'Shikoyatlar' }

export default function AdminAiReportsRoute() {
  return (
    <Suspense>
      <AiReportsPage />
    </Suspense>
  )
}
