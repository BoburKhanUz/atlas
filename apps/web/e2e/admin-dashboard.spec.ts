import AxeBuilder from '@axe-core/playwright'
import type { Page, Response } from '@playwright/test'
import { expect, test } from './fixtures'
import { signedInSuperAdmin } from './admin-helpers'
import { registerViaApi, uniqueUser } from './helpers'

// The dashboard (docs/plan/B8.md: Boshqaruv paneli, stories 15, 18, 30): every figure shown is the API's.
type Figures = { calls: number; costUsd: number | null; failureShare: number | null; avgLatencyMs: number | null }
type Dashboard = {
  period: { key: string }
  users: { total: number; newUsers: { current: number; previous: number }; active: { current: number; previous: number } }
  ai: { current: Figures; previous: Figures }
  series: { unit: string; buckets: { start: string; newUsers: number; aiCalls: { feature: string; calls: number }[] }[] }
  budget: { month: string; costUsd: number | null; budgetUsd: number | null; share: number | null }
  corrections: { analysedItems: number; correctedItems: number; correctedShare: number | null }
  activity: { itemsAdded: number; candidatesShown: number; savedOutfits: number; stylistMessages: number }
}
type Status = Record<'api' | 'database' | 'worker' | 'storage' | 'openai', { state: string }> & { database: { pingMs: number | null } }
type Actor = { kind: string; name: string | null; email: string }
type Audit = { entries: { actor: Actor }[] }

/** "1 232": the panel's thousands separator, worked out here apart from the page's code. */
const spaced = (n: number) => String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ' ')
const isDashboard = (r: Response, period = '7d') => {
  const url = new URL(r.url())
  return url.pathname === '/api/admin/v1/dashboard' && (url.searchParams.get('period') ?? '7d') === period
}
/** Who made an entry, as B8.md words them: an admin by name, "Server buyrug‘i", "Server (avtomatik)", a typed e-mail with "(noma’lum)". */
const who = (a: Actor) => (a.kind === 'admin' ? (a.name ?? a.email) : a.kind === 'command' ? 'Server buyrug‘i' : a.kind === 'server' ? 'Server (avtomatik)' : `${a.email} (noma’lum)`)
const STATE = { ok: 'Ishlayapti', slow: 'Sekin', down: 'Ishlamayapti', unknown: 'Ma’lumot yo‘q' } as Record<string, string>

async function openDashboard(page: Page) {
  const dashboard = page.waitForResponse((r) => isDashboard(r))
  const status = page.waitForResponse((r) => r.url().endsWith('/api/admin/v1/status'))
  const audit = page.waitForResponse((r) => new URL(r.url()).pathname === '/api/admin/v1/audit')
  await signedInSuperAdmin(page, 'dash')
  return {
    dashboard: (await (await dashboard).json()) as Dashboard,
    status: (await (await status).json()) as Status,
    audit: (await (await audit).json()) as Audit,
  }
}

test.describe('admin dashboard', () => {
  test('the KPIs, the charts, the budget, quality, activity, the status and the last actions are the API answers', async ({ page, request }) => {
    await registerViaApi(request, uniqueUser('dash')) // at least one sign-up in the period
    const { dashboard: d, status, audit } = await openDashboard(page)
    expect(d.users.newUsers.current).toBeGreaterThan(0)
    await expect(page.getByRole('button', { name: '7 kun' })).toHaveAttribute('aria-pressed', 'true')
    // the day under the title, as the design writes it ("Juma, 4-dekabr")
    await expect(page.getByRole('heading', { level: 1, name: 'Boshqaruv paneli' }).locator('xpath=following-sibling::p')).toHaveText(
      /^(Dushanba|Seshanba|Chorshanba|Payshanba|Juma|Shanba|Yakshanba), \d{1,2}-[a-z‘]+$/,
    )

    const card = (name: string) => page.getByRole('region', { name, exact: true })
    await expect(card('Jami foydalanuvchilar')).toContainText(spaced(d.users.total))
    await expect(card('Jami foydalanuvchilar')).toContainText(`+${spaced(d.users.newUsers.current)} shu davrda`)
    // a KPI whose period and period before both counted nothing has no data yet (story 18)
    const kpi = async (name: string, current: number, previous: number) => expect(card(name)).toContainText(current + previous === 0 ? 'Hozircha ma’lumot yo‘q' : spaced(current))
    await kpi('Yangi foydalanuvchilar', d.users.newUsers.current, d.users.newUsers.previous)
    await kpi('Faol foydalanuvchilar', d.users.active.current, d.users.active.previous)
    await kpi('AI so‘rovlari', d.ai.current.calls, d.ai.previous.calls)
    // no call in either period: no data, whatever the cost reads (the server sends 0 for no call)
    const cost = d.ai.current.costUsd
    if (d.ai.current.calls + d.ai.previous.calls === 0) await expect(card('AI xarajati')).toContainText('Hozircha ma’lumot yo‘q')
    else if (cost === null) await expect(card('AI xarajati')).toContainText('Narx noma’lum')
    else await expect(card('AI xarajati')).toContainText(`$${cost.toFixed(2).replace('.', ',')}`)

    // the charts: one group (a dot, a stack of bars) per bucket, titles follow the period
    await expect(card('Yangi foydalanuvchilar · 7 kun').locator('[data-bucket]')).toHaveCount(d.series.buckets.length)
    // (the mock AI of the e2e run makes no call for these users: the stacked chart is checked below with calls put in)
    const anyCall = d.series.buckets.some((b) => b.aiCalls.some((c) => c.calls > 0))
    await expect(card('AI so‘rovlari · 7 kun').locator('[data-bucket]')).toHaveCount(anyCall ? d.series.buckets.length : 0)

    // this month's cost against the budget: the KPI's word with the month ("AI xarajati (dekabr)")
    const budget = page.getByRole('region', { name: /^AI xarajati \([a-z‘]+\)$/ })
    // the warnings line belongs to a set budget: without one no warning is sent
    if (d.budget.budgetUsd === null) {
      await expect(budget).toContainText('Byudjet belgilanmagan')
      await expect(budget).not.toContainText('70% va 90% da ogohlantirish yuboriladi')
    } else {
      await expect(budget).toContainText(`$${spaced(d.budget.budgetUsd)},00`)
      await expect(budget).toContainText('70% va 90% da ogohlantirish yuboriladi')
    }

    const activity = card('Faollik · 7 kun')
    const counts = [d.activity.itemsAdded, d.activity.candidatesShown, d.activity.savedOutfits, d.activity.stylistMessages]
    if (counts.every((n) => n === 0)) await expect(activity).toContainText('Hozircha ma’lumot yo‘q')
    else for (const n of counts) await expect(activity).toContainText(spaced(n))

    const health = card('Tizim holati')
    for (const [key, label] of [
      ['api', 'API'],
      ['database', 'Ma’lumotlar bazasi'],
      ['worker', 'Fon ishlari'],
      ['storage', 'Fayl ombori'],
      ['openai', 'OpenAI'],
    ] as const) {
      await expect(health.getByRole('listitem').filter({ hasText: label })).toContainText(STATE[status[key].state])
    }
    if (status.database.pingMs !== null) await expect(health.getByRole('listitem').filter({ hasText: 'Ma’lumotlar bazasi' })).toContainText(`${spaced(status.database.pingMs)} ms`)

    const recent = card('So‘nggi amallar').getByRole('listitem')
    await expect(recent).toHaveCount(Math.min(5, audit.entries.length))
    for (const [i, e] of audit.entries.slice(0, 5).entries()) await expect(recent.nth(i)).toContainText(who(e.actor))
  })

  test('the period switch asks the API for that period and keeps it in the address', async ({ page }) => {
    await openDashboard(page)
    for (const [label, key, title] of [
      ['Bugun', 'today', 'Bugun'],
      ['30 kun', '30d', '30 kun'],
    ] as const) {
      const answer = page.waitForResponse((r) => isDashboard(r, key))
      await page.getByRole('button', { name: label }).click()
      const d = (await (await answer).json()) as Dashboard
      expect(d.period.key).toBe(key)
      expect(new URL(page.url()).searchParams.get('period')).toBe(key)
      await expect(page.getByRole('button', { name: label })).toHaveAttribute('aria-pressed', 'true')
      await expect(page.getByRole('region', { name: `Yangi foydalanuvchilar · ${title}` }).locator('[data-bucket]')).toHaveCount(d.series.buckets.length)
      expect(d.series.unit).toBe(key === 'today' ? 'hour' : 'day')
    }
  })

  test('the AI chart stacks the five parts per bucket, with each part named and counted', async ({ page }) => {
    await page.route('**/api/admin/v1/dashboard*', async (route) => {
      const real = (await (await route.fetch()).json()) as Dashboard
      // calls put into the real answer: bucket i has i+1 of every part but the third (none)
      const buckets = real.series.buckets.map((b, i) => ({ ...b, aiCalls: b.aiCalls.map((c, p) => ({ ...c, calls: [i + 1, i + 1, 0, i + 1, i + 1][p] })) }))
      await route.fulfill({ json: { ...real, series: { ...real.series, buckets } }, headers: { 'cache-control': 'no-store' } })
    })
    const { dashboard: d } = await openDashboard(page)
    const n = d.series.buckets.length
    const chart = page.getByRole('region', { name: 'AI so‘rovlari · 7 kun', exact: true })
    await expect(chart.locator('[data-bucket]')).toHaveCount(n)
    await expect(chart.locator('[data-bucket]').first().locator('rect, path')).toHaveCount(4) // a part with no call draws nothing
    // the legend under the bars: each part, its count and its share of all calls (the design's "(40%)")
    const legend = chart.getByRole('listitem')
    const sum = (n * (n + 1)) / 2 // 1 + 2 + … + n
    await expect(legend).toHaveText([
      `Kiyim tahlili${spaced(sum)}(25%)`,
      `Obraz tushuntirishi${spaced(sum)}(25%)`,
      'Stilist suhbati0(0%)',
      `Rang tahlili${spaced(sum)}(25%)`,
      `Xarid maslahati${spaced(sum)}(25%)`,
    ])
    await expect(chart).toContainText(`Jami: ${spaced(4 * sum)}`)
    // on a phone the page does not scroll sideways: the charts' hidden figure tables take no width
    await page.setViewportSize({ width: 390, height: 844 })
    await expect(chart).toBeVisible()
    expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(390)
  })

  test('the budget card: the share in a pill and on the bar, an amber box from 70% and a red box from 90%; an unknown cost', async ({ page }) => {
    // [cost, share, the pill, the meter's value, the box]: the shown percent is cut, not rounded up, so it never reads 90% before the server warns
    const cases = [
      [184, 0.46, '46%', '46', null],
      [279.85, 0.699625, '69,9%', '69', null],
      [280, 0.7, '70%', '70', 'Oylik byudjetning 70% i ishlatildi'], // the server warns at exactly 70% too
      [312, 0.78, '78%', '78', 'Oylik byudjetning 70% i ishlatildi'],
      [359.85, 0.899625, '89,9%', '89', 'Oylik byudjetning 70% i ishlatildi'],
      [360, 0.9, '90%', '90', 'Oylik byudjetning 90% i ishlatildi'],
      [372, 0.93, '93%', '93', 'Oylik byudjetning 90% i ishlatildi'],
      [null, null, null, null, null], // story 21: the cost cannot be worked out
    ] as const
    let shown: (typeof cases)[number] = cases[0]
    await page.route('**/api/admin/v1/dashboard*', async (route) => {
      const real = (await (await route.fetch()).json()) as Dashboard
      await route.fulfill({ json: { ...real, budget: { ...real.budget, costUsd: shown[0], budgetUsd: 400, share: shown[1] } }, headers: { 'cache-control': 'no-store' } })
    })
    await openDashboard(page)
    for (const c of cases) {
      const [costUsd, , pill, valueNow, box] = c
      if (c !== shown) {
        shown = c
        const answer = page.waitForResponse((r) => isDashboard(r))
        await page.reload()
        await answer
      }
      const budget = page.getByRole('region', { name: /^AI xarajati \([a-z‘]+\)$/ })
      const meter = budget.getByRole('meter', { name: 'Byudjetning ishlatilgan qismi' })
      if (costUsd === null || pill === null) {
        await expect(budget).toContainText('Narx noma’lum / $400,00') // unknown, never $0
        await expect(budget).toContainText('Narxni hisoblash uchun ma’lumot yetarli emas')
        await expect(meter).toHaveCount(0)
      } else {
        await expect(budget).toContainText(`$${costUsd.toFixed(2).replace('.', ',')} / $400,00`)
        await expect(budget.getByTestId('budget-share')).toHaveText(pill)
        await expect(meter).toHaveAttribute('aria-valuenow', valueNow)
      }
      await expect(budget).toContainText('70% va 90% da ogohlantirish yuboriladi')
      for (const text of ['Oylik byudjetning 70% i ishlatildi', 'Oylik byudjetning 90% i ishlatildi']) {
        if (text === box) await expect(budget.getByText(text)).toBeVisible()
        else await expect(budget.getByText(text)).toHaveCount(0)
      }
    }
  })

  test('AI sifati: the failed share, the average answer and the corrected share; a share not measured has no data', async ({ page }) => {
    let measured = true
    await page.route('**/api/admin/v1/dashboard*', async (route) => {
      const real = (await (await route.fetch()).json()) as Dashboard
      const current = { ...real.ai.current, failureShare: measured ? 0.008 : null, avgLatencyMs: measured ? 2400 : null }
      const corrections = { analysedItems: 50, correctedItems: 3, correctedShare: 0.06 }
      await route.fulfill({ json: { ...real, ai: { ...real.ai, current }, corrections }, headers: { 'cache-control': 'no-store' } })
    })
    await openDashboard(page)
    const quality = page.getByRole('region', { name: 'AI sifati', exact: true })
    const row = (label: string) => quality.locator('div').filter({ has: page.getByRole('term').filter({ hasText: label }) })
    await expect(row('Xatolar')).toContainText('0,8%')
    await expect(row('O‘rtacha javob')).toContainText('2,4 s')
    await expect(row('Foydalanuvchi tuzatgan')).toContainText('6%')
    await expect(quality).toContainText('AI tomonidan aniqlangan kiyimlardan foydalanuvchilar tuzatgan ulush.')

    // no AI call left to count: both AI figures have no data, the corrected share still shows
    measured = false
    const answer = page.waitForResponse((r) => isDashboard(r))
    await page.reload()
    await answer
    await expect(row('Xatolar')).toContainText('Hozircha ma’lumot yo‘q')
    await expect(row('O‘rtacha javob')).toContainText('Hozircha ma’lumot yo‘q')
    await expect(row('Foydalanuvchi tuzatgan')).toContainText('6%')
    await expect(row('Foydalanuvchi tuzatgan')).not.toContainText('Hozircha ma’lumot yo‘q')
  })

  test('Tizim holati: each part with its state; the measured time beside it, in a warning pill when slow; none when not measured', async ({ page }) => {
    // first no OpenAI call yet (unknown, no time), then three calls that all failed (down, with their time)
    let openai: Record<string, unknown> = { state: 'unknown', calls: 0, failed: 0, medianMs: null }
    await page.route('**/api/admin/v1/status', async (route) => {
      const real = await (await route.fetch()).json()
      await route.fulfill({
        json: {
          ...real,
          api: { ...real.api, state: 'ok' },
          database: { ...real.database, state: 'ok', pingMs: 28 },
          worker: { ...real.worker, state: 'down', leaderUntil: null },
          storage: { ...real.storage, state: 'slow', checkMs: 2345 },
          openai: { ...real.openai, ...openai },
        },
        headers: { 'cache-control': 'no-store' },
      })
    })
    await openDashboard(page)
    const item = (label: string) => page.getByRole('region', { name: 'Tizim holati' }).getByRole('listitem').filter({ hasText: label })
    await expect(item('API')).toContainText('Ishlayapti')
    await expect(item('Ma’lumotlar bazasi')).toContainText('Ishlayapti')
    await expect(item('Ma’lumotlar bazasi')).toContainText('28 ms')
    await expect(item('Fon ishlari')).toContainText('Ishlamayapti')
    await expect(item('Fayl ombori')).toContainText('Sekin')
    await expect(item('Fayl ombori').getByText('2 345 ms')).toHaveClass(/bg-warning-soft/)
    await expect(item('OpenAI')).toContainText('Ma’lumot yo‘q')
    await expect(item('OpenAI')).not.toContainText(' ms')
    // the slow time stays inside its row (a fixed column let it run into the card's padding)
    const line = await item('Fayl ombori').boundingBox()
    const pill = await item('Fayl ombori').getByText('2 345 ms').boundingBox()
    expect(pill!.x + pill!.width).toBeLessThanOrEqual(line!.x + line!.width)

    openai = { state: 'down', calls: 3, failed: 3, medianMs: 900 }
    const again = page.waitForResponse((r) => r.url().endsWith('/api/admin/v1/status'))
    await page.reload()
    await again
    await expect(item('OpenAI')).toContainText('Ishlamayapti')
    await expect(item('OpenAI')).toContainText('900 ms')
  })

  test('So‘nggi amallar names each kind of author as B8.md words them', async ({ page }) => {
    const entry = (id: number, actor: Record<string, unknown>, action: string) => ({ id, at: new Date().toISOString(), actor, action, target: null, details: {}, ip: null })
    await page.route('**/api/admin/v1/audit*', (route) =>
      route.fulfill({
        json: {
          entries: [
            entry(4, { kind: 'admin', id: '00000000-0000-4000-8000-000000000001', name: 'Aziz Karimov', email: 'aziz@example.com' }, 'admin.signed_in'),
            entry(3, { kind: 'command', id: null, name: null, email: 'new@example.com' }, 'admin.created_by_command'),
            entry(2, { kind: 'server', id: null, name: null, email: '' }, 'ai.budget_warning_sent'),
            entry(1, { kind: 'unknown', id: null, name: null, email: 'stranger@example.com' }, 'admin.sign_in_failed'),
          ],
          page: 1,
          pageSize: 50,
          total: 4,
          admins: [],
        },
        headers: { 'cache-control': 'no-store' },
      }),
    )
    await openDashboard(page)
    const items = page.getByRole('region', { name: 'So‘nggi amallar' }).getByRole('listitem')
    await expect(items).toHaveCount(4)
    await expect(items.nth(0)).toContainText('Aziz Karimov · Tizimga kirdi')
    await expect(items.nth(1)).toContainText('Server buyrug‘i · Admin server buyrug‘i bilan yaratildi')
    await expect(items.nth(2)).toContainText('Server (avtomatik) · AI byudjeti ogohlantirishi yuborildi')
    await expect(items.nth(3)).toContainText('stranger@example.com (noma’lum) · Kirish muvaffaqiyatsiz')
  })

  test('the five KPIs share one row from 1400 px; at 1280 px they take two rows and no title is cut', async ({ page }) => {
    await page.setViewportSize({ width: 1440, height: 900 })
    await openDashboard(page)
    const names = ['Jami foydalanuvchilar', 'Yangi foydalanuvchilar', 'Faol foydalanuvchilar', 'AI so‘rovlari', 'AI xarajati']
    const tops = async () => Promise.all(names.map(async (name) => (await page.getByRole('region', { name, exact: true }).boundingBox())!.y))
    expect(new Set(await tops()).size).toBe(1)
    // no title runs out of its box, in the five-column rows (narrowest at 1400) and in the three-column ones
    const uncut = async (width: number) => {
      for (const name of names) {
        const title = page.getByRole('heading', { level: 2, name, exact: true })
        expect(await title.evaluate((el) => el.scrollWidth <= el.clientWidth), `${name} at ${width}`).toBe(true)
      }
    }
    await uncut(1440)
    await page.setViewportSize({ width: 1400, height: 900 })
    await expect.poll(async () => new Set(await tops()).size).toBe(1)
    await uncut(1400)
    await page.setViewportSize({ width: 1280, height: 900 })
    await expect.poll(async () => new Set(await tops()).size).toBe(2)
    await uncut(1280)
  })

  test('a period with nothing: each card says "Hozircha ma’lumot yo‘q", not zeros as if measured', async ({ page }) => {
    await page.route('**/api/admin/v1/dashboard*', async (route) => {
      const real = (await (await route.fetch()).json()) as Dashboard
      // the figures the server sends for a period with no call (cost 0, not unknown)
      const zero: Figures & Record<string, unknown> = { calls: 0, failures: 0, failureShare: null, avgLatencyMs: null, inputTokens: 0, outputTokens: 0, costUsd: 0 }
      const empty: Dashboard = {
        ...real,
        users: { total: 0, newUsers: { current: 0, previous: 0 }, active: { current: 0, previous: 0 } },
        ai: { current: zero, previous: zero },
        series: { ...real.series, buckets: real.series.buckets.map((b) => ({ ...b, newUsers: 0, aiCalls: b.aiCalls.map((c) => ({ ...c, calls: 0 })) })) },
        corrections: { analysedItems: 0, correctedItems: 0, correctedShare: null },
        activity: { itemsAdded: 0, candidatesShown: 0, savedOutfits: 0, stylistMessages: 0 },
      }
      await route.fulfill({ json: empty, headers: { 'cache-control': 'no-store' } })
    })
    await page.route('**/api/admin/v1/audit*', (route) => route.fulfill({ json: { entries: [], page: 1, pageSize: 50, total: 0, admins: [] }, headers: { 'cache-control': 'no-store' } }))
    await openDashboard(page)
    const kpis = ['Jami foydalanuvchilar', 'Yangi foydalanuvchilar', 'Faol foydalanuvchilar', 'AI so‘rovlari', 'AI xarajati']
    for (const name of [...kpis, 'Yangi foydalanuvchilar · 7 kun', 'AI so‘rovlari · 7 kun', 'AI sifati', 'Faollik · 7 kun', 'So‘nggi amallar']) {
      const card = page.getByRole('region', { name, exact: true })
      await expect(card, name).toContainText('Hozircha ma’lumot yo‘q')
      await expect(card.locator('[data-bucket]'), name).toHaveCount(0)
    }
  })

  test('a failed dashboard answer: its cards offer "Qayta urinish"; the status and the last actions still show', async ({ page }) => {
    let failures = 1
    await page.route('**/api/admin/v1/dashboard*', async (route) => {
      if (failures-- > 0) {
        await route.fulfill({ status: 500, json: { error: 'Serverda xatolik yuz berdi. Keyinroq qayta urinib ko‘ring.', code: 'INTERNAL', requestId: 'e2e' } })
      } else {
        await route.continue()
      }
    })
    const { status } = await openDashboard(page)
    const failed = page.getByRole('main').getByRole('alert').filter({ hasText: 'Ma’lumotlarni yuklab bo‘lmadi' })
    await expect(failed).toHaveCount(1) // one message for the cards of the one answer
    await expect(page.getByRole('region', { name: 'Tizim holati' })).toContainText(STATE[status.api.state])
    await expect(page.getByRole('region', { name: 'So‘nggi amallar' }).getByRole('listitem').first()).toBeVisible()

    const again = page.waitForResponse((r) => isDashboard(r) && r.status() === 200)
    await failed.getByRole('button', { name: 'Qayta urinish' }).click()
    await again
    await expect(failed).toHaveCount(0)
    await expect(page.getByRole('region', { name: 'Jami foydalanuvchilar', exact: true })).toBeVisible()
  })

  test('at 768 px the menu folds into a button; open, it holds the focus and the page behind is out of reach', async ({ page }) => {
    await page.setViewportSize({ width: 768, height: 1000 })
    await openDashboard(page)
    const menu = page.getByRole('navigation', { name: 'Asosiy menyu' })
    await expect(menu).toBeHidden()
    const toggle = page.getByRole('button', { name: 'Menyu', exact: true })
    await expect(toggle).toHaveAttribute('aria-expanded', 'false')
    await toggle.click()
    await expect(menu).toBeVisible()
    await expect(toggle).toHaveAttribute('aria-expanded', 'true')
    const dialog = page.getByRole('dialog', { name: 'Asosiy menyu' })
    await expect(dialog).toHaveAttribute('aria-modal', 'true')
    await expect(dialog.getByRole('button', { name: 'Menyuni yopish' })).toBeFocused() // the focus went into the menu
    const behindInert = () => page.locator('main').evaluate((el) => el.closest('[inert]') !== null)
    expect(await behindInert()).toBe(true) // the page behind takes no focus or click
    for (let i = 0; i < 8; i++) {
      await page.keyboard.press('Tab')
      expect(await dialog.evaluate((el) => el.contains(document.activeElement))).toBe(true)
    }
    await page.keyboard.press('Escape')
    await expect(menu).toBeHidden()
    await expect(toggle).toBeFocused() // back to the button that opened it
    expect(await behindInert()).toBe(false)
    expect(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth)).toBe(true) // no sideways scroll
  })

  for (const width of [1440, 1280, 768]) {
    test(`at ${width} px the dashboard has no WCAG A/AA violation`, async ({ page }) => {
      await page.setViewportSize({ width, height: 900 })
      await openDashboard(page)
      await page.waitForLoadState('networkidle')
      const { violations } = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()
      expect(violations.map((v) => `${v.id}: ${v.help} — ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`)).toEqual([])
    })
  }
})
