import AxeBuilder from '@axe-core/playwright'
import type { Page } from '@playwright/test'
import { expect, test } from './fixtures'
import { createSuperAdmin, firstSignIn, inviteLinksFor, newAdminEmail, signInWithCode, signedInSuperAdmin } from './admin-helpers'

// Adminlar (docs/plan/B8.md: Page map, B8.7d–e): the Super Admin's list and actions, against the real Go server.
type Account = {
  id: string
  email: string
  name: string
  role: 'super_admin' | 'admin'
  twoFactor: 'enabled' | 'pending'
  lastLoginAt: string | null
  status: 'active' | 'disabled' | 'invited'
  inviteExpiresAt: string | null
}

const headers = { 'cache-control': 'no-store' }
const AXE = ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']
const two = (n: number) => String(n).padStart(2, '0')
/** A moment as the panel writes it, in Tashkent time (UTC+5), worked out here. */
const tashkent = (iso: string) => {
  const d = new Date(Date.parse(iso) + 5 * 3600_000)
  return `${two(d.getUTCDate())}.${two(d.getUTCMonth() + 1)}.${d.getUTCFullYear()} ${two(d.getUTCHours())}:${two(d.getUTCMinutes())}`
}

async function openAdmins(page: Page, label: string) {
  const me = await signedInSuperAdmin(page, label)
  const answer = page.waitForResponse((r) => new URL(r.url()).pathname === '/api/admin/v1/admins' && r.request().method() === 'GET')
  await page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Adminlar' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Adminlar' })).toBeVisible()
  const list = ((await (await answer).json()) as { admins: Account[] }).admins
  return { me, list }
}

const rowOf = (page: Page, email: string) =>
  page
    .getByRole('main')
    .getByRole('row')
    .filter({ has: page.getByRole('cell', { name: email, exact: true }) })
const dialog = (page: Page) => page.getByRole('dialog')
const status = (page: Page) => page.getByRole('main').getByRole('status')

const isList = (r: { url: () => string; request: () => { method: () => string } }) => new URL(r.url()).pathname === '/api/admin/v1/admins' && r.request().method() === 'GET'

async function act(page: Page, email: string, action: string) {
  await rowOf(page, email)
    .getByRole('button', { name: /: amallar$/ })
    .click()
  await dialog(page).getByRole('button', { name: action }).click()
  await expect(dialog(page).getByRole('heading', { name: action })).toBeVisible()
}

test.describe('admin Adminlar', () => {
  test.afterEach(async ({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }))

  test('the last menu item; every admin as the API sends them; yourself marked, with no action', async ({ page }) => {
    const { me, list } = await openAdmins(page, 'admins-list')
    const menu = page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link')
    await expect(menu.last()).toHaveText('Adminlar')
    await expect(menu.last()).toHaveAttribute('aria-current', 'page')

    const table = page.getByRole('main').getByRole('table', { name: 'Adminlar' })
    await expect(table.getByRole('columnheader')).toHaveText(['Ism', 'E-mail', 'Rol', '2FA', 'Oxirgi kirish', 'Holat', 'Amallar'])
    await expect(table.getByRole('row')).toHaveCount(list.length + 1)
    const self = list.find((a) => a.email === me.email)!
    expect(self).toMatchObject({ name: me.name, role: 'super_admin', twoFactor: 'enabled', status: 'active' })
    const row = rowOf(page, me.email)
    await expect(row.getByRole('rowheader')).toHaveText(`${me.name} Siz`)
    await expect(row.getByRole('cell')).toHaveText([me.email, 'Super Admin', 'Yoqilgan', tashkent(self.lastLoginAt!), 'Faol', 'O‘zingizga bu amalni qo‘llab bo‘lmaydi'])
    await expect(row.getByRole('button')).toHaveCount(0)
  })

  test('"Admin qo‘shish" sends the invite; the new admin waits for it; sent again, the earlier link is replaced; an e-mail already there is refused', async ({ page }) => {
    await openAdmins(page, 'admins-add')
    const email = newAdminEmail('added')
    const name = `Yangi admin ${Date.now().toString(36)}`
    await page.getByRole('button', { name: 'Admin qo‘shish' }).click()
    const form = dialog(page)
    await expect(form.getByRole('heading', { name: 'Admin qo‘shish' })).toBeVisible()
    await expect(form.getByRole('button', { name: 'Taklif yuborish' })).toBeDisabled()
    await form.getByLabel('E-mail', { exact: true }).fill(`  ${email} `)
    await form.getByLabel('Ism', { exact: true }).fill(name)
    await expect(form.getByRole('radio', { name: 'Admin', exact: true })).toBeChecked()
    await form.getByRole('button', { name: 'Taklif yuborish' }).click()
    await expect(form).toBeHidden()
    await expect(status(page)).toHaveText(`${email} qo‘shildi. Taklif xati yuboriladi.`)

    const row = rowOf(page, email)
    await expect(row.getByRole('rowheader')).toHaveText(name)
    await expect(row.getByRole('cell').nth(1)).toHaveText('Admin')
    await expect(row.getByRole('cell').nth(2)).toHaveText('Kutilmoqda')
    await expect(row.getByRole('cell').nth(3)).toHaveText('Hali kirmagan')
    await expect(row.getByRole('cell').nth(4)).toContainText('Taklif yuborilgan')
    await expect.poll(() => inviteLinksFor(email).length, { timeout: 15_000 }).toBe(1)
    // once the worker made the link, the list says until when it works (24 hours)
    const reread = page.waitForResponse(isList)
    await page.reload()
    const invited = ((await (await reread).json()) as { admins: Account[] }).admins.find((a) => a.email === email)!
    expect(invited.status).toBe('invited')
    await expect(row.getByRole('cell').nth(4)).toHaveText(`Taklif yuborilganHavola ${tashkent(invited.inviteExpiresAt!)} gacha`)

    // the actions an invited admin has: the invite again among them, no 2FA reset (none set yet)
    await row.getByRole('button', { name: `${name} (${email}): amallar` }).click()
    await expect(dialog(page).getByRole('listitem')).toHaveText(['Rolni o‘zgartirish', 'Taklifni qayta yuborish', 'O‘chirib qo‘yish'])
    await dialog(page).getByRole('button', { name: 'Taklifni qayta yuborish' }).click()
    await expect(dialog(page)).toContainText('avvalgi havola darhol bekor bo‘ladi')
    await dialog(page).getByRole('button', { name: 'Taklifni qayta yuborish' }).click()
    await expect(dialog(page)).toBeHidden()
    await expect(status(page)).toHaveText(`${name} ga taklif qayta yuborildi.`)
    await expect.poll(() => inviteLinksFor(email).length, { timeout: 15_000 }).toBe(2)

    // disabled, the invited admin's link ends; enabled again, the link does not come back, and the invite can be sent again
    await act(page, email, 'O‘chirib qo‘yish')
    await dialog(page).getByRole('button', { name: 'O‘chirib qo‘yish' }).click()
    await expect(row.getByRole('cell').nth(4)).toHaveText('O‘chirilgan')
    await row.getByRole('button', { name: /: amallar$/ }).click()
    await expect(dialog(page).getByRole('listitem')).toHaveText(['Rolni o‘zgartirish', 'Yoqish'])
    await dialog(page).getByRole('button', { name: 'Yoqish' }).click()
    await expect(dialog(page).getByRole('heading', { name: 'Yoqish' })).toBeVisible()
    await dialog(page).getByRole('button', { name: 'Yoqish' }).click()
    await expect(row.getByRole('cell').nth(4)).toHaveText('Taklif yuborilganFaol havola yo‘q')
    await row.getByRole('button', { name: /: amallar$/ }).click()
    await expect(dialog(page).getByRole('listitem')).toHaveText(['Rolni o‘zgartirish', 'Taklifni qayta yuborish', 'O‘chirib qo‘yish'])
    await dialog(page).getByRole('button', { name: 'Bekor qilish' }).click()

    // the same e-mail again: the server's words, in the dialog, which stays open
    await page.getByRole('button', { name: 'Admin qo‘shish' }).click()
    await dialog(page).getByLabel('E-mail', { exact: true }).fill(email)
    await dialog(page).getByLabel('Ism', { exact: true }).fill('Ikkinchi')
    await dialog(page).getByRole('button', { name: 'Taklif yuborish' }).click()
    await expect(dialog(page).getByRole('alert')).toHaveText('Bu e-mail bilan admin allaqachon bor')
    await dialog(page).getByRole('button', { name: 'Bekor qilish' }).first().click()
    await expect(dialog(page)).toBeHidden()
  })

  test('role, disable, enable and 2FA reset on another admin: the row follows each answer; the role, disabling and the reset each end that admin’s sessions', async ({ page, browser }) => {
    // three sign-ins of the other admin, each with a fresh authenticator code (a code works once): up to a minute of waiting
    test.setTimeout(150_000)
    const other = createSuperAdmin('admins-other')
    const elsewhere = await browser.newContext()
    try {
      const otherPage = await elsewhere.newPage()
      await firstSignIn(otherPage, other)
      const signedIn = async () => (await otherPage.request.get('/api/admin/v1/me')).status()
      const signInAgain = async () => {
        await otherPage.goto('/admin/login')
        await signInWithCode(otherPage, other)
        await expect(otherPage.getByRole('heading', { level: 1, name: 'Boshqaruv paneli' })).toBeVisible()
        expect(await signedIn()).toBe(200)
      }
      expect(await signedIn()).toBe(200)

      await openAdmins(page, 'admins-act')
      const row = rowOf(page, other.email)
      await row.getByRole('button', { name: /: amallar$/ }).click()
      await expect(dialog(page).getByRole('listitem')).toHaveText(['Rolni o‘zgartirish', '2FA ni qayta o‘rnatish', 'O‘chirib qo‘yish'])
      await dialog(page).getByRole('button', { name: 'Bekor qilish' }).click()

      await act(page, other.email, 'Rolni o‘zgartirish')
      await expect(dialog(page)).toContainText('barcha seanslari tugaydi')
      await expect(dialog(page).getByRole('radio', { name: 'Super Admin' })).toBeChecked()
      await expect(dialog(page).getByRole('button', { name: 'Saqlash' })).toBeDisabled()
      await dialog(page).getByRole('radio', { name: 'Admin', exact: true }).check()
      await dialog(page).getByRole('button', { name: 'Saqlash' }).click()
      await expect(status(page)).toHaveText(`${other.name} endi Admin.`)
      await expect(row.getByRole('cell').nth(1)).toHaveText('Admin')
      expect(await signedIn()).toBe(401)

      await signInAgain()
      await act(page, other.email, 'O‘chirib qo‘yish')
      await expect(dialog(page).getByRole('heading', { name: 'O‘chirib qo‘yish' })).toBeFocused()
      await expect(dialog(page)).toContainText('Admin o‘chirib tashlanmaydi')
      await dialog(page).getByRole('button', { name: 'O‘chirib qo‘yish' }).click()
      await expect(status(page)).toHaveText(`${other.name} o‘chirib qo‘yildi.`)
      await expect(row.getByRole('cell').nth(4)).toHaveText('O‘chirilgan')
      expect(await signedIn()).toBe(401)

      await act(page, other.email, 'Yoqish')
      await dialog(page).getByRole('button', { name: 'Yoqish' }).click()
      await expect(status(page)).toHaveText(`${other.name} yoqildi.`)
      await expect(row.getByRole('cell').nth(4)).toHaveText('Faol')

      await signInAgain()
      await act(page, other.email, '2FA ni qayta o‘rnatish')
      await expect(dialog(page)).toContainText('Keyingi kirishda u autentifikatorni qayta ulaydi')
      await dialog(page).getByRole('button', { name: '2FA ni qayta o‘rnatish' }).click()
      await expect(status(page)).toHaveText(`${other.name} ning 2FA si qayta o‘rnatildi.`)
      await expect(row.getByRole('cell').nth(2)).toHaveText('Kutilmoqda')
      expect(await signedIn()).toBe(401)
      // no authenticator now: no reset to offer
      await row.getByRole('button', { name: /: amallar$/ }).click()
      await expect(dialog(page).getByRole('listitem')).toHaveText(['Rolni o‘zgartirish', 'O‘chirib qo‘yish'])
    } finally {
      await elsewhere.close()
    }
  })

  test('another Super Admin disabled the admin meanwhile: the server’s refusal shows in the dialog, the list is read again, and "Orqaga" offers "Yoqish"', async ({ page }) => {
    const other = createSuperAdmin('admins-conflict')
    const { list } = await openAdmins(page, 'admins-409')
    const id = list.find((a) => a.email === other.email)!.id
    await act(page, other.email, 'O‘chirib qo‘yish')
    // the same change made behind the page's back, with this admin's own session
    expect((await page.request.post(`/api/admin/v1/admins/${id}/disable`)).status()).toBe(200)
    const again = page.waitForResponse(isList)
    await dialog(page).getByRole('button', { name: 'O‘chirib qo‘yish' }).click()
    await expect(dialog(page).getByRole('alert')).toHaveText('Admin allaqachon o‘chirilgan')
    await again
    await expect(status(page)).toHaveText('')
    await expect(rowOf(page, other.email).getByRole('cell').nth(4)).toHaveText('O‘chirilgan')
    await dialog(page).getByRole('button', { name: 'Orqaga' }).click()
    await expect(dialog(page).getByRole('heading', { name: other.name })).toBeFocused()
    await expect(dialog(page).getByRole('listitem')).toHaveText(['Rolni o‘zgartirish', 'Yoqish'])
  })

  test('an invite link past its time reads "Havola muddati tugagan"', async ({ page }) => {
    const expired: Account = {
      id: 'e2e-expired-invite',
      email: newAdminEmail('expired'),
      name: 'Muddati o‘tgan',
      role: 'admin',
      twoFactor: 'pending',
      lastLoginAt: null,
      status: 'invited',
      inviteExpiresAt: new Date(Date.now() - 3600_000).toISOString(),
    }
    await page.route('**/api/admin/v1/admins', async (route) => {
      const real = (await (await route.fetch()).json()) as { admins: Account[] }
      await route.fulfill({ json: { admins: [...real.admins, expired] }, headers })
    })
    await openAdmins(page, 'admins-expired')
    await expect(rowOf(page, expired.email).getByRole('cell').nth(4)).toHaveText('Taklif yuborilganHavola muddati tugagan')
  })

  test('an Admin has no Adminlar in the menu; the address typed by hand says it is the Super Admin’s, and the list is not asked for', async ({ page }) => {
    await page.route('**/api/admin/v1/me', async (route) => {
      const real = (await (await route.fetch()).json()) as { admin: Record<string, unknown> }
      await route.fulfill({ json: { admin: { ...real.admin, role: 'admin' } }, headers })
    })
    const asked: string[] = []
    page.on('request', (r) => {
      if (new URL(r.url()).pathname === '/api/admin/v1/admins') asked.push(r.url())
    })
    await signedInSuperAdmin(page, 'admins-admin')
    await expect(page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Adminlar' })).toHaveCount(0)
    await page.goto('/admin/admins')
    await expect(page.getByRole('main')).toContainText('Bu sahifa faqat Super Admin uchun.')
    await expect(page.getByRole('button', { name: 'Admin qo‘shish' })).toHaveCount(0)
    expect(asked).toEqual([])
  })

  test('a failed list offers "Qayta urinish"; the retry shows the admins', async ({ page }) => {
    let fail = true
    await page.route('**/api/admin/v1/admins', async (route) => {
      if (fail) {
        fail = false
        await route.fulfill({ status: 500, json: { error: 'Serverda xatolik yuz berdi. Keyinroq qayta urinib ko‘ring.', code: 'INTERNAL', requestId: 'req-e2e' } })
      } else await route.continue()
    })
    const me = await signedInSuperAdmin(page, 'admins-fail')
    await page.goto('/admin/admins')
    await expect(page.getByRole('main').getByRole('alert')).toContainText('Ma’lumotlarni yuklab bo‘lmadi')
    await page.getByRole('button', { name: 'Qayta urinish' }).click()
    await expect(rowOf(page, me.email)).toBeVisible()
  })

  test('nothing runs past the page at 1440, 1280, 768 and 390 px; the table scrolls inside its card; no axe violations, with the dialogs open too', async ({ page }) => {
    const other = createSuperAdmin('admins-widths')
    await page.setViewportSize({ width: 1440, height: 900 })
    await openAdmins(page, 'admins-widths-me')
    for (const width of [1440, 1280, 768, 390]) {
      await page.setViewportSize({ width, height: 900 })
      expect(await page.evaluate(() => document.documentElement.scrollWidth), `width ${width}`).toBeLessThanOrEqual(width)
      expect((await new AxeBuilder({ page }).withTags(AXE).analyze()).violations, `axe at ${width}`).toEqual([])
    }
    const scroll = page.getByRole('main').getByRole('region', { name: 'Adminlar' })
    expect(await scroll.evaluate((el) => el.scrollWidth > el.clientWidth)).toBe(true)

    await page.setViewportSize({ width: 1280, height: 900 })
    await page.getByRole('button', { name: 'Admin qo‘shish' }).click()
    expect((await new AxeBuilder({ page }).withTags(AXE).analyze()).violations, 'axe, add dialog').toEqual([])
    await page.keyboard.press('Escape')
    await expect(dialog(page)).toBeHidden()
    await act(page, other.email, 'O‘chirib qo‘yish')
    expect((await new AxeBuilder({ page }).withTags(AXE).analyze()).violations, 'axe, disable dialog').toEqual([])
  })
})
