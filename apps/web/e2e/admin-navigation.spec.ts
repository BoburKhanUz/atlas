import type { Page, Route } from '@playwright/test'
import { expect, test } from './fixtures'
import { createSuperAdmin, enterPassword, nextCode, readEnrolmentKey, signedInSuperAdmin } from './admin-helpers'
import { registerViaApi, uniqueUser } from './helpers'

// Moving between the panel's pages: a click opens the page before the server answers, and a page seen before shows its
// last answer while a fresh one is asked for (src/lib/admin/answers.ts). A held request stands for a slow network.

const API = '/api/admin/v1'
const menu = (page: Page) => page.getByRole('navigation', { name: 'Asosiy menyu' })
const title = (page: Page, name: string) => page.getByRole('heading', { level: 1, name, exact: true })
const users = (page: Page) => page.getByRole('table', { name: 'Foydalanuvchilar' })
const loading = (page: Page) => page.getByRole('main').getByText('Yuklanmoqda…', { exact: true })
const refreshing = (page: Page) => page.getByRole('status').filter({ hasText: 'Yangilanmoqda…' })

/** Holds the requests `which` picks until the returned function lets them go (and stops holding). */
async function hold(page: Page, which: (url: URL, route: Route) => boolean) {
  const held: (() => void)[] = []
  let open = false
  await page.route('**/*', async (route) => {
    if (open || !which(new URL(route.request().url()), route)) return route.fallback()
    await new Promise<void>((go) => held.push(go))
    await route.fallback()
  })
  return {
    count: () => held.length,
    release: () => {
      open = true
      held.forEach((go) => go())
    },
  }
}
const api = (path: string) => (url: URL) => url.pathname === `${API}${path}`
/** The server's answer for a page of the panel (not a prefetch of it). */
const pageAnswer = (url: URL, route: Route) => url.searchParams.has('_rsc') && route.request().headers()['next-router-prefetch'] === undefined

/** The paths of the pages fetched ahead so far: whole (the menu's), or as their frame (a list's rows). */
function fetchedAhead(page: Page) {
  const paths = new Set<string>()
  // At the answer, not at the request's end: CI's Chromium did not report the end of most of these. That the page is
  // really here shows when it opens while every new request is held.
  page.on('response', (r) => {
    const url = new URL(r.url())
    if (r.ok() && url.searchParams.has('_rsc') && r.request().headers()['next-router-segment-prefetch'] === undefined) paths.add(url.pathname)
  })
  return paths
}

async function openFromMenu(page: Page, link: string) {
  await menu(page).getByRole('link', { name: link, exact: true }).click()
}

test.describe('moving between the admin pages', () => {
  test('every page of the menu opens, and is the current one, before the server answers', async ({ page }) => {
    const ahead = fetchedAhead(page)
    await signedInSuperAdmin(page, 'nav')
    const menuPaths = await menu(page).getByRole('link').evaluateAll((links) => links.map((a) => new URL((a as HTMLAnchorElement).href).pathname))
    await expect.poll(() => menuPaths.filter((p) => !ahead.has(p))).toEqual([])
    const slow = await hold(page, (url, route) => url.searchParams.has('_rsc') || (url.pathname.startsWith(API) && route.request().method() === 'GET'))
    for (const name of [
      'Analitika',
      'Foydalanuvchilar',
      'Garderob statistikasi',
      'Obrazlar statistikasi',
      'AI markazi',
      'Shikoyatlar',
      'Xatoliklar',
      'Obuna va to‘lovlar',
      'Tizim sozlamalari',
      'Tizim holati',
      'Audit jurnali',
      'Adminlar',
    ]) {
      await openFromMenu(page, name)
      await expect(title(page, name)).toBeVisible({ timeout: 2_000 })
      await expect(menu(page).getByRole('link', { name, exact: true })).toHaveAttribute('aria-current', 'page')
    }
    await expect(loading(page)).toHaveCount(1)
    slow.release()
    await expect(page.getByRole('main').getByRole('table')).toBeVisible()
  })

  test('an entry pressed before its page was fetched ahead is marked at once', async ({ page }) => {
    await signedInSuperAdmin(page, 'nav-early')
    const slow = await hold(page, (url) => url.searchParams.has('_rsc'))
    await page.reload()
    await expect(title(page, 'Boshqaruv paneli')).toBeVisible()
    const colour = (name: string) => menu(page).getByRole('link', { name, exact: true }).evaluate((el) => getComputedStyle(el).color)
    const current = await colour('Boshqaruv paneli')
    expect(await colour('Analitika')).not.toBe(current)
    await openFromMenu(page, 'Analitika')
    await expect.poll(() => colour('Analitika')).toBe(current)
    await expect(title(page, 'Boshqaruv paneli')).toBeVisible()
    slow.release()
    await expect(title(page, 'Analitika')).toBeVisible()
  })

  test("a user's card opens as its frame before the server answers", async ({ page }) => {
    const user = await registerViaApi(page.request, uniqueUser('nav-card'))
    const ahead = fetchedAhead(page)
    await signedInSuperAdmin(page, 'nav-card')
    await openFromMenu(page, 'Foydalanuvchilar')
    const card = await users(page).getByRole('link', { name: user.email }).getAttribute('href')
    await expect.poll(() => ahead.has(card!)).toBe(true)
    const slow = await hold(page, pageAnswer)
    await users(page).getByRole('link', { name: user.email }).click()
    await expect(title(page, 'Foydalanuvchi kartasi')).toBeVisible({ timeout: 2_000 })
    await expect(loading(page)).toHaveCount(1)
    slow.release()
    await expect(title(page, user.email)).toBeVisible()
  })

  test('a page seen before shows its last answer, says it is being refreshed, then the fresh one; another filter shows none of it', async ({ page }) => {
    const first = await registerViaApi(page.request, uniqueUser('nav-old'))
    await signedInSuperAdmin(page, 'nav-seen')
    await openFromMenu(page, 'Foydalanuvchilar')
    await expect(users(page).getByRole('link', { name: first.email })).toBeVisible()
    await openFromMenu(page, 'Analitika')
    await expect(title(page, 'Analitika')).toBeVisible()

    const second = await registerViaApi(page.request, uniqueUser('nav-new'))
    const slow = await hold(page, api('/users'))
    await openFromMenu(page, 'Foydalanuvchilar')
    await expect(users(page).getByRole('link', { name: first.email })).toBeVisible()
    await expect(refreshing(page)).toBeVisible()
    expect(slow.count()).toBe(1)
    await expect(users(page).getByRole('link', { name: second.email })).toHaveCount(0)

    await page.getByRole('combobox', { name: 'Holat' }).selectOption({ label: 'Bloklangan' })
    await expect(loading(page)).toHaveCount(1)
    await expect(users(page)).toHaveCount(0)
    await page.goBack()
    await expect(users(page).getByRole('link', { name: first.email })).toBeVisible()

    slow.release()
    await expect(users(page).getByRole('link', { name: second.email })).toBeVisible()
    await expect(refreshing(page)).toHaveCount(0)
  })

  test('a refresh that fails shows the failure in place of the old answer', async ({ page }) => {
    const user = await registerViaApi(page.request, uniqueUser('nav-fail'))
    await signedInSuperAdmin(page, 'nav-fail')
    await openFromMenu(page, 'Foydalanuvchilar')
    await expect(users(page).getByRole('link', { name: user.email })).toBeVisible()
    await openFromMenu(page, 'Audit jurnali')
    await expect(title(page, 'Audit jurnali')).toBeVisible()

    const isList = (url: URL) => url.pathname === `${API}/users`
    await page.route(isList, (route) => route.fulfill({ status: 500, json: { error: 'Serverda xatolik', code: 'INTERNAL', requestId: 'e2e' } }))
    await openFromMenu(page, 'Foydalanuvchilar')
    await expect(page.getByRole('main').getByRole('alert')).toContainText('Serverda xatolik')
    await expect(users(page)).toHaveCount(0)
    await page.unroute(isList)
    await page.getByRole('button', { name: 'Qayta urinish' }).click()
    await expect(users(page).getByRole('link', { name: user.email })).toBeVisible()
  })

  test('an ended session takes the last answer off the page, before the sign-in page has come', async ({ page }) => {
    const user = await registerViaApi(page.request, uniqueUser('nav-ended'))
    await signedInSuperAdmin(page, 'nav-ended')
    await openFromMenu(page, 'Foydalanuvchilar')
    await expect(users(page).getByRole('link', { name: user.email })).toBeVisible()
    await openFromMenu(page, 'Audit jurnali')
    await expect(title(page, 'Audit jurnali')).toBeVisible() // its own table then, not the one before
    await expect(page.getByRole('main').getByRole('table')).toBeVisible()

    await page.context().clearCookies()
    const signIn = await hold(page, (url) => url.pathname === '/admin/login')
    const refusal = await hold(page, api('/users'))
    await openFromMenu(page, 'Foydalanuvchilar')
    await expect(users(page).getByRole('link', { name: user.email })).toBeVisible() // until the server has refused
    refusal.release()
    await expect.poll(() => signIn.count()).toBeGreaterThan(0)
    await expect(users(page)).toHaveCount(0)
    await expect(page.getByText(user.email)).toHaveCount(0)
    signIn.release()
    await expect(page.getByText('Seans tugadi')).toBeVisible()
  })

  test('the list of subscriptions, whose every reading is recorded, is never shown from memory', async ({ page }) => {
    await signedInSuperAdmin(page, 'nav-subs')
    const list = page.getByRole('table', { name: 'Obunalar' }).or(page.getByText('Obunalar topilmadi', { exact: true }))
    await openFromMenu(page, 'Obuna va to‘lovlar')
    await expect(list).toBeVisible()
    await openFromMenu(page, 'Analitika')
    await expect(title(page, 'Analitika')).toBeVisible()
    const slow = await hold(page, api('/subscriptions'))
    await openFromMenu(page, 'Obuna va to‘lovlar')
    await expect.poll(() => slow.count()).toBe(1)
    await expect(page.getByRole('heading', { level: 2, name: 'Obunalar' })).toBeVisible()
    await expect(list).toHaveCount(0)
    slow.release()
    await expect(list).toBeVisible()
  })

  test('after a change nothing older is shown; the settings and a user’s card are never shown from memory', async ({ page }) => {
    const user = await registerViaApi(page.request, uniqueUser('nav-change'))
    await signedInSuperAdmin(page, 'nav-change')
    await openFromMenu(page, 'Tizim sozlamalari')
    await expect(page.getByRole('main').getByRole('tab').first()).toBeVisible()
    await openFromMenu(page, 'Foydalanuvchilar')
    await users(page).getByRole('link', { name: user.email }).click()
    await expect(title(page, user.email)).toBeVisible()

    let slow = await hold(page, (url) => url.pathname.startsWith(`${API}/users/`) || url.pathname === `${API}/settings`)
    await openFromMenu(page, 'Foydalanuvchilar')
    await users(page).getByRole('link', { name: user.email }).click()
    await expect(loading(page)).toHaveCount(1)
    await expect(title(page, user.email)).toHaveCount(0)
    await openFromMenu(page, 'Tizim sozlamalari')
    await expect(loading(page)).toHaveCount(1)
    await expect(page.getByRole('main').getByRole('tab')).toHaveCount(0)
    slow.release()

    await openFromMenu(page, 'Foydalanuvchilar')
    await users(page).getByRole('link', { name: user.email }).click()
    await page.getByRole('button', { name: 'Bloklash' }).click()
    const dialog = page.getByRole('dialog')
    await dialog.getByRole('radio', { name: 'Spam' }).check()
    await dialog.getByRole('button', { name: 'Bloklash' }).click()
    await expect(page.getByRole('button', { name: 'Blokdan chiqarish' })).toBeVisible()

    slow = await hold(page, api('/users'))
    await openFromMenu(page, 'Foydalanuvchilar')
    await expect(loading(page)).toHaveCount(1)
    await expect(users(page)).toHaveCount(0)
    slow.release()
    await expect(users(page).getByRole('row').filter({ hasText: user.email })).toContainText('Bloklangan')
  })

  test('nothing seen before a sign-out is shown after another sign-in, nor in another open tab', async ({ page, context }) => {
    const user = await registerViaApi(page.request, uniqueUser('nav-out'))
    await signedInSuperAdmin(page, 'nav-out')
    await openFromMenu(page, 'Foydalanuvchilar')
    await expect(users(page).getByRole('link', { name: user.email })).toBeVisible()
    const tab = await context.newPage()
    await tab.goto('/admin/users')
    await expect(users(tab).getByRole('link', { name: user.email })).toBeVisible()
    await openFromMenu(tab, 'Analitika')
    await expect(title(tab, 'Analitika')).toBeVisible()

    await page.getByRole('button', { name: 'Chiqish' }).click()
    await expect(page.getByLabel('Parol', { exact: true })).toBeVisible()

    // The other tab still stands on its page; what it saw is gone, and the ended session sends it to the sign-in page.
    const inTab = await hold(tab, api('/users'))
    await openFromMenu(tab, 'Foydalanuvchilar')
    await expect(loading(tab)).toHaveCount(1)
    await expect(users(tab)).toHaveCount(0)
    inTab.release()
    await expect(tab.getByText('Seans tugadi')).toBeVisible()

    const other = createSuperAdmin('nav-other')
    await enterPassword(page, other)
    await readEnrolmentKey(page, other)
    await page.getByLabel('Kodni kiriting').fill(await nextCode(other))
    await page.getByRole('button', { name: 'Tasdiqlash' }).click()
    await expect(title(page, 'Boshqaruv paneli')).toBeVisible()
    const slow = await hold(page, api('/users'))
    await openFromMenu(page, 'Foydalanuvchilar')
    await expect(loading(page)).toHaveCount(1)
    await expect(users(page)).toHaveCount(0)
    slow.release()
    await expect(users(page).getByRole('link', { name: user.email })).toBeVisible()
  })
})
