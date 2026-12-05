import { execFileSync } from 'node:child_process'
import { createHmac, randomUUID } from 'node:crypto'
import type { APIRequestContext } from '@playwright/test'
import { contractViolation } from '../api-e2e/contract'
import { expect, test } from './fixtures'

/**
 * The landing page (docs/plan/W0.md): public, built to the approved mockup, with the
 * store badges in their "Tez kunda" state until a Super Admin sets the links (B8.6).
 * The tests of this file run in order in one worker: one of them sets the links and
 * clears them again.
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

async function putStores(request: APIRequestContext, links: { googlePlay: string | null; appStore: string | null }) {
  const answer = await request.put('/api/admin/v1/settings/stores', { data: links })
  const body = await answer.json()
  expect(answer.status(), JSON.stringify(body)).toBe(200)
  expect(contractViolation('PUT', '/api/admin/v1/settings/stores', answer.status(), answer.headers()['content-type'] ?? '', body)).toBeNull()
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
    try {
      await page.goto(LANDING)
      // Two places (hero, banner) × two stores, each a link to its store.
      await expect(page.locator(`a[href="${googlePlay}"]`)).toHaveCount(2)
      await expect(page.locator(`a[href="${appStore}"]`)).toHaveCount(2)
      await expect(page.getByText('Tez kunda')).toHaveCount(0)
      await expect(page.locator(`a[href="${googlePlay}"]`).first().getByRole('img', { name: 'Google Play orqali oling' })).toBeVisible()

      // One link cleared: that badge waits again.
      await putStores(request, { googlePlay, appStore: null })
      await page.goto(LANDING)
      await expect(page.locator(`a[href="${googlePlay}"]`)).toHaveCount(2)
      await expect(page.locator('a[href*="apps.apple.com"]')).toHaveCount(0)
      await expect(page.getByText('Tez kunda')).toHaveCount(2)
    } finally {
      await putStores(request, { googlePlay: null, appStore: null })
    }
    await page.goto(LANDING)
    await expect(page.getByText('Tez kunda')).toHaveCount(4)
    await expect(page.locator('a[href*="play.google.com"], a[href*="apps.apple.com"]')).toHaveCount(0)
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
