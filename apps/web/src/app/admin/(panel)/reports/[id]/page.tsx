import type { Metadata } from 'next'
import { Suspense } from 'react'
import { AiReportPage } from '@/components/admin/ai-report-page'

export const metadata: Metadata = { title: 'Shikoyat' }

export default async function AdminAiReportRoute({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params
  return (
    <Suspense>
      <AiReportPage id={decodeURIComponent(id)} />
    </Suspense>
  )
}
