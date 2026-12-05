import type { Metadata } from 'next'
import { Suspense } from 'react'
import { AiCentrePage } from '@/components/admin/ai-page'

export const metadata: Metadata = { title: 'AI markazi' }

export default function AdminAiRoute() {
  return (
    <Suspense>
      <AiCentrePage />
    </Suspense>
  )
}
