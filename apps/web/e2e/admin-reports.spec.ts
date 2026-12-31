import AxeBuilder from '@axe-core/playwright'
import type { Page, Request, Route } from '@playwright/test'
import { expect, test } from './fixtures'
import { signedInSuperAdmin } from './admin-helpers'
import { addItem, report, reporter, saveAnswerAsOutfit, stylistAnswer, type Reporter, type StoredReport } from './admin-reports-data'

// Shikoyatlar (docs/plan/R4.md: Admin panel): the users' reports of AI content, made through the real user API; every
// answer the pages receive is checked against the contract (fixtures.ts).
type Row = {
  id: string
  kind: string
  reason: string
  hasNote: boolean
  createdAt: string
  status: 'open' | 'reviewed'
  reviewedAt: string | null
  user: { id: string; email: string | null; phone: string | null }
}
type List = { reports: Row[]; page: number; pageSize: 25; total: number }

const TASHKENT_MS = 5 * 60 * 60 * 1000
const two = (n: number) => String(n).padStart(2, '0')
/** "05.12.2026 14:03", Tashkent time, worked out here apart from the page's code. */
function dayTime(iso: string) {
  const d = new Date(new Date(iso).getTime() + TASHKENT_MS)
  return `${two(d.getUTCDate())}.${two(d.getUTCMonth() + 1)}.${d.getUTCFullYear()} ${two(d.getUTCHours())}:${two(d.getUTCMinutes())}`
}

const headers = { 'cache-control': 'no-store' }
const isList = (r: { url(): string }) => new URL(r.url()).pathname === '/api/admin/v1/ai-reports'
const listParams = (r: Request) => Object.fromEntries(new URL(r.url()).searchParams)
const menu = (page: Page) => page.getByRole('navigation', { name: 'Asosiy menyu' })
const table = (page: Page) => page.getByRole('table', { name: 'Shikoyatlar' })
const rowOf = (page: Page, email: string) => table(page).locator('tbody tr').filter({ hasText: email })
const statusFilter = (page: Page) => page.getByRole('combobox', { name: 'Holat', exact: true })
const kindFilter = (page: Page) => page.getByRole('combobox', { name: 'Turi', exact: true })
const term = (page: Page, region: string, label: string) =>
  page
    .getByRole('region', { name: region, exact: true })
    .locator('div')
    .filter({ has: page.getByRole('term').filter({ hasText: new RegExp(`^${label}$`) }) })
    .last()

/** Signs in a Super Admin who the panel takes for an Admin (the narrower role; the API lets both in). */
async function signedInAdmin(page: Page, label: string) {
  await page.route('**/api/admin/v1/me', async (route) => {
    const real = (await (await route.fetch()).json()) as { admin: Record<string, unknown> }
    await route.fulfill({ json: { admin: { ...real.admin, role: 'admin' } }, headers })
  })
  return signedInSuperAdmin(page, label)
}

async function openReports(page: Page) {
  const answer = page.waitForResponse((r) => isList(r) && r.request().method() === 'GET')
  await menu(page).getByRole('link', { name: 'Shikoyatlar' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Shikoyatlar' })).toBeVisible()
  return (await (await answer).json()) as List
}

/** A user whose stylist answer is reported with a note; the answer's question and text. */
async function reportedAnswer(page: Page, label: string, reason: StoredReport['reason'] = 'offensive', note: string | null = 'Bu javob menga yoqmadi.\nIkkinchi qator.') {
  const u = await reporter(page.request, label)
  await addItem(page.request, u, 'shirt')
  const question = `Ertaga ishga nima kiyay? (${label})`
  const answer = await stylistAnswer(page.request, u, question)
  const stored = await report(page.request, u, { kind: 'stylist_answer', id: answer.id, reason, note })
  return { u, question, answer, stored }
}

/** A list of `total` open reports answered by the test, `n` a page (the contract checks each answer). */
function fakeRows(page: number, count: number): Row[] {
  return Array.from({ length: count }, (_, i) => ({
    id: `report-${page}-${i}`,
    kind: 'stylist_answer',
    reason: 'wrong',
    hasNote: false,
    createdAt: new Date(Date.UTC(2026, 11, 23, 5, 0) - (page * 100 + i) * 60_000).toISOString(),
    status: 'open',
    reviewedAt: null,
    user: { id: `user-${page}-${i}`, email: `p${page}-${i}@example.test`, phone: null },
  }))
}

async function noOverflowNoAxe(page: Page, what: string, widths = [1440, 1280, 768, 390]) {
  for (const width of widths) {
    await page.setViewportSize({ width, height: 900 })
    expect(await page.evaluate(() => document.documentElement.scrollWidth), `${what} at ${width}`).toBeLessThanOrEqual(width)
    expect((await new AxeBuilder({ page }).analyze()).violations, `${what} at ${width}`).toEqual([])
  }
  await page.setViewportSize({ width: 1440, height: 900 })
}

test.describe('admin reports (Shikoyatlar)', () => {
  test.afterEach(async ({ page }) => page.unrouteAll({ behavior: 'ignoreErrors' }))

  test('an Admin: a user’s report is in Ochiq with no content; opening it shows the question, the answer, the reason, the note and a working card link; the audit log has the opening', async ({ page }) => {
    const { u, question, answer, stored } = await reportedAnswer(page, 'rep-open')
    await signedInAdmin(page, 'reports-admin')
    // the menu item sits after AI markazi
    await expect(menu(page).getByRole('listitem')).toContainText(['AI markazi', 'Shikoyatlar', 'Xatoliklar'])
    const list = await openReports(page)
    expect(list.pageSize).toBe(25)
    const mine = list.reports.find((r) => r.id === stored.id)!
    expect(mine).toMatchObject({ kind: 'stylist_answer', reason: 'offensive', hasNote: true, status: 'open', reviewedAt: null, user: { id: u.id, email: u.email, phone: null } })
    // the list carries no content and no note
    expect(JSON.stringify(list)).not.toContain(answer.text)
    expect(JSON.stringify(list)).not.toContain('Bu javob menga yoqmadi')

    await expect(statusFilter(page)).toHaveValue('open')
    await expect(page.getByRole('heading', { level: 2, name: `Ochiq: ${list.total}` })).toBeVisible()
    await expect(table(page).getByRole('columnheader')).toHaveText(['Sana', 'Turi', 'Sabab', 'Izoh', 'Foydalanuvchi', 'Holat'])
    const row = rowOf(page, u.email)
    await expect(row.getByRole('cell')).toHaveText([dayTime(stored.createdAt), 'Stilist javobi', 'Haqoratli yoki noo‘rin', 'Bor', u.email, 'Ochiq'])
    await expect(row).not.toContainText(answer.text)

    const opened = page.waitForResponse((r) => new URL(r.url()).pathname === `/api/admin/v1/ai-reports/${stored.id}`)
    await row.getByRole('link', { name: 'Stilist javobi' }).click()
    expect((await opened).status()).toBe(200)
    await expect(page).toHaveURL(new RegExp(`/admin/reports/${stored.id}$`))
    await expect(page.getByRole('heading', { level: 1, name: 'Shikoyat' })).toBeVisible()
    await expect(page.getByRole('main')).toContainText('Foydalanuvchi shikoyat qilgan matn. Faqat ko‘rib chiqish uchun.')
    await expect(term(page, 'Shikoyat', 'Turi')).toContainText('Stilist javobi')
    await expect(term(page, 'Shikoyat', 'Sana')).toContainText(dayTime(stored.createdAt))
    await expect(term(page, 'Shikoyat', 'Sabab')).toContainText('Haqoratli yoki noo‘rin')
    await expect(term(page, 'Shikoyat', 'Izoh').getByRole('definition')).toHaveText('Bu javob menga yoqmadi.\nIkkinchi qator.', { useInnerText: true })
    await expect(term(page, 'Shikoyat', 'Foydalanuvchi')).toContainText(u.email)
    const content = page.getByRole('region', { name: 'Shikoyat qilingan javob', exact: true })
    await expect(term(page, 'Shikoyat qilingan javob', 'Foydalanuvchining savoli').getByRole('definition')).toHaveText(question)
    await expect(term(page, 'Shikoyat qilingan javob', 'Stilist javobi').getByRole('definition')).toHaveText(answer.text)
    await expect(content.getByRole('link')).toHaveCount(0)
    await expect(page.getByRole('button', { name: 'Ko‘rib chiqildi' })).toBeEnabled()

    // the user's card opens from the report
    await page.getByRole('link', { name: 'Foydalanuvchi kartasini ochish' }).click()
    await expect(page).toHaveURL(new RegExp(`/admin/users/${u.id}$`))
    await expect(page.getByRole('heading', { level: 1, name: u.email })).toBeVisible()

    // the opening is in the audit log: the user as the target, the kind as a detail
    const audit = page.waitForResponse((r) => new URL(r.url()).pathname === '/api/admin/v1/audit')
    await page.goto(`/admin/audit?action=ai_report.opened&target=${encodeURIComponent(u.email)}`)
    await audit
    await expect(page.getByRole('combobox', { name: 'Amal', exact: true })).toHaveValue('ai_report.opened')
    const entry = page.getByRole('table', { name: 'Audit jurnali' }).locator('tbody tr').first()
    await expect(entry.getByRole('cell').nth(2)).toHaveText('Shikoyat ko‘rildi')
    await expect(entry.getByRole('link', { name: u.email })).toHaveAttribute('href', `/admin/users/${u.id}`)
    await expect(entry.getByRole('cell').nth(4)).toHaveText(`Turi: Stilist javobiShikoyat: ${stored.id}`)
    await expect(entry).not.toContainText(answer.text)
  })

  test('a Super Admin sees the same; "Ko‘rib chiqildi" marks it, it leaves Ochiq for Ko‘rib chiqilgan, and the audit log records it', async ({ page }) => {
    const { u, stored } = await reportedAnswer(page, 'rep-review', 'dangerous', null)
    const admin = await signedInSuperAdmin(page, 'reports-review')
    await openReports(page)
    await expect(rowOf(page, u.email).getByRole('cell')).toHaveText([dayTime(stored.createdAt), 'Stilist javobi', 'Xavfli maslahat', 'Yo‘q', u.email, 'Ochiq'])
    await rowOf(page, u.email).getByRole('cell').first().click() // a click anywhere on the row opens it
    await expect(page).toHaveURL(new RegExp(`/admin/reports/${stored.id}$`))
    await expect(term(page, 'Shikoyat', 'Izoh')).toContainText('Izoh yo‘q')
    // the opening is read once: the review's own answer updates the page
    const reads: Request[] = []
    page.on('request', (r) => r.method() === 'GET' && new URL(r.url()).pathname === `/api/admin/v1/ai-reports/${stored.id}` && reads.push(r))

    const sent = page.waitForResponse((r) => r.url().endsWith(`/ai-reports/${stored.id}/review`) && r.request().method() === 'POST')
    await page.getByRole('button', { name: 'Ko‘rib chiqildi' }).click()
    const answer = (await (await sent).json()) as { report: Row; review: { at: string; by: string | null } }
    expect(answer.review.by).toBe(admin.email)
    expect(answer.report).toMatchObject({ id: stored.id, status: 'reviewed', reviewedAt: answer.review.at })
    await expect(page.getByRole('main').getByRole('status')).toHaveText('Shikoyat ko‘rib chiqilgan deb belgilandi')
    const mark = page.getByText(`Ko‘rib chiqildi: ${dayTime(answer.review.at)}, ${admin.email}`)
    await expect(mark).toBeVisible()
    await expect(mark.locator('xpath=..')).toBeFocused() // the focus moves from the button to the mark that replaced it
    await expect(page.getByRole('button', { name: 'Ko‘rib chiqildi' })).toHaveCount(0)
    // the content stays on the page (the review's answer carries none)
    await expect(page.getByRole('region', { name: 'Shikoyat qilingan javob' })).toContainText('Foydalanuvchining savoli')
    expect(reads).toEqual([])

    // gone from Ochiq, in Ko‘rib chiqilgan with its date
    await page.getByRole('link', { name: 'Shikoyatlar', exact: true }).last().click()
    await expect(page.getByRole('heading', { level: 1, name: 'Shikoyatlar' })).toBeVisible()
    await expect(table(page).or(page.getByText('Ochiq shikoyatlar yo‘q'))).toBeVisible()
    await expect(rowOf(page, u.email)).toHaveCount(0)
    const reviewed = page.waitForResponse((r) => isList(r) && listParams(r.request()).status === 'reviewed')
    await statusFilter(page).selectOption({ label: 'Ko‘rib chiqilgan' })
    const got = (await (await reviewed).json()) as List
    expect(got.reports.find((r) => r.id === stored.id)).toMatchObject({ status: 'reviewed', reviewedAt: answer.review.at })
    await expect(page).toHaveURL(/[?&]status=reviewed/)
    await expect(page.getByRole('heading', { level: 2, name: `Ko‘rib chiqilgan: ${got.total}` })).toBeVisible()
    await expect(rowOf(page, u.email).getByRole('cell').last()).toHaveText(`Ko‘rib chiqildi${dayTime(answer.review.at)}`)

    // the audit log: one entry for the review
    await page.goto(`/admin/audit?action=ai_report.reviewed&target=${encodeURIComponent(u.email)}`)
    const entries = page.getByRole('table', { name: 'Audit jurnali' }).locator('tbody tr')
    await expect(entries).toHaveCount(1)
    await expect(entries.first().getByRole('cell').nth(1)).toHaveText(admin.name)
    await expect(entries.first().getByRole('cell').nth(2)).toHaveText('Shikoyat ko‘rib chiqildi')
    await expect(entries.first().getByRole('cell').nth(4)).toContainText('Turi: Stilist javobi')
  })

  test('another admin marked it first: the click changes nothing, shows their mark, and writes no second entry', async ({ page, browser }) => {
    const { u, stored } = await reportedAnswer(page, 'rep-race', 'wrong', 'Ma’nosiz')
    await signedInSuperAdmin(page, 'reports-race-a')
    await page.goto(`/admin/reports/${stored.id}`)
    await expect(page.getByRole('button', { name: 'Ko‘rib chiqildi' })).toBeVisible()
    // meanwhile another admin, in their own browser, marks it
    const other = await browser.newContext({ baseURL: test.info().project.use.baseURL, locale: 'uz-UZ' })
    const otherPage = await other.newPage()
    const otherAdmin = await signedInSuperAdmin(otherPage, 'reports-race-b')
    expect((await otherPage.request.post(`/api/admin/v1/ai-reports/${stored.id}/review`)).status()).toBe(200)
    await other.close()

    await page.getByRole('button', { name: 'Ko‘rib chiqildi' }).click()
    await expect(page.getByRole('main').getByRole('status')).toHaveText('Bu shikoyatni boshqa admin allaqachon ko‘rib chiqqan')
    await expect(page.getByRole('main')).toContainText(`, ${otherAdmin.email}`)
    await page.goto(`/admin/audit?action=ai_report.reviewed&target=${encodeURIComponent(u.email)}`)
    const entries = page.getByRole('table', { name: 'Audit jurnali' }).locator('tbody tr')
    await expect(entries).toHaveCount(1)
    await expect(entries.first().getByRole('cell').nth(1)).toHaveText(otherAdmin.name)
  })

  test('Turi and Holat filter the list, stay in the address and start again from page 1; Hammasi shows both states', async ({ page }) => {
    const u: Reporter = await reporter(page.request, 'rep-filter')
    for (const kind of ['shirt', 'jeans', 'sneaker'] as const) await addItem(page.request, u, kind)
    const answer = await stylistAnswer(page.request, u, 'Kechqurun nima kiyay?')
    const byAnswer = await report(page.request, u, { kind: 'stylist_answer', id: answer.id, reason: 'other' })
    const other = await stylistAnswer(page.request, u, 'Shanba kuni sayrga nima kiyay?')
    const outfit = await saveAnswerAsOutfit(page.request, u, other.id)
    const byOutfit = await report(page.request, u, { kind: 'saved_outfit', id: outfit.id, reason: 'wrong', note: 'Mavsumga mos emas' })
    await signedInSuperAdmin(page, 'reports-filter')
    await openReports(page)
    await expect(rowOf(page, u.email)).toHaveCount(2)
    // newest first
    await expect(rowOf(page, u.email).nth(0).getByRole('cell').nth(1)).toHaveText('Saqlangan obraz')
    await expect(rowOf(page, u.email).nth(1).getByRole('cell').nth(1)).toHaveText('Stilist javobi')

    await expect(statusFilter(page).locator('option')).toHaveText(['Ochiq', 'Ko‘rib chiqilgan', 'Hammasi'])
    await expect(kindFilter(page).locator('option')).toHaveText(['Hammasi', 'Stilist javobi', 'Stilist tanlovi', 'Saqlangan obraz', 'Rang profili'])
    await page.goto('/admin/reports?page=2')
    await expect(page.getByRole('heading', { level: 1, name: 'Shikoyatlar' })).toBeVisible()
    let asked = page.waitForRequest((r) => isList(r) && listParams(r).kind === 'saved_outfit')
    await kindFilter(page).selectOption({ label: 'Saqlangan obraz' })
    expect(listParams(await asked)).toEqual({ status: 'open', kind: 'saved_outfit', page: '1' })
    await expect(page).toHaveURL(/[?&]kind=saved_outfit/)
    await expect(rowOf(page, u.email)).toHaveCount(1)
    await expect(rowOf(page, u.email).getByRole('cell')).toHaveText([dayTime(byOutfit.createdAt), 'Saqlangan obraz', 'Noto‘g‘ri yoki ma’nosiz', 'Bor', u.email, 'Ochiq'])

    // the outfit's report reviewed: Ochiq no longer has it, Hammasi has both, with their states
    expect((await page.request.post(`/api/admin/v1/ai-reports/${byOutfit.id}/review`)).status()).toBe(200)
    asked = page.waitForRequest((r) => isList(r) && listParams(r).status === 'all')
    await kindFilter(page).selectOption({ label: 'Hammasi' })
    await statusFilter(page).selectOption({ label: 'Hammasi' })
    expect(listParams(await asked)).toEqual({ status: 'all', page: '1' })
    await expect(rowOf(page, u.email)).toHaveCount(2)
    await expect(rowOf(page, u.email).nth(0).getByRole('cell').last()).toContainText('Ko‘rib chiqildi')
    await expect(rowOf(page, u.email).nth(1).getByRole('cell').last()).toHaveText('Ochiq')
    // a reload keeps the filters
    await kindFilter(page).selectOption({ label: 'Stilist javobi' })
    await expect(page).toHaveURL(/kind=stylist_answer/)
    const again = page.waitForRequest((r) => isList(r))
    await page.reload()
    expect(listParams(await again)).toEqual({ status: 'all', kind: 'stylist_answer', page: '1' })
    await expect(statusFilter(page)).toHaveValue('all')
    await expect(kindFilter(page)).toHaveValue('stylist_answer')
    await expect(rowOf(page, u.email).getByRole('cell').nth(1)).toHaveText('Stilist javobi')
    await expect(rowOf(page, u.email).getByRole('link', { name: 'Stilist javobi' })).toHaveAttribute('href', `/admin/reports/${byAnswer.id}`)
    // values the address should not have are read as the defaults
    const read = page.waitForRequest((r) => isList(r))
    await page.goto('/admin/reports?status=bogus&kind=bogus&page=0')
    expect(listParams(await read)).toEqual({ status: 'open', page: '1' })
  })

  test('a filter changed while the change before it is still loading: both are kept; a change the menu replaced does not come back', async ({ page }) => {
    await page.route('**/api/admin/v1/ai-reports?*', (route: Route) => route.fulfill({ json: { reports: [], page: 1, pageSize: 25, total: 0 }, headers }))
    await signedInSuperAdmin(page, 'reports-quick')
    // the navigations to one kind wait until they are let go
    let held: { kind: string; asked: () => void; release: Promise<void> } | null = null
    await page.route(
      (url) => url.pathname === '/admin/reports' && url.searchParams.has('_rsc'),
      async (route: Route) => {
        if (held && new URL(route.request().url()).searchParams.get('kind') === held.kind) {
          held.asked()
          await held.release
        }
        await route.continue()
      }
    )
    const hold = (kind: string) => {
      let release = () => {}
      let asked = () => {}
      const waiting = new Promise<void>((r) => (asked = r))
      held = { kind, asked, release: new Promise<void>((r) => (release = r)) }
      return { waiting, release }
    }

    await page.goto('/admin/reports?kind=saved_outfit&page=2')
    await expect(kindFilter(page)).toHaveValue('saved_outfit')
    const first = hold('stylist_answer')
    await kindFilter(page).selectOption({ label: 'Stilist javobi' })
    await first.waiting
    await expect(page).toHaveURL(/kind=saved_outfit/)
    await statusFilter(page).selectOption({ label: 'Hammasi' })
    first.release()
    await expect(statusFilter(page)).toHaveValue('all')
    await expect(kindFilter(page)).toHaveValue('stylist_answer')
    await expect(page).toHaveURL((url) => url.search === '?kind=stylist_answer&status=all')

    // the menu's link to the same page replaces a change still loading
    await page.goto('/admin/reports')
    await expect(kindFilter(page)).toHaveValue('all')
    const second = hold('saved_outfit')
    await kindFilter(page).selectOption({ label: 'Saqlangan obraz' })
    await second.waiting
    const menu = page.waitForResponse((r) => new URL(r.url()).pathname === '/admin/reports' && !new URL(r.url()).searchParams.has('kind'))
    await page.getByRole('link', { name: 'Shikoyatlar' }).click()
    await menu
    second.release()
    await page.waitForLoadState('networkidle')
    await statusFilter(page).selectOption({ label: 'Hammasi' })
    await expect(page).toHaveURL((url) => url.search === '?status=all')
    await expect(kindFilter(page)).toHaveValue('all')
  })

  test('25 a page: Keyingi and Oldingi move through the pages; a page past the last offers the last page', async ({ page }) => {
    // 60 reports matched: 25, 25 and 10 rows
    await page.route('**/api/admin/v1/ai-reports?*', async (route: Route) => {
      const n = Number(new URL(route.request().url()).searchParams.get('page') ?? '1')
      await route.fulfill({ json: { reports: fakeRows(n, n < 3 ? 25 : n === 3 ? 10 : 0), page: n, pageSize: 25, total: 60 }, headers })
    })
    await signedInSuperAdmin(page, 'reports-pages')
    await openReports(page)
    await expect(page.getByRole('heading', { level: 2, name: 'Ochiq: 60' })).toBeVisible()
    await expect(page.getByText('1–25 / 60')).toBeVisible()
    const previous = page.getByRole('button', { name: 'Oldingi' })
    const next = page.getByRole('button', { name: 'Keyingi' })
    await expect(previous).toBeDisabled()
    await next.click()
    await expect(page).toHaveURL(/[?&]page=2/)
    await expect(page.getByText('26–50 / 60')).toBeVisible()
    await next.click()
    await expect(page.getByText('51–60 / 60')).toBeVisible()
    await expect(table(page).locator('tbody tr')).toHaveCount(10)
    await expect(next).toBeDisabled()
    await previous.click()
    await expect(page.getByText('26–50 / 60')).toBeVisible()

    await page.goto('/admin/reports?page=9')
    await expect(page.getByRole('main')).toContainText('Bu sahifada shikoyat yo‘q. Jami: 60')
    await page.getByRole('button', { name: 'Oxirgi sahifaga o‘tish' }).click()
    await expect(page).toHaveURL(/[?&]page=3(&|$)/)
    await expect(page.getByText('51–60 / 60')).toBeVisible()
  })

  test('nothing to show: each state says so; a failed load offers "Qayta urinish"', async ({ page }) => {
    let fail = true
    await page.route('**/api/admin/v1/ai-reports?*', async (route: Route) => {
      const p = Object.fromEntries(new URL(route.request().url()).searchParams)
      if (p.kind === 'saved_outfit' && fail) {
        fail = false
        return route.fulfill({ status: 500, json: { error: 'Serverda xatolik yuz berdi. Keyinroq qayta urinib ko‘ring.', code: 'INTERNAL', requestId: 'req-e2e' } })
      }
      return route.fulfill({ json: { reports: [], page: 1, pageSize: 25, total: 0 }, headers })
    })
    await signedInSuperAdmin(page, 'reports-empty')
    await openReports(page)
    await expect(page.getByRole('main')).toContainText('Ochiq shikoyatlar yo‘q')
    await expect(page.getByRole('heading', { level: 2, name: 'Ochiq: 0' })).toBeVisible()
    await expect(table(page)).toHaveCount(0)
    await statusFilter(page).selectOption({ label: 'Ko‘rib chiqilgan' })
    await expect(page.getByRole('main')).toContainText('Ko‘rib chiqilgan shikoyatlar yo‘q')
    await statusFilter(page).selectOption({ label: 'Hammasi' })
    await expect(page.getByRole('main')).toContainText('Shikoyatlar yo‘q')

    await kindFilter(page).selectOption({ label: 'Saqlangan obraz' })
    const alert = page.getByRole('main').getByRole('alert')
    await expect(alert).toContainText('Ma’lumotlarni yuklab bo‘lmadi')
    await expect(alert).toContainText('Serverda xatolik yuz berdi. Keyinroq qayta urinib ko‘ring.')
    await page.getByRole('button', { name: 'Qayta urinish' }).click()
    await expect(page.getByRole('main')).toContainText('Shikoyatlar yo‘q')
    await expect(alert).toHaveCount(0)
  })

  test('each kind’s content: a saved outfit (with its source and question) from the real API; a colour profile and a stylist’s choice as the server answers them', async ({ page }) => {
    const u = await reporter(page.request, 'rep-kinds')
    for (const kind of ['shirt', 'jeans', 'sneaker'] as const) await addItem(page.request, u, kind)
    const question = 'Shanba kuni sayrga nima kiyay?'
    const answer = await stylistAnswer(page.request, u, question)
    const outfit = await saveAnswerAsOutfit(page.request, u, answer.id)
    const byOutfit = await report(page.request, u, { kind: 'saved_outfit', id: outfit.id, reason: 'dangerous', note: null })
    await signedInSuperAdmin(page, 'reports-kinds')

    // Saqlangan obraz
    await page.goto(`/admin/reports/${byOutfit.id}`)
    await expect(page.getByRole('heading', { level: 1, name: 'Shikoyat' })).toBeVisible()
    const outfitRegion = 'Shikoyat qilingan izoh'
    await expect(term(page, outfitRegion, 'Obraz izohi').getByRole('definition')).toHaveText(outfit.explanation)
    await expect(term(page, outfitRegion, 'Manba')).toContainText('Stilist javobidan')
    await expect(term(page, outfitRegion, 'Foydalanuvchining savoli').getByRole('definition')).toHaveText(question)
    await expect(term(page, outfitRegion, 'Nomi')).toBeVisible()
    await expect(term(page, 'Shikoyat', 'Turi')).toContainText('Saqlangan obraz')
    await expect(term(page, 'Shikoyat', 'Sabab')).toContainText('Xavfli maslahat')
    await expect(page.getByRole('region', { name: 'Shikoyat qilingan javob', exact: true })).toHaveCount(0)
    await noOverflowNoAxe(page, 'a saved outfit’s report')

    // Rang profili: a report from before the profile was switched off, as the server answers it (the contract checks it):
    // catalog values under the app's names, and that no AI makes it
    const profileId = 'profile-report-e2e'
    const analyzedAt = '2026-12-20T07:15:00Z'
    await page.route(`**/api/admin/v1/ai-reports/${profileId}`, (route) =>
      route.fulfill({
        json: {
          id: profileId,
          kind: 'color_profile',
          reason: 'wrong',
          hasNote: false,
          createdAt: '2026-12-20T07:20:00Z',
          status: 'open',
          reviewedAt: null,
          user: { id: u.id, email: u.email, phone: null },
          note: null,
          content: {
            kind: 'color_profile', analyzedAt, season: 'spring', secondarySeason: 'autumn', undertone: 'warm', contrastLevel: 'medium', skinTone: 'light', hairColor: 'brown', eyeColor: 'brown',
            recommendedColors: ['beige'], neutralColors: ['white'], cautionColors: ['black'], confidence: 0.8,
          },
          review: null,
        },
        headers,
      }),
    )
    await page.goto(`/admin/reports/${profileId}`)
    const region = page.getByRole('region', { name: 'Shikoyat qilingan natija', exact: true })
    for (const label of ['Mavsum', 'Yaqin variant', 'Ton', 'Kontrast', 'Teri', 'Soch', 'Ko‘z', 'Sizga mos ranglar', 'Neytral ranglar', 'Ehtiyot bo‘ling', 'Ishonch']) {
      await expect(region.getByRole('term').filter({ hasText: new RegExp(`^${label}$`) })).toBeVisible()
    }
    await expect(term(page, 'Shikoyat qilingan natija', 'Aniqlangan')).toContainText(dayTime(analyzedAt))
    await expect(region).toContainText('Rang profili avtomatik tahlil bilan aniqlanadi, AI emas.')
    await noOverflowNoAxe(page, 'a colour profile’s report')

    // Stilist tanlovi: the suite's mock AI makes no choice, so the server's answer is given here (the contract checks it)
    const choiceId = 'choice-report-e2e'
    await page.route(`**/api/admin/v1/ai-reports/${choiceId}`, (route) =>
      route.fulfill({
        json: {
          id: choiceId,
          kind: 'outfit_choice',
          reason: 'offensive',
          hasNote: true,
          createdAt: '2026-12-23T06:10:00Z',
          status: 'open',
          reviewedAt: null,
          user: { id: u.id, email: null, phone: '+998901234567' },
          note: 'Izoh <b>qalin</b>',
          content: { kind: 'outfit_choice', explanation: 'Bu <a href="https://evil.example">havola</a> obraz uchrashuvga mos.', occasion: 'date', generatedAt: '2026-12-23T05:58:00Z' },
          review: null,
        },
        headers,
      }),
    )
    await page.goto(`/admin/reports/${choiceId}`)
    await expect(term(page, 'Shikoyat qilingan izoh', 'Stilist izohi').getByRole('definition')).toHaveText('Bu <a href="https://evil.example">havola</a> obraz uchrashuvga mos.')
    await expect(term(page, 'Shikoyat qilingan izoh', 'Tadbir')).toContainText('Uchrashuv')
    await expect(term(page, 'Shikoyat qilingan izoh', 'Obrazlar tuzilgan vaqt')).toContainText('23.12.2026 10:58')
    await expect(term(page, 'Shikoyat', 'Izoh')).toContainText('Izoh <b>qalin</b>')
    await expect(term(page, 'Shikoyat', 'Foydalanuvchi')).toContainText('+998 90 123 45 67')
    await expect(page.getByRole('main').getByRole('link', { name: 'havola' })).toHaveCount(0)
    await noOverflowNoAxe(page, 'a stylist choice’s report')
  })

  test('"Ko‘rib chiqildi" refused: the limit, a failure and no network keep the button; a report gone meanwhile leaves only the way back', async ({ page }) => {
    const { stored } = await reportedAnswer(page, 'rep-refused', 'other', null)
    await signedInSuperAdmin(page, 'reports-refused')
    const answers = [
      { status: 429, headers: { 'retry-after': '120' }, json: { error: 'Juda ko‘p urinish. Birozdan so‘ng qayta urinib ko‘ring.', code: 'RATE_LIMITED', requestId: 'req-e2e' } },
      { status: 500, json: { error: 'Serverda xatolik yuz berdi. Keyinroq qayta urinib ko‘ring.', code: 'INTERNAL', requestId: 'req-e2e' } },
    ]
    await page.route(`**/api/admin/v1/ai-reports/${stored.id}/review`, (route) => route.fulfill(answers.shift()!))
    await page.goto(`/admin/reports/${stored.id}`)
    const button = page.getByRole('button', { name: 'Ko‘rib chiqildi' })
    const alert = page.getByRole('main').getByRole('alert')
    await button.click()
    await expect(alert).toHaveText('Juda ko‘p urinish. 2 daqiqadan so‘ng qayta urinib ko‘ring.')
    await button.click()
    await expect(alert).toHaveText('Serverda xatolik yuz berdi. Keyinroq qayta urinib ko‘ring.')
    await expect(button).toBeEnabled()
    await expect(page.getByRole('main')).not.toContainText('Ko‘rib chiqildi:')
    // the network gone
    await page.unroute(`**/api/admin/v1/ai-reports/${stored.id}/review`)
    await page.route(`**/api/admin/v1/ai-reports/${stored.id}/review`, (route) => route.abort())
    await button.click()
    await expect(alert).toHaveText('Tarmoq xatosi yuz berdi')
    await expect(button).toBeEnabled()
    // gone meanwhile (the account deleted): the action goes, the way back stays, the content stays as it was shown
    await page.unroute(`**/api/admin/v1/ai-reports/${stored.id}/review`)
    await page.route(`**/api/admin/v1/ai-reports/${stored.id}/review`, (route) => route.fulfill({ status: 404, json: { error: 'Shikoyat topilmadi', code: 'NOT_FOUND', requestId: 'req-e2e' } }))
    await button.click()
    await expect(alert).toHaveText('Shikoyat topilmadi')
    await expect(button).toHaveCount(0)
    await expect(page.getByRole('link', { name: 'Shikoyatlar', exact: true }).last()).toHaveAttribute('href', '/admin/reports')
    await expect(page.getByRole('main')).not.toContainText('Ko‘rib chiqildi:')
  })

  test('an unknown report says so, with the way back and no "Qayta urinish"', async ({ page }) => {
    await signedInSuperAdmin(page, 'reports-404')
    await page.goto('/admin/reports/no-such-report')
    await expect(page.getByRole('main').getByRole('alert')).toBeVisible()
    await expect(page.getByRole('button', { name: 'Qayta urinish' })).toHaveCount(0)
    await expect(page.getByRole('link', { name: 'Shikoyatlar', exact: true }).last()).toHaveAttribute('href', '/admin/reports')
  })

  test('the list and a report stay inside the page at 1440, 1280, 768 and 390 px, with no axe violations', async ({ page }) => {
    const { u, stored } = await reportedAnswer(page, 'rep-a11y', 'offensive', 'Juda uzun izoh '.repeat(30).trim())
    await signedInSuperAdmin(page, 'reports-a11y')
    await openReports(page)
    await expect(rowOf(page, u.email)).toHaveCount(1)
    await noOverflowNoAxe(page, 'the list')
    await page.goto('/admin/reports?status=all')
    await expect(rowOf(page, u.email)).toHaveCount(1)
    await noOverflowNoAxe(page, 'the list, Hammasi')
    await page.goto('/admin/reports?kind=saved_outfit&status=reviewed')
    await expect(page.getByRole('heading', { level: 2 })).toBeVisible()
    await noOverflowNoAxe(page, 'the list, maybe empty')

    await page.goto(`/admin/reports/${stored.id}`)
    await expect(page.getByRole('button', { name: 'Ko‘rib chiqildi' })).toBeVisible()
    await noOverflowNoAxe(page, 'an open report')
    await page.getByRole('button', { name: 'Ko‘rib chiqildi' }).click()
    await expect(page.getByRole('main').getByRole('status')).toHaveText('Shikoyat ko‘rib chiqilgan deb belgilandi')
    await noOverflowNoAxe(page, 'a reviewed report')
  })
})
