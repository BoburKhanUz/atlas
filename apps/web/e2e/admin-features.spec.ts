import AxeBuilder from '@axe-core/playwright'
import type { Page } from '@playwright/test'
import { expect, test } from './fixtures'
import { signedInSuperAdmin } from './admin-helpers'

// Funksiyalar (docs/plan/P1-admin-insights.md, P1.4; SMS sign-in, docs/plan/B9.md; W3.md): five switches on the
// "Tezkor boshqaruv" tab of Tizim sozlamalari, each saved as soon as it is turned (not through the save bar). Turning one
// off asks first and names what users lose; turning SMS sign-in on asks too (every code is a paid SMS).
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

  test('four on and SMS sign-in off by default; turning one off asks first, naming what users lose, then saves at once with the five switches', async ({ page }) => {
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
    await expect(card(page).getByRole('button', { name: 'Saqlash' })).toHaveCount(0)

    await card(page).getByRole('switch', { name: 'Stilist suhbati' }).click()
    const dialog = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
    await expect(dialog).toContainText('Foydalanuvchilar stilistga yangi xabar yoza olmaydi.')
    await expect(card(page).getByRole('switch', { name: 'Stilist suhbati' })).toBeChecked() // not turned until confirmed
    expect(sent).toEqual([])
    await dialog.getByRole('button', { name: 'Ha, o‘chirish' }).click()
    await expect(card(page).getByRole('status')).toHaveText('Saqlandi')
    expect(sent).toEqual([{ stylist: false, colorProfile: true, visionAi: true, outfitAi: true, smsSignIn: false }])
    await expect(card(page).getByRole('switch', { name: 'Stilist suhbati' })).not.toBeChecked()

    await card(page).getByRole('switch', { name: 'Kiyim tahlilida AI' }).click()
    await expect(dialog).toContainText('Yangi kiyimlar AI’siz tahlil qilinadi.')
    await dialog.getByRole('button', { name: 'Ha, o‘chirish' }).click()
    await expect.poll(() => sent.at(-1)).toEqual({ stylist: false, colorProfile: true, visionAi: false, outfitAi: true, smsSignIn: false })

    // Turning one back on needs no confirmation; the save bar is not involved.
    await card(page).getByRole('switch', { name: 'Stilist suhbati' }).click()
    await expect(page.getByRole('dialog')).toHaveCount(0)
    await expect.poll(() => sent.at(-1)?.stylist).toBe(true)
    await expect(card(page).getByRole('switch', { name: 'Stilist suhbati' })).toBeChecked()
    await expect(page.getByTestId('save-bar').getByRole('status')).toHaveText('Hozircha o‘zgarish yo‘q')

    for (const width of [1440, 390]) {
      await page.setViewportSize({ width, height: 900 })
      expect(await page.evaluate(() => document.documentElement.scrollWidth), `width ${width}`).toBeLessThanOrEqual(width)
      await page.evaluate(() => Promise.all(document.getAnimations().map((a) => a.finished)))
      expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations, `axe at ${width}`).toEqual([])
    }
  })

  test('turning SMS sign-in on asks first (paid SMS), cancel sends nothing; turning it off names the phone-only accounts', async ({ page }) => {
    const sent = await answerFeatures(page, { serverSms: true })
    await openSettings(page, 'features-sms')
    // A server with an SMS provider: no note under the switch.
    await expect(card(page).getByText('Serverda SMS xizmati sozlanmagan', { exact: false })).toHaveCount(0)
    const sms = card(page).getByRole('switch', { name: SMS })
    await expect(sms).not.toBeChecked()

    await sms.click()
    let dialog = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
    await expect(dialog).toContainText('Har bir kod pullik SMS bilan yuboriladi: bir raqamga kuniga 5 tagacha, bir manzildan kuniga 20 tagacha.')
    // Cancelling sends nothing and leaves the switch off.
    await dialog.getByRole('button', { name: 'Bekor qilish' }).last().click() // the cancel button, not the close cross
    await expect(dialog).toBeHidden()
    expect(sent).toEqual([])
    await expect(sms).not.toBeChecked()

    await sms.click()
    await page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' }).getByRole('button', { name: 'Ha, yoqish' }).click()
    await expect(card(page).getByRole('status')).toHaveText('Saqlandi')
    expect(sent).toEqual([{ stylist: true, colorProfile: true, visionAi: true, outfitAi: true, smsSignIn: true }])
    await expect(sms).toBeChecked()

    await sms.click()
    dialog = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
    await expect(dialog).toContainText('Foydalanuvchilar SMS kod bilan kira olmaydi: e-maili yo‘q hisoblar tizimdan chiqqach qayta kira olmaydi.')
    await dialog.getByRole('button', { name: 'Ha, o‘chirish' }).click()
    await expect.poll(() => sent.at(-1)?.smsSignIn).toBe(false)
    await expect(sms).not.toBeChecked()
  })

  test('a refused save is shown under the switches and the switch stays as it was', async ({ page }) => {
    await openSettings(page, 'features-refused')
    await page.route('**/api/admin/v1/settings/features', (route) =>
      route.fulfill({ status: 500, json: { error: 'Serverda xatolik yuz berdi. Keyinroq qayta urinib ko‘ring.', code: 'INTERNAL', requestId: 'req-e2e' } }),
    )
    await card(page).getByRole('switch', { name: 'Obraz izohlarida AI' }).click()
    await page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' }).getByRole('button', { name: 'Ha, o‘chirish' }).click()
    await expect(card(page).getByRole('alert')).toHaveText('Serverda xatolik yuz berdi. Keyinroq qayta urinib ko‘ring.')
    await expect(card(page).getByRole('switch', { name: 'Obraz izohlarida AI' })).toBeChecked()
    await expect(card(page).getByRole('status')).toHaveCount(0)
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
