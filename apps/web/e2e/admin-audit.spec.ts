import AxeBuilder from '@axe-core/playwright'
import type { Page, Request } from '@playwright/test'
import { expect, test } from './fixtures'
import { signedInSuperAdmin, type TestAdmin } from './admin-helpers'

// Audit jurnali (docs/plan/B8.md: Page map, B8.7b): the filters, 50 rows a page newest first, each row as the API gives it.
type Entry = {
  id: number
  at: string
  actor: { kind: 'admin' | 'command' | 'server' | 'unknown'; id: string | null; name: string | null; email: string }
  action: string
  target: { type: 'user' | 'admin' | 'setting'; id: string | null; label: string | null } | null
  details: Record<string, unknown>
  ip: string | null
}
type AuditList = { entries: Entry[]; page: number; pageSize: 50; total: number; admins: { id: string; name: string; email: string }[] }

const isAudit = (url: string) => new URL(url).pathname === '/api/admin/v1/audit'
const params = (r: Request) => Object.fromEntries(new URL(r.url()).searchParams)
const headers = { 'cache-control': 'no-store' }

/** One row of each kind of maker and target, worked out by hand (Tashkent is UTC+5). */
const ROWS: Entry[] = [
  {
    id: 9,
    at: '2026-12-05T09:15:00Z',
    actor: { kind: 'admin', id: 'a1', name: 'Dilnoza', email: 'dilnoza@example.test' },
    action: 'user.blocked',
    target: { type: 'user', id: 'u42', label: 'aziz@example.test' },
    details: { reason: 'spam', note: 'Reklama', sessionsEnded: 2 },
    ip: '203.0.113.7',
  },
  {
    id: 8,
    at: '2026-12-05T08:00:00Z',
    actor: { kind: 'admin', id: 'a1', name: 'Dilnoza', email: 'dilnoza@example.test' },
    action: 'setting.changed',
    target: { type: 'setting', id: 'ai.monthlyBudgetUsd', label: 'ai.monthlyBudgetUsd' },
    details: { old: null, new: '50' },
    ip: '203.0.113.7',
  },
  {
    id: 7,
    at: '2026-12-04T19:30:00Z',
    actor: { kind: 'command', id: null, name: null, email: 'server command' },
    action: 'admin.created_by_command',
    target: { type: 'admin', id: 'a1', label: 'dilnoza@example.test' },
    details: { role: 'super_admin' },
    ip: null,
  },
  {
    id: 6,
    at: '2026-12-04T05:00:00Z',
    actor: { kind: 'server', id: null, name: null, email: 'server' },
    action: 'ai.budget_warning_sent',
    target: { type: 'admin', id: 'a1', label: 'dilnoza@example.test' },
    details: { month: '2026-12', threshold: 70, costUsd: 35.5, budgetUsd: 50 },
    ip: null,
  },
  {
    id: 5,
    at: '2026-12-03T22:10:00Z',
    actor: { kind: 'unknown', id: null, name: null, email: 'guess@example.test' },
    action: 'admin.sign_in_failed',
    target: null,
    details: { reason: 'unknown_or_disabled' },
    ip: '198.51.100.4',
  },
  {
    id: 4,
    at: '2026-12-03T06:00:00Z',
    actor: { kind: 'admin', id: 'a1', name: 'Dilnoza', email: 'dilnoza@example.test' },
    action: 'user.deleted',
    target: { type: 'user', id: 'u77', label: 'gone@example.test' },
    details: {},
    ip: '203.0.113.7',
  },
]

/** Signs a new Super Admin in and waits for the dashboard's own audit request (So‘nggi amallar), so a route installed next serves only the audit page. */
async function onDashboard(page: Page, label: string): Promise<TestAdmin> {
  const admin = await signedInSuperAdmin(page, label)
  await expect(page.getByRole('region', { name: 'So‘nggi amallar' }).getByRole('listitem').first()).toBeVisible()
  return admin
}

/** Every audit request the page makes from now on, by its parameters. */
function auditRequests(page: Page): Record<string, string>[] {
  const seen: Record<string, string>[] = []
  page.on('request', (r) => {
    if (isAudit(r.url())) seen.push(params(r))
  })
  return seen
}

/** Serves `make(params)` for every audit request the page makes after the sign-in. */
async function serve(page: Page, make: (p: Record<string, string>) => Partial<AuditList>) {
  await page.route('**/api/admin/v1/audit*', async (route) => {
    const real = (await (await route.fetch()).json()) as AuditList
    await route.fulfill({ json: { ...real, ...make(params(route.request())) }, headers })
  })
}

const table = (page: Page) => page.getByRole('table', { name: 'Audit jurnali' })
const adminFilter = (page: Page) => page.getByRole('combobox', { name: 'Admin', exact: true })
const periodFilter = (page: Page) => page.getByRole('combobox', { name: 'Davr', exact: true })

test.describe('admin audit log', () => {
  // A route may still be answering when a test ends (the page asks again on each filter): drop it quietly.
  test.afterEach(async ({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }))

  test('the real log: "Hammasini ko‘rish" on the dashboard opens it; the admin’s own newest row is the sign-in just made, by name', async ({ page }) => {
    const admin = await onDashboard(page, 'audit-real')
    await page.getByRole('region', { name: 'So‘nggi amallar' }).getByRole('link', { name: 'Hammasini ko‘rish' }).click()
    await expect(page).toHaveURL(/\/admin\/audit$/)
    await expect(page.getByRole('heading', { level: 1, name: 'Audit jurnali' })).toBeVisible()
    await expect(page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Audit jurnali' })).toHaveAttribute('aria-current', 'page')
    await expect(table(page).getByRole('columnheader')).toHaveText(['Vaqt', 'Admin', 'Amal', 'Obyekt', 'Tafsilot', 'IP manzil'])
    // the Admin filter names each admin with the e-mail (names repeat; the e-mail is this run's own)
    await adminFilter(page).selectOption({ label: `${admin.name} (${admin.email})` })
    await expect(page).toHaveURL(/[?&]admin=/)
    const first = table(page).locator('tbody tr').first().getByRole('cell')
    await expect(first.nth(1)).toHaveText(admin.name)
    await expect(first.nth(2)).toHaveText('Tizimga kirdi')
  })

  test('an Admin (not a Super Admin) has the menu item and the page', async ({ page }) => {
    await page.route('**/api/admin/v1/me', async (route) => {
      const real = (await (await route.fetch()).json()) as { admin: Record<string, unknown> }
      await route.fulfill({ json: { admin: { ...real.admin, role: 'admin' } }, headers })
    })
    await onDashboard(page, 'audit-admin')
    await page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Audit jurnali' }).click()
    await expect(page.getByRole('heading', { level: 1, name: 'Audit jurnali' })).toBeVisible()
    await expect(table(page).locator('tbody tr').first()).toBeVisible()
  })

  test('each row as the answer gives it: the maker’s kind, the action, the target (a user opens their card, a deleted one is text), the details, the address', async ({ page }) => {
    await onDashboard(page, 'audit-rows')
    await serve(page, () => ({ entries: ROWS, page: 1, total: ROWS.length }))
    await page.goto('/admin/audit')
    const rows = table(page).locator('tbody tr')
    await expect(rows).toHaveCount(6)
    await expect(rows.nth(0).getByRole('cell')).toHaveText([
      '05.12.2026 14:15',
      'Dilnoza',
      'Foydalanuvchi bloklandi',
      'aziz@example.test',
      'Sabab: SpamIzoh: ReklamaTugatilgan seanslar: 2',
      '203.0.113.7',
    ])
    await expect(rows.nth(1).getByRole('cell')).toHaveText(['05.12.2026 13:00', 'Dilnoza', 'Sozlama o‘zgartirildi', 'AI byudjeti', 'belgilanmagan → 50', '203.0.113.7'])
    await expect(rows.nth(2).getByRole('cell')).toHaveText(['05.12.2026 00:30', 'Server buyrug‘i', 'Admin server buyrug‘i bilan yaratildi', 'dilnoza@example.test', 'Rol: Super Admin', '—'])
    await expect(rows.nth(3).getByRole('cell')).toHaveText([
      '04.12.2026 10:00',
      'Server (avtomatik)',
      'AI byudjeti ogohlantirishi yuborildi',
      'dilnoza@example.test',
      'Dekabr: 70% ($35,50 / $50,00)',
      '—',
    ])
    await expect(rows.nth(4).getByRole('cell')).toHaveText(['04.12.2026 03:10', 'guess@example.test (noma’lum)', 'Kirish muvaffaqiyatsiz', '—', 'Bunday faol admin yo‘q', '198.51.100.4'])
    await expect(rows.nth(5).getByRole('cell')).toHaveText(['03.12.2026 11:00', 'Dilnoza', 'Foydalanuvchi hisobi o‘chirildi', 'gone@example.test', '—', '203.0.113.7'])
    await expect(rows.nth(0).getByRole('link', { name: 'aziz@example.test' })).toHaveAttribute('href', '/admin/users/u42')
    await expect(rows.nth(5).getByRole('link')).toHaveCount(0)
    await expect(page.getByRole('navigation', { name: 'Sahifalar' })).toContainText('1–6 / 6')
  })

  test('the filters ask the API and stay in the address; a new filter starts from page 1', async ({ page }) => {
    const admin = await onDashboard(page, 'audit-filters')
    await serve(page, (p) => ({ entries: ROWS.slice(0, 1), page: Number(p.page ?? 1), total: 120 }))
    await page.goto('/admin/audit?page=2')
    await expect(table(page)).toBeVisible()

    const own = page.waitForRequest((r) => isAudit(r.url()) && params(r).admin !== undefined)
    await adminFilter(page).selectOption({ label: `${admin.name} (${admin.email})` })
    const p1 = params(await own)
    expect(p1.page ?? '1').toBe('1')
    await expect(page).toHaveURL(new RegExp(`[?&]admin=${p1.admin}`))

    const action = page.waitForRequest((r) => isAudit(r.url()) && params(r).action === 'user.blocked')
    await page.getByRole('combobox', { name: 'Amal', exact: true }).selectOption({ label: 'Foydalanuvchi bloklandi' })
    expect(params(await action).admin).toBe(p1.admin)

    for (const [label, period] of [
      ['Bugun', 'today'],
      ['30 kun', '30d'],
      ['Hammasi', 'all'],
      ['7 kun', '7d'],
    ]) {
      const asked = page.waitForRequest((r) => isAudit(r.url()) && params(r).period === period)
      await periodFilter(page).selectOption({ label })
      await asked
      // Hammasi is the default, so the address leaves it out
      if (period === 'all') await expect(page).not.toHaveURL(/period=/)
      else await expect(page).toHaveURL(new RegExp(`[?&]period=${period}`))
    }

    const target = page.waitForRequest((r) => isAudit(r.url()) && params(r).target === 'aziz@example.test')
    await page.getByLabel('Obyekt e-maili', { exact: true }).fill(' aziz@example.test ')
    await page.getByRole('button', { name: 'Qidirish' }).click()
    expect(params(await target)).toMatchObject({ action: 'user.blocked', period: '7d', admin: p1.admin })
    await expect(page).toHaveURL(/[?&]target=aziz%40example\.test/)

    // a reload keeps every filter
    const again = page.waitForRequest((r) => isAudit(r.url()))
    await page.reload()
    expect(params(await again)).toMatchObject({ action: 'user.blocked', period: '7d', admin: p1.admin, target: 'aziz@example.test' })
    await expect(page.getByRole('combobox', { name: 'Amal', exact: true })).toHaveValue('user.blocked')

    // paging
    const next = page.waitForRequest((r) => isAudit(r.url()) && params(r).page === '2')
    await page.getByRole('button', { name: 'Keyingi' }).click()
    await next
    await expect(page.getByRole('navigation', { name: 'Sahifalar' })).toContainText('51–51 / 120')
  })

  test('custom dates: both dates, "Gacha" not before "Dan", at most 731 days, none asked for until valid; the range shown stays editable', async ({ page }) => {
    await onDashboard(page, 'audit-dates')
    await serve(page, () => ({ entries: ROWS.slice(0, 2), page: 1, total: 2 }))
    await page.goto('/admin/audit')
    await expect(table(page)).toBeVisible()
    const asked = auditRequests(page)
    await periodFilter(page).selectOption({ label: 'Sanalar oralig‘i' })
    const show = page.getByRole('button', { name: 'Ko‘rsatish' })

    await show.click()
    await expect(page.getByRole('main').getByRole('alert')).toHaveText('Ikkala sanani tanlang')
    await page.getByLabel('Dan', { exact: true }).fill('2026-12-05')
    await page.getByLabel('Gacha', { exact: true }).fill('2026-12-01')
    await show.click()
    await expect(page.getByRole('main').getByRole('alert')).toHaveText('“Gacha” sanasi “Dan” sanasidan oldin bo‘lmasin')
    await page.getByLabel('Dan', { exact: true }).fill('2024-12-01')
    await page.getByLabel('Gacha', { exact: true }).fill('2026-12-03') // 732 days after
    await show.click()
    await expect(page.getByRole('main').getByRole('alert')).toHaveText('Oraliq 731 kundan oshmasin')
    await expect(page.getByLabel('Gacha', { exact: true })).toHaveAttribute('aria-describedby', 'audit-range-error')
    expect(asked.filter((p) => p.period === 'custom')).toEqual([])

    const sent = page.waitForRequest((r) => isAudit(r.url()) && params(r).period === 'custom')
    await page.getByLabel('Gacha', { exact: true }).fill('2026-12-02') // 731 days after
    await show.click()
    expect(params(await sent)).toMatchObject({ period: 'custom', from: '2024-12-01', to: '2026-12-02' })
    await expect(page.getByRole('main').getByRole('alert')).toHaveCount(0)
    await expect(page).toHaveURL(/period=custom/)

    // the applied range keeps its dates on the page and can be changed there
    await expect(periodFilter(page)).toHaveValue('custom')
    await expect(page.getByLabel('Dan', { exact: true })).toHaveValue('2024-12-01')
    await expect(page.getByLabel('Gacha', { exact: true })).toHaveValue('2026-12-02')
    const changed = page.waitForRequest((r) => isAudit(r.url()) && params(r).from === '2026-11-01')
    await page.getByLabel('Dan', { exact: true }).fill('2026-11-01')
    await show.click()
    expect(params(await changed)).toMatchObject({ period: 'custom', from: '2026-11-01', to: '2026-12-02' })
  })

  test('a target shorter than 3 characters is not asked for and says why; values the address should not have are read as the defaults', async ({ page }) => {
    await onDashboard(page, 'audit-address')
    await serve(page, () => ({ entries: ROWS.slice(0, 1), page: 1, total: 1 }))
    const asked = auditRequests(page)
    await page.goto('/admin/audit')
    await expect(table(page)).toBeVisible()
    await page.getByLabel('Obyekt e-maili', { exact: true }).fill('az')
    await page.getByRole('button', { name: 'Qidirish' }).click()
    await expect(page).toHaveURL(/[?&]target=az(&|$)/)
    await expect(page.getByRole('main').getByRole('alert')).toHaveText('E-mail kamida 3 ta belgidan iborat bo‘lsin')
    await expect(page.getByLabel('Obyekt e-maili', { exact: true })).toHaveAttribute('aria-invalid', 'true')
    await expect(table(page)).toHaveCount(0)
    expect(asked.filter((p) => p.target !== undefined)).toEqual([])

    // an unknown action, page 0 and an impossible date: no action, page 1, Hammasi
    const read = page.waitForRequest((r) => isAudit(r.url()))
    await page.goto('/admin/audit?action=bogus&page=0&period=custom&from=2026-02-30&to=2026-03-05')
    expect(params(await read)).toEqual({ period: 'all', page: '1' })
    await expect(table(page)).toBeVisible()
    await expect(page.getByRole('combobox', { name: 'Amal', exact: true })).toHaveValue('')
    await expect(periodFilter(page)).toHaveValue('all')
    await expect(page.getByLabel('Dan', { exact: true })).toHaveCount(0)
  })

  test('no entry: "Yozuvlar topilmadi"; a page past the end offers the last page; a failed answer offers "Qayta urinish"', async ({ page }) => {
    await onDashboard(page, 'audit-empty')
    let fail = true
    await page.route('**/api/admin/v1/audit*', async (route) => {
      const p = params(route.request())
      if (p.action === 'user.deleted' && fail) {
        fail = false
        return route.fulfill({ status: 500, json: { error: 'Serverda xatolik yuz berdi. Keyinroq qayta urinib ko‘ring.', code: 'INTERNAL', requestId: 'req-e2e' } })
      }
      const real = (await (await route.fetch()).json()) as AuditList
      if (p.page === '9') return route.fulfill({ json: { ...real, entries: [], page: 9, total: 120 }, headers })
      return route.fulfill({ json: { ...real, entries: [], page: 1, total: 0 }, headers })
    })
    await page.goto('/admin/audit?action=admin.enabled')
    await expect(page.getByRole('main')).toContainText('Yozuvlar topilmadi')

    await page.goto('/admin/audit?page=9')
    await expect(page.getByRole('main')).toContainText('Bu sahifada yozuv yo‘q. Jami: 120')
    const last = page.waitForRequest((r) => isAudit(r.url()) && params(r).page === '3')
    await page.getByRole('button', { name: 'Oxirgi sahifaga o‘tish' }).click()
    await last

    await page.goto('/admin/audit?action=user.deleted')
    await expect(page.getByRole('main').getByRole('alert')).toContainText('Ma’lumotlarni yuklab bo‘lmadi')
    await page.getByRole('button', { name: 'Qayta urinish' }).click()
    await expect(page.getByRole('main')).toContainText('Yozuvlar topilmadi')
  })

  test('nothing runs past the page at 1440, 1280, 768 and 390 px; no axe violations', async ({ page }) => {
    await onDashboard(page, 'audit-widths')
    await serve(page, () => ({ entries: ROWS, page: 1, total: ROWS.length }))
    await page.goto('/admin/audit')
    await expect(table(page)).toBeVisible()
    for (const width of [1440, 1280, 768, 390]) {
      await page.setViewportSize({ width, height: 900 })
      expect(await page.evaluate(() => document.documentElement.scrollWidth), `width ${width}`).toBeLessThanOrEqual(width)
      expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations, `axe at ${width}`).toEqual([])
    }
  })
})
