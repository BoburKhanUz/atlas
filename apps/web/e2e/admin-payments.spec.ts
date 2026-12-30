import AxeBuilder from '@axe-core/playwright'
import type { Page } from '@playwright/test'
import { expect, test } from './fixtures'
import { accessible, nextCode, signedInSuperAdmin, wrongCode } from './admin-helpers'
import { registerViaApi, uniqueUser } from './helpers'

// Obuna va to‘lovlar (docs/plan/B11.md): whom payments are on for, the test accounts, the prices, the limits of each tier, the Premium-only
// features, the payment ways and the subscriptions. The suite's server is shared: the prices and limits saved here
// change nothing while payments are off, and turning payments on is answered from the real settings (the audience's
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

  test('off by default; the prices first, then turning payments on, for the test accounts or for everyone, asks', async ({ page }) => {
    await openPayments(page, 'payments')
    const card = region(page, 'To‘lovlar')
    const save = card.getByRole('button', { name: 'Saqlash' })
    await expect(card.getByRole('radio', { name: /^Hech kim/ })).toBeChecked()
    await expect(card.getByTestId('payments-state')).toHaveText('O‘chirilgan')
    await expect(save).toBeDisabled()
    // The suite's server has no provider keys.
    for (const name of ['Click', 'Payme', 'PayX', 'Google Play', 'App Store']) await expect(region(page, 'To‘lov usullari').getByText(name, { exact: true })).toBeVisible()
    await expect(region(page, 'To‘lov usullari').getByText('Kalitlar yo‘q')).toHaveCount(5)

    // A price outside the range is refused on the page.
    const prices = region(page, 'Narxlar')
    await prices.getByLabel('Oylik narx (so‘m)').fill('500')
    await prices.getByLabel('Yillik narx (so‘m)').fill('490000')
    await prices.getByRole('button', { name: 'Saqlash' }).click()
    await expect(prices.getByRole('alert')).toHaveText('Narx butun so‘mda, 1 000 dan 10 000 000 gacha bo‘lsin')
    await prices.getByLabel('Oylik narx (so‘m)').fill('49 000')
    await prices.getByRole('button', { name: 'Saqlash' }).click()
    await expect(main(page).getByRole('status').filter({ hasText: 'Narxlar saqlandi' })).toBeVisible()
    await expect(card.getByRole('radio', { name: /^Hamma/ })).toBeEnabled()

    // Turning on asks first; "Bekor qilish" leaves it off and sends nothing.
    const sent: { audience: string }[] = []
    await page.route('**/api/admin/v1/payments/audience', async (route) => {
      const asked = route.request().postDataJSON() as { audience: string }
      sent.push(asked)
      const real = (await (await page.request.get('/api/admin/v1/payments')).json()) as { payments: Record<string, unknown> }
      await route.fulfill({ json: { payments: { ...real.payments, audience: asked.audience, audienceStored: asked.audience } }, headers })
    })
    await card.getByRole('radio', { name: /^Hamma/ }).check()
    await save.click()
    const dialog = page.getByRole('dialog', { name: 'To‘lovlarni hamma uchun yoqasizmi?' })
    await expect(dialog).toContainText('ilovada Premium ko‘rinadi')
    // older app versions without the Premium screen: the admin is warned before switching on
    await expect(dialog).toContainText('Premium ekrani yo‘q eski ilova versiyalarida')
    await dialog.getByRole('button', { name: 'Bekor qilish' }).last().click() // the footer's, not the corner's ×
    await expect(dialog).toBeHidden()
    expect(sent).toEqual([])
    await expect(card.getByTestId('payments-state')).toHaveText('O‘chirilgan')

    await card.getByRole('radio', { name: /^Faqat sinov hisoblari/ }).check()
    await save.click()
    const listed = page.getByRole('dialog', { name: 'Sinov hisoblari uchun yoqasizmi?' })
    await expect(listed).toContainText('Boshqa foydalanuvchilarda hech narsa o‘zgarmaydi')
    await expect(listed).not.toContainText('eski ilova versiyalarida')
    await listed.getByRole('button', { name: 'Ha, yoqish' }).click()
    await expect(main(page).getByRole('status').filter({ hasText: 'To‘lovlar sinov hisoblari uchun yoqildi' })).toBeVisible()
    await expect(card.getByTestId('payments-state')).toHaveText('Faqat sinov hisoblari uchun')

    await card.getByRole('radio', { name: /^Hamma/ }).check()
    await save.click()
    await page.getByRole('dialog', { name: 'To‘lovlarni hamma uchun yoqasizmi?' }).getByRole('button', { name: 'Ha, yoqish' }).click()
    await expect(card.getByTestId('payments-state')).toHaveText('Hamma uchun yoqilgan')
    // Back to the test accounts alone stops the sales for the rest, and says so.
    await card.getByRole('radio', { name: /^Faqat sinov hisoblari/ }).check()
    await save.click()
    const narrowed = page.getByRole('dialog', { name: 'Sotuvni sinov hisoblari bilan cheklaysizmi?' })
    await expect(narrowed).toContainText('Boshqalarga sotuv to‘xtaydi')
    await expect(narrowed).not.toContainText('hech narsa o‘zgarmaydi')
    await narrowed.getByRole('button', { name: 'Ha, cheklash' }).click()
    await expect(card.getByTestId('payments-state')).toHaveText('Faqat sinov hisoblari uchun')
    // Turning off is at once.
    await card.getByRole('radio', { name: /^Hech kim/ }).check()
    await save.click()
    await expect(main(page).getByRole('status').filter({ hasText: 'To‘lovlar o‘chirildi' })).toBeVisible()
    expect(sent).toEqual([{ audience: 'listed' }, { audience: 'everyone' }, { audience: 'listed' }, { audience: 'off' }])

    // A saved "Hamma" that cannot hold (a staging server) is said, and can be cleared.
    await page.route('**/api/admin/v1/payments', async (route) => {
      const real = (await (await route.fetch()).json()) as { payments: Record<string, unknown> }
      await route.fulfill({ json: { payments: { ...real.payments, audience: 'off', audienceStored: 'everyone' } }, headers })
    })
    await page.reload()
    await expect(card.getByText('Saqlangan tanlov: “Hamma”')).toBeVisible()
    await expect(card.getByTestId('payments-state')).toHaveText('O‘chirilgan')
    await save.click()
    await expect(card.getByText('Saqlangan tanlov')).toHaveCount(0)
    expect(sent.at(-1)).toEqual({ audience: 'off' })
    expect(sent).toHaveLength(5)

    // Another card's save brings what another admin chose since: the form follows it.
    await page.route('**/api/admin/v1/payments/prices', async (route) => {
      const real = (await (await route.fetch()).json()) as { payments: Record<string, unknown> }
      await route.fulfill({ json: { payments: { ...real.payments, audience: 'listed', audienceStored: 'listed' } }, headers })
    })
    await prices.getByRole('button', { name: 'Saqlash' }).click()
    await expect(card.getByTestId('payments-state')).toHaveText('Faqat sinov hisoblari uchun')
    await expect(card.getByRole('radio', { name: /^Faqat sinov hisoblari/ })).toBeChecked()
    await expect(save).toBeDisabled()
  })

  test('the test accounts: added by the ID from the user card, refused when unknown, removed', async ({ page, request }) => {
    const user = await registerViaApi(request, uniqueUser('test-account'))
    await signedInSuperAdmin(page, 'payments-test-accounts')
    // The user's ID is on their card.
    const found = (await (await page.request.get(`/api/admin/v1/users?search=${encodeURIComponent(user.email)}`)).json()) as { users: { id: string }[] }
    const id = found.users[0].id
    await page.goto(`/admin/users/${id}`)
    await expect(region(page, 'Hisob').getByText(id, { exact: true })).toBeVisible()

    await page.goto('/admin/payments')
    const card = region(page, 'Sinov hisoblari')
    await expect(card.getByText('Hali sinov hisobi qo‘shilmagan.')).toBeVisible()
    await card.getByRole('button', { name: 'Qo‘shish' }).click()
    await expect(card.getByRole('alert')).toHaveText('Foydalanuvchi ID’sini kiriting.')
    await expect(card.getByLabel('Foydalanuvchi ID’si')).toHaveAttribute('aria-invalid', 'true')
    await card.getByLabel('Foydalanuvchi ID’si').fill('cnobody00000000000000000')
    await card.getByRole('button', { name: 'Qo‘shish' }).click()
    await expect(card.getByRole('alert')).toHaveText('Bunday foydalanuvchi topilmadi. ID’ni tekshiring.')

    await card.getByLabel('Foydalanuvchi ID’si').fill(` ${id} `)
    await card.getByRole('button', { name: 'Qo‘shish' }).click()
    await expect(main(page).getByRole('status').filter({ hasText: 'Sinov hisobi qo‘shildi' })).toBeVisible()
    const row = card.getByRole('listitem')
    await expect(row).toContainText(`${user.email[0]}***@${user.email.split('@')[1]}`)
    await expect(row).toContainText(id)
    await expect(card.getByLabel('Foydalanuvchi ID’si')).toHaveValue('')
    for (const width of [390, 1280]) {
      await page.setViewportSize({ width, height: 900 })
      expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations, `axe at ${width}`).toEqual([])
    }

    // Taken off in another tab: this one, still showing it, does not put it back with the next account.
    const other = await page.context().newPage()
    await other.goto('/admin/payments')
    const otherCard = region(other, 'Sinov hisoblari')
    await otherCard.getByRole('button', { name: /hisobini ro‘yxatdan olib tashlash$/ }).click()
    await expect(otherCard.getByText('Hali sinov hisobi qo‘shilmagan.')).toBeVisible()
    await other.close()
    const next = await registerViaApi(request, uniqueUser('test-account-next'))
    const nextFound = (await (await page.request.get(`/api/admin/v1/users?search=${encodeURIComponent(next.email)}`)).json()) as { users: { id: string }[] }
    await expect(row).toContainText(id)
    await card.getByLabel('Foydalanuvchi ID’si').fill(nextFound.users[0].id)
    await card.getByRole('button', { name: 'Qo‘shish' }).click()
    await expect(row).toContainText(nextFound.users[0].id)
    await expect(card.getByText(id, { exact: true })).toHaveCount(0)

    await row.getByRole('button', { name: /hisobini ro‘yxatdan olib tashlash$/ }).click()
    await expect(main(page).getByRole('status').filter({ hasText: 'Sinov hisobi olib tashlandi' })).toBeVisible()
    await expect(card.getByText('Hali sinov hisobi qo‘shilmagan.')).toBeVisible()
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

    // A store's test purchase is marked in the list; a paid one is not.
    const row = { userId: 'c1', phone: null, plan: 'monthly', state: 'active', startsAt: '2026-12-20T10:00:00Z', endsAt: '2027-01-20T10:00:00Z', autoRenew: true, updatedAt: '2026-12-20T10:00:00Z' }
    await page.route('**/api/admin/v1/subscriptions**', (route) =>
      route.fulfill({
        json: {
          subscriptions: [
            { ...row, id: 's1', email: 'tester@example.test', source: 'google_play', test: true },
            { ...row, id: 's2', email: 'payer@example.test', source: 'app_store', test: false },
          ],
          page: 1,
          pageSize: 25,
          total: 2,
        },
        headers,
      }),
    )
    await list.getByLabel('Holat').selectOption('active')
    await expect(list.getByRole('row', { name: /tester@example\.test/ }).getByText('Sinov', { exact: true })).toBeVisible()
    await expect(list.getByRole('row', { name: /payer@example\.test/ }).getByText('Sinov', { exact: true })).toHaveCount(0)
    // Next.js takes the title off and puts it back when the address changes.
    await expect(page).toHaveTitle('Obuna va to‘lovlar — Lookly Admin')

    for (const width of [390, 1280]) {
      await page.setViewportSize({ width, height: 900 })
      expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations, `axe at ${width}`).toEqual([])
    }
  })

  test('PayX is connected with its key, which PayX is asked about first, and disconnected; payments stay off', async ({ page }) => {
    test.setTimeout(240_000) // each confirmation needs a new authenticator code: up to half a minute each
    const TOKEN = 'payx_e2e_stand_in_token_0001'
    const admin = await signedInSuperAdmin(page, 'payment-ways')
    await page.goto('/admin/payments')
    const ways = region(page, 'To‘lov usullari')
    const payx = ways.getByRole('listitem', { name: 'PayX' })
    await expect(payx.getByText('Kalitlar yo‘q')).toBeVisible()
    await expect(ways.getByRole('button', { name: /uzish$/ })).toHaveCount(0)

    // Click's window: its own fields and the two addresses its cabinet asks for.
    await ways.getByRole('button', { name: 'Click: kalitlarni ulash' }).click()
    const click = page.getByRole('dialog', { name: 'Click: kalitlarni ulash' })
    for (const path of ['prepare', 'complete']) await expect(click).toContainText(`${new URL(page.url()).origin}/api/v1/payments/click/${path}`)
    await expect(click.getByLabel('Secret key')).toHaveAttribute('type', 'password')
    await expect(click.getByRole('button', { name: 'Ulash', exact: true })).toBeDisabled()
    await click.getByRole('button', { name: 'Bekor qilish' }).last().click()

    // A key PayX does not take and a wrong code are said in the dialog, and nothing is saved.
    await payx.getByRole('button', { name: 'PayX: kalitlarni ulash' }).click()
    const dialog = page.getByRole('dialog', { name: 'PayX: kalitlarni ulash' })
    const submit = dialog.getByRole('button', { name: 'Ulash', exact: true })
    await expect(dialog).toContainText('/api/v1/payments/payx')
    await dialog.getByLabel('Loyiha kaliti').fill('payx_not_the_key_of_any_project')
    await dialog.getByLabel('Tasdiqlash kodi').fill(wrongCode(admin))
    await accessible(page)
    await submit.click()
    // The code comes first: without it PayX is not even asked.
    await expect(dialog.getByRole('alert')).toContainText('Kod noto‘g‘ri')
    await dialog.getByLabel('Tasdiqlash kodi').fill(await nextCode(admin))
    await submit.click()
    await expect(dialog.getByRole('alert')).toContainText('PayX bu kalitni qabul qilmadi')
    // What PayX refused left the code unused.
    await dialog.getByLabel('Loyiha kaliti').fill(` ${TOKEN} `)
    await submit.click()
    await expect(dialog).toBeHidden()
    await expect(page.getByRole('status').filter({ hasText: 'PayX ulandi' })).toBeVisible()
    await expect(payx.getByText('Sinov rejimida ulangan')).toBeVisible()
    await expect(region(page, 'To‘lovlar').getByTestId('payments-state')).toHaveText('O‘chirilgan')
    expect(await page.content()).not.toContain(TOKEN)
    await accessible(page)
    await page.setViewportSize({ width: 390, height: 844 })
    expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(390)
    await page.setViewportSize({ width: 1280, height: 900 })

    // An Admin sees the ways and changes nothing.
    await page.route('**/api/admin/v1/me', async (route) => {
      const real = (await (await route.fetch()).json()) as { admin: Record<string, unknown> }
      await route.fulfill({ json: { admin: { ...real.admin, role: 'admin' } } })
    })
    await page.reload()
    await expect(payx.getByText('Sinov rejimida ulangan')).toBeVisible()
    await expect(ways.getByRole('button')).toHaveCount(0)
    await page.unroute('**/api/admin/v1/me')
    await page.reload()

    await payx.getByRole('button', { name: 'PayX: uzish' }).click()
    const leave = page.getByRole('dialog', { name: 'PayX: uzish' })
    await leave.getByLabel('Tasdiqlash kodi').fill(await nextCode(admin))
    await leave.getByRole('button', { name: 'Uzish', exact: true }).click()
    await expect(page.getByRole('status').filter({ hasText: 'PayX uzildi' })).toBeVisible()
    await expect(payx.getByText('Kalitlar yo‘q')).toBeVisible()

    await page.goto('/admin/audit?action=payments.way_connected')
    await expect(page.getByRole('cell', { name: 'To‘lov usuli ulandi' }).first()).toBeVisible()
    await expect(page.getByText('Sinov to‘lovlari').first()).toBeVisible()
    expect(await page.content()).not.toContain(TOKEN)
  })
})
