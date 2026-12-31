import { readdirSync, readFileSync } from 'node:fs'
import path from 'node:path'
import { expect, test } from './fixtures'
import { PASSWORD, registerViaApi, uniqueUser } from './helpers'

const OUTBOX = process.env.E2E_MAIL_OUTBOX_DIR!
const NEW_PASSWORD = 'e2e-New-Passw0rd!'
const MOBILE = { 'X-Atlas-Client': 'mobile' }
// A new password needs 8 characters, a letter and a digit (owner decision, 2026-11-28): the server's words.
const WEAK = 'Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.'

/** Reset links e-mailed to `to`, oldest first (the Go worker writes them in the background). */
function linksFor(to: string): string[] {
  return readdirSync(OUTBOX)
    .sort()
    .map((f) => JSON.parse(readFileSync(path.join(OUTBOX, f), 'utf8')) as { to: string; text: string })
    .filter((m) => m.to === to)
    .map((m) => {
      const url = new URL(m.text.match(/https?:\/\/\S+/)![0])
      return `${url.pathname}${url.search}`
    })
}

test.describe('the page an e-mailed reset link opens', () => {
  test('the phone asks for a link; the page sets the new password once: every session signed out, the new password works', async ({ page, request }) => {
    const user = await registerViaApi(request, uniqueUser('reset')) // signed in on the phone
    expect((await request.post('/api/v1/auth/password/forgot', { data: { email: user.email } })).status()).toBe(200)

    await expect.poll(() => linksFor(user.email).length, { timeout: 15_000 }).toBe(1)
    const link = linksFor(user.email)[0]
    expect(link).toMatch(/^\/reset-password\?token=[A-Za-z0-9_-]{43}$/)

    await page.goto(link)
    await page.getByLabel('Yangi parol').fill(NEW_PASSWORD)
    await page.getByLabel('Parolni takrorlang').fill(NEW_PASSWORD)
    await page.getByRole('button', { name: 'Parolni saqlash' }).click()
    await expect(page.getByRole('heading', { name: 'Parol o‘zgartirildi' })).toBeVisible()
    await expect(page.getByRole('main').getByRole('status')).toContainText('Lookly ilovasida')
    expect(new URL(page.url()).search).toBe('') // the spent token left the address bar

    // the phone is signed out; the old password no longer works, the new one does
    const refreshed = await request.post('/api/v1/auth/refresh', { headers: MOBILE, data: { refreshToken: user.refreshToken } })
    expect(refreshed.status()).toBe(401)
    expect((await request.post('/api/v1/auth/login', { headers: MOBILE, data: { email: user.email, password: PASSWORD } })).status()).toBe(401)
    expect((await request.post('/api/v1/auth/login', { headers: MOBILE, data: { email: user.email, password: NEW_PASSWORD } })).status()).toBe(200)

    // the link works once
    await page.goto(link)
    await page.getByLabel('Yangi parol').fill('e2e-Third-Passw0rd!')
    await page.getByLabel('Parolni takrorlang').fill('e2e-Third-Passw0rd!')
    await page.getByRole('button', { name: 'Parolni saqlash' }).click()
    await expect(page.getByRole('main').getByRole('alert')).toContainText('Havola yaroqsiz')
    await expect(page.getByRole('link', { name: 'Bosh sahifaga' })).toHaveAttribute('href', '/')
  })

  test("an English user's link opens the page in English; the server answers it in English too", async ({ page, request }) => {
    const user = await registerViaApi(request, { ...uniqueUser('reset-en'), language: 'en' })
    // The phone asks in Russian: the link follows the stored language, not the request's.
    expect((await request.post('/api/v1/auth/password/forgot', { headers: { 'Accept-Language': 'ru' }, data: { email: user.email } })).status()).toBe(200)

    await expect.poll(() => linksFor(user.email).length, { timeout: 15_000 }).toBe(1)
    const link = linksFor(user.email)[0]
    expect(link).toMatch(/^\/reset-password\?token=[A-Za-z0-9_-]{43}&lang=en$/)

    await page.goto(link)
    await expect(page.locator('html')).toHaveAttribute('lang', 'en')
    await expect(page).toHaveTitle('New password — Lookly')
    await page.getByLabel('New password').fill(NEW_PASSWORD)
    await page.getByLabel('Repeat the password').fill(NEW_PASSWORD)
    await page.getByRole('button', { name: 'Save password' }).click()
    await expect(page.getByRole('heading', { name: 'Password changed' })).toBeVisible()
    await expect(page.getByRole('main').getByRole('status')).toContainText('sign in again in the Lookly app')
    expect(new URL(page.url()).search).toBe('?lang=en') // the spent token left the address bar, the language stayed
    expect((await request.post('/api/v1/auth/login', { headers: MOBILE, data: { email: user.email, password: NEW_PASSWORD } })).status()).toBe(200)

    // the link works once: the dead link is said in English
    await page.goto(link)
    await page.getByLabel('New password').fill('e2e-Third-Passw0rd!')
    await page.getByLabel('Repeat the password').fill('e2e-Third-Passw0rd!')
    await page.getByRole('button', { name: 'Save password' }).click()
    await expect(page.getByRole('main').getByRole('alert')).toContainText('The link is invalid or has expired')

    // the home page is Uzbek: the link home loads it as a new page
    await page.getByRole('link', { name: 'Go to the home page' }).click()
    await expect(page).toHaveURL(/\/$/)
    await expect(page.locator('html')).toHaveAttribute('lang', 'uz')
  })

  test("a Russian page checks the fields in Russian, and the server's refusal comes in Russian", async ({ page }) => {
    await page.goto(`/reset-password?token=${'a'.repeat(43)}&lang=ru`)
    await expect(page.locator('html')).toHaveAttribute('lang', 'ru')
    await expect(page.getByText('Не менее 8 символов, буква и цифра')).toBeVisible()
    await page.getByLabel('Новый пароль').fill('qisqa1')
    await page.getByLabel('Повторите пароль').fill('qisqa1')
    await page.getByRole('button', { name: 'Сохранить пароль' }).click()
    await expect(page.getByRole('main').getByRole('alert')).toHaveText('Пароль должен содержать не менее 8 символов, включая букву и цифру.')
    await page.getByLabel('Новый пароль').fill(NEW_PASSWORD)
    await page.getByLabel('Повторите пароль').fill(`${NEW_PASSWORD}x`)
    await page.getByRole('button', { name: 'Сохранить пароль' }).click()
    await expect(page.getByRole('main').getByRole('alert')).toHaveText('Пароли не совпадают.')

    const tooLong = `${'a'.repeat(72)}1` // passes the page's rule; the server refuses it
    await page.getByLabel('Новый пароль').fill(tooLong)
    await page.getByLabel('Повторите пароль').fill(tooLong)
    const answer = page.waitForResponse((r) => r.url().endsWith('/api/v1/auth/password/reset'))
    await page.getByRole('button', { name: 'Сохранить пароль' }).click()
    const res = await answer
    expect(res.status()).toBe(400)
    expect(res.request().headers()['accept-language']).toBe('ru')
    const body = (await res.json()) as { error: string }
    expect(body.error).toMatch(/[а-яё]/i)
    await expect(page.getByRole('main').getByRole('alert')).toHaveText(body.error)
  })

  test('a link without a token is refused in its language', async ({ page }) => {
    await page.goto('/reset-password?lang=en')
    await expect(page.getByRole('main').getByRole('alert')).toContainText('The link is invalid or has expired')
    await page.goto('/reset-password?lang=ru')
    await expect(page.getByRole('main').getByRole('alert')).toContainText('Ссылка недействительна или устарела')
  })

  for (const lang of ['de', 'EN', 'en-US', '%3Cscript%3Ealert(1)%3C%2Fscript%3E', '']) {
    test(`a language outside uz, en and ru gives the Uzbek page: lang=${lang}`, async ({ page }) => {
      await page.goto(`/reset-password?token=${'a'.repeat(43)}&lang=${lang}`)
      await expect(page.locator('html')).toHaveAttribute('lang', 'uz')
      await expect(page.getByRole('button', { name: 'Parolni saqlash' })).toBeVisible()
    })
  }

  test('the other pages stay Uzbek whatever the address says, and no page takes a language from the request headers', async ({ request }) => {
    // The landing page has a language menu of its own (docs/plan/W0.md): without `lang` it is Uzbek.
    for (const path of ['/', '/privacy?lang=ru', '/delete-account?lang=en', '/reset-password?token=e2e']) {
      const html = await (await request.get(path, { headers: { 'X-NEXT-INTL-LOCALE': 'en' } })).text()
      expect(html, path).toContain('<html lang="uz"')
    }
  })

  test('a link without a token is refused', async ({ page }) => {
    await page.goto('/reset-password')
    await expect(page.getByRole('main').getByRole('alert')).toContainText('Havola yaroqsiz')
  })

  for (const [what, password, confirm, message] of [
    ['mismatched passwords', NEW_PASSWORD, `${NEW_PASSWORD}x`, 'Parollar bir xil emas.'],
    ['a password under 8 characters', 'qisqa1', 'qisqa1', WEAK],
    ['a password without a digit', 'raqamsiz-parol', 'raqamsiz-parol', WEAK],
    ['a password without a letter', '2026-12-03', '2026-12-03', WEAK],
  ] as const) {
    test(`caught on the page, in Uzbek, before any request: ${what}`, async ({ page }) => {
      let sent = 0
      page.on('request', (r) => {
        if (r.url().endsWith('/api/v1/auth/password/reset')) sent++
      })
      await page.goto(`/reset-password?token=${'a'.repeat(43)}`)
      await page.getByLabel('Yangi parol').fill(password)
      await page.getByLabel('Parolni takrorlang').fill(confirm)
      await page.getByRole('button', { name: 'Parolni saqlash' }).click()
      await expect(page.getByRole('main').getByRole('alert')).toHaveText(message)
      expect(sent).toBe(0)
    })
  }

  test("a refusal from the server other than a dead link is shown in the server's words", async ({ page }) => {
    await page.goto(`/reset-password?token=${'a'.repeat(43)}`)
    const tooLong = `${'a'.repeat(72)}1` // passes the page's rule; over bcrypt's 72 bytes: the server refuses it
    await page.getByLabel('Yangi parol').fill(tooLong)
    await page.getByLabel('Parolni takrorlang').fill(tooLong)
    const answer = page.waitForResponse((r) => r.url().endsWith('/api/v1/auth/password/reset'))
    await page.getByRole('button', { name: 'Parolni saqlash' }).click()
    const res = await answer
    expect(res.status()).toBe(400)
    const body = (await res.json()) as { error: string; code: string }
    expect(body.code).not.toBe('RESET_TOKEN_INVALID')
    await expect(page.getByRole('main').getByRole('alert')).toHaveText(body.error)
    await expect(page.getByLabel('Yangi parol')).toBeVisible() // the form stays for another try
  })
})
