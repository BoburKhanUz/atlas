import AxeBuilder from '@axe-core/playwright'
import type { Page } from '@playwright/test'
import { expect, test } from './fixtures'
import { registerViaApi, uniqueUser } from './helpers'

// lookly.uz/premium (docs/plan/B11.md, ADR 0018). The suite's server keeps payments off (the default), so the page says
// Premium is not on sale; the on-sale journeys answer the plans, the order and its state from here (each answer is
// still checked against the contract), while the sign-in is the real server's. Nothing is paid and no provider is
// called: the provider's page is answered by the test.

const headers = { 'cache-control': 'no-store' }
const ORDER = 'cteh29jqcc0fgu98iiokay2hf'
const PLANS = {
  enabled: true,
  monthlyTiyin: 4_900_000,
  yearlyTiyin: 49_000_000,
  trialDays: 7,
  premiumFeatures: ['colorProfile', 'wardrobeInsights', 'unlimitedWardrobe', 'buyingAdvisor'],
  premiumLimits: { stylistChat: 50, outfitExplanation: 30, clothingAnalysis: 50, colorAnalysis: 10, purchaseCheck: 20, wardrobeItems: null },
  providers: ['click', 'payme'],
}
const order = (state: string, extra: Record<string, unknown> = {}) => ({
  id: ORDER,
  plan: 'yearly',
  provider: 'click',
  amountTiyin: 49_000_000,
  state,
  createdAt: '2026-12-23T10:00:00Z',
  paidAt: null,
  premiumEndsAt: null,
  ...extra,
})

async function axe(page: Page) {
  expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations).toEqual([])
}

test.describe('the website’s Premium', () => {
  test.afterEach(async ({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }))

  test('while payments are off, Premium is not on sale', async ({ page }) => {
    await page.goto('/premium')
    await expect(page.getByRole('heading', { level: 1, name: 'Lookly Premium' })).toBeVisible()
    await expect(page.getByRole('heading', { name: 'Premium hozircha sotuvda emas' })).toBeVisible()
    await expect(page.getByLabel('E-mail')).toHaveCount(0)
    await axe(page)
  })

  test('on sale to the test accounts only: the sign-in is at /premium?signin; the plans are asked again for the account', async ({ page, request }) => {
    const user = await registerViaApi(request, uniqueUser('premium-test-account'))
    // The server's answer for a test account, given here to the signed-in browser alone.
    let listed = true
    await page.route('**/api/v1/billing/plans', async (route) => {
      const signedIn = (await page.request.get('/api/v1/auth/me')).ok()
      await route.fulfill({ json: signedIn && listed ? PLANS : { ...PLANS, enabled: false, monthlyTiyin: null, yearlyTiyin: null, premiumFeatures: [], premiumLimits: null, providers: [] }, headers })
    })
    await page.goto('/premium')
    await expect(page.getByRole('heading', { name: 'Premium hozircha sotuvda emas' })).toBeVisible()
    await expect(page.getByLabel('E-mail')).toHaveCount(0)

    await page.goto('/premium?signin')
    await expect(page.getByRole('heading', { name: 'Premium hozircha sotuvda emas' })).toBeVisible()
    await axe(page)
    const signIn = async () => {
      await page.getByLabel('E-mail').fill(user.email)
      await page.getByLabel('Parol').fill(user.password)
      await page.getByRole('button', { name: 'Kirish' }).click()
    }
    await signIn()
    await expect(page.getByRole('heading', { name: 'Rejani tanlang' })).toBeVisible()
    await expect(page.getByRole('heading', { name: 'Premium hozircha sotuvda emas' })).toHaveCount(0)
    await page.getByRole('button', { name: /^Chiqish/ }).click()
    await expect(page.getByRole('heading', { name: 'Premium hozircha sotuvda emas' })).toBeVisible()
    await expect(page.getByRole('heading', { name: 'Rejani tanlang' })).toHaveCount(0)

    // An account that is not on the list: nothing on sale, and it can sign out again.
    listed = false
    await signIn()
    await expect(page.getByText(`Siz ${user.email} hisobiga kirgansiz.`)).toBeVisible()
    await expect(page.getByRole('heading', { name: 'Premium hozircha sotuvda emas' })).toBeVisible()
    await page.getByRole('button', { name: /^Chiqish/ }).click()
    await expect(page.getByLabel('E-mail')).toBeVisible()
  })

  test('on sale: the user signs in, picks a plan and a way, and is sent to the provider’s page', async ({ page, request }) => {
    const user = await registerViaApi(request, uniqueUser('premium'))
    const sent: unknown[] = []
    await page.route('**/api/v1/billing/plans', (route) => route.fulfill({ json: PLANS, headers }))
    await page.route('**/api/v1/billing/checkout', async (route) => {
      sent.push(route.request().postDataJSON())
      await route.fulfill({ status: 201, json: { order: order('pending'), paymentUrl: `https://my.click.uz/services/pay?service_id=1&transaction_param=${ORDER}` } })
    })
    await page.route('https://my.click.uz/**', (route) => route.fulfill({ status: 200, contentType: 'text/html', body: '<title>Click</title><h1>Click</h1>' }))

    await page.goto('/premium')
    await expect(page.getByRole('heading', { name: 'Premium’da nimalar bor' })).toBeVisible()
    await expect(page.getByText('Garderob balansi va maslahatlar')).toBeVisible()
    await expect(page.getByText('Xarid maslahati: do‘kondagi kiyim garderobingizga mosmi')).toBeVisible()
    await expect(page.getByText(/premium\.features\./)).toHaveCount(0)
    await expect(page.getByText('Ko‘proq AI: kuniga 50 ta stilist xabari, 50 ta kiyim tahlili')).toBeVisible()

    // A wrong password is the server's refusal.
    await page.getByLabel('E-mail').fill(user.email)
    await page.getByLabel('Parol').fill('wrong-Passw0rd!')
    await page.getByRole('button', { name: 'Kirish' }).click()
    await expect(page.getByRole('main').getByRole('alert')).toBeVisible()
    await page.getByLabel('Parol').fill(user.password)
    await page.getByRole('button', { name: 'Kirish' }).click()
    await expect(page.getByRole('heading', { name: 'Rejani tanlang' })).toBeVisible()
    await expect(page.getByRole('radio', { name: /Yillik/ })).toBeChecked()
    await expect(page.getByText('490\u00a0000 so‘m')).toBeVisible()
    // The sign-in left the server's own cookies: an order is asked as this user (not found: not theirs), not refused.
    const asked = await page.request.get(`/api/v1/billing/orders/${ORDER}`)
    expect(asked.status()).toBe(404)
    expect(((await asked.json()) as { code: string }).code).toBe('NOT_FOUND')
    await axe(page)

    await page.getByRole('radio', { name: 'Click' }).check()
    await page.getByRole('button', { name: 'To‘lovga o‘tish' }).click()
    await page.waitForURL(/^https:\/\/my\.click\.uz\/services\/pay/)
    expect(sent).toEqual([{ plan: 'yearly', provider: 'click' }])
  })

  test('a link to anywhere but Click’s or Payme’s page is not followed', async ({ page, request }) => {
    const user = await registerViaApi(request, uniqueUser('premium-link'))
    await page.route('**/api/v1/billing/plans', (route) => route.fulfill({ json: PLANS, headers }))
    await page.route('**/api/v1/billing/checkout', (route) => route.fulfill({ status: 201, json: { order: order('pending'), paymentUrl: 'https://evil.example/pay' } }))
    await page.goto('/premium')
    await page.getByLabel('E-mail').fill(user.email)
    await page.getByLabel('Parol').fill(user.password)
    await page.getByRole('button', { name: 'Kirish' }).click()
    await page.getByRole('button', { name: 'To‘lovga o‘tish' }).click()
    await expect(page.getByRole('main').getByRole('alert')).toHaveText('To‘lov havolasi noto‘g‘ri. Birozdan so‘ng qayta urinib ko‘ring.')
    expect(new URL(page.url()).pathname).toBe('/premium')
  })

  test('the return page asks the server until the order is paid', async ({ page }) => {
    let asked = 0
    await page.route(`**/api/v1/billing/orders/${ORDER}`, (route) => {
      asked += 1
      return route.fulfill({ json: { order: asked < 2 ? order('pending') : order('paid', { paidAt: '2026-12-23T10:01:00Z', premiumEndsAt: '2027-12-23T10:01:00Z' }) } })
    })
    await page.goto(`/premium/return?order=${ORDER}`)
    await expect(page.getByText('To‘lov hali tasdiqlanmadi')).toBeVisible()
    await expect(page.getByText('To‘lov qabul qilindi. Premium yoqildi!')).toBeVisible({ timeout: 10_000 })
    await expect(page.getByText('Premium 23.12.2027 gacha amal qiladi.')).toBeVisible()
    await axe(page)
  })

  test('the return page without a signed-in user sends the user back to sign in', async ({ page }) => {
    await page.goto(`/premium/return?order=${ORDER}`)
    await expect(page.getByRole('main').getByRole('alert')).toContainText('Hisobingizdan chiqilgan')
    await page.goto('/premium/return?order=../../admin')
    await expect(page.getByRole('main').getByRole('alert')).toContainText('Buyurtma topilmadi.')
  })
})
