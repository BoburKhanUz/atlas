import AxeBuilder from '@axe-core/playwright'
import type { Page } from '@playwright/test'
import { expect, test } from './fixtures'
import { signedInSuperAdmin } from './admin-helpers'

// Funksiyalar (docs/plan/P1-admin-insights.md, P1.4): four switches in Tizim sozlamalari. Turning one off asks first and
// names what users lose. The suite's server is shared, so the saves here are answered from the real settings with the
// switches changed: nothing is turned off for the other specs.
type Features = { stylist: boolean; colorProfile: boolean; visionAi: boolean; outfitAi: boolean; serverAi: { stylist: boolean; visionAi: boolean; outfitAi: boolean } }
type Settings = { features: Features } & Record<string, unknown>

const headers = { 'cache-control': 'no-store' }
const card = (page: Page) => page.getByRole('main').getByRole('region', { name: 'Funksiyalar', exact: true })
const LABELS = ['Stilist suhbati', 'Rang profili', 'Kiyim tahlilida AI', 'Obraz izohlarida AI']

async function openSettings(page: Page, label: string) {
  await signedInSuperAdmin(page, label)
  await page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Tizim sozlamalari' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Tizim sozlamalari' })).toBeVisible()
  await expect(card(page)).toBeVisible()
}

test.describe('admin settings: the feature switches', () => {
  test.afterEach(async ({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }))

  test('all on by default; turning two off asks first, naming what users lose, and sends the four switches', async ({ page }) => {
    let sent: Record<string, boolean> | null = null
    // The server's own AI switches are shown as off here, so the panel's note that the AI needs both is drawn.
    const serverOff = { stylist: false, visionAi: false, outfitAi: false }
    await page.route('**/api/admin/v1/settings', async (route) => {
      const real = (await (await route.fetch()).json()) as Settings
      await route.fulfill({ json: { ...real, features: { ...real.features, serverAi: serverOff } }, headers })
    })
    await page.route('**/api/admin/v1/settings/features', async (route) => {
      sent = route.request().postDataJSON() as Record<string, boolean>
      const real = (await (await page.request.get('/api/admin/v1/settings')).json()) as Settings
      await route.fulfill({ json: { ...real, features: { ...real.features, ...sent, serverAi: serverOff } }, headers })
    })
    await openSettings(page, 'features')
    const switches = card(page).getByRole('switch')
    await expect(switches).toHaveCount(4)
    for (const name of LABELS) await expect(card(page).getByRole('switch', { name })).toBeChecked()
    // Three hints (not the colour profile's, which uses no AI) say the AI needs both switches.
    await expect(card(page).getByText('Serverning o‘z AI sozlamasi o‘chiq', { exact: false })).toHaveCount(3)

    await card(page).getByRole('switch', { name: 'Stilist suhbati' }).uncheck()
    await card(page).getByRole('switch', { name: 'Kiyim tahlilida AI' }).uncheck()
    await card(page).getByRole('button', { name: 'Saqlash' }).click()
    const dialog = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
    await expect(dialog).toContainText('Foydalanuvchilar stilistga yangi xabar yoza olmaydi. Yangi kiyimlar AI’siz tahlil qilinadi.')
    await dialog.getByRole('button', { name: 'Ha, saqlash' }).click()
    await expect(card(page)).toContainText('Saqlandi')
    expect(sent).toEqual({ stylist: false, colorProfile: true, visionAi: false, outfitAi: true })
    await expect(card(page).getByRole('switch', { name: 'Stilist suhbati' })).not.toBeChecked()

    // Turning one back on needs no confirmation.
    await card(page).getByRole('switch', { name: 'Stilist suhbati' }).check()
    await card(page).getByRole('button', { name: 'Saqlash' }).click()
    await expect(page.getByRole('dialog')).toHaveCount(0)
    await expect.poll(() => sent?.stylist).toBe(true)

    for (const width of [1440, 390]) {
      await page.setViewportSize({ width, height: 900 })
      expect(await page.evaluate(() => document.documentElement.scrollWidth), `width ${width}`).toBeLessThanOrEqual(width)
      expect((await new AxeBuilder({ page }).include('#features').withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations, `axe at ${width}`).toEqual([])
    }
  })

  test('an Admin sees the switches and no "Saqlash"', async ({ page }) => {
    await page.route('**/api/admin/v1/me', async (route) => {
      const real = (await (await route.fetch()).json()) as { admin: Record<string, unknown> }
      await route.fulfill({ json: { admin: { ...real.admin, role: 'admin' } }, headers })
    })
    await page.route('**/api/admin/v1/settings', async (route) => {
      const real = (await (await route.fetch()).json()) as Settings
      await route.fulfill({ json: { ...real, features: { ...real.features, colorProfile: false } }, headers })
    })
    await openSettings(page, 'features-admin')
    await expect(card(page).getByRole('switch')).toHaveCount(0)
    await expect(card(page).getByRole('button', { name: 'Saqlash' })).toHaveCount(0)
    await expect(card(page)).toContainText('Rang profili')
    await expect(card(page)).toContainText('O‘chirilgan')
  })
})
