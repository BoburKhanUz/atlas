import AxeBuilder from '@axe-core/playwright'
import type { Page, Request } from '@playwright/test'
import { expect, test } from './fixtures'
import { signedInSuperAdmin } from './admin-helpers'
import { POLICY_UNSET, type PolicyParts } from './admin-app-policy-data'

// The mobile app's part of Tizim sozlamalari (docs/plan/P0-app-policy.md, W3.md): the "Mobil ilova" tab (the new version,
// each platform's store status, store link and force update) and "Texnik tanaffus" on the "Tezkor boshqaruv" tab, saved
// from the one save bar. A save that can stop users is confirmed first. Force update is never turned on for real here:
// the landing spec beside this one clears the Google Play link, which force update would refuse; its saves are answered
// by the page's own route instead.
type Settings = Record<string, unknown> & PolicyParts & { stores: { googlePlay: string | null; appStore: string | null } }

const headers = { 'cache-control': 'no-store' }
const GOOGLE_PLAY = 'https://play.google.com/store/apps/details?id=uz.lookly.app'
const region = (page: Page, name: string) => page.getByRole('main').getByRole('region', { name, exact: true })
const tab = (page: Page, name: string) => page.getByRole('tablist', { name: 'Sozlamalar bo‘limlari' }).getByRole('tab', { name })
const bar = (page: Page) => page.getByTestId('save-bar')
const saveAll = (page: Page) => bar(page).getByRole('button', { name: 'Saqlash' })
const confirmDialog = (page: Page) => page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
const isPut = (r: Request, path: string) => r.method() === 'PUT' && new URL(r.url()).pathname === `/api/admin/v1/settings/${path}`

async function show(page: Page, name: string) {
  await tab(page, name).click()
  await expect(tab(page, name)).toHaveAttribute('aria-selected', 'true')
}

/** Opens "Qo‘shimcha" (the build number) in the "Yangi versiya" card. */
async function more(page: Page) {
  await region(page, 'Yangi versiya').getByText('Qo‘shimcha', { exact: true }).click()
  await expect(region(page, 'Yangi versiya').getByLabel('Build raqami', { exact: true })).toBeVisible()
}

async function readSettings(page: Page): Promise<Settings> {
  const res = await page.request.get('/api/admin/v1/settings')
  expect(res.status()).toBe(200)
  return (await res.json()) as Settings
}

async function openSettings(page: Page, label: string) {
  await signedInSuperAdmin(page, label)
  await page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Tizim sozlamalari' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Tizim sozlamalari' })).toBeVisible()
  await expect(region(page, 'Texnik tanaffus')).toBeVisible()
}

test.describe('admin settings: the mobile app', () => {
  test.afterEach(async ({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }))

  test('a Super Admin saves the new version, a platform’s store status and a scheduled maintenance in one save; confirmed first, each audited and kept on reload', async ({ page }) => {
    await openSettings(page, 'policy-real')
    const before = await readSettings(page)
    try {
      // The new version: common to both platforms; the build number is under "Qo‘shimcha" (information only).
      await show(page, 'Mobil ilova')
      const release = region(page, 'Yangi versiya')
      await expect(release).toContainText('Android va iOS uchun bitta.')
      await release.getByLabel('Joriy versiya', { exact: true }).fill('3.4.5')
      await expect(release.getByLabel('Build raqami', { exact: true })).toBeHidden()
      await more(page)
      await release.getByLabel('Build raqami', { exact: true }).fill('1 234')
      await release.getByLabel('Yangilash oynasidagi matn', { exact: true }).fill('  Yangi obraz tavsiyalari.  ')

      // iOS in review, force update off: nothing is refused, so it adds nothing to the confirmation.
      const ios = region(page, 'iOS')
      await ios.getByLabel('Holat', { exact: true }).selectOption('in_review')
      await expect(ios.getByLabel('Minimal versiya', { exact: true })).toHaveCount(0) // shown only with force update on

      // A maintenance far ahead, on the other tab; the times are typed as kk.oo.yyyy ss:dd, Tashkent time.
      await show(page, 'Tezkor boshqaruv')
      const maintenance = region(page, 'Texnik tanaffus')
      await expect(maintenance.getByLabel('Foydalanuvchiga ko‘rsatiladigan xabar', { exact: true })).toHaveCount(0) // shown once it is switched on
      await maintenance.getByRole('switch', { name: 'Texnik tanaffusni yoqish' }).check()
      await maintenance.getByLabel('Foydalanuvchiga ko‘rsatiladigan xabar', { exact: true }).fill('Texnik ishlar olib borilmoqda.')
      await maintenance.getByLabel('Boshlanish (Toshkent vaqti)', { exact: true }).fill('02.01.2099 03:00')
      await expect(tab(page, 'Mobil ilova')).toHaveAccessibleName(/saqlanmagan o‘zgarish bor/)

      const sent = [page.waitForRequest((r) => isPut(r, 'mobile-app')), page.waitForRequest((r) => isPut(r, 'mobile-app/ios')), page.waitForRequest((r) => isPut(r, 'maintenance'))]
      await saveAll(page).click()
      const dialog = confirmDialog(page)
      await expect(dialog.getByRole('listitem')).toHaveCount(1)
      await expect(dialog).toContainText('Mobil ilova 02.01.2099 03:00 dan texnik tanaffusga o‘tadi')
      await expect(dialog).toContainText('Tanaffus siz o‘chirmaguningizcha davom etadi.')
      await dialog.getByRole('button', { name: 'Ha, saqlash' }).click()
      const [releaseSent, iosSent, maintenanceSent] = await Promise.all(sent)
      expect(releaseSent.postDataJSON()).toEqual({ latestVersion: '3.4.5', latestBuild: 1234, releaseNotes: 'Yangi obraz tavsiyalari.' })
      expect(iosSent.postDataJSON()).toEqual({ minimumVersion: before.mobileApp.ios.minimumVersion, forceUpdate: false, status: 'in_review' })
      expect(maintenanceSent.postDataJSON()).toEqual({ enabled: true, message: 'Texnik ishlar olib borilmoqda.', startsAt: '2099-01-01T22:00:00.000Z', endsAt: null })
      await expect(bar(page).getByRole('status')).toHaveText('Saqlandi')
      await expect(maintenance.getByTestId('maintenance-state')).toContainText('Rejalashtirilgan')
      await expect(maintenance.getByTestId('maintenance-state')).toContainText('02.01.2099 03:00')

      await show(page, 'Mobil ilova')
      await expect(region(page, 'iOS')).toContainText('Ko‘rib chiqilmoqda')
      await expect(region(page, 'iOS').getByTestId('ios-summary')).toHaveText('Yangilash taklif qilinmaydi: holat “Chiqarilgan” emas. Majburiy yangilash o‘chiq.')

      await page.reload()
      await expect(tab(page, 'Mobil ilova')).toHaveAttribute('aria-selected', 'true')
      await expect(region(page, 'Yangi versiya').getByLabel('Joriy versiya', { exact: true })).toHaveValue('3.4.5')
      await more(page)
      await expect(region(page, 'Yangi versiya').getByLabel('Build raqami', { exact: true })).toHaveValue('1234')
      await expect(region(page, 'iOS').getByLabel('Holat', { exact: true })).toHaveValue('in_review')
      await show(page, 'Tezkor boshqaruv')
      await expect(region(page, 'Texnik tanaffus').getByLabel('Boshlanish (Toshkent vaqti)', { exact: true })).toHaveValue('02.01.2099 03:00')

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

  test('turning force update on lists what it still needs, is confirmed with who is refused; cancel sends nothing', async ({ page }) => {
    await openSettings(page, 'policy-confirm')
    const now = await readSettings(page)
    const shown: Settings = { ...now, stores: { ...now.stores, googlePlay: GOOGLE_PLAY }, mobileApp: { ...now.mobileApp, latestVersion: '1.2.0', android: { ...now.mobileApp.android, status: 'released', storeUrl: GOOGLE_PLAY, storeUrlMatchesApp: true } } }
    const puts: Request[] = []
    await page.route('**/api/admin/v1/settings', (route) => route.fulfill({ json: shown, headers }))
    await page.route('**/api/admin/v1/settings/mobile-app/*', async (route) => {
      puts.push(route.request())
      const body = route.request().postDataJSON() as { minimumVersion: string; forceUpdate: boolean; status: 'released' }
      const android = { ...shown.mobileApp.android, ...body, enforcedMinimum: body.minimumVersion }
      await route.fulfill({ json: { ...shown, mobileApp: { ...shown.mobileApp, android } }, headers })
    })
    await page.reload()
    await show(page, 'Mobil ilova')
    const android = region(page, 'Android')
    await expect(android.getByTestId('android-summary')).toHaveText('Foydalanuvchilarga 1.2.0 taklif qilinadi. Majburiy yangilash o‘chiq.')
    await android.getByRole('switch', { name: 'Majburiy yangilash' }).check()
    await expect(android).toContainText('Majburiy yangilash uchun: minimal versiyani kiriting.')
    await android.getByLabel('Minimal versiya', { exact: true }).fill('1.1.0')
    await expect(android).not.toContainText('Majburiy yangilash uchun:')
    await saveAll(page).click()
    const dialog = confirmDialog(page)
    await expect(dialog).toContainText('1.1.0 dan eski Android ilovalar ishlamay qoladi. iOS’ga ta’sir qilmaydi.')
    // the footer's button (the close button in the corner has the same name)
    await dialog.getByRole('button', { name: 'Bekor qilish' }).last().click()
    await expect(dialog).toBeHidden()
    expect(puts).toEqual([])
    await expect(bar(page).getByRole('status')).toHaveText('2 ta o‘zgarish saqlanmagan')

    await saveAll(page).click()
    await confirmDialog(page).getByRole('button', { name: 'Ha, saqlash' }).click()
    await expect(bar(page).getByRole('status')).toHaveText('Saqlandi')
    expect(puts.map((r) => r.postDataJSON())).toEqual([{ minimumVersion: '1.1.0', forceUpdate: true, status: 'released' }])
    await expect(android.getByTestId('android-summary')).toHaveText('Foydalanuvchilarga 1.2.0 taklif qilinadi. 1.1.0 dan eski ilovalar ishlamaydi.')
  })

  test('with nothing set, force update lists every missing step; a store link and force update saved together go in the order that works, both ways', async ({ page }) => {
    await openSettings(page, 'policy-order')
    const now = await readSettings(page)
    let shown: Settings = { ...now, stores: { googlePlay: null, appStore: null }, ...POLICY_UNSET }
    // The server's own rule (V9 / V10, P0-app-policy.md): force update needs the store link, and the link cannot be cleared under it.
    const refuse = (error: string) => ({ status: 400, json: { error, code: 'VALIDATION_ERROR', requestId: 'req-e2e' }, headers })
    const order: string[] = []
    await page.route('**/api/admin/v1/settings', (route) => route.fulfill({ json: shown, headers }))
    await page.route('**/api/admin/v1/settings/stores', async (route) => {
      const body = route.request().postDataJSON() as Settings['stores']
      if (body.googlePlay === null && shown.mobileApp.android.forceUpdate) {
        order.push('stores refused')
        return route.fulfill(refuse('Android’da majburiy yangilash yoqilgan: avval uni o‘chiring, keyin havolani o‘zgartiring'))
      }
      order.push('stores')
      shown = { ...shown, stores: body, mobileApp: { ...shown.mobileApp, android: { ...shown.mobileApp.android, storeUrl: body.googlePlay } } }
      await route.fulfill({ json: shown, headers })
    })
    await page.route('**/api/admin/v1/settings/maintenance', async (route) => {
      order.push('maintenance')
      shown = { ...shown, maintenance: { ...shown.maintenance, ...(route.request().postDataJSON() as object), state: 'active' } }
      await route.fulfill({ json: shown, headers })
    })
    await page.route('**/api/admin/v1/settings/mobile-app/android', async (route) => {
      const body = route.request().postDataJSON() as { minimumVersion: string | null; forceUpdate: boolean; status: 'released' }
      if (body.forceUpdate && shown.stores.googlePlay === null) {
        order.push('android refused')
        return route.fulfill(refuse('Majburiy yangilash uchun avval shu platformaning do‘kon havolasini kiriting'))
      }
      order.push('android')
      shown = { ...shown, mobileApp: { ...shown.mobileApp, android: { ...shown.mobileApp.android, ...body } } }
      await route.fulfill({ json: shown, headers })
    })
    await page.reload()
    await show(page, 'Mobil ilova')
    const android = region(page, 'Android')
    await android.getByRole('switch', { name: 'Majburiy yangilash' }).check()
    await expect(android).toContainText('Majburiy yangilash uchun: holat “Chiqarilgan” bo‘lsin; do‘kon havolasini kiriting; “Yangi versiya”da joriy versiyani kiriting; minimal versiyani kiriting.')

    // on together: the link is saved first, so force update is taken in the same save
    await android.getByLabel('Holat', { exact: true }).selectOption('released')
    await android.getByLabel('Do‘kon havolasi', { exact: true }).fill(GOOGLE_PLAY)
    await android.getByLabel('Minimal versiya', { exact: true }).fill('1.0.0')
    // maintenance turned on in the same save: both confirmations are asked together, in one dialog
    await show(page, 'Tezkor boshqaruv')
    const maintenance = region(page, 'Texnik tanaffus')
    await maintenance.getByRole('switch', { name: 'Texnik tanaffusni yoqish' }).check()
    await maintenance.getByLabel('Foydalanuvchiga ko‘rsatiladigan xabar', { exact: true }).fill('Texnik ishlar.')
    await saveAll(page).click()
    await expect(confirmDialog(page).getByRole('listitem')).toHaveCount(2)
    await expect(confirmDialog(page).getByRole('listitem').nth(0)).toContainText('Android')
    await expect(confirmDialog(page).getByRole('listitem').nth(1)).toContainText('texnik tanaffus')
    await confirmDialog(page).getByRole('button', { name: 'Ha, saqlash' }).click()
    await expect(bar(page).getByRole('status')).toHaveText('Saqlandi')
    expect(order).toEqual(['stores', 'android', 'maintenance'])
    await show(page, 'Mobil ilova')

    // off together: the link is refused while force update is on, and taken in the second round once it is off
    order.length = 0
    await android.getByRole('switch', { name: 'Majburiy yangilash' }).uncheck()
    await expect(android.getByLabel('Minimal versiya', { exact: true })).toHaveCount(0)
    await expect(android).toContainText('Minimal versiya 1.0.0 saqlab qo‘yilgan: majburiy yangilash yoqilganda ishlaydi.')
    // a minimum typed but not saved is not called saved
    await android.getByRole('switch', { name: 'Majburiy yangilash' }).check()
    await android.getByLabel('Minimal versiya', { exact: true }).fill('1.0.1')
    await android.getByRole('switch', { name: 'Majburiy yangilash' }).uncheck()
    await expect(android).not.toContainText('saqlab qo‘yilgan')
    await android.getByRole('switch', { name: 'Majburiy yangilash' }).check()
    await android.getByLabel('Minimal versiya', { exact: true }).fill('1.0.0')
    await android.getByRole('switch', { name: 'Majburiy yangilash' }).uncheck()
    await android.getByLabel('Do‘kon havolasi', { exact: true }).fill('')
    await saveAll(page).click()
    await expect(bar(page).getByRole('status')).toHaveText('Saqlandi')
    expect(order).toEqual(['stores refused', 'android', 'stores'])
    await expect(page.getByRole('tabpanel').getByRole('alert')).toHaveCount(0)
    await expect(android.getByLabel('Do‘kon havolasi', { exact: true })).toHaveValue('')
  })

  test('the server’s refusal is shown in the card that was saved, and nothing is kept; a build number the page cannot read holds the save', async ({ page }) => {
    await openSettings(page, 'policy-refused')
    const before = await readSettings(page)
    const sent: Request[] = []
    page.on('request', (r) => {
      if (r.method() === 'PUT' && new URL(r.url()).pathname.startsWith('/api/admin/v1/settings/')) sent.push(r)
    })
    await show(page, 'Mobil ilova')
    const android = region(page, 'Android')
    await android.getByRole('switch', { name: 'Majburiy yangilash' }).check()
    await android.getByLabel('Minimal versiya', { exact: true }).fill('')
    const release = region(page, 'Yangi versiya')
    await more(page)
    await release.getByLabel('Build raqami', { exact: true }).fill('12a')
    await saveAll(page).click()
    await expect(release.getByRole('alert')).toHaveText('Build raqami 1 dan 999 999 999 gacha butun son bo‘lsin')
    await expect(android.getByRole('alert')).toHaveCount(0)
    expect(sent).toEqual([])
    // "Qo‘shimcha" stays open across tabs; closed, typing elsewhere keeps it closed, and the next refusal opens it
    await show(page, 'Qo‘llab-quvvatlash')
    await show(page, 'Mobil ilova')
    await expect(release.getByLabel('Build raqami', { exact: true })).toBeVisible()
    await release.getByText('Qo‘shimcha', { exact: true }).click()
    await expect(release.getByLabel('Build raqami', { exact: true })).toBeHidden()
    await release.getByLabel('Joriy versiya', { exact: true }).fill(before.mobileApp.latestVersion ?? '')
    await expect(release.getByLabel('Build raqami', { exact: true })).toBeHidden()
    await saveAll(page).click()
    await expect(release.getByLabel('Build raqami', { exact: true })).toBeVisible()

    await release.getByLabel('Build raqami', { exact: true }).fill(before.mobileApp.latestBuild === null ? '' : String(before.mobileApp.latestBuild))
    await expect(release.getByRole('alert')).toHaveCount(0)
    await saveAll(page).click()
    await expect(android.getByRole('alert')).toHaveText('Majburiy yangilash uchun minimal versiyani kiriting')
    await expect(confirmDialog(page)).toHaveCount(0)
    await expect(bar(page).getByRole('status')).toHaveText('O‘zgarishlar saqlanmadi: sababi o‘z joyida yozilgan')
    await bar(page).getByRole('button', { name: 'Bekor qilish' }).click()

    await show(page, 'Tezkor boshqaruv')
    const maintenance = region(page, 'Texnik tanaffus')
    await maintenance.getByRole('switch', { name: 'Texnik tanaffusni yoqish' }).check()
    await maintenance.getByLabel('Foydalanuvchiga ko‘rsatiladigan xabar', { exact: true }).fill('')
    await maintenance.getByLabel('Boshlanish (Toshkent vaqti)', { exact: true }).fill('2099-01-02 03:00')
    await saveAll(page).click()
    await expect(maintenance.getByRole('alert')).toHaveText('Vaqtni kk.oo.yyyy ss:dd ko‘rinishida yozing, masalan 25.12.2026 02:00')
    await maintenance.getByLabel('Boshlanish (Toshkent vaqti)', { exact: true }).fill('')
    await saveAll(page).click()
    await confirmDialog(page).getByRole('button', { name: 'Ha, saqlash' }).click()
    await expect(maintenance.getByRole('alert')).toHaveText('Tanaffus yoqilganda foydalanuvchiga ko‘rsatiladigan xabarni yozing')
    const after = await readSettings(page)
    expect([after.mobileApp.android.forceUpdate, after.maintenance.enabled]).toEqual([before.mobileApp.android.forceUpdate, before.maintenance.enabled])
  })

  test('the server’s own view of the maintenance is said only when it is not what the saved values say', async ({ page }) => {
    await openSettings(page, 'policy-differs')
    const real = await readSettings(page)
    let view: { state: 'scheduled' | 'active'; active: boolean } = { state: 'scheduled', active: true }
    await page.route('**/api/admin/v1/settings', (route) =>
      route.fulfill({
        json: { ...real, maintenance: { enabled: true, message: 'Texnik ishlar.', startsAt: '2099-01-01T21:00:00Z', endsAt: null, state: view.state }, effective: { ...real.effective, maintenanceActive: view.active } },
        headers,
      }),
    )
    const maintenance = region(page, 'Texnik tanaffus')
    for (const [next, said] of [
      [{ state: 'scheduled', active: true }, 'Server tanaffusni hozir faol deb hisoblayapti.'],
      [{ state: 'active', active: false }, 'Server tanaffusni hozir faol emas deb hisoblayapti.'],
    ] as const) {
      view = next
      await page.reload()
      await expect(maintenance).toContainText(said)
    }
    view = { state: 'active', active: true }
    await page.reload()
    await expect(maintenance.getByTestId('maintenance-state')).toContainText('Faol')
    await expect(maintenance).not.toContainText('Server tanaffusni')
  })

  test('an Admin sees the policy and the maintenance mode, and no "Saqlash"; a policy the server could not read is said', async ({ page }) => {
    await page.route('**/api/admin/v1/me', async (route) => {
      const real = (await (await route.fetch()).json()) as { admin: Record<string, unknown> }
      await route.fulfill({ json: { admin: { ...real.admin, role: 'admin' } }, headers })
    })
    await page.route('**/api/admin/v1/settings', async (route) => {
      const real = (await (await route.fetch()).json()) as Settings
      const shown: Settings = {
        ...real,
        stores: { googlePlay: GOOGLE_PLAY, appStore: 'https://apps.apple.com/uz/app/lookly' },
        mobileApp: {
          ...POLICY_UNSET.mobileApp,
          latestVersion: '1.2.0',
          latestBuild: 15,
          releaseNotes: 'Yangi obraz tavsiyalari.',
          android: { minimumVersion: '1.1.0', forceUpdate: true, status: 'released', storeUrl: GOOGLE_PLAY, storeUrlMatchesApp: true, enforcedMinimum: '1.1.0' },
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
    const maintenance = region(page, 'Texnik tanaffus')
    await expect(maintenance.getByTestId('maintenance-state')).toContainText('Faol')
    await expect(maintenance.getByRole('definition')).toHaveText(['Yoqilgan', 'Texnik ishlar.', 'Belgilanmagan', '02.01.2099 02:00'])
    await expect(bar(page)).toHaveCount(0)

    await show(page, 'Mobil ilova')
    const panel = page.getByRole('tabpanel')
    await expect(panel.getByRole('button', { name: 'Saqlash' })).toHaveCount(0)
    await expect(panel).toContainText('Sozlamalar o‘qilmadi: oxirgi to‘g‘ri qiymat ishlatilmoqda')
    await expect(panel).toContainText('Noto‘g‘ri saqlangan va e’tiborsiz qoldirilgan: iOS: minimal versiya')
    await expect(region(page, 'Yangi versiya').getByRole('definition')).toHaveText(['1.2.0', 'Yangi obraz tavsiyalari.', '15'])
    await expect(region(page, 'Android').getByRole('definition')).toHaveText(['Chiqarilgan', GOOGLE_PLAY, 'Yoqilgan', '1.1.0'])
    await expect(region(page, 'Android').getByTestId('android-summary')).toHaveText('Foydalanuvchilarga 1.2.0 taklif qilinadi. 1.1.0 dan eski ilovalar ishlamaydi.')
    await expect(region(page, 'iOS')).toContainText('Tekshiring: bu Lookly ilovasining sahifasi emas')
    await expect(panel).toContainText('Platformasiz so‘rovlar uchun server sozlamasi: 0.1.0')
    for (const width of [1280, 390]) {
      await page.setViewportSize({ width, height: 900 })
      expect(await page.evaluate(() => document.documentElement.scrollWidth), `width ${width}`).toBeLessThanOrEqual(width)
    }
    await page.evaluate(() => Promise.all(document.getAnimations().map((a) => a.finished)))
    expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations).toEqual([])
  })
})
