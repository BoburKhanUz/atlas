import type { Metadata } from 'next'
import { PremiumPage } from '@/components/premium/premium-page'

export const metadata: Metadata = { title: 'Lookly Premium', robots: { index: false, follow: false } }

/** Premium bought on the website (docs/plan/B11.md, ADR 0018); it calls the Go API only. */
export default function PremiumRoute() {
  return <PremiumPage />
}
