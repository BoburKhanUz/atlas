import AxeBuilder from '@axe-core/playwright'
import { execFileSync } from 'node:child_process'
import { createHmac, randomUUID } from 'node:crypto'
import type { APIRequestContext, PlaywrightWorkerArgs, TestInfo } from '@playwright/test'
import { contractViolation } from '../api-e2e/contract'
import { expect, test } from './fixtures'
import { signedInSuperAdmin as signedInOnPanel } from './admin-helpers'

/**
 * The landing page (docs/plan/W0.md): public, built to the owner's canvas, with the
 * store badges in their "Tez kunda" state until a Super Admin sets the links (B8.6).
 * The store-badge tests run in order in one worker: they clear the links before they
 * start and after they end, whatever an earlier run on the same database left.
 */
const LANDING = '/'

/** The authenticator's code now (RFC 6238: SHA-1, 30 s, 6 digits) for a base32 key. */
function authenticatorCode(key: string): string {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'
  let bits = ''
  for (const c of key.toUpperCase()) bits += alphabet.indexOf(c).toString(2).padStart(5, '0')
  const secret = Buffer.from(bits.match(/.{8}/g)!.map((b) => parseInt(b, 2)))
  const step = Buffer.alloc(8)
  step.writeBigUInt64BE(BigInt(Math.floor(Date.now() / 1000 / 30)))
  const mac = createHmac('sha1', secret).update(step).digest()
  const at = mac[mac.length - 1] & 0x0f
  return String((mac.readUInt32BE(at) & 0x7fffffff) % 1_000_000).padStart(6, '0')
}

/** A new Super Admin, made as the owner makes one (lookly admin create), signed in through the API. */
async function signedInSuperAdmin(request: APIRequestContext): Promise<void> {
  const email = `e2e-owner-${randomUUID()}@example.test`
  const password = `E2e-owner-${randomUUID()}`
  execFileSync(process.env.E2E_GO_BINARY!, ['admin', 'create', '--email', email, '--name', 'E2E Owner'], {
    env: { ...process.env, LOOKLY_ENV: 'test', DATABASE_URL: process.env.E2E_DATABASE_URL!, ADMIN_PASSWORD: password },
    stdio: 'pipe',
  })
  const login = await request.post('/api/admin/v1/auth/login', { data: { email, password } })
  expect(login.status(), await login.text()).toBe(200)
  const { step, enrolment } = await login.json()
  expect(step).toBe('enrol')
  const code = await request.post('/api/admin/v1/auth/code', { data: { code: authenticatorCode(enrolment.key) } })
  expect(code.status(), await code.text()).toBe(200)
}

type Links = { googlePlay: string | null; appStore: string | null }

/** Saves the store links, then checks the public answer the landing page reads now carries them. */
async function putStores(request: APIRequestContext, links: Links) {
  const answer = await request.put('/api/admin/v1/settings/stores', { data: links })
  const body = await answer.json()
  expect(answer.status(), JSON.stringify(body)).toBe(200)
  expect(contractViolation('PUT', '/api/admin/v1/settings/stores', answer.status(), answer.headers()['content-type'] ?? '', body)).toBeNull()

  const landing = await request.get('/api/v1/app/landing')
  const served = await landing.json()
  expect(landing.status(), JSON.stringify(served)).toBe(200)
  expect(contractViolation('GET', '/api/v1/app/landing', landing.status(), landing.headers()['content-type'] ?? '', served)).toBeNull()
  expect(served).toEqual(links)
}

/** Clears both links as a new Super Admin, in a request context of its own (it outlives a test that timed out). */
async function clearStores({ playwright }: PlaywrightWorkerArgs, testInfo: TestInfo) {
  const request = await playwright.request.newContext({ baseURL: testInfo.project.use.baseURL })
  try {
    await signedInSuperAdmin(request)
    await putStores(request, { googlePlay: null, appStore: null })
  } finally {
    await request.dispose()
  }
}

test.describe('landing page', () => {
  test('a visitor sees every section without signing in', async ({ page }) => {
    const res = await page.goto(LANDING)
    expect(res?.status()).toBe(200)
    await expect(page).toHaveURL(LANDING)
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Garderobingizdan har kuni tayyor obraz')
    for (const title of [
      'Olti kiyim, uch xil kun',
      'Uch qadamda tayyor',
      'Lookly nimalar qila oladi',
      'Hozir bepul',
      'Savollar',
      'Ertaga nima kiyishni bugun biling',
    ]) {
      await expect(page.getByRole('heading', { level: 2, name: title })).toBeVisible()
    }
    for (const feature of ['Kiyimni AI o‘zi taniydi', 'Stilistdan so‘rang', 'Nima kiyganingiz esda qoladi', 'Rasmlaringiz faqat sizniki']) {
      await expect(page.getByRole('heading', { level: 3, name: feature })).toBeVisible()
    }
    // No web version of the app (ADR 0012).
    await expect(page.getByText('Brauzerda ochish')).toHaveCount(0)
    await expect(page).toHaveTitle(/Lookly/)
  })

  test('the header leads to the sections, the footer to the legal pages', async ({ page }) => {
    await page.goto(LANDING)
    const nav = page.getByRole('navigation', { name: 'Bo‘limlar' })
    await nav.getByRole('link', { name: 'Savollar' }).click()
    await expect(page).toHaveURL(`${LANDING}#savollar`)
    await page.getByRole('banner').getByRole('link', { name: 'Yuklab olish' }).click()
    await expect(page).toHaveURL(`${LANDING}#yuklab-olish`)

    for (const [name, path] of [['Maxfiylik siyosati', '/privacy'], ['Foydalanish shartlari', '/terms']]) {
      await page.goto(LANDING)
      await page.getByRole('contentinfo').getByRole('link', { name }).click()
      await expect(page).toHaveURL(path)
      await expect(page.getByRole('heading', { level: 1 })).toBeVisible()
    }
  })

  test('an answer opens and closes', async ({ page }) => {
    await page.goto(LANDING)
    const answer = page.getByText('Ha, hozir Lookly bepul.', { exact: false })
    // The first answer is open from the start.
    await expect(answer).toBeVisible()
    await page.getByText('Lookly bepulmi?').click()
    await expect(answer).toBeHidden()
    await page.getByText('Lookly bepulmi?').click()
    await expect(answer).toBeVisible()
  })

  test('a chosen day lights up its clothes and fills the phone with its outfit', async ({ page }) => {
    await page.goto(LANDING)
    const band = page.getByRole('region', { name: 'Olti kiyim, uch xil kun' })
    const worn = () => band.getByRole('img').evaluateAll((all) => all.map((i) => i.getAttribute('alt')).filter(Boolean))
    await expect(band.getByRole('button', { name: 'Ish, +8°' })).toHaveAttribute('aria-pressed', 'true')
    expect(await worn()).toEqual(['Kulrang palto', 'Oq ko‘ylak', 'To‘q ko‘k shim', 'Jigarrang sumka', 'Qora botinka'])

    await band.getByRole('button', { name: 'Sayr, +12°' }).click()
    await expect(band.getByText('Trikotaj iliq tutadi', { exact: false })).toBeVisible()
    await expect(band.getByRole('button', { name: 'Ish, +8°' })).toHaveAttribute('aria-pressed', 'false')
    expect(await worn()).toEqual(['Bej trikotaj', 'To‘q ko‘k shim', 'Qora botinka'])
    await expect(band.locator('li[data-used="true"]')).toHaveText(['Bej trikotaj', 'To‘q ko‘k shim', 'Qora botinka'])
  })

  test('the language menu turns the page Russian, English and back', async ({ page }) => {
    await page.goto(LANDING)
    const choose = async (from: string, to: string) => {
      await page.locator('summary', { hasText: from }).click()
      await page.getByRole('banner').getByRole('link', { name: to, exact: true }).click()
    }
    await choose('O‘zbekcha', 'Русский')
    await expect(page).toHaveURL('/?lang=ru')
    await expect(page.locator('html')).toHaveAttribute('lang', 'ru')
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Готовый образ из вашего гардероба каждый день')
    await page.getByRole('button', { name: 'Прогулка, +12°' }).click()
    await expect(page.getByText('В свитере тепло', { exact: false })).toBeVisible()
    await choose('Русский', 'English')
    await expect(page).toHaveURL('/?lang=en')
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('An outfit from your own wardrobe, every day')
    await choose('English', 'O‘zbekcha')
    await expect(page).toHaveURL(LANDING)
    await expect(page.locator('html')).toHaveAttribute('lang', 'uz')
  })

  test('the title stays off the picture between a tablet and a computer, in any language', async ({ page }) => {
    for (const lang of ['uz', 'ru', 'en']) {
      for (const width of [901, 1024, 1180, 1280]) {
        await page.setViewportSize({ width, height: 800 })
        await page.goto(`/?lang=${lang}`)
        const over = await page.evaluate(() => [...document.querySelectorAll('h1, h2, h3')].filter((heading) => {
          const range = document.createRange()
          range.selectNodeContents(heading)
          return range.getBoundingClientRect().width > 1 && range.getBoundingClientRect().right > heading.parentElement!.getBoundingClientRect().right + 1
        }).map((heading) => heading.textContent))
        expect(over, `${lang} at ${width}`).toEqual([])
      }
    }
  })

  test('the legal pages open in Uzbek from the Russian page', async ({ page }) => {
    await page.goto('/?lang=ru')
    await page.getByRole('contentinfo').getByRole('link', { name: 'Политика конфиденциальности' }).click()
    await expect(page).toHaveURL('/privacy')
    await expect(page.locator('html')).toHaveAttribute('lang', 'uz')
  })

  test('at phone width no word is cut off, in any language', async ({ page }) => {
    for (const lang of ['uz', 'ru', 'en']) {
      for (const width of [320, 360, 390]) {
        await page.setViewportSize({ width, height: 780 })
        await page.goto(`/?lang=${lang}`)
        // The page clips what passes its edge, so the text's own boxes are measured.
        const cut = await page.evaluate(() => {
          const walker = document.createTreeWalker(document.querySelector('main')!, NodeFilter.SHOW_TEXT)
          const out: string[] = []
          while (walker.nextNode()) {
            const range = document.createRange()
            range.selectNodeContents(walker.currentNode)
            const box = range.getBoundingClientRect()
            if (box.width > 1 && (box.right > innerWidth || box.left < 0)) out.push(walker.currentNode.textContent!)
          }
          return out
        })
        expect(cut, `${lang} at ${width}`).toEqual([])
        // Both badges, of one size, stay in one row (owner, 2026-12-31).
        for (const place of ['main > section:first-child', '#yuklab-olish']) {
          const [play, apple] = await page.locator(`${place} li img`).evaluateAll((all) => all.map((i) => i.getBoundingClientRect().toJSON()))
          expect([apple.top, apple.width, apple.height], `${place}, ${lang} at ${width}`).toEqual([play.top, play.width, play.height])
        }
      }
    }
  })
})

test.describe('store badges', () => {
  test.describe.configure({ mode: 'serial' })
  test.beforeAll(clearStores)
  test.afterAll(clearStores)

  test('while no store link is set, the badges say "Tez kunda" and link nowhere', async ({ page }) => {
    await page.goto(LANDING)
    // Two places (hero, banner) × two stores.
    await expect(page.getByText('Tez kunda')).toHaveCount(4)
    await expect(page.getByRole('img', { name: 'Google Play orqali oling' })).toHaveCount(2)
    // The badges' own words: Apple gives none in Uzbek.
    await expect(page.getByRole('img', { name: 'Download on the App Store' })).toHaveCount(2)
    await expect(page.locator('a[href*="play.google.com"], a[href*="apps.apple.com"]')).toHaveCount(0)
  })

  test('the links a Super Admin saves lead the badges to the stores, and clearing them brings "Tez kunda" back', async ({ page, request }) => {
    const googlePlay = 'https://play.google.com/store/apps/details?id=uz.lookly.app'
    const appStore = 'https://apps.apple.com/uz/app/lookly/id6740000000'
    await signedInSuperAdmin(request)
    await putStores(request, { googlePlay, appStore })
    await page.goto(LANDING)
    // Two places (hero, banner) × two stores, each a link to its store.
    await expect(page.locator(`a[href="${googlePlay}"]`)).toHaveCount(2)
    await expect(page.locator(`a[href="${appStore}"]`)).toHaveCount(2)
    await expect(page.getByText('Tez kunda')).toHaveCount(0)
    await expect(page.locator(`a[href="${googlePlay}"]`).first().getByRole('img', { name: 'Google Play orqali oling' })).toBeVisible()
    // The badges as links pass the same WCAG A/AA rules as the rest of the page.
    const { violations } = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()
    expect(violations.map((v) => `${v.id}: ${v.help}`), 'axe findings with the links set').toEqual([])

    // One link cleared: that badge waits again.
    await putStores(request, { googlePlay, appStore: null })
    await page.goto(LANDING)
    await expect(page.locator(`a[href="${googlePlay}"]`)).toHaveCount(2)
    await expect(page.locator('a[href*="apps.apple.com"]')).toHaveCount(0)
    await expect(page.getByText('Tez kunda')).toHaveCount(2)

    // Both cleared: every badge waits.
    await putStores(request, { googlePlay: null, appStore: null })
    await page.goto(LANDING)
    await expect(page.getByText('Tez kunda')).toHaveCount(4)
    await expect(page.locator('a[href*="play.google.com"], a[href*="apps.apple.com"]')).toHaveCount(0)
  })

  test('the links a Super Admin saves in Tizim sozlamalari reach the landing page; cleared there, "Tez kunda" is back', async ({ page }) => {
    const googlePlay = 'https://play.google.com/store/apps/details?id=uz.lookly.app'
    const appStore = 'https://apps.apple.com/uz/app/lookly/id6740000000'
    await signedInOnPanel(page, 'landing-panel')
    // the store links are edited in each platform's card on the "Mobil ilova" tab and saved from the save bar (W3.md)
    const saveStores = async (play: string, apple: string) => {
      await page.goto('/admin/settings#mobile-app')
      const link = (platform: string) => page.getByRole('main').getByRole('region', { name: platform, exact: true }).getByLabel('Do‘kon havolasi', { exact: true })
      await link('Android').fill(play)
      await link('iOS').fill(apple)
      await page.getByTestId('save-bar').getByRole('button', { name: 'Saqlash' }).click()
      await expect(page.getByTestId('save-bar').getByRole('status')).toHaveText('Saqlandi')
    }
    // from nothing set, so the first save always changes both links
    await putStores(page.request, { googlePlay: null, appStore: null })

    await saveStores(googlePlay, appStore)
    await page.goto(LANDING)
    await expect(page.locator(`a[href="${googlePlay}"]`)).toHaveCount(2)
    await expect(page.locator(`a[href="${appStore}"]`)).toHaveCount(2)
    await expect(page.getByText('Tez kunda')).toHaveCount(0)

    await saveStores('', '')
    await page.goto(LANDING)
    await expect(page.getByText('Tez kunda')).toHaveCount(4)
    await expect(page.locator('a[href*="play.google.com"], a[href*="apps.apple.com"]')).toHaveCount(0)
  })
})
