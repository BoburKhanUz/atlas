import { readFileSync, readdirSync } from 'node:fs'
import path from 'node:path'
import AxeBuilder from '@axe-core/playwright'
import type { Page } from '@playwright/test'
import { expect, test } from './fixtures'
import { CONSENT, registerViaApi, uniqueUser } from './helpers'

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

/** The server of the suite mails codes, so the page opens on the e-mailed code; the password is one click away. */
const byPassword = (page: Page) => page.getByRole('button', { name: 'E-mail va parol bilan kirish' }).click()

/** The newest code mailed to the address. */
async function mailedCode(to: string): Promise<string> {
  const outbox = process.env.E2E_MAIL_OUTBOX_DIR!
  let code = ''
  await expect
    .poll(() => {
      const mails = readdirSync(outbox).sort().map((f) => JSON.parse(readFileSync(path.join(outbox, f), 'utf8')) as { to: string; text: string })
      code = /\b\d{6}\b/.exec(mails.filter((m) => m.to === to).at(-1)?.text ?? '')?.[0] ?? ''
      return code
    }, { timeout: 20_000 })
    .not.toBe('')
  return code
}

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
      await byPassword(page)
      await page.getByLabel('E-mail').fill(user.email)
      await page.getByLabel('Parol').fill(user.password)
      await page.getByRole('button', { name: 'Kirish', exact: true }).click()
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
    await byPassword(page)
    await page.getByLabel('E-mail').fill(user.email)
    await page.getByLabel('Parol').fill('wrong-Passw0rd!')
    await page.getByRole('button', { name: 'Kirish', exact: true }).click()
    await expect(page.getByRole('main').getByRole('alert')).toBeVisible()
    await page.getByLabel('Parol').fill(user.password)
    await page.getByRole('button', { name: 'Kirish', exact: true }).click()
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

  test('signing in with a code mailed to the address; a new address is sent to the app to finish', async ({ page, request }) => {
    const user = await registerViaApi(request, uniqueUser('premium-code'))
    await page.route('**/api/v1/billing/plans', (route) => route.fulfill({ json: PLANS, headers }))
    await page.goto('/premium')
    await page.getByLabel('E-mail').fill(user.email)
    await page.getByRole('button', { name: 'Kod olish' }).click()
    await expect(page.getByText(`${user.email} ga 6 xonali kod yuborildi.`)).toBeVisible()
    await expect(page.getByRole('button', { name: /^Qayta yuborish: \d+ soniyadan keyin$/ })).toBeDisabled()
    await axe(page)
    const code = await mailedCode(user.email)
    await page.getByLabel('Kod', { exact: true }).fill(code === '000000' ? '000001' : '000000')
    await page.getByRole('button', { name: 'Kirish', exact: true }).click()
    await expect(page.getByRole('main').getByRole('alert')).toBeVisible()
    await page.getByLabel('Kod', { exact: true }).fill(code)
    await page.getByRole('button', { name: 'Kirish', exact: true }).click()
    // Registered with a password and never confirmed: the server asks the address's owner for the consent again.
    const finish = page.getByRole('heading', { name: 'Avval ilovada yakunlang' })
    await expect(finish).toBeVisible()
    await expect(page.getByRole('heading', { name: 'Rejani tanlang' })).toHaveCount(0)
    await axe(page)
    // Finished in the app (its call, sent with this browser's session): the page sells.
    const finished = await page.evaluate(async (consent) => (await fetch('/api/v1/legal/consent', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(consent) })).status, CONSENT)
    expect(finished).toBe(200)
    await page.reload()
    await expect(page.getByRole('heading', { name: 'Rejani tanlang' })).toBeVisible()
    await page.getByRole('button', { name: /^Chiqish/ }).click()

    const fresh = uniqueUser('premium-new').email
    await page.getByLabel('E-mail').fill(fresh)
    await page.getByRole('button', { name: 'Kod olish' }).click()
    await page.getByLabel('Kod', { exact: true }).fill(await mailedCode(fresh))
    await page.getByRole('button', { name: 'Kirish', exact: true }).click()
    await expect(finish).toBeVisible()
  })

  test('with SMS on, the number comes first, sent as the server stores it', async ({ page }) => {
    // The switch is the whole server's and other specs read it: the two SMS calls are answered here.
    const sent: unknown[] = []
    await page.route('**/api/v1/billing/plans', (route) => route.fulfill({ json: PLANS, headers }))
    await page.route('**/api/v1/app/version', async (route) => {
      const real = (await (await route.fetch()).json()) as { features: Record<string, unknown> }
      await route.fulfill({ json: { ...real, features: { ...real.features, smsSignIn: true } }, headers })
    })
    await page.route('**/api/v1/auth/phone/code', async (route) => {
      sent.push(route.request().postDataJSON())
      await route.fulfill({ json: { phone: '+998901234567', expiresInSeconds: 300, resendAfterSeconds: 1 }, headers })
    })
    await page.route('**/api/v1/auth/phone/verify', async (route) => {
      sent.push(route.request().postDataJSON())
      await route.fulfill({ status: 400, json: { error: 'Kod noto‘g‘ri. Yana 4 ta urinish qoldi.', code: 'PHONE_CODE_INVALID', requestId: 'r1' }, headers })
    })
    await page.goto('/premium')
    await expect(page.getByText('Telefon raqami bilan kirgan bo‘lsangiz')).toHaveCount(0)
    const get = page.getByRole('button', { name: 'Kod olish' })
    await page.getByLabel('Telefon raqami').fill('90 123 45')
    await expect(get).toBeDisabled()
    await page.getByLabel('Telefon raqami').fill('90 123 45 67')
    await axe(page)
    await get.click()
    await expect(page.getByText('+998 90 123 45 67 ga 6 xonali kod yuborildi.')).toBeVisible()
    await page.getByRole('button', { name: 'Kodni qayta yuborish' }).click()
    await expect.poll(() => sent.length).toBe(2)
    await page.getByLabel('Kod', { exact: true }).fill('12 34-56')
    await page.getByRole('button', { name: 'Kirish', exact: true }).click()
    await expect(page.getByRole('main').getByRole('alert')).toContainText('Yana 4 ta urinish')
    expect(sent).toEqual([{ phone: '+998901234567' }, { phone: '+998901234567' }, { phone: '+998901234567', code: '123456' }])
    await page.getByRole('button', { name: 'Boshqa raqam' }).click()
    // The button pressed is gone each time: the new first field has the focus.
    await expect(page.getByLabel('Telefon raqami')).toHaveValue('90 123 45 67')
    await expect(page.getByLabel('Telefon raqami')).toBeFocused()
    await page.getByRole('button', { name: 'E-mailga kod olib kirish' }).click()
    await expect(page.getByLabel('E-mail')).toHaveValue('')
    await expect(page.getByLabel('E-mail')).toBeFocused()
    await byPassword(page)
    await expect(page.getByLabel('E-mail')).toBeFocused()
  })

  test('PayX: the buyer goes to its page, and “back” shows the order’s state', async ({ page, request }) => {
    const user = await registerViaApi(request, uniqueUser('premium-payx'))
    await page.route('**/api/v1/billing/plans', (route) => route.fulfill({ json: { ...PLANS, providers: ['click', 'payx'] }, headers }))
    await page.route('**/api/v1/billing/checkout', (route) => route.fulfill({ status: 201, json: { order: order('pending', { provider: 'payx' }), paymentUrl: 'https://payx.uz/pay/1f2e3d4c-0000-1111-2222-000000000001' } }))
    await page.route(`**/api/v1/billing/orders/${ORDER}`, (route) => route.fulfill({ json: { order: order('paid', { provider: 'payx', paidAt: '2026-12-23T10:01:00Z', premiumEndsAt: '2027-12-23T10:01:00Z' }) } }))
    await page.route('https://payx.uz/**', (route) => route.fulfill({ status: 200, contentType: 'text/html', body: '<title>PayX</title><h1>PayX</h1>' }))
    await page.goto('/premium')
    await byPassword(page)
    await page.getByLabel('E-mail').fill(user.email)
    await page.getByLabel('Parol').fill(user.password)
    await page.getByRole('button', { name: 'Kirish', exact: true }).click()
    await expect(page.getByText('To‘lov Click sahifasida ochiladi.')).toBeVisible()
    await page.getByRole('radio', { name: 'PayX' }).check()
    await expect(page.getByText('brauzerning “orqaga” tugmasi')).toBeVisible()
    await axe(page)
    await page.getByRole('button', { name: 'To‘lovga o‘tish' }).click()
    await page.waitForURL(/^https:\/\/payx\.uz\/pay\//)
    await page.goBack()
    await expect(page).toHaveURL(new RegExp(`/premium/return\\?order=${ORDER}$`))
    await expect(page.getByText('To‘lov qabul qilindi. Premium yoqildi!')).toBeVisible()
    // On a computer others use, the buyer can sign out where the way ends.
    await page.getByRole('button', { name: 'Hisobdan chiqish' }).click()
    await expect(page.getByRole('heading', { name: 'Lookly hisobingizga kiring' })).toBeVisible()
    expect((await page.request.get('/api/v1/auth/me')).status()).toBe(401)
  })

  test('an account of someone under 18 is told so, and can only sign out', async ({ page, request }) => {
    const user = await registerViaApi(request, uniqueUser('premium-under'))
    await page.route('**/api/v1/billing/plans', (route) => route.fulfill({ json: PLANS, headers }))
    await page.route('**/api/v1/auth/me', async (route) => {
      const res = await route.fetch()
      await route.fulfill(res.ok() ? { json: { ...((await res.json()) as object), consentRequired: true, ageStatus: 'under_age' }, headers } : { response: res })
    })
    await page.goto('/premium')
    await byPassword(page)
    await page.getByLabel('E-mail').fill(user.email)
    await page.getByLabel('Parol').fill(user.password)
    await page.getByRole('button', { name: 'Kirish', exact: true }).click()
    await expect(page.getByRole('heading', { name: 'Bu hisob bilan Premium olib bo‘lmaydi' })).toBeVisible()
    await expect(page.getByText('18 yoshdan boshlab')).toBeVisible()
    await expect(page.getByRole('heading', { name: 'Avval ilovada yakunlang' })).toHaveCount(0)
    await expect(page.getByRole('heading', { name: 'Rejani tanlang' })).toHaveCount(0)
    await expect(page.getByRole('button', { name: /^Chiqish/ })).toBeVisible()
    await axe(page)
  })

  test('a link to anywhere but a payment way’s own page is not followed', async ({ page, request }) => {
    const user = await registerViaApi(request, uniqueUser('premium-link'))
    await page.route('**/api/v1/billing/plans', (route) => route.fulfill({ json: PLANS, headers }))
    await page.route('**/api/v1/billing/checkout', (route) => route.fulfill({ status: 201, json: { order: order('pending'), paymentUrl: 'https://evil.example/pay' } }))
    await page.goto('/premium')
    await byPassword(page)
    await page.getByLabel('E-mail').fill(user.email)
    await page.getByLabel('Parol').fill(user.password)
    await page.getByRole('button', { name: 'Kirish', exact: true }).click()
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
