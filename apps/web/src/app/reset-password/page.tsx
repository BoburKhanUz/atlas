import type { Metadata } from 'next'
import { getTranslations } from 'next-intl/server'
import { Suspense } from 'react'
import { ResetPasswordScreen } from '@/components/auth/password-reset-screens'

// The URL carries a one-time token: never sent on as a Referer, never indexed.
// The title is in the link's language (src/i18n/config.ts).
export async function generateMetadata(): Promise<Metadata> {
  const t = await getTranslations('passwordReset')
  return { title: t('resetTitle'), referrer: 'no-referrer', robots: { index: false, follow: false } }
}

/** The page of the e-mailed reset link: public; it calls the Go API only. */
export default function ResetPasswordPage() {
  return (
    <Suspense>
      <ResetPasswordScreen />
    </Suspense>
  )
}
