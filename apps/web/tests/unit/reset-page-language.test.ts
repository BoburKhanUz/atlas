/**
 * The reset page speaks the language the e-mailed link names (docs/plan/B10.md,
 * open item 5): the Go server adds `lang=en` or `lang=ru` to the link of an
 * English or Russian user; src/proxy.ts turns it into the page's locale. The
 * landing page takes it from its language menu (docs/plan/W0.md). Only these
 * two pages take it, only the three languages are taken, and a locale a
 * client sends itself is never believed. Every other page stays Uzbek.
 */
import { NextRequest } from 'next/server'
import { describe, expect, it } from 'vitest'
import { LOCALE_HEADER, MULTILINGUAL_NAMESPACES, pageLocale } from '@/i18n/config'
import { proxy } from '@/proxy'
import en from '../../messages/en.json'
import ru from '../../messages/ru.json'
import uz from '../../messages/uz.json'

describe('pageLocale', () => {
  it('the reset page takes uz, en and ru from the link', () => {
    expect(pageLocale('/reset-password', 'en')).toBe('en')
    expect(pageLocale('/reset-password', 'ru')).toBe('ru')
    expect(pageLocale('/reset-password', 'uz')).toBe('uz')
  })

  it('the landing page takes them from its language menu', () => {
    expect(pageLocale('/', 'en')).toBe('en')
    expect(pageLocale('/', 'ru')).toBe('ru')
    expect(pageLocale('/', 'de')).toBe('uz')
    expect(pageLocale('/', null)).toBe('uz')
  })

  it('the reset page is Uzbek for a missing or unknown value', () => {
    for (const lang of [null, '', 'de', 'EN', 'Ru', ' en', 'en ', 'en-US', 'en&lang=ru', '../en', 'en\n', 'uz,en', '<script>']) {
      expect(pageLocale('/reset-password', lang), JSON.stringify(lang)).toBe('uz')
    }
  })

  it('every other page is Uzbek whatever it is asked', () => {
    for (const path of ['/privacy', '/terms', '/delete-account', '/premium', '/admin/login', '/reset-password/x', '/reset-passwordx', '/no-such-page']) {
      expect(pageLocale(path, 'en'), path).toBe('uz')
      expect(pageLocale(path, 'ru'), path).toBe('uz')
    }
  })
})

/** The locale the proxy passes on to the page's rendering. */
function localeSentOn(url: string, headers: Record<string, string> = {}): string | null {
  const res = proxy(new NextRequest(url, { headers }))
  return res.headers.get(`x-middleware-request-${LOCALE_HEADER.toLowerCase()}`)
}

describe('the proxy', () => {
  it("passes the link's language to the reset page", () => {
    expect(localeSentOn('https://lookly.uz/reset-password?token=t&lang=en')).toBe('en')
    expect(localeSentOn('https://lookly.uz/reset-password?lang=ru&token=t')).toBe('ru')
    expect(localeSentOn('https://lookly.uz/reset-password?token=t')).toBe('uz')
    expect(localeSentOn('https://lookly.uz/reset-password?token=t&lang=xx')).toBe('uz')
    // The first value counts, as URLSearchParams.get reads it.
    expect(localeSentOn('https://lookly.uz/reset-password?token=t&lang=de&lang=en')).toBe('uz')
  })

  it("overwrites a locale the client sends itself, on every page", () => {
    for (const name of [LOCALE_HEADER, LOCALE_HEADER.toLowerCase()]) {
      expect(localeSentOn('https://lookly.uz/', { [name]: 'en' })).toBe('uz')
      expect(localeSentOn('https://lookly.uz/privacy?lang=ru', { [name]: 'ru' })).toBe('uz')
      expect(localeSentOn('https://lookly.uz/reset-password?token=t', { [name]: 'ru' })).toBe('uz')
      expect(localeSentOn('https://lookly.uz/reset-password?token=t&lang=en', { [name]: 'ru' })).toBe('en')
    }
  })

  it('keeps the page policy beside it', () => {
    const res = proxy(new NextRequest('https://lookly.uz/reset-password?token=t&lang=ru'))
    expect(res.headers.get('content-security-policy')).toMatch(/script-src 'self' 'nonce-[A-Za-z0-9+/=]+' 'strict-dynamic'/)
  })
})

type Tree = { [key: string]: string | Tree }

/** Each key path of `tree` with the ICU arguments of its text, e.g. `errors.request {status}`. */
function shape(tree: Tree, prefix = ''): string[] {
  return Object.entries(tree).flatMap(([key, value]) =>
    typeof value === 'string'
      ? [`${prefix}${key} ${[...value.matchAll(/\{(\w+)/g)].map((m) => m[1]).sort().join(',')}`]
      : shape(value, `${prefix}${key}.`),
  )
}

function texts(tree: Tree): string[] {
  return Object.values(tree).flatMap((value) => (typeof value === 'string' ? [value] : texts(value)))
}

describe('the English and Russian messages', () => {
  it("hold the two pages' namespaces and the 404 view's, and nothing else", () => {
    expect([...MULTILINGUAL_NAMESPACES].sort()).toEqual(['auth', 'common', 'errors', 'landing', 'passwordReset'])
    expect(Object.keys(en).sort()).toEqual([...MULTILINGUAL_NAMESPACES].sort())
    expect(Object.keys(ru).sort()).toEqual([...MULTILINGUAL_NAMESPACES].sort())
  })

  for (const [name, messages] of [['en', en], ['ru', ru]] as const) {
    it(`${name}: every Uzbek key of those namespaces, with the same arguments, none empty`, () => {
      for (const ns of MULTILINGUAL_NAMESPACES) {
        const translated = (messages as unknown as Record<string, Tree>)[ns]
        expect(shape(translated), ns).toEqual(shape((uz as unknown as Record<string, Tree>)[ns]))
        expect(texts(translated).filter((text) => text.trim() === ''), ns).toEqual([])
      }
    })
  }

  it("the new-password rule is refused in the server's words (apps/api msgNewPassword)", () => {
    expect(en.passwordReset.weakPassword).toBe('The password must be at least 8 characters long and contain a letter and a digit.')
    expect(ru.passwordReset.weakPassword).toBe('Пароль должен содержать не менее 8 символов, включая букву и цифру.')
  })
})
