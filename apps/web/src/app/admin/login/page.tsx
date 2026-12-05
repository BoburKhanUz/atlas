import type { Metadata } from 'next'
import { Suspense } from 'react'
import { SignInScreen } from '@/components/admin/auth-screens'

export const metadata: Metadata = { title: 'Kirish' }

export default function AdminSignInPage() {
  return (
    <Suspense>
      <SignInScreen />
    </Suspense>
  )
}
