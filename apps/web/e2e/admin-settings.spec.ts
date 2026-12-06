import AxeBuilder from '@axe-core/playwright'
import type { Page, Request } from '@playwright/test'
import { expect, test } from './fixtures'
import { signedInSuperAdmin, type TestAdmin } from './admin-helpers'
import { POLICY_UNSET, type PolicyParts } from './admin-app-policy-data'

// Tizim sozlamalari (docs/plan/B8.md: Page map, stories 22 and 23): a Super Admin saves each group, an Admin only reads.
// The store links and the AI budget are shared by the landing and the dashboard specs running beside this one, so their
// saves are answered here; the support contacts are saved for real and put back.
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
const isPut = (r: Request, group: string) => r.method() === 'PUT' && new URL(r.url()).pathname === `/api/admin/v1/settings/${group}`

const region = (page: Page, name: string) => page.getByRole('main').getByRole('region', { name, exact: true })
const box = (page: Page, group: string, label: string) => region(page, group).getByLabel(label, { exact: true })
const save = (page: Page, group: string) => region(page, group).getByRole('button', { name: 'Saqlash' })

async function readSettings(page: Page): Promise<Settings> {
  const res = await page.request.get('/api/admin/v1/settings')
  expect(res.status()).toBe(200)
  return (await res.json()) as Settings
}

/** Answers every settings request with `settings` (the saves too, unless `onPut` answers them). */
async function serveSettings(page: Page, settings: Settings) {
  await page.route('**/api/admin/v1/settings', (route) => route.fulfill({ json: settings, headers }))
}

async function openSettings(page: Page, label: string): Promise<TestAdmin> {
  const admin = await signedInSuperAdmin(page, label)
  await page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Tizim sozlamalari' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Tizim sozlamalari' })).toBeVisible()
  await expect(region(page, 'Qo‘llab-quvvatlash')).toBeVisible()
  return admin
}

test.describe('admin settings', () => {
  test.afterEach(async ({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }))

  test('the menu in the order of B8.md (with P1’s Analitika and Xatoliklar), Adminlar last for a Super Admin; the page holds the three groups with the saved values', async ({ page }) => {
    await openSettings(page, 'settings-menu')
    const menu = page.getByRole('navigation', { name: 'Asosiy menyu' })
    await expect(menu.getByRole('link', { name: 'Tizim sozlamalari' })).toHaveAttribute('aria-current', 'page')
    const items = (await menu.getByRole('listitem').allTextContents()).map((i) => i.replace('Tez kunda', '').trim())
    expect(items).toEqual(['Boshqaruv paneli', 'Analitika', 'Foydalanuvchilar', 'Garderob statistikasi', 'Obrazlar statistikasi', 'AI markazi', 'Xatoliklar', 'Obuna va to‘lovlar', 'Tizim sozlamalari', 'Tizim holati', 'Audit jurnali', 'Adminlar'])

    const s = await readSettings(page)
    await expect(box(page, 'Qo‘llab-quvvatlash', 'E-mail')).toHaveValue(s.support.email ?? '')
    await expect(box(page, 'Qo‘llab-quvvatlash', 'Telegram')).toHaveValue(s.support.telegram ?? '')
    await expect(box(page, 'Qo‘llab-quvvatlash', 'Savol-javob havolasi')).toHaveValue(s.support.faqUrl ?? '')
    // (the store links are not compared: the landing spec beside this one changes them)
    await expect(box(page, 'Landing sahifa', 'Google Play havolasi')).toBeEditable()
    await expect(box(page, 'Landing sahifa', 'App Store havolasi')).toBeEditable()
    await expect(box(page, 'AI byudjeti', 'Oylik byudjet (dollar)')).toHaveValue(s.aiBudget.monthlyBudgetUsd === null ? '' : String(s.aiBudget.monthlyBudgetUsd))
  })

  test('the support contacts save for real: "Saqlandi", "@" dropped, kept on reload, one audit entry per changed value', async ({ page }) => {
    const admin = await openSettings(page, 'settings-support')
    const before = await readSettings(page)
    const email = `help-${Date.now().toString(36)}@example.test`
    try {
      await box(page, 'Qo‘llab-quvvatlash', 'E-mail').fill(email)
      await box(page, 'Qo‘llab-quvvatlash', 'Telegram').fill('  @lookly_help ')
      await box(page, 'Qo‘llab-quvvatlash', 'Savol-javob havolasi').fill('https://lookly.uz/savollar')
      const sent = page.waitForRequest((r) => isPut(r, 'support'))
      await save(page, 'Qo‘llab-quvvatlash').click()
      // the page sends each value trimmed (a plain text box keeps the spaces typed); the server drops the "@"
      expect((await sent).postDataJSON()).toEqual({ email, telegram: '@lookly_help', faqUrl: 'https://lookly.uz/savollar' })
      await expect(region(page, 'Qo‘llab-quvvatlash').getByRole('status')).toHaveText('Saqlandi')
      await expect(box(page, 'Qo‘llab-quvvatlash', 'Telegram')).toHaveValue('lookly_help')

      await page.reload()
      await expect(box(page, 'Qo‘llab-quvvatlash', 'E-mail')).toHaveValue(email)
      await expect(box(page, 'Qo‘llab-quvvatlash', 'Telegram')).toHaveValue('lookly_help')
      await expect(region(page, 'Qo‘llab-quvvatlash').getByRole('status')).toHaveCount(0)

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

  test('the server’s refusal is shown and nothing is kept; editing again hides it', async ({ page }) => {
    await openSettings(page, 'settings-refused')
    const before = await readSettings(page)
    await box(page, 'Qo‘llab-quvvatlash', 'Telegram').fill('ab')
    await save(page, 'Qo‘llab-quvvatlash').click()
    await expect(region(page, 'Qo‘llab-quvvatlash').getByRole('alert')).toHaveText('Telegram nomi 5–32 ta lotin harfi, raqam yoki _ dan iborat bo‘lsin')
    await box(page, 'Landing sahifa', 'Google Play havolasi').fill('https://example.com/lookly')
    await save(page, 'Landing sahifa').click()
    await expect(region(page, 'Landing sahifa').getByRole('alert')).toHaveText('Faqat Google Play havolasi qabul qilinadi (https://play.google.com/...)')
    await box(page, 'AI byudjeti', 'Oylik byudjet (dollar)').fill('0')
    await save(page, 'AI byudjeti').click()
    await expect(region(page, 'AI byudjeti').getByRole('alert')).toHaveText('Byudjet 1 dan 100 000 gacha butun son (dollar) bo‘lsin')
    // the boxes keep what was typed, the single budget box is marked, and nothing says "Saqlandi"
    await expect(box(page, 'Qo‘llab-quvvatlash', 'Telegram')).toHaveValue('ab')
    await expect(box(page, 'Landing sahifa', 'Google Play havolasi')).toHaveValue('https://example.com/lookly')
    await expect(box(page, 'AI byudjeti', 'Oylik byudjet (dollar)')).toHaveValue('0')
    await expect(box(page, 'AI byudjeti', 'Oylik byudjet (dollar)')).toHaveAttribute('aria-invalid', 'true')
    await expect(page.getByRole('main').getByRole('status')).toHaveCount(0)
    const after = await readSettings(page)
    expect([after.support, after.aiBudget]).toEqual([before.support, before.aiBudget])

    await box(page, 'Qo‘llab-quvvatlash', 'Telegram').fill('abcde')
    await expect(region(page, 'Qo‘llab-quvvatlash').getByRole('alert')).toHaveCount(0)
  })

  test('store links and the budget: what is sent, empty sent as null; a budget that is no whole number is not sent', async ({ page }) => {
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

    await box(page, 'Landing sahifa', 'Google Play havolasi').fill(GOOGLE_PLAY)
    await box(page, 'Landing sahifa', 'App Store havolasi').fill(APP_STORE)
    await save(page, 'Landing sahifa').click()
    await expect(region(page, 'Landing sahifa').getByRole('status')).toHaveText('Saqlandi')
    expect(puts.at(-1)!.postDataJSON()).toEqual({ googlePlay: GOOGLE_PLAY, appStore: APP_STORE })
    await box(page, 'Landing sahifa', 'App Store havolasi').fill('   ')
    await save(page, 'Landing sahifa').click()
    await expect(region(page, 'Landing sahifa').getByRole('status')).toHaveText('Saqlandi')
    expect(puts.at(-1)!.postDataJSON()).toEqual({ googlePlay: GOOGLE_PLAY, appStore: null })

    const budget = box(page, 'AI byudjeti', 'Oylik byudjet (dollar)')
    for (const typed of ['12.5', '50$', '-3']) {
      await budget.fill(typed)
      await save(page, 'AI byudjeti').click()
      await expect(region(page, 'AI byudjeti').getByRole('alert')).toHaveText('Byudjet 1 dan 100 000 gacha butun son (dollar) bo‘lsin')
    }
    expect(puts.filter((r) => isPut(r, 'ai-budget'))).toEqual([])
    await budget.fill('1 500')
    await save(page, 'AI byudjeti').click()
    await expect(region(page, 'AI byudjeti').getByRole('status')).toHaveText('Saqlandi')
    expect(puts.at(-1)!.postDataJSON()).toEqual({ monthlyBudgetUsd: 1500 })
    await expect(budget).toHaveValue('1500')
    await budget.fill('')
    await save(page, 'AI byudjeti').click()
    await expect(region(page, 'AI byudjeti').getByRole('status')).toHaveText('Saqlandi')
    expect(puts.at(-1)!.postDataJSON()).toEqual({ monthlyBudgetUsd: null })
  })

  test('an Admin sees the values, "Belgilanmagan" for one not set, and no "Saqlash"; a long link stays inside the page', async ({ page }) => {
    await page.route('**/api/admin/v1/me', async (route) => {
      const real = (await (await route.fetch()).json()) as { admin: Record<string, unknown> }
      await route.fulfill({ json: { admin: { ...real.admin, role: 'admin' } }, headers })
    })
    await serveSettings(page, {
      support: { email: 'help@lookly.uz', telegram: 'lookly_help', faqUrl: null },
      stores: { googlePlay: LONG_LINK, appStore: null },
      aiBudget: { monthlyBudgetUsd: 1500 },
      ...POLICY_UNSET,
    })
    await openSettings(page, 'settings-admin')
    await expect(page.getByRole('button', { name: 'Saqlash' })).toHaveCount(0)
    await expect(page.getByRole('main').getByRole('textbox')).toHaveCount(0)
    await expect(region(page, 'Qo‘llab-quvvatlash').getByRole('definition')).toHaveText(['help@lookly.uz', '@lookly_help', 'Belgilanmagan'])
    await expect(region(page, 'Landing sahifa').getByRole('definition')).toHaveText([LONG_LINK, 'Belgilanmagan'])
    await expect(region(page, 'AI byudjeti').getByRole('definition')).toHaveText(['$1 500,00'])
    for (const width of [1280, 390]) {
      await page.setViewportSize({ width, height: 900 })
      expect(await page.evaluate(() => document.documentElement.scrollWidth), `width ${width}`).toBeLessThanOrEqual(width)
    }
    expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations).toEqual([])
  })

  test('"Byudjet belgilanmagan" on the dashboard links to the budget here', async ({ page }) => {
    await page.route('**/api/admin/v1/dashboard*', async (route) => {
      const real = (await (await route.fetch()).json()) as { budget: Record<string, unknown> }
      await route.fulfill({ json: { ...real, budget: { ...real.budget, budgetUsd: null, share: null } }, headers })
    })
    await signedInSuperAdmin(page, 'settings-link')
    // one column, so the budget (the third group) is below the fold until the link brings it up
    await page.setViewportSize({ width: 768, height: 600 })
    await page.getByRole('link', { name: 'Tizim sozlamalarida' }).click()
    await expect(page).toHaveURL(/\/admin\/settings#ai-budget$/)
    await expect(region(page, 'AI byudjeti')).toBeInViewport()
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
    await expect(region(page, 'Qo‘llab-quvvatlash')).toBeVisible()
  })

  test('nothing runs past the page at 1440, 1280, 768 and 390 px; no axe violations, for a Super Admin with a message shown', async ({ page }) => {
    await openSettings(page, 'settings-widths')
    await box(page, 'AI byudjeti', 'Oylik byudjet (dollar)').fill('12.5')
    await save(page, 'AI byudjeti').click()
    await expect(region(page, 'AI byudjeti').getByRole('alert')).toBeVisible()
    for (const width of [1440, 1280, 768, 390]) {
      await page.setViewportSize({ width, height: 900 })
      expect(await page.evaluate(() => document.documentElement.scrollWidth), `width ${width}`).toBeLessThanOrEqual(width)
      expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations, `axe at ${width}`).toEqual([])
    }
  })
})
