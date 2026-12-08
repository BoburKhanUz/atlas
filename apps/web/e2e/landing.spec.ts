import AxeBuilder from '@axe-core/playwright'
import { execFileSync } from 'node:child_process'
import { createHmac, randomUUID } from 'node:crypto'
import type { APIRequestContext, PlaywrightWorkerArgs, TestInfo } from '@playwright/test'
import { contractViolation } from '../api-e2e/contract'
import { expect, test } from './fixtures'
import { signedInSuperAdmin as signedInOnPanel } from './admin-helpers'

/**
 * The landing page (docs/plan/W0.md): public, built to the approved mockup, with the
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
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Shaxsiy AI stilistingiz')
    for (const title of [
      'Lookly nimalar qila oladi',
      'Qanday ishlaydi',
      'Ma’lumotlaringiz himoyada',
      'Lookly bilan har kuni chiroyli kiyining',
      'Ko‘p beriladigan savollar',
    ]) {
      await expect(page.getByRole('heading', { level: 2, name: title })).toBeVisible()
    }
    for (const feature of ['Raqamli garderob', 'Har kunga obraz', 'AI stilist', 'Rang profilingiz']) {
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
    await page.getByRole('link', { name: 'Ilovani yuklab olish' }).first().click()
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
    await expect(answer).toBeHidden()
    await page.getByText('Lookly bepulmi?').click()
    await expect(answer).toBeVisible()
    await page.getByText('Lookly bepulmi?').click()
    await expect(answer).toBeHidden()
  })

  test('at phone width nothing scrolls sideways, and the menu opens', async ({ page }) => {
    await page.setViewportSize({ width: 360, height: 780 })
    await page.goto(LANDING)
    const overflow = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth)
    expect(overflow).toBeLessThanOrEqual(0)
    // The section links sit behind the menu button on a phone.
    await expect(page.getByRole('navigation', { name: 'Bo‘limlar' })).toBeHidden()
    await page.locator('summary', { hasText: 'Menyu' }).click()
    const menu = page.getByRole('navigation', { name: 'Menyu' })
    await menu.getByRole('link', { name: 'Qanday ishlaydi' }).click()
    await expect(page).toHaveURL(`${LANDING}#qanday-ishlaydi`)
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
