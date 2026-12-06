import AxeBuilder from '@axe-core/playwright'
import type { Page, Request } from '@playwright/test'
import { expect, test } from './fixtures'
import { signedInSuperAdmin } from './admin-helpers'
import { POLICY_UNSET, type PolicyParts } from './admin-app-policy-data'

// The mobile app's cards of Tizim sozlamalari (docs/plan/P0-app-policy.md): "Mobil ilova" (the released version and each
// platform's policy) and "Texnik tanaffus". A save that can stop users is confirmed first. Force update is never turned
// on for real here: the landing spec beside this one clears the Google Play link, which force update would refuse; its
// saves are answered by the page's own route instead.
type Settings = Record<string, unknown> & PolicyParts

const headers = { 'cache-control': 'no-store' }
const region = (page: Page, name: string) => page.getByRole('main').getByRole('region', { name, exact: true })
const part = (page: Page, name: string) => region(page, 'Mobil ilova').getByRole('region', { name, exact: true })
const isPut = (r: Request, path: string) => r.method() === 'PUT' && new URL(r.url()).pathname === `/api/admin/v1/settings/${path}`

async function readSettings(page: Page): Promise<Settings> {
  const res = await page.request.get('/api/admin/v1/settings')
  expect(res.status()).toBe(200)
  return (await res.json()) as Settings
}

async function openSettings(page: Page, label: string) {
  await signedInSuperAdmin(page, label)
  await page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Tizim sozlamalari' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Tizim sozlamalari' })).toBeVisible()
  await expect(region(page, 'Mobil ilova')).toBeVisible()
}

test.describe('admin settings: the mobile app', () => {
  test.afterEach(async ({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }))

  test('a Super Admin saves the released version, a platform’s policy and a scheduled maintenance for real; each is audited and kept on reload', async ({ page }) => {
    await openSettings(page, 'policy-real')
    const before = await readSettings(page)
    try {
      // The released version: common to both platforms; the build number is information only.
      const common = part(page, 'Umumiy versiya')
      await expect(common).toContainText('Lookly')
      await expect(common).toContainText('Faqat ma’lumot uchun; yangilash qarorlarida ishlatilmaydi')
      await common.getByLabel('Joriy versiya', { exact: true }).fill('3.4.5')
      await common.getByLabel('Build raqami', { exact: true }).fill('1 234')
      await common.getByLabel('Yangilanish izohi (Release Notes)', { exact: true }).fill('  Yangi obraz tavsiyalari.  ')
      const sent = page.waitForRequest((r) => isPut(r, 'mobile-app'))
      await common.getByRole('button', { name: 'Saqlash' }).click()
      expect((await sent).postDataJSON()).toEqual({ latestVersion: '3.4.5', latestBuild: 1234, releaseNotes: 'Yangi obraz tavsiyalari.' })
      await expect(common.getByRole('status')).toHaveText('Saqlandi')

      // iOS in review with a minimum and force update off: no confirmation (nobody is refused), Android untouched.
      const ios = part(page, 'iOS')
      await ios.getByLabel('Holat', { exact: true }).selectOption('in_review')
      await ios.getByLabel('Minimal versiya', { exact: true }).fill('3.0.0')
      const iosSent = page.waitForRequest((r) => isPut(r, 'mobile-app/ios'))
      await ios.getByRole('button', { name: 'Saqlash' }).click()
      expect((await iosSent).postDataJSON()).toEqual({ minimumVersion: '3.0.0', forceUpdate: false, status: 'in_review' })
      await expect(ios.getByRole('status')).toHaveText('Saqlandi')
      await expect(ios).toContainText('Ko‘rib chiqilmoqda')
      await expect(ios).toContainText('—, holat “Chiqarilgan” emas') // nothing offered while in review
      await expect(ios).toContainText('Hech kim bloklanmaydi')

      // A maintenance far ahead: confirmed first, then "Rejalashtirilgan"; the times are Tashkent time.
      const maintenance = region(page, 'Texnik tanaffus')
      await maintenance.getByRole('switch', { name: 'Texnik tanaffusni yoqish' }).check()
      await maintenance.getByLabel('Foydalanuvchiga ko‘rsatiladigan xabar', { exact: true }).fill('Texnik ishlar olib borilmoqda.')
      await maintenance.getByLabel('Boshlanish (Toshkent vaqti)', { exact: true }).fill('2099-01-02T03:00')
      await maintenance.getByRole('button', { name: 'Saqlash' }).click()
      const dialog = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
      await expect(dialog).toContainText('Mobil ilova 02.01.2099 03:00 dan texnik tanaffusga o‘tadi')
      await expect(dialog).toContainText('Tanaffus siz o‘chirmaguningizcha davom etadi.')
      const mSent = page.waitForRequest((r) => isPut(r, 'maintenance'))
      await dialog.getByRole('button', { name: 'Ha, saqlash' }).click()
      expect((await mSent).postDataJSON()).toEqual({ enabled: true, message: 'Texnik ishlar olib borilmoqda.', startsAt: '2099-01-01T22:00:00.000Z', endsAt: null })
      await expect(maintenance.getByRole('status')).toHaveText('Saqlandi')
      await expect(maintenance.getByTestId('maintenance-state')).toContainText('Rejalashtirilgan')

      await page.reload()
      await expect(part(page, 'Umumiy versiya').getByLabel('Joriy versiya', { exact: true })).toHaveValue('3.4.5')
      await expect(part(page, 'Umumiy versiya').getByLabel('Build raqami', { exact: true })).toHaveValue('1234')
      await expect(part(page, 'iOS').getByLabel('Minimal versiya', { exact: true })).toHaveValue('3.0.0')
      await expect(region(page, 'Texnik tanaffus').getByLabel('Boshlanish (Toshkent vaqti)', { exact: true })).toHaveValue('2099-01-02T03:00')

      const audit = (await (await page.request.get('/api/admin/v1/audit?action=setting.changed')).json()) as { entries: { target: { id: string | null } | null; details: Record<string, unknown> }[] }
      const changed = (key: string) => audit.entries.find((e) => e.target?.id === key)?.details
      expect(changed('app.latestVersion')?.new).toBe('3.4.5')
      expect(changed('app.ios.status')?.new).toBe('in_review')
      expect(changed('maintenance.startsAt')?.new).toBe('2099-01-01T22:00:00Z')
    } finally {
      const back = async (path: string, data: unknown) => expect((await page.request.put(`/api/admin/v1/settings/${path}`, { data })).status()).toBe(200)
      const m = before.maintenance
      await back('maintenance', { enabled: m.enabled, message: m.message, startsAt: m.startsAt, endsAt: m.endsAt })
      for (const p of ['android', 'ios'] as const) {
        const pp = before.mobileApp[p]
        await back(`mobile-app/${p}`, { minimumVersion: pp.minimumVersion, forceUpdate: pp.forceUpdate, status: pp.status })
      }
      const a = before.mobileApp
      await back('mobile-app', { latestVersion: a.latestVersion, latestBuild: a.latestBuild, releaseNotes: a.releaseNotes })
    }
  })

  test('turning force update on is confirmed with who is refused; cancel sends nothing', async ({ page }) => {
    await openSettings(page, 'policy-confirm')
    const now = await readSettings(page)
    const shown: Settings = { ...now, mobileApp: { ...now.mobileApp, latestVersion: '1.2.0', android: { ...now.mobileApp.android, status: 'released' } } }
    const puts: Request[] = []
    await page.route('**/api/admin/v1/settings', (route) => route.fulfill({ json: shown, headers }))
    await page.route('**/api/admin/v1/settings/mobile-app/*', async (route) => {
      puts.push(route.request())
      const body = route.request().postDataJSON() as { minimumVersion: string; forceUpdate: boolean; status: 'released' }
      const android = { ...shown.mobileApp.android, ...body, enforcedMinimum: body.minimumVersion }
      await route.fulfill({ json: { ...shown, mobileApp: { ...shown.mobileApp, android } }, headers })
    })
    await page.reload()
    const android = part(page, 'Android')
    await android.getByLabel('Minimal versiya', { exact: true }).fill('1.1.0')
    await android.getByRole('switch', { name: 'Majburiy yangilash' }).check()
    await android.getByRole('button', { name: 'Saqlash' }).click()
    const dialog = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
    await expect(dialog).toContainText('1.1.0 dan eski Android ilovalar ishlamay qoladi. iOS’ga ta’sir qilmaydi.')
    // the footer's button (the close button in the corner has the same name)
    await dialog.getByRole('button', { name: 'Bekor qilish' }).last().click()
    await expect(dialog).toBeHidden()
    expect(puts).toEqual([])

    await android.getByRole('button', { name: 'Saqlash' }).click()
    await dialog.getByRole('button', { name: 'Ha, saqlash' }).click()
    await expect(android.getByRole('status')).toHaveText('Saqlandi')
    expect(puts.map((r) => r.postDataJSON())).toEqual([{ minimumVersion: '1.1.0', forceUpdate: true, status: 'released' }])
    await expect(android).toContainText('1.1.0 dan eski ilovalar ishlamaydi')
  })

  test('the server’s refusal is shown in the part that was saved, and nothing is kept', async ({ page }) => {
    await openSettings(page, 'policy-refused')
    const before = await readSettings(page)
    const android = part(page, 'Android')
    await android.getByLabel('Minimal versiya', { exact: true }).fill('')
    await android.getByRole('switch', { name: 'Majburiy yangilash' }).check()
    await android.getByRole('button', { name: 'Saqlash' }).click()
    await expect(android.getByRole('alert')).toHaveText('Majburiy yangilash uchun minimal versiyani kiriting')
    await expect(page.getByRole('dialog')).toHaveCount(0)
    const common = part(page, 'Umumiy versiya')
    await common.getByLabel('Build raqami', { exact: true }).fill('12a')
    await common.getByRole('button', { name: 'Saqlash' }).click()
    await expect(common.getByRole('alert')).toHaveText('Build raqami 1 dan 999 999 999 gacha butun son bo‘lsin')
    const maintenance = region(page, 'Texnik tanaffus')
    await maintenance.getByRole('switch', { name: 'Texnik tanaffusni yoqish' }).check()
    await maintenance.getByLabel('Foydalanuvchiga ko‘rsatiladigan xabar', { exact: true }).fill('')
    await maintenance.getByRole('button', { name: 'Saqlash' }).click()
    await page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' }).getByRole('button', { name: 'Ha, saqlash' }).click()
    await expect(maintenance.getByRole('alert')).toHaveText('Tanaffus yoqilganda foydalanuvchiga ko‘rsatiladigan xabarni yozing')
    const after = await readSettings(page)
    expect([after.mobileApp.android.forceUpdate, after.maintenance.enabled]).toEqual([before.mobileApp.android.forceUpdate, before.maintenance.enabled])
  })

  test('an Admin sees the policy and the maintenance mode, and no "Saqlash"; "Amalda" says what the server uses', async ({ page }) => {
    await page.route('**/api/admin/v1/me', async (route) => {
      const real = (await (await route.fetch()).json()) as { admin: Record<string, unknown> }
      await route.fulfill({ json: { admin: { ...real.admin, role: 'admin' } }, headers })
    })
    await page.route('**/api/admin/v1/settings', async (route) => {
      const real = (await (await route.fetch()).json()) as Settings
      const shown: Settings = {
        ...real,
        mobileApp: {
          ...POLICY_UNSET.mobileApp,
          latestVersion: '1.2.0',
          latestBuild: 15,
          releaseNotes: 'Yangi obraz tavsiyalari.',
          android: { minimumVersion: '1.1.0', forceUpdate: true, status: 'released', storeUrl: 'https://play.google.com/store/apps/details?id=uz.lookly.app', storeUrlMatchesApp: true, enforcedMinimum: '1.1.0' },
          ios: { minimumVersion: null, forceUpdate: false, status: 'in_review', storeUrl: 'https://apps.apple.com/uz/app/lookly', storeUrlMatchesApp: false, enforcedMinimum: null },
          legacyMinimumVersion: '0.1.0',
        },
        maintenance: { enabled: true, message: 'Texnik ishlar.', startsAt: null, endsAt: '2099-01-01T21:00:00Z', state: 'active' },
        effective: { policy: 'stale', since: '2026-12-05T10:00:00Z', maintenanceActive: true, invalidKeys: ['app.ios.minimumVersion'] },
      }
      await route.fulfill({ json: shown, headers })
    })
    await signedInSuperAdmin(page, 'policy-admin')
    await page.goto('/admin/settings')
    const card = region(page, 'Mobil ilova')
    await expect(card).toBeVisible()
    await expect(card.getByRole('button', { name: 'Saqlash' })).toHaveCount(0)
    await expect(region(page, 'Texnik tanaffus').getByRole('button', { name: 'Saqlash' })).toHaveCount(0)
    await expect(card.getByTestId('mobile-app-summary')).toHaveText(/Android: Chiqarilgan · 1\.2\.0\s*iOS: Ko‘rib chiqilmoqda/)
    await expect(card).toContainText('Sozlamalar o‘qilmadi: oxirgi to‘g‘ri qiymat ishlatilmoqda')
    await expect(card).toContainText('Noto‘g‘ri saqlangan va e’tiborsiz qoldirilgan: iOS: minimal versiya')
    await expect(part(page, 'Umumiy versiya').getByRole('definition')).toHaveText(['Lookly', '1.2.0', '15', 'Yangi obraz tavsiyalari.'])
    await expect(part(page, 'Android').getByRole('definition')).toHaveText(['Chiqarilgan', '1.1.0', 'Yoqilgan', '1.2.0'])
    await expect(part(page, 'Android')).toContainText('1.1.0 dan eski ilovalar ishlamaydi')
    await expect(part(page, 'iOS')).toContainText('Tekshiring: bu Lookly ilovasining sahifasi emas')
    await expect(card).toContainText('Platformasiz so‘rovlar uchun server sozlamasi: 0.1.0')
    const maintenance = region(page, 'Texnik tanaffus')
    await expect(maintenance.getByTestId('maintenance-state')).toContainText('Faol')
    await expect(maintenance.getByRole('definition')).toHaveText(['Yoqilgan', 'Texnik ishlar.', 'Belgilanmagan', '02.01.2099 02:00'])
    for (const width of [1280, 390]) {
      await page.setViewportSize({ width, height: 900 })
      expect(await page.evaluate(() => document.documentElement.scrollWidth), `width ${width}`).toBeLessThanOrEqual(width)
    }
    expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations).toEqual([])
  })

  test('the store link is edited in the "Landing sahifa" card: the mobile app’s card links there', async ({ page }) => {
    await openSettings(page, 'policy-store-link')
    await part(page, 'Android').getByRole('link', { name: 'Android: “Landing sahifa” kartasida tahrirlanadi' }).click()
    await expect(page).toHaveURL(/\/admin\/settings#stores$/)
    await expect(region(page, 'Landing sahifa')).toBeInViewport()
  })
})
