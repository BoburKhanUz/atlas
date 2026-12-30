import AxeBuilder from '@axe-core/playwright'
import type { Page, Request } from '@playwright/test'
import { expect, test } from './fixtures'
import { signedInSuperAdmin, type TestAdmin } from './admin-helpers'
import { POLICY_UNSET, type PolicyParts } from './admin-app-policy-data'

// Tizim sozlamalari (docs/plan/W3.md; B8.md stories 22 and 23): four tabs, one save bar for every edit on them; a Super
// Admin saves, an Admin only reads. The store links and the AI budget are shared by the landing and the dashboard specs
// running beside this one, so their saves are answered here; the support contacts are saved for real and put back.
type Settings = {
  support: { email: string | null; telegram: string | null; faqUrl: string | null }
  stores: { googlePlay: string | null; appStore: string | null }
  aiBudget: { monthlyBudgetUsd: number | null }
} & PolicyParts
type AuditList = { entries: { action: string; target: { id: string | null } | null; details: Record<string, unknown> }[]; admins: { id: string; email: string }[] }

const headers = { 'cache-control': 'no-store' }
const GOOGLE_PLAY = 'https://play.google.com/store/apps/details?id=uz.lookly.app'
const APP_STORE = 'https://apps.apple.com/uz/app/lookly/id6740000000'
const LONG_LINK = `${GOOGLE_PLAY}&referrer=utm_source%3Dlookly_landing_page_with_a_very_long_campaign_name_that_has_no_spaces`
const BUDGET_INVALID = 'Byudjet 1 dan 100 000 gacha butun son (dollar) bo‘lsin'
const TABS = ['Tezkor boshqaruv', 'Mobil ilova', 'Qo‘llab-quvvatlash', 'AI byudjeti', 'Telegram bot', 'SMS xizmati']
const isPut = (r: Request, group: string) => r.method() === 'PUT' && new URL(r.url()).pathname === `/api/admin/v1/settings/${group}`

const region = (page: Page, name: string) => page.getByRole('main').getByRole('region', { name, exact: true })
const box = (page: Page, group: string, label: string) => region(page, group).getByLabel(label, { exact: true })
const tab = (page: Page, name: string) => page.getByRole('tablist', { name: 'Sozlamalar bo‘limlari' }).getByRole('tab', { name })
const panel = (page: Page) => page.getByRole('tabpanel')
const bar = (page: Page) => page.getByTestId('save-bar')
const saveAll = (page: Page) => bar(page).getByRole('button', { name: 'Saqlash' })

async function show(page: Page, name: string) {
  await tab(page, name).click()
  await expect(tab(page, name)).toHaveAttribute('aria-selected', 'true')
}

/** Waits for the bot's tab to load and for the tabs' colour change to end: axe reads the colours drawn at that moment. */
async function settled(page: Page) {
  await expect(panel(page).locator('[aria-busy="true"]')).toHaveCount(0)
  await page.evaluate(() => Promise.all(document.getAnimations().map((a) => a.finished)))
}

async function readSettings(page: Page): Promise<Settings> {
  const res = await page.request.get('/api/admin/v1/settings')
  expect(res.status()).toBe(200)
  return (await res.json()) as Settings
}

async function openSettings(page: Page, label: string): Promise<TestAdmin> {
  const admin = await signedInSuperAdmin(page, label)
  await page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Tizim sozlamalari' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Tizim sozlamalari' })).toBeVisible()
  await expect(region(page, 'Texnik tanaffus')).toBeVisible()
  return admin
}

test.describe('admin settings', () => {
  test.afterEach(async ({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }))

  test('the menu with the payments item (B11) and with "Chiqish"; six tabs, moved between by the arrow keys; each holds the saved values', async ({ page }) => {
    await openSettings(page, 'settings-menu')
    const menu = page.getByRole('navigation', { name: 'Asosiy menyu' })
    await expect(menu.getByRole('link', { name: 'Tizim sozlamalari' })).toHaveAttribute('aria-current', 'page')
    await expect(menu.getByRole('listitem')).toHaveText(['Boshqaruv paneli', 'Analitika', 'Foydalanuvchilar', 'Garderob statistikasi', 'Obrazlar statistikasi', 'AI markazi', 'Shikoyatlar', 'Xatoliklar', 'Obuna va to‘lovlar', 'Tizim sozlamalari', 'Tizim holati', 'Audit jurnali', 'Adminlar'])
    await expect(menu.getByText('Tez kunda')).toHaveCount(0)
    await expect(page.getByRole('button', { name: 'Chiqish' })).toBeInViewport()

    // The first tab is shown; the others' panels are hidden until chosen.
    const tabs = page.getByRole('tablist', { name: 'Sozlamalar bo‘limlari' }).getByRole('tab')
    await expect(tabs).toHaveText(TABS)
    await expect(tab(page, 'Tezkor boshqaruv')).toHaveAttribute('aria-selected', 'true')
    await expect(region(page, 'Funksiyalar')).toBeVisible()
    await expect(region(page, 'Qo‘llab-quvvatlash')).toHaveCount(0)
    // one save bar for every tab, there from the start: "Saqlash" is off until something changes
    for (const name of TABS) {
      await show(page, name)
      await expect(bar(page).getByRole('status')).toHaveText('Hozircha o‘zgarish yo‘q')
      await expect(saveAll(page)).toBeDisabled()
      await expect(bar(page).getByRole('button', { name: 'Bekor qilish' })).toHaveCount(0)
    }
    await show(page, 'Tezkor boshqaruv')

    await tab(page, 'Tezkor boshqaruv').focus()
    await page.keyboard.press('ArrowRight')
    await expect(tab(page, 'Mobil ilova')).toBeFocused()
    await expect(tab(page, 'Mobil ilova')).toHaveAttribute('aria-selected', 'true')
    await expect(page).toHaveURL(/\/admin\/settings#mobile-app$/)
    await page.keyboard.press('End')
    await expect(tab(page, 'SMS xizmati')).toBeFocused()
    await page.keyboard.press('ArrowRight')
    await expect(tab(page, 'Tezkor boshqaruv')).toHaveAttribute('aria-selected', 'true')
    await page.keyboard.press('ArrowLeft')
    await expect(tab(page, 'SMS xizmati')).toHaveAttribute('aria-selected', 'true')
    await page.keyboard.press('Home')
    await expect(tab(page, 'Tezkor boshqaruv')).toBeFocused()

    const s = await readSettings(page)
    await show(page, 'Qo‘llab-quvvatlash')
    await expect(box(page, 'Qo‘llab-quvvatlash', 'E-mail')).toHaveValue(s.support.email ?? '')
    await expect(box(page, 'Qo‘llab-quvvatlash', 'Telegram')).toHaveValue(s.support.telegram ?? '')
    await expect(box(page, 'Qo‘llab-quvvatlash', 'Savol-javob havolasi')).toHaveValue(s.support.faqUrl ?? '')
    // (the store links are not compared: the landing spec beside this one changes them)
    await show(page, 'Mobil ilova')
    await expect(box(page, 'Android', 'Do‘kon havolasi')).toBeEditable()
    await expect(box(page, 'iOS', 'Do‘kon havolasi')).toBeEditable()
    await show(page, 'AI byudjeti')
    await expect(box(page, 'AI byudjeti', 'Oylik byudjet (dollar)')).toHaveValue(s.aiBudget.monthlyBudgetUsd === null ? '' : String(s.aiBudget.monthlyBudgetUsd))
  })

  test('the support contacts save for real from the save bar: the tab is marked until saved, "@" dropped, kept on reload, one audit entry per changed value', async ({ page }) => {
    const admin = await openSettings(page, 'settings-support')
    const before = await readSettings(page)
    const email = `help-${Date.now().toString(36)}@example.test`
    try {
      await show(page, 'Qo‘llab-quvvatlash')
      await box(page, 'Qo‘llab-quvvatlash', 'E-mail').fill(email)
      await box(page, 'Qo‘llab-quvvatlash', 'Telegram').fill('  @lookly_help ')
      await box(page, 'Qo‘llab-quvvatlash', 'Savol-javob havolasi').fill('https://lookly.uz/savollar')
      await expect(bar(page).getByRole('status')).toHaveText('3 ta o‘zgarish saqlanmagan')
      await expect(tab(page, 'Qo‘llab-quvvatlash')).toHaveAccessibleName(/saqlanmagan o‘zgarish bor/)
      await expect(tab(page, 'Mobil ilova')).not.toHaveAccessibleName(/saqlanmagan/)
      const sent = page.waitForRequest((r) => isPut(r, 'support'))
      await saveAll(page).click()
      // the page sends each value trimmed (a plain text box keeps the spaces typed); the server drops the "@"
      expect((await sent).postDataJSON()).toEqual({ email, telegram: '@lookly_help', faqUrl: 'https://lookly.uz/savollar' })
      await expect(bar(page).getByRole('status')).toHaveText('Saqlandi')
      await expect(saveAll(page)).toBeDisabled()
      await expect(bar(page).getByRole('button', { name: 'Bekor qilish' })).toHaveCount(0)
      await expect(box(page, 'Qo‘llab-quvvatlash', 'Telegram')).toHaveValue('lookly_help')
      await expect(tab(page, 'Qo‘llab-quvvatlash')).not.toHaveAccessibleName(/saqlanmagan/)

      // the address keeps the tab: the reload opens it again
      await page.reload()
      await expect(tab(page, 'Qo‘llab-quvvatlash')).toHaveAttribute('aria-selected', 'true')
      await expect(box(page, 'Qo‘llab-quvvatlash', 'E-mail')).toHaveValue(email)
      await expect(box(page, 'Qo‘llab-quvvatlash', 'Telegram')).toHaveValue('lookly_help')
      await expect(bar(page).getByRole('status')).toHaveText('Hozircha o‘zgarish yo‘q')

      // the audit log has this admin's change of the e-mail: from the old value to the new one
      const all = (await (await page.request.get('/api/admin/v1/audit?action=setting.changed')).json()) as AuditList
      const id = all.admins.find((a) => a.email === admin.email)!.id
      const mine = (await (await page.request.get(`/api/admin/v1/audit?action=setting.changed&admin=${id}`)).json()) as AuditList
      expect(mine.entries.find((e) => e.target?.id === 'support.email')?.details).toEqual({ old: before.support.email, new: email })
      expect(mine.entries.find((e) => e.target?.id === 'support.telegram')?.details.new).toBe('lookly_help')
    } finally {
      const back = await page.request.put('/api/admin/v1/settings/support', { data: before.support })
      expect(back.status()).toBe(200)
    }
  })

  test('refusals from three tabs: the first refused tab is shown, each reason is in its own tab, nothing is kept; editing hides a reason, "Bekor qilish" drops every edit', async ({ page }) => {
    await openSettings(page, 'settings-refused')
    const before = await readSettings(page)
    await show(page, 'Qo‘llab-quvvatlash')
    await box(page, 'Qo‘llab-quvvatlash', 'Telegram').fill('ab')
    await show(page, 'Mobil ilova')
    await box(page, 'Android', 'Do‘kon havolasi').fill('https://example.com/lookly')
    await show(page, 'AI byudjeti')
    await box(page, 'AI byudjeti', 'Oylik byudjet (dollar)').fill('0')
    await expect(bar(page).getByRole('status')).toHaveText('3 ta o‘zgarish saqlanmagan')
    await saveAll(page).click()

    // the store link is tried first (PART_ORDER), so its tab is the one shown
    await expect(tab(page, 'Mobil ilova')).toHaveAttribute('aria-selected', 'true')
    // the store links are one save; its reason is in the card of the link the server names
    await expect(region(page, 'Android').getByRole('alert')).toHaveText('Faqat Google Play havolasi qabul qilinadi (https://play.google.com/...)')
    await expect(panel(page).getByRole('alert')).toHaveCount(1)
    // nothing was taken, so the bar does not say "some"
    await expect(bar(page).getByRole('status')).toHaveText('O‘zgarishlar saqlanmadi: sababi o‘z joyida yozilgan')
    await expect(box(page, 'Android', 'Do‘kon havolasi')).toHaveValue('https://example.com/lookly')
    await show(page, 'Qo‘llab-quvvatlash')
    await expect(panel(page).getByRole('alert')).toHaveText('Telegram nomi 5–32 ta lotin harfi, raqam yoki _ dan iborat bo‘lsin')
    await expect(box(page, 'Qo‘llab-quvvatlash', 'Telegram')).toHaveValue('ab')
    await show(page, 'AI byudjeti')
    await expect(panel(page).getByRole('alert')).toHaveText(BUDGET_INVALID)
    await expect(box(page, 'AI byudjeti', 'Oylik byudjet (dollar)')).toHaveValue('0')
    await expect(box(page, 'AI byudjeti', 'Oylik byudjet (dollar)')).toHaveAttribute('aria-invalid', 'true')
    for (const name of ['Mobil ilova', 'Qo‘llab-quvvatlash', 'AI byudjeti']) await expect(tab(page, name)).toHaveAccessibleName(/saqlanmagan o‘zgarish bor/)
    const after = await readSettings(page)
    expect([after.support, after.aiBudget]).toEqual([before.support, before.aiBudget])

    // editing the box again hides its reason; the bar counts the edits again
    await box(page, 'AI byudjeti', 'Oylik byudjet (dollar)').fill('7')
    await expect(panel(page).getByRole('alert')).toHaveCount(0)
    await expect(box(page, 'AI byudjeti', 'Oylik byudjet (dollar)')).not.toHaveAttribute('aria-invalid', 'true')
    await expect(bar(page).getByRole('status')).toHaveText('3 ta o‘zgarish saqlanmagan')

    await bar(page).getByRole('button', { name: 'Bekor qilish' }).click()
    await expect(bar(page).getByRole('status')).toHaveText('Hozircha o‘zgarish yo‘q')
    await expect(box(page, 'AI byudjeti', 'Oylik byudjet (dollar)')).toHaveValue(before.aiBudget.monthlyBudgetUsd === null ? '' : String(before.aiBudget.monthlyBudgetUsd))
    await show(page, 'Qo‘llab-quvvatlash')
    await expect(box(page, 'Qo‘llab-quvvatlash', 'Telegram')).toHaveValue(before.support.telegram ?? '')
    await expect(panel(page).getByRole('alert')).toHaveCount(0)
  })

  test('store links and the budget: what is sent, empty sent as null; a budget that is no whole number stops the whole save', async ({ page }) => {
    await openSettings(page, 'settings-mocked')
    const now: Settings = { ...(await readSettings(page)) }
    const puts: Request[] = []
    await page.route('**/api/admin/v1/settings/*', async (route) => {
      const r = route.request()
      puts.push(r)
      const body = r.postDataJSON() as Record<string, unknown>
      if (isPut(r, 'stores')) now.stores = body as Settings['stores']
      if (isPut(r, 'ai-budget')) now.aiBudget = body as Settings['aiBudget']
      await route.fulfill({ json: now, headers })
    })

    // the two platforms' links are one save (PUT /settings/stores)
    await show(page, 'Mobil ilova')
    await box(page, 'Android', 'Do‘kon havolasi').fill(GOOGLE_PLAY)
    await box(page, 'iOS', 'Do‘kon havolasi').fill(APP_STORE)
    await expect(bar(page).getByRole('status')).toHaveText('2 ta o‘zgarish saqlanmagan')
    await saveAll(page).click()
    await expect(bar(page).getByRole('status')).toHaveText('Saqlandi')
    expect(puts.map((r) => [new URL(r.url()).pathname, r.postDataJSON()])).toEqual([['/api/admin/v1/settings/stores', { googlePlay: GOOGLE_PLAY, appStore: APP_STORE }]])
    await box(page, 'iOS', 'Do‘kon havolasi').fill('   ')
    await saveAll(page).click()
    await expect(bar(page).getByRole('status')).toHaveText('Saqlandi')
    expect(puts.at(-1)!.postDataJSON()).toEqual({ googlePlay: GOOGLE_PLAY, appStore: null })
    await expect(box(page, 'iOS', 'Do‘kon havolasi')).toHaveValue('')

    // While a save is on its way the boxes are locked: nothing typed then could be lost when the answer comes.
    let answer!: () => void
    const answered = new Promise<void>((resolve) => (answer = resolve))
    await page.route('**/api/admin/v1/settings/stores', async (route) => {
      await answered
      await route.fallback()
    })
    await box(page, 'iOS', 'Do‘kon havolasi').fill(APP_STORE)
    await saveAll(page).click()
    await expect(bar(page).getByRole('button', { name: 'Saqlanmoqda…' })).toBeDisabled()
    await expect(box(page, 'iOS', 'Do‘kon havolasi')).toBeDisabled()
    await expect(box(page, 'Android', 'Do‘kon havolasi')).toBeDisabled()
    answer()
    await expect(bar(page).getByRole('status')).toHaveText('Saqlandi')
    await expect(box(page, 'iOS', 'Do‘kon havolasi')).toBeEnabled()
    await expect(box(page, 'iOS', 'Do‘kon havolasi')).toHaveValue(APP_STORE)
    await page.unroute('**/api/admin/v1/settings/stores')

    // a budget the page cannot read holds every part of the save, the support contact edited beside it too
    puts.length = 0
    await show(page, 'Qo‘llab-quvvatlash')
    await box(page, 'Qo‘llab-quvvatlash', 'E-mail').fill('held@example.test')
    await show(page, 'AI byudjeti')
    const budget = box(page, 'AI byudjeti', 'Oylik byudjet (dollar)')
    for (const typed of ['12.5', '50$', '-3']) {
      await show(page, 'Qo‘llab-quvvatlash')
      await show(page, 'AI byudjeti')
      await budget.fill(typed)
      await show(page, 'Qo‘llab-quvvatlash')
      await saveAll(page).click()
      await expect(tab(page, 'AI byudjeti')).toHaveAttribute('aria-selected', 'true')
      await expect(panel(page).getByRole('alert')).toHaveText(BUDGET_INVALID)
    }
    expect(puts).toEqual([])
    await bar(page).getByRole('button', { name: 'Bekor qilish' }).click()

    // one part taken and one refused: the bar says "some"
    await page.route('**/api/admin/v1/settings/ai-budget', (route) =>
      route.fulfill({ status: 400, json: { error: BUDGET_INVALID, code: 'VALIDATION_ERROR', requestId: 'req-e2e' }, headers }),
    )
    await show(page, 'Qo‘llab-quvvatlash')
    await box(page, 'Qo‘llab-quvvatlash', 'E-mail').fill('mixed@example.test')
    await show(page, 'AI byudjeti')
    await budget.fill('5')
    await saveAll(page).click()
    await expect(bar(page).getByRole('status')).toHaveText('Ba’zi o‘zgarishlar saqlanmadi: sababi o‘z joyida yozilgan')
    await expect(panel(page).getByRole('alert')).toHaveText(BUDGET_INVALID)
    expect(puts.map((r) => new URL(r.url()).pathname)).toEqual(['/api/admin/v1/settings/support'])
    await page.unroute('**/api/admin/v1/settings/ai-budget')
    await bar(page).getByRole('button', { name: 'Bekor qilish' }).click()
    puts.length = 0

    await budget.fill('1 500')
    await saveAll(page).click()
    await expect(bar(page).getByRole('status')).toHaveText('Saqlandi')
    expect(puts.map((r) => [new URL(r.url()).pathname, r.postDataJSON()])).toEqual([['/api/admin/v1/settings/ai-budget', { monthlyBudgetUsd: 1500 }]])
    await expect(budget).toHaveValue('1500')
    await budget.fill('')
    await saveAll(page).click()
    await expect(bar(page).getByRole('status')).toHaveText('Saqlandi')
    expect(puts.at(-1)!.postDataJSON()).toEqual({ monthlyBudgetUsd: null })
  })

  test('leaving with unsaved edits asks first: "no" stays with the edits kept, "yes" leaves', async ({ page }) => {
    await openSettings(page, 'settings-leave')
    await show(page, 'Qo‘llab-quvvatlash')
    await box(page, 'Qo‘llab-quvvatlash', 'E-mail').fill('leave@example.test')
    const asked: string[] = []
    page.once('dialog', (d) => {
      asked.push(d.message())
      void d.dismiss()
    })
    await page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Tizim holati' }).click()
    await expect.poll(() => asked).toEqual(['Saqlanmagan o‘zgarishlar bor. Sahifadan chiqsangiz, ular yo‘qoladi. Chiqasizmi?'])
    await expect(page).toHaveURL(/\/admin\/settings#support$/)
    await expect(box(page, 'Qo‘llab-quvvatlash', 'E-mail')).toHaveValue('leave@example.test')

    // the top bar's search and "Chiqish" ask too; "no" keeps the page, signed in
    for (const leave of [
      () => page.getByRole('search').getByRole('searchbox').fill('someone@example.test').then(() => page.getByRole('search').getByRole('searchbox').press('Enter')),
      () => page.getByRole('button', { name: 'Chiqish' }).click(),
    ]) {
      asked.length = 0
      page.once('dialog', (d) => {
        asked.push(d.message())
        void d.dismiss()
      })
      await leave()
      await expect.poll(() => asked).toEqual(['Saqlanmagan o‘zgarishlar bor. Sahifadan chiqsangiz, ular yo‘qoladi. Chiqasizmi?'])
      await expect(page).toHaveURL(/\/admin\/settings#support$/)
      await expect(box(page, 'Qo‘llab-quvvatlash', 'E-mail')).toHaveValue('leave@example.test')
    }
    expect((await page.request.get('/api/admin/v1/me')).status()).toBe(200)

    // moving between the tabs never asks
    await show(page, 'AI byudjeti')
    await show(page, 'Qo‘llab-quvvatlash')
    page.once('dialog', (d) => void d.accept())
    await page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Tizim holati' }).click()
    await expect(page).toHaveURL(/\/admin\/status$/)

    // once off the page, nothing is held: the search goes without asking
    page.on('dialog', (d) => {
      asked.push(`unexpected: ${d.message()}`)
      void d.dismiss()
    })
    asked.length = 0
    await page.getByRole('search').getByRole('searchbox').fill('someone@example.test')
    await page.getByRole('search').getByRole('searchbox').press('Enter')
    await expect(page).toHaveURL(/\/admin\/users\?search=/)
    expect(asked).toEqual([])
  })

  test('a reload with unsaved edits asks first ("no" keeps the page); saved, it does not', async ({ page }) => {
    await openSettings(page, 'settings-reload')
    await show(page, 'Qo‘llab-quvvatlash')
    await box(page, 'Qo‘llab-quvvatlash', 'E-mail').fill('reload@example.test')
    const asked: string[] = []
    page.once('dialog', (d) => {
      asked.push(d.type())
      void d.dismiss()
    })
    await page.evaluate(() => window.location.reload())
    await expect.poll(() => asked).toEqual(['beforeunload'])
    await expect(box(page, 'Qo‘llab-quvvatlash', 'E-mail')).toHaveValue('reload@example.test')
    await bar(page).getByRole('button', { name: 'Bekor qilish' }).click()
    await page.reload()
    await expect(tab(page, 'Qo‘llab-quvvatlash')).toHaveAttribute('aria-selected', 'true')
    await expect(box(page, 'Qo‘llab-quvvatlash', 'E-mail')).not.toHaveValue('reload@example.test')
    expect(asked).toEqual(['beforeunload'])
  })

  test('an Admin sees the values, "Belgilanmagan" for one not set, and no box, switch or "Saqlash"; a long link stays inside the page', async ({ page }) => {
    await page.route('**/api/admin/v1/me', async (route) => {
      const real = (await (await route.fetch()).json()) as { admin: Record<string, unknown> }
      await route.fulfill({ json: { admin: { ...real.admin, role: 'admin' } }, headers })
    })
    await page.route('**/api/admin/v1/settings', (route) =>
      route.fulfill({
        json: {
          support: { email: 'help@lookly.uz', telegram: 'lookly_help', faqUrl: null },
          stores: { googlePlay: LONG_LINK, appStore: null },
          aiBudget: { monthlyBudgetUsd: 1500 },
          ...POLICY_UNSET,
          mobileApp: { ...POLICY_UNSET.mobileApp, android: { ...POLICY_UNSET.mobileApp.android, storeUrl: LONG_LINK, storeUrlMatchesApp: true } },
        },
        headers,
      }),
    )
    await openSettings(page, 'settings-admin')
    for (const name of TABS) {
      await show(page, name)
      await expect(page.getByRole('main').getByRole('button', { name: 'Saqlash' })).toHaveCount(0)
      await expect(page.getByRole('main').getByRole('textbox')).toHaveCount(0)
      await expect(page.getByRole('main').getByRole('switch')).toHaveCount(0)
      await expect(page.getByRole('main').getByRole('combobox')).toHaveCount(0)
    }
    await show(page, 'Qo‘llab-quvvatlash')
    await expect(region(page, 'Qo‘llab-quvvatlash').getByRole('definition')).toHaveText(['help@lookly.uz', '@lookly_help', 'Belgilanmagan'])
    await show(page, 'AI byudjeti')
    await expect(region(page, 'AI byudjeti').getByRole('definition')).toHaveText(['$1 500,00'])
    await show(page, 'Mobil ilova')
    await expect(region(page, 'Android').getByRole('definition')).toHaveText(['Chiqarilmagan', LONG_LINK, 'O‘chirilgan'])
    await expect(region(page, 'iOS').getByRole('definition')).toHaveText(['Chiqarilmagan', 'Belgilanmagan', 'O‘chirilgan'])
    await expect(bar(page)).toHaveCount(0)
    for (const width of [1280, 390]) {
      await page.setViewportSize({ width, height: 900 })
      expect(await page.evaluate(() => document.documentElement.scrollWidth), `width ${width}`).toBeLessThanOrEqual(width)
    }
    await settled(page)
    expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations).toEqual([])
  })

  test('"Byudjet belgilanmagan" on the dashboard opens the budget tab; the old card addresses open the tab that holds them', async ({ page }) => {
    await page.route('**/api/admin/v1/dashboard*', async (route) => {
      const real = (await (await route.fetch()).json()) as { budget: Record<string, unknown> }
      await route.fulfill({ json: { ...real, budget: { ...real.budget, budgetUsd: null, share: null } }, headers })
    })
    await signedInSuperAdmin(page, 'settings-link')
    await page.setViewportSize({ width: 768, height: 600 })
    await page.getByRole('link', { name: 'Tizim sozlamalarida' }).click()
    await expect(page).toHaveURL(/\/admin\/settings#ai-budget$/)
    await expect(tab(page, 'AI byudjeti')).toHaveAttribute('aria-selected', 'true')
    await expect(region(page, 'AI byudjeti')).toBeInViewport()

    for (const [hash, name] of [['stores', 'Mobil ilova'], ['features', 'Tezkor boshqaruv'], ['maintenance', 'Tezkor boshqaruv'], ['support', 'Qo‘llab-quvvatlash']] as const) {
      await page.goto(`/admin/settings#${hash}`)
      await expect(tab(page, name), hash).toHaveAttribute('aria-selected', 'true')
    }
  })

  test('a failed answer offers "Qayta urinish"; the retry shows the page', async ({ page }) => {
    let fail = true
    await page.route('**/api/admin/v1/settings', async (route) => {
      if (fail) {
        fail = false
        return route.fulfill({ status: 500, json: { error: 'Serverda xatolik yuz berdi. Keyinroq qayta urinib ko‘ring.', code: 'INTERNAL', requestId: 'req-e2e' } })
      }
      return route.fallback()
    })
    await signedInSuperAdmin(page, 'settings-fail')
    await page.goto('/admin/settings')
    await expect(page.getByRole('main').getByRole('alert')).toContainText('Ma’lumotlarni yuklab bo‘lmadi')
    await page.getByRole('button', { name: 'Qayta urinish' }).click()
    await expect(region(page, 'Texnik tanaffus')).toBeVisible()
  })

  test('nothing runs past the page at 1440, 1280, 768 and 390 px, on every tab; no axe violations, with a refusal and the save bar shown', async ({ page }) => {
    await openSettings(page, 'settings-widths')
    await show(page, 'AI byudjeti')
    await box(page, 'AI byudjeti', 'Oylik byudjet (dollar)').fill('12.5')
    await saveAll(page).click()
    await expect(panel(page).getByRole('alert')).toBeVisible()
    for (const width of [1440, 1280, 768, 390]) {
      await page.setViewportSize({ width, height: 900 })
      for (const name of TABS) {
        await show(page, name)
        await expect(bar(page)).toBeVisible()
        await settled(page)
        expect(await page.evaluate(() => document.documentElement.scrollWidth), `${name} at ${width}`).toBeLessThanOrEqual(width)
        expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations, `axe: ${name} at ${width}`).toEqual([])
      }
    }
  })
})
