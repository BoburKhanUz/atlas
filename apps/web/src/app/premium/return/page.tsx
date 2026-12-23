import type { Metadata } from 'next'
import { Suspense } from 'react'
import { ReturnPage } from '@/components/premium/return-page'

export const metadata: Metadata = { title: 'To‘lov holati', robots: { index: false, follow: false } }

/** Where Click and Payme send the user back (docs/plan/B11.md). */
export default function PremiumReturnRoute() {
  return (
    <Suspense>
      <ReturnPage />
    </Suspense>
  )
}
