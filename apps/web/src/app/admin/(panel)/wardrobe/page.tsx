import type { Metadata } from 'next'
import { Suspense } from 'react'
import { WardrobePage } from '@/components/admin/wardrobe-page'

export const metadata: Metadata = { title: 'Garderob statistikasi' }

export default function AdminWardrobeRoute() {
  return (
    <Suspense>
      <WardrobePage />
    </Suspense>
  )
}
