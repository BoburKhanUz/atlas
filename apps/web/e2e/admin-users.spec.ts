import AxeBuilder from '@axe-core/playwright'
import type { Page, Request } from '@playwright/test'
import { expect, test } from './fixtures'
import { nextCode, signedInSuperAdmin, type TestAdmin } from './admin-helpers'
import { registerViaApi, uniqueUser } from './helpers'

// Foydalanuvchilar and the user's card (docs/plan/B8.md: Page map, stories 9–14): every figure shown is the API's.
type Row = { id: string; email: string | null; phone: string | null; name: string | null; createdAt: string; lastActiveAt: string | null; items: number; savedOutfits: number; status: 'active' | 'blocked'; demo: boolean }
type List = { users: Row[]; page: number; pageSize: 25; total: number }

const TASHKENT_MS = 5 * 60 * 60 * 1000
const two = (n: number) => String(n).padStart(2, '0')
/** "05.12.2026", the Tashkent day, worked out here apart from the page's code. */
function day(iso: string) {
  const d = new Date(new Date(iso).getTime() + TASHKENT_MS)
  return `${two(d.getUTCDate())}.${two(d.getUTCMonth() + 1)}.${d.getUTCFullYear()}`
}
/** "05.12.2026 14:03", Tashkent time. */
function dayTime(iso: string) {
  const d = new Date(new Date(iso).getTime() + TASHKENT_MS)
  return `${day(iso)} ${two(d.getUTCHours())}:${two(d.getUTCMinutes())}`
}

const isList = (r: { url(): string }) => new URL(r.url()).pathname === '/api/admin/v1/users'
const listParams = (r: Request) => Object.fromEntries(new URL(r.url()).searchParams)

/** Three users whose e-mails share one tag, made in this order (the list shows the newest first). */
async function threeUsers(page: Page, label: string) {
  const users: Awaited<ReturnType<typeof registerViaApi>>[] = []
  for (let i = 0; i < 3; i++) users.push(await registerViaApi(page.request, uniqueUser(`${label}${i}`)))
  return users
}

async function openUsers(page: Page) {
  await page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Foydalanuvchilar' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Foydalanuvchilar' })).toBeVisible()
}

async function search(page: Page, text: string) {
  // sent trimmed, as typed (the server matches in any case)
  const answer = page.waitForResponse((r) => isList(r) && new URL(r.url()).searchParams.get('search') === text.trim())
  await page.getByRole('searchbox', { name: 'E-mail yoki telefon bo‘yicha qidirish' }).fill(text)
  await page.getByRole('button', { name: 'Qidirish', exact: true }).click()
  return (await (await answer).json()) as List
}

test.describe('admin users', () => {
  test('a store reviewers\' demo account is marked in the list, and nobody else is', async ({ page }) => {
    await signedInSuperAdmin(page, 'usersdemo')
    const tag = `demo${Date.now().toString(36)}`
    await threeUsers(page, tag)
    await page.route('**/api/admin/v1/users?*', async (route) => {
      const real = await route.fetch()
      const list = (await real.json()) as List
      expect(list.users.every((u) => u.demo === false)).toBe(true)
      await route.fulfill({ json: { ...list, users: list.users.map((u, i) => ({ ...u, demo: i === 1 })) } })
    })
    await openUsers(page)
    await search(page, tag)
    const rows = page.getByRole('table', { name: 'Foydalanuvchilar' }).getByRole('row')
    await expect(rows).toHaveCount(4)
    await expect(rows.nth(2).getByText('Demo', { exact: true })).toBeVisible()
    await expect(page.getByText('Demo', { exact: true })).toHaveCount(1)
  })

  test('the list: search by part of the e-mail, newest first, every column the API answer; a row opens the card', async ({ page }) => {
    await signedInSuperAdmin(page, 'users')
    const tag = `lst${Date.now().toString(36)}`
    const made = await threeUsers(page, tag)
    await openUsers(page)
    // part of the address, in any case
    const list = await search(page, `  ${tag.toUpperCase()}  `)
    expect(list.total).toBe(3)
    expect(list.users.map((u) => u.email)).toEqual(made.map((u) => u.email).reverse())
    await expect(page).toHaveURL(new RegExp(`[?&]search=${tag.toUpperCase()}`))

    const table = page.getByRole('table', { name: 'Foydalanuvchilar' })
    await expect(table.getByRole('columnheader')).toHaveText(['E-mail yoki telefon', 'Ism', 'Ro‘yxatdan o‘tgan', 'Oxirgi faollik', 'Kiyimlar', 'Saqlangan obrazlar', 'Holat'])
    const rows = table.locator('tbody tr')
    await expect(rows).toHaveCount(3)
    for (const [i, u] of list.users.entries()) {
      await expect(rows.nth(i).getByRole('cell')).toHaveText([
        u.email!,
        u.name ?? '—',
        day(u.createdAt),
        u.lastActiveAt ? dayTime(u.lastActiveAt) : '—',
        String(u.items),
        String(u.savedOutfits),
        'Faol',
      ])
    }
    await expect(page.getByText('1–3 / 3')).toBeVisible()

    // the row opens the card
    await rows.nth(0).getByRole('cell').nth(2).click()
    await expect(page).toHaveURL(new RegExp(`/admin/users/${list.users[0].id}$`))
    await expect(page.getByRole('heading', { level: 1, name: list.users[0].email! })).toBeVisible()
  })

  test('a search shorter than 3 characters is not sent; nobody found says so', async ({ page }) => {
    await signedInSuperAdmin(page, 'users-short')
    await openUsers(page)
    const sent: Request[] = []
    page.on('request', (r) => isList(r) && sent.push(r))
    await page.getByRole('searchbox', { name: 'E-mail yoki telefon bo‘yicha qidirish' }).fill(' ab ')
    await page.getByRole('button', { name: 'Qidirish', exact: true }).click()
    await expect(page.getByText('Qidirish uchun kamida 3 ta belgi kiriting')).toBeVisible()
    await expect(page.getByText('Hozircha ma’lumot yo‘q')).toHaveCount(0) // the rule, not "no data yet"
    await expect(page.getByRole('table', { name: 'Foydalanuvchilar' })).toHaveCount(0)
    expect(sent.filter((r) => listParams(r).search !== undefined)).toEqual([])

    // the API counts UTF-16 units: an emoji and a letter are 3, so the search is sent
    await search(page, '😀a')

    await search(page, `nobody-${Date.now().toString(36)}`)
    await expect(page.getByText('Hech kim topilmadi')).toBeVisible()
    await expect(page.getByRole('table', { name: 'Foydalanuvchilar' })).toHaveCount(0)
  })

  test('a page past the last one says so and offers the last page, not "Hech kim topilmadi"', async ({ page }) => {
    // 30 users matched: page 2 is the last
    await page.route('**/api/admin/v1/users?*', async (route) => {
      const n = Number(new URL(route.request().url()).searchParams.get('page') ?? '1')
      const users = Array.from({ length: n === 1 ? 25 : n === 2 ? 5 : 0 }, (_, i) => ({
        id: `user-${n}-${i}`,
        email: `q${n}-${i}@example.test`,
        phone: null,
        name: null,
        createdAt: new Date().toISOString(),
        lastActiveAt: null,
        items: 0,
        savedOutfits: 0,
        status: 'active',
        demo: false,
      }))
      await route.fulfill({ json: { users, page: n, pageSize: 25, total: 30 }, headers: { 'cache-control': 'no-store' } })
    })
    await signedInSuperAdmin(page, 'users-past')
    await page.goto('/admin/users?page=9')
    await expect(page.getByRole('main')).toContainText('Bu sahifada hech kim yo‘q. Jami: 30')
    await expect(page.getByText('Hech kim topilmadi')).toHaveCount(0)
    await page.getByRole('button', { name: 'Oxirgi sahifaga o‘tish' }).click()
    await expect(page).toHaveURL(/[?&]page=2(&|$)/)
    await expect(page.getByText('26–30 / 30')).toBeVisible()
  })

  test('Holat and Ro‘yxatdan o‘tgan filter the list; they go with the search and start again from page 1', async ({ page }) => {
    await signedInSuperAdmin(page, 'users-filter')
    const tag = `flt${Date.now().toString(36)}`
    const made = await threeUsers(page, tag)
    await openUsers(page)
    const list = await search(page, tag)
    const blocked = list.users.find((u) => u.email === made[1].email)!
    expect((await page.request.post(`/api/admin/v1/users/${blocked.id}/block`, { data: { reason: 'spam' } })).status()).toBe(200)

    const holat = page.getByRole('combobox', { name: 'Holat' })
    await expect(holat.locator('option')).toHaveText(['Hammasi', 'Faol', 'Bloklangan'])
    let answer = page.waitForResponse((r) => isList(r) && listParams(r.request()).status === 'blocked')
    await holat.selectOption({ label: 'Bloklangan' })
    let got = (await (await answer).json()) as List
    expect(listParams((await answer).request())).toMatchObject({ search: tag, status: 'blocked', page: '1' })
    expect(got.users.map((u) => u.email)).toEqual([blocked.email])
    const rows = page.getByRole('table', { name: 'Foydalanuvchilar' }).locator('tbody tr')
    await expect(rows).toHaveCount(1)
    await expect(rows.first().getByRole('cell').last()).toHaveText('Bloklangan')

    answer = page.waitForResponse((r) => isList(r) && listParams(r.request()).status === 'active')
    await holat.selectOption({ label: 'Faol' })
    got = (await (await answer).json()) as List
    expect(got.users.map((u) => u.email).sort()).toEqual([made[0].email, made[2].email].sort())
    await expect(rows).toHaveCount(2)

    const joined = page.getByRole('combobox', { name: 'Ro‘yxatdan o‘tgan' })
    await expect(joined.locator('option')).toHaveText(['Hammasi', '7 kun', '30 kun', '90 kun'])
    answer = page.waitForResponse((r) => isList(r) && listParams(r.request()).joined === '7d')
    await joined.selectOption({ label: '7 kun' })
    expect(listParams((await answer).request())).toMatchObject({ search: tag, status: 'active', joined: '7d' })
    await expect(rows).toHaveCount(2) // made today
    // the filters are in the address: a reload keeps them
    await page.reload()
    await expect(holat).toHaveValue('active')
    await expect(joined).toHaveValue('7d')
    await expect(page.getByRole('searchbox', { name: 'E-mail yoki telefon bo‘yicha qidirish' })).toHaveValue(tag)
  })

  test('25 a page: Keyingi and Oldingi move through the pages', async ({ page }) => {
    // 60 users matched: 25, 25 and 10 rows (the contract checks the answer)
    await page.route('**/api/admin/v1/users?*', async (route) => {
      const n = Number(new URL(route.request().url()).searchParams.get('page') ?? '1')
      const users = Array.from({ length: n < 3 ? 25 : 10 }, (_, i) => ({
        id: `user-${n}-${i}`,
        email: `p${n}-${i}@example.test`,
        phone: null,
        name: null,
        createdAt: new Date().toISOString(),
        lastActiveAt: null,
        items: 0,
        savedOutfits: 0,
        status: 'active',
        demo: false,
      }))
      await route.fulfill({ json: { users, page: n, pageSize: 25, total: 60 }, headers: { 'cache-control': 'no-store' } })
    })
    await signedInSuperAdmin(page, 'users-pages')
    await openUsers(page)
    await expect(page.getByText('1–25 / 60')).toBeVisible()
    const previous = page.getByRole('button', { name: 'Oldingi' })
    const next = page.getByRole('button', { name: 'Keyingi' })
    await expect(previous).toBeDisabled()
    await next.click()
    await expect(page).toHaveURL(/[?&]page=2/)
    await expect(page.getByText('26–50 / 60')).toBeVisible()
    await next.click()
    await expect(page.getByText('51–60 / 60')).toBeVisible()
    await expect(page.getByRole('table', { name: 'Foydalanuvchilar' }).locator('tbody tr')).toHaveCount(10)
    await expect(next).toBeDisabled()
    await previous.click()
    await expect(page.getByText('26–50 / 60')).toBeVisible()
  })

  test('the top bar’s e-mail search opens Foydalanuvchilar with the query', async ({ page }) => {
    await signedInSuperAdmin(page, 'users-top')
    const tag = `top${Date.now().toString(36)}`
    const [u] = [await registerViaApi(page.request, uniqueUser(tag))]
    const answer = page.waitForResponse((r) => isList(r) && listParams(r.request()).search === tag)
    const box = page.getByRole('search').getByRole('searchbox', { name: 'Foydalanuvchi qidirish (e-mail yoki telefon)' })
    await box.fill(tag)
    await box.press('Enter')
    await answer
    await expect(page.getByRole('heading', { level: 1, name: 'Foydalanuvchilar' })).toBeVisible()
    await expect(page.getByRole('searchbox', { name: 'E-mail yoki telefon bo‘yicha qidirish' })).toHaveValue(tag)
    await expect(page.getByRole('table', { name: 'Foydalanuvchilar' }).locator('tbody tr')).toHaveText([new RegExp(u.email)])
  })

  test('the card: the account, the counts and the AI use are the API answer; nothing private', async ({ page }) => {
    await signedInSuperAdmin(page, 'card')
    const user = await registerViaApi(page.request, uniqueUser('card'))
    await openUsers(page)
    const list = await search(page, user.email)
    const id = list.users[0].id
    const answer = page.waitForResponse((r) => new URL(r.url()).pathname === `/api/admin/v1/users/${id}`)
    await page.getByRole('link', { name: user.email }).click()
    const card = (await (await answer).json()) as {
      user: { createdAt: string; lastActiveAt: string | null; lastClient: string | null }
      counts: { items: number; savedOutfits: number; candidatesShown: number; conversations: number; colorProfile: boolean }
      aiUse: { feature: string; today: number; dailyLimit: number; last30Days: number }[]
    }
    await expect(page.getByRole('heading', { level: 1, name: user.email })).toBeVisible()
    await expect(page.getByRole('main')).toContainText(user.name)
    await expect(page.getByRole('main').getByText('Faol', { exact: true }).first()).toBeVisible()

    const account = page.getByRole('region', { name: 'Hisob' })
    const term = (region: typeof account, label: string) => region.locator('div').filter({ has: page.getByRole('term').filter({ hasText: new RegExp(`^${label}$`) }) })
    await expect(term(account, 'Ro‘yxatdan o‘tgan')).toContainText(dayTime(card.user.createdAt))
    await expect(term(account, 'Oxirgi faollik')).toContainText(card.user.lastActiveAt ? dayTime(card.user.lastActiveAt) : 'Ma’lumot yo‘q')
    await expect(term(account, 'Oxirgi kirish usuli')).toContainText(card.user.lastClient === 'mobile' ? 'Ilova' : card.user.lastClient === 'web' ? 'Veb' : 'Ma’lumot yo‘q')
    expect(card.user.lastClient).toBe('mobile') // registered as the phone app does

    const counts = page.getByRole('region', { name: 'Ko‘rsatkichlar' })
    await expect(term(counts, 'Kiyimlar')).toContainText(String(card.counts.items))
    await expect(term(counts, 'Saqlangan obrazlar')).toContainText(String(card.counts.savedOutfits))
    await expect(term(counts, 'Obraz takliflari')).toContainText(String(card.counts.candidatesShown))
    await expect(term(counts, 'Stilist suhbatlari')).toContainText(String(card.counts.conversations))
    await expect(term(counts, 'Rang profili')).toContainText(card.counts.colorProfile ? 'Bor' : 'Yo‘q')

    const ai = page.getByRole('table', { name: 'AI foydalanish' })
    await expect(ai.getByRole('columnheader')).toHaveText(['Qism', 'Bugun', 'Kunlik limit', 'So‘nggi 30 kun'])
    const names: Record<string, string> = {
      clothing_analysis: 'Kiyim tahlili',
      outfit_explanation: 'Obraz tushuntirishi',
      stylist_chat: 'Stilist suhbati',
      color_analysis: 'Rang tahlili',
      purchase_check: 'Xarid maslahati',
    }
    await expect(ai.locator('tbody tr')).toHaveCount(card.aiUse.length)
    for (const [i, use] of card.aiUse.entries()) {
      await expect(ai.locator('tbody tr').nth(i).getByRole('cell')).toHaveText([names[use.feature], String(use.today), String(use.dailyLimit), String(use.last30Days)])
    }
    // not blocked: no block box; the back link goes to the list
    await expect(page.getByRole('region', { name: 'Blok' })).toHaveCount(0)
    await page.getByRole('link', { name: 'Foydalanuvchilar', exact: true }).last().click()
    await expect(page).toHaveURL(/\/admin\/users$/)
  })

  test('Bloklash with a reason and a note ends the user’s sessions; Blokdan chiqarish lets them back', async ({ page }) => {
    const admin = await signedInSuperAdmin(page, 'block')
    const user = await registerViaApi(page.request, uniqueUser('block'))
    const list = await (await page.request.get(`/api/admin/v1/users?search=${encodeURIComponent(user.email)}`)).json()
    const id = (list as List).users[0].id
    await page.goto(`/admin/users/${id}`)
    await expect(page.getByRole('heading', { level: 1, name: user.email })).toBeVisible()
    // each opening of the card is audited: the actions' answers update it, it is not read again
    const reads: Request[] = []
    page.on('request', (r) => r.method() === 'GET' && new URL(r.url()).pathname === `/api/admin/v1/users/${id}` && reads.push(r))

    await page.getByRole('button', { name: 'Bloklash' }).click()
    const dialog = page.getByRole('dialog', { name: 'Foydalanuvchini bloklash' })
    await expect(dialog.getByRole('radio')).toHaveCount(5)
    await expect(dialog.getByRole('radiogroup', { name: 'Sabab' })).toContainText('SpamQoidabuzarlikXavfsizlik18 yoshga to‘lmaganBoshqa')
    // the note is up to 500 characters
    const note = dialog.getByRole('textbox', { name: 'Izoh (ixtiyoriy)' })
    await note.fill('x'.repeat(510))
    await expect(note).toHaveValue('x'.repeat(500))
    await expect(dialog).toContainText('500 / 500')
    // a reason is needed first
    await expect(dialog.getByRole('button', { name: 'Bloklash' })).toBeDisabled()
    await dialog.getByRole('radio', { name: 'Qoidabuzarlik' }).check()
    await note.fill('  Spam havolalar yubordi  ')
    const sent = page.waitForRequest((r) => r.url().endsWith('/block') && r.method() === 'POST')
    await dialog.getByRole('button', { name: 'Bloklash' }).click()
    expect((await sent).postDataJSON()).toEqual({ reason: 'abuse', note: 'Spam havolalar yubordi' })
    await expect(dialog).toBeHidden()
    await expect(page.getByRole('main').getByRole('status')).toHaveText('Foydalanuvchi bloklandi')
    await expect(page.getByRole('button', { name: 'Blokdan chiqarish' })).toBeFocused() // the focus stays on the action

    const block = page.getByRole('region', { name: 'Blok' })
    await expect(block).toContainText('Qoidabuzarlik')
    await expect(block).toContainText('Spam havolalar yubordi')
    await expect(block).toContainText(admin.email)
    await expect(page.getByRole('main').getByText('Bloklangan', { exact: true }).first()).toBeVisible()
    // the user's sessions ended: the app's refresh is refused as blocked
    const refresh = await page.request.post('/api/v1/auth/refresh', { headers: { 'X-Atlas-Client': 'mobile' }, data: { refreshToken: user.refreshToken } })
    expect(refresh.status()).toBe(403)
    expect(((await refresh.json()) as { code: string }).code).toBe('ACCOUNT_BLOCKED')

    await page.getByRole('button', { name: 'Blokdan chiqarish' }).click()
    const confirm = page.getByRole('dialog', { name: 'Blokdan chiqarish' })
    await confirm.getByRole('button', { name: 'Blokdan chiqarish' }).click()
    await expect(confirm).toBeHidden()
    await expect(page.getByRole('main').getByRole('status')).toHaveText('Foydalanuvchi blokdan chiqarildi')
    await expect(page.getByRole('region', { name: 'Blok' })).toHaveCount(0)
    await expect(page.getByRole('main').getByText('Faol', { exact: true }).first()).toBeVisible()
    await expect(page.getByRole('button', { name: 'Bloklash' })).toBeFocused()
    expect(reads).toEqual([])
  })

  test('another admin got there first: the 409 is shown on the card, which then shows the block that is there', async ({ page }) => {
    await signedInSuperAdmin(page, 'block-race')
    const user = await registerViaApi(page.request, uniqueUser('race'))
    const id = ((await (await page.request.get(`/api/admin/v1/users?search=${encodeURIComponent(user.email)}`)).json()) as List).users[0].id
    await page.goto(`/admin/users/${id}`)
    await page.getByRole('button', { name: 'Bloklash' }).click()
    const dialog = page.getByRole('dialog', { name: 'Foydalanuvchini bloklash' })
    await dialog.getByRole('radio', { name: 'Xavfsizlik' }).check()
    // meanwhile another admin blocks the user for spam
    expect((await page.request.post(`/api/admin/v1/users/${id}/block`, { data: { reason: 'spam', note: null } })).status()).toBe(200)
    await dialog.getByRole('button', { name: 'Bloklash' }).click()
    await expect(dialog).toBeHidden()
    await expect(page.getByRole('main').getByRole('alert')).toHaveText('Foydalanuvchi allaqachon bloklangan')
    await expect(page.getByRole('region', { name: 'Blok' })).toContainText('Spam')
    await expect(page.getByRole('region', { name: 'Blok' })).not.toContainText('Xavfsizlik')

    // and the other way: lifted meanwhile
    await page.getByRole('button', { name: 'Blokdan chiqarish' }).click()
    expect((await page.request.post(`/api/admin/v1/users/${id}/unblock`)).status()).toBe(200)
    await page.getByRole('dialog', { name: 'Blokdan chiqarish' }).getByRole('button', { name: 'Blokdan chiqarish' }).click()
    await expect(page.getByRole('main').getByRole('alert')).toHaveText('Foydalanuvchi bloklanmagan')
    await expect(page.getByRole('region', { name: 'Blok' })).toHaveCount(0)
    await expect(page.getByRole('button', { name: 'Bloklash' })).toBeVisible()
  })

  test('the limit and a user gone meanwhile are shown in the dialog; a blocker whose record is gone is named so', async ({ page }) => {
    await signedInSuperAdmin(page, 'block-refused')
    const user = await registerViaApi(page.request, uniqueUser('refused'))
    const id = ((await (await page.request.get(`/api/admin/v1/users?search=${encodeURIComponent(user.email)}`)).json()) as List).users[0].id
    await page.route(`**/api/admin/v1/users/${id}/block`, (route) =>
      route.fulfill({ status: 429, headers: { 'retry-after': '120' }, json: { error: 'Juda ko‘p urinish. Birozdan so‘ng qayta urinib ko‘ring.', code: 'RATE_LIMITED', requestId: 'req-e2e' } }),
    )
    await page.route(`**/api/admin/v1/users/${id}/delete`, (route) => route.fulfill({ status: 404, json: { error: 'Foydalanuvchi topilmadi', code: 'NOT_FOUND', requestId: 'req-e2e' } }))
    await page.goto(`/admin/users/${id}`)
    await page.getByRole('button', { name: 'Bloklash' }).click()
    const dialog = page.getByRole('dialog', { name: 'Foydalanuvchini bloklash' })
    await dialog.getByRole('radio', { name: 'Spam' }).check()
    await dialog.getByRole('button', { name: 'Bloklash' }).click()
    await expect(dialog.getByRole('alert')).toHaveText('Juda ko‘p urinish. 2 daqiqadan so‘ng qayta urinib ko‘ring.')
    await dialog.getByRole('button', { name: 'Bekor qilish' }).last().click()

    await page.getByRole('button', { name: 'Hisobni o‘chirish' }).click()
    const del = page.getByRole('dialog', { name: 'Hisobni o‘chirish' })
    await del.getByRole('textbox', { name: 'Foydalanuvchining e-maili' }).fill(user.email)
    await del.getByRole('textbox', { name: 'Tasdiqlash kodi' }).fill('123456')
    await del.getByRole('button', { name: 'Hisobni o‘chirish' }).click()
    await expect(del.getByRole('alert')).toHaveText('Foydalanuvchi topilmadi')

    // the admin who blocked no longer exists: by is null
    await page.route(`**/api/admin/v1/users/${id}`, async (route) => {
      const real = (await (await route.fetch()).json()) as { user: Record<string, unknown> }
      await route.fulfill({
        json: { ...real, user: { ...real.user, status: 'blocked' }, block: { at: new Date().toISOString(), by: null, reason: 'other', note: null } },
        headers: { 'cache-control': 'no-store' },
      })
    })
    await page.reload()
    await expect(page.getByRole('region', { name: 'Blok' })).toContainText('Admin endi mavjud emas')
  })

  test('the result of Hisobni o‘chirish is shown even if the dialog was closed while it ran', async ({ page }) => {
    const admin = await signedInSuperAdmin(page, 'delete-escape')
    const user = await registerViaApi(page.request, uniqueUser('escape'))
    const id = ((await (await page.request.get(`/api/admin/v1/users?search=${encodeURIComponent(user.email)}`)).json()) as List).users[0].id
    let release = () => {}
    const held = new Promise<void>((resolve) => (release = resolve))
    await page.route(`**/api/admin/v1/users/${id}/delete`, async (route) => {
      await held
      await route.continue()
    })
    await page.goto(`/admin/users/${id}`)
    await page.getByRole('button', { name: 'Hisobni o‘chirish' }).click()
    const dialog = page.getByRole('dialog', { name: 'Hisobni o‘chirish' })
    await dialog.getByRole('textbox', { name: 'Foydalanuvchining e-maili' }).fill(user.email)
    await dialog.getByRole('textbox', { name: 'Tasdiqlash kodi' }).fill(await nextCode(admin))
    await dialog.getByRole('button', { name: 'Hisobni o‘chirish' }).click()
    await page.keyboard.press('Escape')
    await page.keyboard.press('Escape')
    release()
    await expect(page.getByRole('main')).toContainText('Hisob o‘chirildi')
    await expect(page.getByRole('link', { name: 'Foydalanuvchilarga qaytish' })).toBeVisible()
    await expect(page.getByRole('button', { name: 'Hisobni o‘chirish' })).toHaveCount(0)
  })

  test('Hisobni o‘chirish: the Super Admin types the e-mail and a code; the account is gone', async ({ page }) => {
    const admin: TestAdmin = await signedInSuperAdmin(page, 'delete')
    const user = await registerViaApi(page.request, uniqueUser('delete'))
    const id = ((await (await page.request.get(`/api/admin/v1/users?search=${encodeURIComponent(user.email)}`)).json()) as List).users[0].id
    await page.goto(`/admin/users/${id}`)
    await page.getByRole('button', { name: 'Hisobni o‘chirish' }).click()
    const dialog = page.getByRole('dialog', { name: 'Hisobni o‘chirish' })
    await expect(dialog).toContainText('Bu amalni ortga qaytarib bo‘lmaydi')
    const submit = dialog.getByRole('button', { name: 'Hisobni o‘chirish' })
    const email = dialog.getByRole('textbox', { name: 'Foydalanuvchining e-maili' })
    const code = dialog.getByRole('textbox', { name: 'Tasdiqlash kodi' })
    await email.fill('boshqa@example.test')
    await code.fill('123456')
    await expect(submit).toBeDisabled() // the e-mail does not match
    await email.fill(`  ${user.email.toUpperCase()} `)
    await code.fill('000000')
    await submit.click()
    await expect(dialog.getByRole('alert')).toHaveText('Kod noto‘g‘ri')
    await code.fill(await nextCode(admin))
    await submit.click()
    await expect(dialog).toBeHidden()
    await expect(page.getByRole('main').getByRole('status')).toHaveText('Hisob o‘chirildi')
    await expect(page.getByRole('main')).toContainText('Rasmlar fon jarayonida o‘chiriladi.')
    await page.getByRole('link', { name: 'Foydalanuvchilarga qaytish' }).click()
    await expect(page.getByRole('heading', { level: 1, name: 'Foydalanuvchilar' })).toBeVisible()
    expect((await page.request.get(`/api/admin/v1/users/${id}`)).status()).toBe(404)
  })

  test('Premiumni hozir tugatish (B11): a website-paid Premium is ended with a reason; nothing to end is said on the card', async ({ page }) => {
    await signedInSuperAdmin(page, 'end-premium')
    const user = await registerViaApi(page.request, uniqueUser('end-premium'))
    const id = ((await (await page.request.get(`/api/admin/v1/users?search=${encodeURIComponent(user.email)}`)).json()) as List).users[0].id
    // The suite's server takes no payment: the card is shown a Premium paid with Click; the end itself is the real server's.
    const paid = {
      premium: true,
      state: 'active',
      source: 'click',
      plan: 'monthly',
      endsAt: '2027-01-20T10:00:00Z',
      autoRenew: false,
      trialUsed: false,
      test: false,
      events: [{ kind: 'purchased', source: 'click', endsAt: '2027-01-20T10:00:00Z', at: '2026-12-20T10:00:00Z', test: false }],
    }
    let source = 'payx'
    await page.route(`**/api/admin/v1/users/${id}/subscription`, (route) => route.fulfill({ json: { subscription: { ...paid, source } }, headers: { 'cache-control': 'no-store' } }))
    const obuna = page.getByRole('region', { name: 'Obuna', exact: true })
    // Every way of the website can be ended here; PayX announces no refund, so it is the only remedy.
    for (source of ['payx', 'payme', 'click']) {
      await page.goto(`/admin/users/${id}`)
      await expect(obuna.getByRole('button', { name: 'Premiumni hozir tugatish' })).toBeVisible()
    }
    await expect(obuna.getByText('Sinov xaridi')).toHaveCount(0) // paid, not a test purchase
    await obuna.getByRole('button', { name: 'Premiumni hozir tugatish' }).click()
    const dialog = page.getByRole('dialog', { name: 'Premiumni hozir tugatish' })
    await expect(dialog).toContainText('Google Play va App Store obunasini do‘kon o‘zi qaytaradi')
    // a reason is needed
    const reason = dialog.getByRole('textbox', { name: 'Sababi' })
    await expect(dialog.getByRole('button', { name: 'Premiumni tugatish' })).toBeDisabled()
    await reason.fill('   ')
    await expect(dialog.getByRole('button', { name: 'Premiumni tugatish' })).toBeDisabled()
    await reason.fill('  Click orqali qaytarildi  ')
    const sent = page.waitForRequest((r) => r.url().endsWith(`/users/${id}/subscription/end`) && r.method() === 'POST')
    await dialog.getByRole('button', { name: 'Premiumni tugatish' }).click()
    expect((await sent).postDataJSON()).toEqual({ reason: 'Click orqali qaytarildi' })
    // the real server: this user has no website Premium (409), which the card says
    await expect(dialog).toBeHidden()
    await expect(page.getByRole('main').getByRole('alert')).toHaveText('Foydalanuvchida sayt orqali to‘langan Premium yo‘q')

    // The server's answer after an end updates the card.
    await page.route(`**/api/admin/v1/users/${id}/subscription/end`, (route) =>
      route.fulfill({
        json: { subscription: { ...paid, premium: false, state: 'expired', events: [{ kind: 'revoked', source: 'click', endsAt: null, at: '2026-12-23T10:00:00Z', test: false }, ...paid.events] } },
        headers: { 'cache-control': 'no-store' },
      }),
    )
    await obuna.getByRole('button', { name: 'Premiumni hozir tugatish' }).click()
    await dialog.getByRole('textbox', { name: 'Sababi' }).fill('Payme orqali qaytarildi')
    await dialog.getByRole('button', { name: 'Premiumni tugatish' }).click()
    await expect(page.getByRole('main').getByRole('status')).toHaveText('Premium tugatildi')
    await expect(obuna).toContainText('Bekor qilindi · Click')
    await expect(obuna.getByRole('button', { name: 'Premiumni hozir tugatish' })).toHaveCount(0)
  })

  test('a store’s test purchase is marked on the card, in its state and its history, and has nothing to end', async ({ page }) => {
    await signedInSuperAdmin(page, 'test-purchase')
    const user = await registerViaApi(page.request, uniqueUser('test-purchase'))
    const id = ((await (await page.request.get(`/api/admin/v1/users?search=${encodeURIComponent(user.email)}`)).json()) as List).users[0].id
    const subscription = {
      premium: true,
      state: 'active',
      source: 'google_play',
      plan: 'monthly',
      endsAt: '2027-01-20T10:00:00Z',
      autoRenew: true,
      trialUsed: false,
      test: true,
      events: [{ kind: 'purchased', source: 'google_play', endsAt: '2027-01-20T10:00:00Z', at: '2026-12-20T10:00:00Z', test: true }],
    }
    await page.route(`**/api/admin/v1/users/${id}/subscription`, (route) => route.fulfill({ json: { subscription }, headers: { 'cache-control': 'no-store' } }))
    await page.goto(`/admin/users/${id}`)
    const obuna = page.getByRole('region', { name: 'Obuna', exact: true })
    await expect(obuna.getByText('Sinov xaridi')).toHaveCount(2)
    await expect(obuna.getByRole('button', { name: 'Premiumni hozir tugatish' })).toHaveCount(0)
  })

  test('an Admin sees the card without Hisobni o‘chirish (a Super Admin’s action)', async ({ page }) => {
    await page.route('**/api/admin/v1/me', async (route) => {
      const real = (await (await route.fetch()).json()) as { admin: Record<string, unknown> }
      await route.fulfill({ json: { admin: { ...real.admin, role: 'admin' } }, headers: { 'cache-control': 'no-store' } })
    })
    await signedInSuperAdmin(page, 'card-admin')
    const user = await registerViaApi(page.request, uniqueUser('card-admin'))
    const id = ((await (await page.request.get(`/api/admin/v1/users?search=${encodeURIComponent(user.email)}`)).json()) as List).users[0].id
    await page.goto(`/admin/users/${id}`)
    await expect(page.getByRole('heading', { level: 1, name: user.email })).toBeVisible()
    await expect(page.getByRole('button', { name: 'Bloklash' })).toBeVisible()
    await expect(page.getByRole('button', { name: 'Hisobni o‘chirish' })).toHaveCount(0)
    await expect(page.getByRole('button', { name: 'Premiumni hozir tugatish' })).toHaveCount(0)
  })

  test('a phone-only account (B9) is named by its number in the list and the card; deleting it asks for the number', async ({ page }) => {
    // The suite's server has no SMS provider, so the account is answered here (the contract checks each answer); the
    // server's side, deleting by the typed number, is the Go integration suite's.
    const id = 'phone-only-e2e'
    const createdAt = new Date().toISOString()
    const row = { id, email: null, phone: '+998901234567', name: null, createdAt, lastActiveAt: null, items: 0, savedOutfits: 0, status: 'active', demo: false }
    await page.route('**/api/admin/v1/users?*', (route) => route.fulfill({ json: { users: [row], page: 1, pageSize: 25, total: 1 }, headers: { 'cache-control': 'no-store' } }))
    await page.route(`**/api/admin/v1/users/${id}`, (route) =>
      route.fulfill({
        json: {
          user: { id, email: null, phone: '+998901234567', name: null, createdAt, lastActiveAt: null, lastClient: null, status: 'active' },
          counts: { items: 0, savedOutfits: 0, candidatesShown: 0, conversations: 0, colorProfile: false },
          aiUse: [],
          block: null,
        },
        headers: { 'cache-control': 'no-store' },
      }),
    )
    let deleteBody: unknown = null
    await page.route(`**/api/admin/v1/users/${id}/delete`, async (route) => {
      deleteBody = route.request().postDataJSON()
      await route.fulfill({ json: { ok: true } })
    })
    await signedInSuperAdmin(page, 'users-phone')
    await openUsers(page)
    const rows = page.getByRole('table', { name: 'Foydalanuvchilar' }).locator('tbody tr')
    await expect(rows).toHaveCount(1)
    await expect(rows.first().getByRole('cell').first()).toHaveText('+998 90 123 45 67')

    await page.getByRole('link', { name: '+998 90 123 45 67' }).click()
    await expect(page.getByRole('heading', { level: 1, name: '+998 90 123 45 67' })).toBeVisible()
    await page.getByRole('button', { name: 'Hisobni o‘chirish' }).click()
    const dialog = page.getByRole('dialog', { name: 'Hisobni o‘chirish' })
    await expect(dialog).toContainText('Tasdiqlash uchun +998 90 123 45 67 ni kiriting.')
    const number = dialog.getByRole('textbox', { name: 'Foydalanuvchining telefon raqami' })
    const submit = dialog.getByRole('button', { name: 'Hisobni o‘chirish' })
    await dialog.getByRole('textbox', { name: 'Tasdiqlash kodi' }).fill('123456')
    await number.fill('+998 90 123 45 68')
    await expect(submit).toBeDisabled() // another number
    // the number in a usual form, as the server reads it
    await number.fill(' (90) 123-45-67 ')
    await submit.click()
    await expect(page.getByRole('main').getByRole('status')).toHaveText('Hisob o‘chirildi')
    expect(deleteBody).toEqual({ email: '(90) 123-45-67', code: '123456' })
  })

  test('an unknown user’s card says so, with the way back', async ({ page }) => {
    await signedInSuperAdmin(page, 'card-404')
    await page.goto('/admin/users/no-such-user')
    await expect(page.getByRole('main').getByRole('alert')).toContainText('Foydalanuvchi topilmadi')
    await expect(page.getByRole('button', { name: 'Qayta urinish' })).toHaveCount(0) // trying again cannot find it
    await expect(page.getByRole('link', { name: 'Foydalanuvchilar', exact: true }).last()).toHaveAttribute('href', '/admin/users')
  })

  test('the list and the card at 768 px stay inside the page; no axe violations at 1440 and 768', async ({ page }) => {
    await signedInSuperAdmin(page, 'users-a11y')
    const user = await registerViaApi(page.request, uniqueUser('a11y'))
    await openUsers(page)
    await search(page, user.email)
    for (const width of [1440, 768]) {
      await page.setViewportSize({ width, height: 900 })
      expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(width)
      expect((await new AxeBuilder({ page }).analyze()).violations).toEqual([])
    }
    await page.setViewportSize({ width: 1440, height: 900 })
    await page.getByRole('link', { name: user.email }).click()
    await expect(page.getByRole('heading', { level: 1, name: user.email })).toBeVisible()
    const id = new URL(page.url()).pathname.split('/').pop()!
    const check = async (what: string) => {
      for (const width of [1440, 768]) {
        await page.setViewportSize({ width, height: 900 })
        expect(await page.evaluate(() => document.documentElement.scrollWidth), `${what} at ${width}`).toBeLessThanOrEqual(width)
        expect((await new AxeBuilder({ page }).analyze()).violations, `${what} at ${width}`).toEqual([])
      }
      await page.setViewportSize({ width: 1440, height: 900 })
    }
    await page.getByRole('button', { name: 'Bloklash' }).click()
    await check('the block dialog')
    await page.keyboard.press('Escape')
    await page.getByRole('button', { name: 'Hisobni o‘chirish' }).click()
    await check('the delete dialog')
    await page.keyboard.press('Escape')
    expect((await page.request.post(`/api/admin/v1/users/${id}/block`, { data: { reason: 'other', note: 'Sinov uchun' } })).status()).toBe(200)
    await page.reload()
    await expect(page.getByRole('region', { name: 'Blok' })).toBeVisible()
    await check('the blocked card')
    await page.getByRole('button', { name: 'Blokdan chiqarish' }).click()
    await check('the unblock dialog')
  })
})
