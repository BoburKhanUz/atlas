import AxeBuilder from '@axe-core/playwright'
import type { Page } from '@playwright/test'
import { expect, test } from './fixtures'
import { signedInSuperAdmin } from './admin-helpers'

// Funksiyalar (docs/plan/P1-admin-insights.md, P1.4; SMS sign-in, docs/plan/B9.md): five switches in Tizim sozlamalari.
// Turning one off asks first and names what users lose; turning SMS sign-in on asks too (every code is a paid SMS).
// The suite's server is shared, so the saves here are answered from the real settings with the switches changed:
// nothing is changed for the other specs.
type Features = {
  stylist: boolean
  colorProfile: boolean
  visionAi: boolean
  outfitAi: boolean
  smsSignIn: boolean
  serverAi: { stylist: boolean; visionAi: boolean; outfitAi: boolean }
  serverSms: boolean
}
type Settings = { features: Features } & Record<string, unknown>

const headers = { 'cache-control': 'no-store' }
const card = (page: Page) => page.getByRole('main').getByRole('region', { name: 'Funksiyalar', exact: true })
const ON_BY_DEFAULT = ['Stilist suhbati', 'Rang profili', 'Kiyim tahlilida AI', 'Obraz izohlarida AI']
const SMS = 'SMS orqali kirish'

async function openSettings(page: Page, label: string) {
  await signedInSuperAdmin(page, label)
  await page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Tizim sozlamalari' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Tizim sozlamalari' })).toBeVisible()
  await expect(card(page)).toBeVisible()
}

/** Answers the settings with `server` laid over the real features, and each save from the real settings with the sent switches. */
async function answerFeatures(page: Page, server: Partial<Features>) {
  const sent: Record<string, boolean>[] = []
  await page.route('**/api/admin/v1/settings', async (route) => {
    const real = (await (await route.fetch()).json()) as Settings
    await route.fulfill({ json: { ...real, features: { ...real.features, ...server } }, headers })
  })
  await page.route('**/api/admin/v1/settings/features', async (route) => {
    const body = route.request().postDataJSON() as Record<string, boolean>
    sent.push(body)
    const real = (await (await page.request.get('/api/admin/v1/settings')).json()) as Settings
    await route.fulfill({ json: { ...real, features: { ...real.features, ...server, ...body } }, headers })
  })
  return sent
}

test.describe('admin settings: the feature switches', () => {
  test.afterEach(async ({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }))

  test('four on and SMS sign-in off by default; turning two off asks first, naming what users lose, and sends the five switches', async ({ page }) => {
    // The server's own AI switches are shown as off here, so the panel's note that the AI needs both is drawn; the
    // suite's server has no SMS provider, so the SMS switch says so.
    const sent = await answerFeatures(page, { serverAi: { stylist: false, visionAi: false, outfitAi: false } })
    await openSettings(page, 'features')
    await expect(card(page).getByRole('switch')).toHaveCount(5)
    for (const name of ON_BY_DEFAULT) await expect(card(page).getByRole('switch', { name })).toBeChecked()
    await expect(card(page).getByRole('switch', { name: SMS })).not.toBeChecked()
    // Three hints (not the colour profile's, which uses no AI) say the AI needs both switches.
    await expect(card(page).getByText('Serverning o‘z AI sozlamasi o‘chiq', { exact: false })).toHaveCount(3)
    await expect(card(page).getByText('Serverda SMS xizmati sozlanmagan', { exact: false })).toHaveCount(1)

    await card(page).getByRole('switch', { name: 'Stilist suhbati' }).uncheck()
    await card(page).getByRole('switch', { name: 'Kiyim tahlilida AI' }).uncheck()
    await card(page).getByRole('button', { name: 'Saqlash' }).click()
    const dialog = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
    await expect(dialog).toContainText('Foydalanuvchilar stilistga yangi xabar yoza olmaydi. Yangi kiyimlar AI’siz tahlil qilinadi.')
    await dialog.getByRole('button', { name: 'Ha, saqlash' }).click()
    await expect(card(page)).toContainText('Saqlandi')
    expect(sent.at(-1)).toEqual({ stylist: false, colorProfile: true, visionAi: false, outfitAi: true, smsSignIn: false })
    await expect(card(page).getByRole('switch', { name: 'Stilist suhbati' })).not.toBeChecked()

    // Turning one back on needs no confirmation.
    await card(page).getByRole('switch', { name: 'Stilist suhbati' }).check()
    await card(page).getByRole('button', { name: 'Saqlash' }).click()
    await expect(page.getByRole('dialog')).toHaveCount(0)
    await expect.poll(() => sent.at(-1)?.stylist).toBe(true)

    for (const width of [1440, 390]) {
      await page.setViewportSize({ width, height: 900 })
      expect(await page.evaluate(() => document.documentElement.scrollWidth), `width ${width}`).toBeLessThanOrEqual(width)
      expect((await new AxeBuilder({ page }).include('#features').withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations, `axe at ${width}`).toEqual([])
    }
  })

  test('turning SMS sign-in on asks first (paid SMS), turning it off names the phone-only accounts', async ({ page }) => {
    const sent = await answerFeatures(page, { serverSms: true })
    await openSettings(page, 'features-sms')
    // A server with an SMS provider: no note under the switch.
    await expect(card(page).getByText('Serverda SMS xizmati sozlanmagan', { exact: false })).toHaveCount(0)
    const sms = card(page).getByRole('switch', { name: SMS })
    await expect(sms).not.toBeChecked()

    await sms.check()
    await card(page).getByRole('button', { name: 'Saqlash' }).click()
    let dialog = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
    await expect(dialog).toContainText('Har bir kod pullik SMS bilan yuboriladi: bir raqamga kuniga 5 tagacha, bir manzildan kuniga 20 tagacha.')
    // Cancelling sends nothing.
    await dialog.getByRole('button', { name: 'Bekor qilish' }).last().click() // the cancel button, not the close cross
    await expect(dialog).toBeHidden()
    expect(sent).toEqual([])
    await card(page).getByRole('button', { name: 'Saqlash' }).click()
    await page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' }).getByRole('button', { name: 'Ha, saqlash' }).click()
    await expect(card(page)).toContainText('Saqlandi')
    expect(sent).toEqual([{ stylist: true, colorProfile: true, visionAi: true, outfitAi: true, smsSignIn: true }])
    await expect(sms).toBeChecked()

    await sms.uncheck()
    await card(page).getByRole('button', { name: 'Saqlash' }).click()
    dialog = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
    await expect(dialog).toContainText('Foydalanuvchilar SMS kod bilan kira olmaydi: e-maili yo‘q hisoblar tizimdan chiqqach qayta kira olmaydi.')
    await dialog.getByRole('button', { name: 'Ha, saqlash' }).click()
    await expect.poll(() => sent.at(-1)?.smsSignIn).toBe(false)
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
    await expect(card(page)).toContainText(SMS)
    await expect(card(page)).toContainText('Serverda SMS xizmati sozlanmagan')
  })
})
