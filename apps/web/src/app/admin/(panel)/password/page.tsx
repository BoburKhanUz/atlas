import type { Metadata } from 'next'
import { Suspense } from 'react'
import { PasswordPage } from '@/components/admin/password-page'

export const metadata: Metadata = { title: 'Parolni o‘zgartirish' }

export default function AdminPasswordRoute() {
  return (
    <Suspense>
      <PasswordPage />
    </Suspense>
  )
}
