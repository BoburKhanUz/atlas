import { getRequestConfig } from 'next-intl/server'
import { defaultLocale, isAppLocale, type AppLocale } from './config'

/**
 * Per-request next-intl config (wired up via createNextIntlPlugin in
 * next.config.ts). Without `[locale]` routing, `requestLocale` is the locale
 * src/proxy.ts puts in the request (see src/i18n/config.ts), or one asked for
 * explicitly (`getTranslations({ locale })`); anything else is Uzbek.
 */
export default getRequestConfig(async ({ requestLocale }) => {
  const requested = await requestLocale
  const locale: AppLocale = isAppLocale(requested) ? requested : defaultLocale

  return {
    locale,
    messages: (await import(`../../messages/${locale}.json`)).default,
    timeZone: 'Asia/Tashkent',
  }
})
