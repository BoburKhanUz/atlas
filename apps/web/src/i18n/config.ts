/**
 * The website's languages (no locale-prefixed routing: URLs stay `/privacy`,
 * not `/uz/privacy`).
 *
 * The site is Uzbek. Only the reset page, which an e-mailed link opens, also
 * speaks English and Russian (docs/plan/B10.md): the Go server writes the link
 * of an English or Russian user with `lang=en` or `lang=ru`, and src/proxy.ts
 * passes the page's locale to the rendering in LOCALE_HEADER, which
 * next-intl's `requestLocale` reads (src/i18n/request.ts). The proxy sets that
 * header on every page, so a value a client sends itself never counts.
 *
 * `messages/uz.json` holds every text; `messages/en.json` and
 * `messages/ru.json` hold only what the reset page draws
 * (MULTILINGUAL_NAMESPACES; tests/unit/reset-page-language.test.ts keeps them
 * complete).
 */
export const locales = ['uz', 'en', 'ru'] as const
export type AppLocale = (typeof locales)[number]
export const defaultLocale: AppLocale = 'uz'

/** The request header next-intl reads the locale of a rendering from. */
export const LOCALE_HEADER = 'X-NEXT-INTL-LOCALE'

/** The pages that take their language from the link's `lang`. */
const MULTILINGUAL_PAGES: readonly string[] = ['/reset-password']

/**
 * The message namespaces those pages use, with the 404 view's (Next.js renders
 * the root 404 boundary within every page's tree): all that en.json and
 * ru.json hold.
 */
export const MULTILINGUAL_NAMESPACES = ['common', 'auth', 'errors', 'passwordReset'] as const

export function isAppLocale(value: string | undefined | null): value is AppLocale {
  return !!value && (locales as readonly string[]).includes(value)
}

/**
 * The locale of the page at `pathname` asked for in `lang`: exactly `uz`,
 * `en` or `ru` on a multilingual page, otherwise Uzbek.
 */
export function pageLocale(pathname: string, lang: string | null): AppLocale {
  return MULTILINGUAL_PAGES.includes(pathname) && isAppLocale(lang) ? lang : defaultLocale
}
