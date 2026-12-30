import type { Metadata } from 'next'
import { Suspense } from 'react'
import { ReturnPage } from '@/components/premium/return-page'

export const metadata: Metadata = { title: 'To‘lov holati', robots: { index: false, follow: false } }

/** Where Click and Payme send the user back, and where the page itself goes before PayX (docs/plan/B11.md, PX-payment-keys.md). */
export default function PremiumReturnRoute() {
  return (
    <Suspense>
      <ReturnPage />
    </Suspense>
  )
}
