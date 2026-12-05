import type { Metadata } from 'next'
import { Suspense } from 'react'
import { OutfitsPage } from '@/components/admin/outfits-page'

export const metadata: Metadata = { title: 'Obrazlar statistikasi' }

export default function AdminOutfitsRoute() {
  return (
    <Suspense>
      <OutfitsPage />
    </Suspense>
  )
}
