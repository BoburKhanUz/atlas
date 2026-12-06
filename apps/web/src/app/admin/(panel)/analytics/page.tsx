import type { Metadata } from 'next'
import { Suspense } from 'react'
import { AnalyticsPage } from '@/components/admin/analytics-page'

export const metadata: Metadata = { title: 'Analitika' }

export default function AdminAnalyticsRoute() {
  return (
    <Suspense>
      <AnalyticsPage />
    </Suspense>
  )
}
