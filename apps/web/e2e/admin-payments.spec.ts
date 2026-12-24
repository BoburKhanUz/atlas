import AxeBuilder from '@axe-core/playwright'
import type { Page } from '@playwright/test'
import { expect, test } from './fixtures'
import { signedInSuperAdmin } from './admin-helpers'

// Obuna va to‘lovlar (docs/plan/B11.md): the payments switch, the prices, the limits of each tier, the Premium-only
// features, the payment ways and the subscriptions. The suite's server is shared: the prices and limits saved here
// change nothing while payments are off, and turning payments on is answered from the real settings (the switch's
// own save is never sent), so no other spec sees Premium.

const headers = { 'cache-control': 'no-store' }
const main = (page: Page) => page.getByRole('main')
const region = (page: Page, name: string) => main(page).getByRole('region', { name, exact: true })

async function openPayments(page: Page, label: string) {
  await signedInSuperAdmin(page, label)
  await page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Obuna va to‘lovlar' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Obuna va to‘lovlar' })).toBeVisible()
  await expect(region(page, 'To‘lovlar')).toBeVisible()
}

test.describe('admin: subscriptions and payments', () => {
  test.afterEach(async ({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }))

  test('off by default; the prices first, then the switch asks before turning payments on', async ({ page }) => {
    await openPayments(page, 'payments')
    const toggle = region(page, 'To‘lovlar').getByRole('switch', { name: 'To‘lovlarni yoqish' })
    await expect(toggle).not.toBeChecked()
    await expect(region(page, 'To‘lovlar').getByTestId('payments-state')).toHaveText('O‘chirilgan')
    // The suite's server has no provider keys.
    for (const name of ['Click', 'Payme', 'Google Play', 'App Store']) await expect(region(page, 'To‘lov usullari').getByText(name)).toBeVisible()
    await expect(region(page, 'To‘lov usullari').getByText('Kalitlar yo‘q')).toHaveCount(4)

    // A price outside the range is refused on the page.
    const prices = region(page, 'Narxlar')
    await prices.getByLabel('Oylik narx (so‘m)').fill('500')
    await prices.getByLabel('Yillik narx (so‘m)').fill('490000')
    await prices.getByRole('button', { name: 'Saqlash' }).click()
    await expect(prices.getByRole('alert')).toHaveText('Narx butun so‘mda, 1 000 dan 10 000 000 gacha bo‘lsin')
    await prices.getByLabel('Oylik narx (so‘m)').fill('49 000')
    await prices.getByRole('button', { name: 'Saqlash' }).click()
    await expect(main(page).getByRole('status').filter({ hasText: 'Narxlar saqlandi' })).toBeVisible()
    await expect(toggle).toBeEnabled()

    // Turning on asks first; "Bekor qilish" leaves it off and sends nothing.
    const sent: unknown[] = []
    await page.route('**/api/admin/v1/payments/switch', async (route) => {
      sent.push(route.request().postDataJSON())
      const real = (await (await page.request.get('/api/admin/v1/payments')).json()) as { payments: Record<string, unknown> }
      await route.fulfill({ json: { payments: { ...real.payments, enabled: true, switchStored: true } }, headers })
    })
    await toggle.click()
    const dialog = page.getByRole('dialog', { name: 'To‘lovlarni yoqasizmi?' })
    await expect(dialog).toContainText('ilovada Premium ko‘rinadi')
    // older app versions without the Premium screen: the admin is warned before switching on
    await expect(dialog).toContainText('Premium ekrani yo‘q eski ilova versiyalarida')
    await dialog.getByRole('button', { name: 'Bekor qilish' }).last().click() // the footer's, not the corner's ×
    await expect(dialog).toBeHidden()
    expect(sent).toEqual([])
    await expect(toggle).not.toBeChecked()

    await toggle.click()
    await page.getByRole('dialog', { name: 'To‘lovlarni yoqasizmi?' }).getByRole('button', { name: 'Ha, yoqish' }).click()
    await expect(main(page).getByRole('status').filter({ hasText: 'To‘lovlar yoqildi' })).toBeVisible()
    expect(sent).toEqual([{ enabled: true }])
    await expect(toggle).toBeChecked()
    await expect(region(page, 'To‘lovlar').getByTestId('payments-state')).toHaveText('Yoqilgan')
  })

  test('the limits and the Premium-only features are saved with their checks; the subscriptions list filters by the address', async ({ page }) => {
    await openPayments(page, 'payments-limits')
    const limits = region(page, 'Kunlik limitlar')
    await expect(limits.getByLabel('Premium: Stilist suhbati')).toHaveValue('50')
    await limits.getByLabel('Bepul: Rang tahlili').fill('0')
    await limits.getByRole('button', { name: 'Saqlash' }).click()
    await expect(limits.getByRole('alert')).toHaveText('Har bir limit 1 dan 1000 gacha, bepul garderob 10 dan 1000 gacha bo‘lsin')
    await expect(limits.getByLabel('Bepul: Rang tahlili')).toHaveAttribute('aria-invalid', 'true')
    await limits.getByLabel('Bepul: Rang tahlili').fill('10')
    // Xarid maslahati (docs/plan/BA2.md): the owner's defaults, 3 a day free and 20 with Premium, are sent with the rest.
    await expect(limits.getByLabel('Bepul: Xarid maslahati')).toHaveValue('3')
    await expect(limits.getByLabel('Premium: Xarid maslahati')).toHaveValue('20')
    const limitsSent = page.waitForRequest((r) => r.method() === 'PUT' && new URL(r.url()).pathname === '/api/admin/v1/payments/limits')
    await limits.getByRole('button', { name: 'Saqlash' }).click()
    await expect(main(page).getByRole('status').filter({ hasText: 'Limitlar saqlandi' })).toBeVisible()
    const limitsBody = (await limitsSent).postDataJSON() as { free: Record<string, number>; premium: Record<string, number> }
    expect([limitsBody.free.purchaseCheck, limitsBody.premium.purchaseCheck]).toEqual([3, 20])

    const features = region(page, 'Faqat Premium uchun')
    await expect(features.getByRole('switch', { name: 'Rang profili' })).toBeChecked()
    await expect(features.getByRole('switch', { name: 'Obrazlar kalendari' })).not.toBeChecked()
    // Xarid maslahati is Premium-only by default (the owner's decision, 2026-12-24).
    await expect(features.getByRole('switch', { name: 'Xarid maslahati' })).toBeChecked()
    const featuresSent = page.waitForRequest((r) => r.method() === 'PUT' && new URL(r.url()).pathname === '/api/admin/v1/payments/features')
    await features.getByRole('button', { name: 'Saqlash' }).click()
    await expect(main(page).getByRole('status').filter({ hasText: 'Imkoniyatlar saqlandi' })).toBeVisible()
    expect(((await featuresSent).postDataJSON() as Record<string, boolean>).buyingAdvisor).toBe(true)

    const list = main(page).getByRole('region', { name: 'Obunalar' }).first()
    await list.getByLabel('Holat').selectOption('refunded')
    await expect(page).toHaveURL(/\/admin\/payments\?state=refunded$/)
    await expect(main(page).getByText('Obunalar topilmadi')).toBeVisible()

    for (const width of [390, 1280]) {
      await page.setViewportSize({ width, height: 900 })
      expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations, `axe at ${width}`).toEqual([])
    }
  })
})
