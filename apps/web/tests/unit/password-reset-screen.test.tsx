/**
 * The reset page (src/components/auth/password-reset-screens.tsx) as drawn in
 * each language, with only that language's messages: no Uzbek word on an
 * English or Russian page, and no missing text. The steps after a click are
 * the browser suite's (e2e/password-reset.spec.ts).
 */
import { NextIntlClientProvider } from 'next-intl'
import { renderToStaticMarkup } from 'react-dom/server'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { ResetPasswordScreen } from '@/components/auth/password-reset-screens'
import { NotFoundView } from '@/components/states/not-found-view'
import en from '../../messages/en.json'
import ru from '../../messages/ru.json'
import uz from '../../messages/uz.json'

let search = ''
vi.mock('next/navigation', () => ({ useSearchParams: () => new URLSearchParams(search) }))

afterEach(() => {
  search = ''
})

function draw(locale: string, messages: object, query: string, page = <ResetPasswordScreen />): string {
  search = query
  const missing: string[] = []
  const html = renderToStaticMarkup(
    <NextIntlClientProvider locale={locale} messages={messages} timeZone="Asia/Tashkent" onError={(e) => missing.push(e.message)}>
      {page}
    </NextIntlClientProvider>,
  )
  expect(missing, locale).toEqual([])
  return html
}

const UZBEK_WORDS = /Yangi parol|Parolni|Havola|Bosh sahifaga|Kamida/

describe('the reset form', () => {
  const token = `token=${'a'.repeat(43)}`

  it('in Uzbek', () => {
    const html = draw('uz', uz, token)
    for (const text of ['Yangi parol', 'Parolni takrorlang', 'Parolni saqlash', 'Kamida 8 belgi, harf va raqam']) expect(html).toContain(text)
  })

  it('in English', () => {
    const html = draw('en', en, `${token}&lang=en`)
    for (const text of ['New password', 'Repeat the password', 'Save password', 'At least 8 characters, a letter and a digit']) expect(html).toContain(text)
    expect(html).not.toMatch(UZBEK_WORDS)
  })

  it('in Russian', () => {
    const html = draw('ru', ru, `${token}&lang=ru`)
    for (const text of ['Новый пароль', 'Повторите пароль', 'Сохранить пароль', 'Не менее 8 символов, буква и цифра']) expect(html).toContain(text)
    expect(html).not.toMatch(UZBEK_WORDS)
  })
})

describe('a link without a token', () => {
  for (const [locale, messages, text, home] of [
    ['uz', uz, 'Havola yaroqsiz', 'Bosh sahifaga'],
    ['en', en, 'The link is invalid or has expired', 'Go to the home page'],
    ['ru', ru, 'Ссылка недействительна или устарела', 'На главную'],
  ] as const) {
    it(`is refused in ${locale}, with a link home`, () => {
      const html = draw(locale, messages, locale === 'uz' ? '' : `lang=${locale}`)
      expect(html).toContain(text)
      expect(html).toMatch(new RegExp(`<a [^>]*href="/"[^>]*>${home}</a>`))
      if (locale !== 'uz') expect(html).not.toMatch(UZBEK_WORDS)
    })
  }
})

// Next.js renders the root 404 boundary within every page's tree, so the
// reset page's messages must hold the 404 view's too.
describe("the 404 view in the reset page's tree", () => {
  for (const [locale, messages, title] of [
    ['en', en, 'Page not found'],
    ['ru', ru, 'Страница не найдена'],
  ] as const) {
    it(`has every text in ${locale}`, () => {
      expect(draw(locale, messages, '', <NotFoundView />)).toContain(title)
    })
  }
})
