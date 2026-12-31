import AxeBuilder from '@axe-core/playwright'
import type { Page } from '@playwright/test'
import { expect, test } from './fixtures'
import { signedInSuperAdmin } from './admin-helpers'

// Funksiyalar (docs/plan/P1-admin-insights.md, P1.4; SMS sign-in, docs/plan/B9.md; the e-mail code, docs/plan/B9-email.md;
// the buying advisor, docs/plan/BA2.md; W3.md): seven switches on the "Tezkor boshqaruv" tab of Tizim sozlamalari, each
// saved as soon as it is turned (not through the save bar). Turning one off asks first and names what users lose; turning
// SMS sign-in on asks too (every code is a paid SMS), so does turning the e-mail code on (older apps cannot register), and
// so does the buying advisor (every check is a paid AI analysis); the e-mail code cannot be turned on while the server
// cannot send mail.
// The suite's server is shared, so the saves here are answered from the real settings with the switches changed:
// nothing is changed for the other specs.
type Features = {
  stylist: boolean
  colorProfile: boolean
  visionAi: boolean
  outfitAi: boolean
  smsSignIn: boolean
  demoSignIn: boolean
  emailVerification: boolean
  buyingAdvisor: boolean
  serverAi: { stylist: boolean; visionAi: boolean; outfitAi: boolean }
  serverSms: boolean
  serverMail: boolean
  serverColorProfile: boolean
}
type Settings = { features: Features } & Record<string, unknown>

const headers = { 'cache-control': 'no-store' }
const card = (page: Page) => page.getByRole('main').getByRole('region', { name: 'Funksiyalar', exact: true })
const ON_BY_DEFAULT = ['Stilist suhbati', 'Kiyim tahlilida AI', 'Obraz izohlarida AI']
const COLOUR = 'Rang profili'
const SMS = 'SMS orqali kirish'
const EMAIL = 'Emailni kod bilan tasdiqlash'
const ADVISOR = 'Xarid maslahati'
const NO_MAIL = 'Serverda pochta sozlanmagan: avval MAIL_TRANSPORT ni sozlang.'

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

  test('three on, the colour profile, the buying advisor, SMS sign-in, the e-mail code and the store reviewers\' sign-in off by default; turning one off asks first, naming what users lose, then saves at once with all the switches', async ({ page }) => {
    // The server's own AI switches are shown as off here, so the panel's note that the AI needs both is drawn; no
    // SMS service is shown as connected (admin-sms.spec.ts connects one beside this), so the SMS switch says so; mail is shown as not configured, so the e-mail
    // code's switch is locked and says so.
    const sent = await answerFeatures(page, { serverAi: { stylist: false, visionAi: false, outfitAi: false }, serverSms: false, serverMail: false })
    await openSettings(page, 'features')
    await expect(card(page).getByRole('switch')).toHaveCount(8)
    for (const name of ON_BY_DEFAULT) await expect(card(page).getByRole('switch', { name })).toBeChecked()
    // The colour profile: off, and locked while the server's own flag does not allow it (the suite's server, as every
    // deployed one).
    await expect(card(page).getByRole('switch', { name: COLOUR })).not.toBeChecked()
    await expect(card(page).getByRole('switch', { name: COLOUR })).toBeDisabled()
    await expect(card(page).getByText('Serverda rang profiliga ruxsat berilmagan', { exact: false })).toHaveCount(1)
    await expect(card(page).getByRole('switch', { name: ADVISOR })).not.toBeChecked()
    await expect(card(page).getByRole('switch', { name: SMS })).not.toBeChecked()
    await expect(card(page).getByRole('switch', { name: 'Do‘kon tekshiruvchilari uchun kirish' })).not.toBeChecked()
    await expect(card(page).getByRole('switch', { name: EMAIL })).not.toBeChecked()
    await expect(card(page).getByRole('switch', { name: EMAIL })).toBeDisabled()
    await expect(card(page).getByText(NO_MAIL, { exact: false })).toHaveCount(1)
    await expect(card(page).getByText('Yoqishdan oldin ilovaning eng past versiyasini ko‘taring: eski ilovalar kodsiz ro‘yxatdan o‘ta olmaydi.', { exact: false })).toHaveCount(1)
    // Four hints (not the colour profile's, which uses no AI; the buying advisor's, which needs the vision AI) say the AI
    // needs both switches.
    await expect(card(page).getByText('Serverning o‘z AI sozlamasi o‘chiq', { exact: false })).toHaveCount(4)
    await expect(card(page).getByText('SMS xizmati ulanmagan', { exact: false })).toHaveCount(1)
    await expect(card(page).getByRole('button', { name: 'Saqlash' })).toHaveCount(0)

    await card(page).getByRole('switch', { name: 'Stilist suhbati' }).click()
    const dialog = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
    await expect(dialog).toContainText('Foydalanuvchilar stilistga yangi xabar yoza olmaydi.')
    await expect(card(page).getByRole('switch', { name: 'Stilist suhbati' })).toBeChecked() // not turned until confirmed
    expect(sent).toEqual([])
    await dialog.getByRole('button', { name: 'Ha, o‘chirish' }).click()
    await expect(card(page).getByRole('status')).toHaveText('Saqlandi')
    expect(sent).toEqual([{ stylist: false, colorProfile: false, visionAi: true, outfitAi: true, buyingAdvisor: false, smsSignIn: false, emailVerification: false, demoSignIn: false }])
    await expect(card(page).getByRole('switch', { name: 'Stilist suhbati' })).not.toBeChecked()

    await card(page).getByRole('switch', { name: 'Kiyim tahlilida AI' }).click()
    await expect(dialog).toContainText('Yangi kiyimlar AI’siz tahlil qilinadi.')
    await dialog.getByRole('button', { name: 'Ha, o‘chirish' }).click()
    await expect.poll(() => sent.at(-1)).toEqual({ stylist: false, colorProfile: false, visionAi: false, outfitAi: true, buyingAdvisor: false, smsSignIn: false, emailVerification: false, demoSignIn: false })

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
    await expect(card(page).getByText('SMS xizmati ulanmagan', { exact: false })).toHaveCount(0)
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
    expect(sent).toEqual([{ stylist: true, colorProfile: false, visionAi: true, outfitAi: true, buyingAdvisor: false, smsSignIn: true, emailVerification: false, demoSignIn: false }])
    await expect(sms).toBeChecked()

    await sms.click()
    dialog = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
    await expect(dialog).toContainText('SMS kod bilan kirib bo‘lmaydi. E-maili ulanganlar kiraveradi; Telegram orqali kirish yoqilgan bo‘lsa, Telegrami ulanganlar ham. Qolganlar tizimdan chiqqach qayta kira olmaydi.')
    await dialog.getByRole('button', { name: 'Ha, o‘chirish' }).click()
    await expect.poll(() => sent.at(-1)?.smsSignIn).toBe(false)
    await expect(sms).not.toBeChecked()
  })

  test('turning the e-mail code on asks first (older apps cannot register), cancel sends nothing; turning it off says new accounts go unconfirmed', async ({ page }) => {
    const sent = await answerFeatures(page, { serverMail: true, emailVerification: false })
    await openSettings(page, 'features-email')
    // A server that can send mail: no note, and the switch can be turned.
    await expect(card(page).getByText(NO_MAIL, { exact: false })).toHaveCount(0)
    const email = card(page).getByRole('switch', { name: EMAIL })
    await expect(email).not.toBeChecked()
    await expect(email).toBeEnabled()

    await email.click()
    let dialog = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
    await expect(dialog).toContainText('Eski ilovalar kodsiz ro‘yxatdan o‘ta olmaydi: “Mobil ilova” bo‘limida ilovaning eng past versiyasi ko‘tarilganini tekshiring.')
    await dialog.getByRole('button', { name: 'Bekor qilish' }).last().click() // the cancel button, not the close cross
    await expect(dialog).toBeHidden()
    expect(sent).toEqual([])
    await expect(email).not.toBeChecked()

    await email.click()
    await page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' }).getByRole('button', { name: 'Ha, yoqish' }).click()
    await expect(card(page).getByRole('status')).toHaveText('Saqlandi')
    expect(sent).toEqual([{ stylist: true, colorProfile: false, visionAi: true, outfitAi: true, buyingAdvisor: false, smsSignIn: false, emailVerification: true, demoSignIn: false }])
    await expect(email).toBeChecked()
    await expect(page.getByTestId('save-bar').getByRole('status')).toHaveText('Hozircha o‘zgarish yo‘q')

    await email.click()
    dialog = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
    await expect(dialog).toContainText('Yangi hisoblar emailni kod bilan tasdiqlamasdan ochiladi.')
    await dialog.getByRole('button', { name: 'Ha, o‘chirish' }).click()
    await expect.poll(() => sent.at(-1)?.emailVerification).toBe(false)
    await expect(email).not.toBeChecked()
  })

  test('turning the buying advisor on asks first (paid AI), cancel sends nothing; turning it off says users keep their checks', async ({ page }) => {
    const sent = await answerFeatures(page, { buyingAdvisor: false, serverAi: { stylist: true, visionAi: true, outfitAi: true } })
    await openSettings(page, 'features-advisor')
    const advisor = card(page).getByRole('switch', { name: ADVISOR })
    await expect(advisor).not.toBeChecked()
    await expect(advisor).toBeEnabled()
    await expect(card(page).getByText('Faqat “Kiyim tahlilida AI” yoqilganda ishlaydi', { exact: false })).toHaveCount(1)

    await advisor.click()
    let dialog = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
    await expect(dialog).toContainText('Har bir tekshiruv bitta pullik AI tahlili: kunlik chegaralar “Obuna va to‘lovlar” bo‘limida.')
    await dialog.getByRole('button', { name: 'Bekor qilish' }).last().click() // the cancel button, not the close cross
    await expect(dialog).toBeHidden()
    expect(sent).toEqual([])
    await expect(advisor).not.toBeChecked()

    await advisor.click()
    await page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' }).getByRole('button', { name: 'Ha, yoqish' }).click()
    await expect(card(page).getByRole('status')).toHaveText('Saqlandi')
    expect(sent).toEqual([{ stylist: true, colorProfile: false, visionAi: true, outfitAi: true, buyingAdvisor: true, smsSignIn: false, emailVerification: false, demoSignIn: false }])
    await expect(advisor).toBeChecked()
    await expect(page.getByTestId('save-bar').getByRole('status')).toHaveText('Hozircha o‘zgarish yo‘q')

    await advisor.click()
    dialog = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
    await expect(dialog).toContainText('Foydalanuvchilar yangi kiyimni tekshira olmaydi; oldingi tekshiruvlari ko‘rinib turadi.')
    await dialog.getByRole('button', { name: 'Ha, o‘chirish' }).click()
    await expect.poll(() => sent.at(-1)?.buyingAdvisor).toBe(false)
    await expect(advisor).not.toBeChecked()
  })

  test('turning the store reviewers\' sign-in on says who sees it first; turning it off, what a running review loses', async ({ page }) => {
    const sent = await answerFeatures(page, {})
    await openSettings(page, 'features-demo')
    const demo = card(page).getByRole('switch', { name: 'Do‘kon tekshiruvchilari uchun kirish' })
    await expect(demo).not.toBeChecked()
    await expect(demo).toBeEnabled()

    await demo.click()
    let dialog = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
    await expect(dialog).toContainText('Kirish oynasida “Demo hisob bilan kirish” hamma foydalanuvchiga ko‘rinadi.')
    expect(sent).toEqual([])
    await dialog.getByRole('button', { name: 'Ha, yoqish' }).click()
    await expect(card(page).getByRole('status')).toHaveText('Saqlandi')
    expect(sent).toEqual([{ stylist: true, colorProfile: false, visionAi: true, outfitAi: true, buyingAdvisor: false, smsSignIn: false, emailVerification: false, demoSignIn: true }])
    await expect(demo).toBeChecked()

    await demo.click()
    dialog = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
    await expect(dialog).toContainText('Kirib turganlar uchun demo hisobni bloklang.')
    await dialog.getByRole('button', { name: 'Ha, o‘chirish' }).click()
    await expect.poll(() => sent.at(-1)?.demoSignIn).toBe(false)
    await expect(demo).not.toBeChecked()
  })

  test('the colour profile, once the server allows it: turning it on names the legal review first', async ({ page }) => {
    const sent = await answerFeatures(page, { serverColorProfile: true })
    await openSettings(page, 'features-colour')
    await expect(card(page).getByText('Serverda rang profiliga ruxsat berilmagan', { exact: false })).toHaveCount(0)
    await card(page).getByRole('switch', { name: COLOUR }).click()
    const dialog = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
    await expect(dialog).toContainText('huquqiy tekshiruv tugamaguncha yoqmang')
    expect(sent).toEqual([])
    await dialog.getByRole('button', { name: 'Ha, yoqish' }).click()
    await expect.poll(() => sent.at(-1)?.colorProfile).toBe(true)
    await expect(card(page).getByRole('switch', { name: COLOUR })).toBeChecked()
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
      await route.fulfill({ json: { ...real, features: { ...real.features, colorProfile: false, serverSms: false, serverMail: false } }, headers })
    })
    await openSettings(page, 'features-admin')
    await expect(card(page).getByRole('switch')).toHaveCount(0)
    await expect(card(page).getByRole('button', { name: 'Saqlash' })).toHaveCount(0)
    await expect(card(page)).toContainText('Rang profili')
    await expect(card(page)).toContainText('O‘chirilgan')
    await expect(card(page)).toContainText(SMS)
    await expect(card(page)).toContainText('SMS xizmati ulanmagan')
    await expect(card(page)).toContainText(EMAIL)
    await expect(card(page)).toContainText(NO_MAIL)
  })
})
