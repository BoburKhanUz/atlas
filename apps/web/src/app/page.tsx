import type { Metadata } from 'next'
import { getLocale, getTranslations } from 'next-intl/server'
import { LandingPage } from '@/components/landing/landing-page'

const OG_LOCALES = { uz: 'uz_UZ', ru: 'ru_RU', en: 'en_US' } as const

export async function generateMetadata(): Promise<Metadata> {
  const [t, locale] = await Promise.all([getTranslations('landing.meta'), getLocale()])
  return {
    title: { absolute: t('title') },
    description: t('description'),
    openGraph: { title: t('title'), description: t('description'), siteName: 'Lookly', type: 'website', locale: OG_LOCALES[locale] },
  }
}

export default function Landing() {
  return <LandingPage />
}
