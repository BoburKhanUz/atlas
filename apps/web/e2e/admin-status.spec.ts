import AxeBuilder from '@axe-core/playwright'
import type { Page } from '@playwright/test'
import { expect, test } from './fixtures'
import { signedInSuperAdmin } from './admin-helpers'

// Tizim holati (docs/plan/B8.md: Page map, B8.7c): every state and figure is the API's; the page asks again on "Yangilash" and every 30 seconds.
type State = 'ok' | 'slow' | 'down' | 'unknown'
type Status = {
  checkedAt: string
  api: { state: State; version: string; startedAt: string }
  database: { state: State; pingMs: number | null }
  worker: { state: State; leaderUntil: string | null }
  storage: { state: State; checkMs: number | null; checkedAt: string }
  openai: { state: State; calls: number; failed: number; medianMs: number | null }
  jobs: { kind: 'maintenance_cleanup' | 'storage_sweep' | 'ai_budget_check'; intervalMinutes: number; lastSuccessAt: string | null; state: State }[]
  queue: { waiting: number; retrying: number; failed24h: number }
  versions: { server: string; schema: number; minAppVersion: string | null }
}

const STATE: Record<State, string> = { ok: 'Ishlayapti', slow: 'Sekin', down: 'Ishlamayapti', unknown: 'Ma’lumot yo‘q' }
const JOB: Record<Status['jobs'][number]['kind'], string> = {
  maintenance_cleanup: 'Eski yozuvlarni tozalash',
  storage_sweep: 'Keraksiz rasmlarni tozalash',
  ai_budget_check: 'AI byudjetini tekshirish',
}
const isStatus = (url: string) => new URL(url).pathname === '/api/admin/v1/status'

/** Every state once, with figures worked out by hand (Tashkent is UTC+5). */
function sample(real: Status): Status {
  return {
    ...real,
    checkedAt: '2026-12-05T10:30:00Z',
    api: { state: 'ok', version: '1.4.0', startedAt: '2026-12-01T03:00:00Z' },
    database: { state: 'slow', pingMs: 340 },
    worker: { state: 'down', leaderUntil: null },
    storage: { state: 'ok', checkMs: 12, checkedAt: '2026-12-05T10:29:40Z' },
    openai: { state: 'unknown', calls: 0, failed: 0, medianMs: null },
    jobs: [
      { kind: 'maintenance_cleanup', intervalMinutes: 60, lastSuccessAt: '2026-12-05T10:00:00Z', state: 'ok' },
      { kind: 'storage_sweep', intervalMinutes: 360, lastSuccessAt: null, state: 'down' },
      { kind: 'ai_budget_check', intervalMinutes: 15, lastSuccessAt: null, state: 'unknown' },
    ],
    queue: { waiting: 3, retrying: 1, failed24h: 1250 },
    versions: { server: '1.4.0', schema: 42, minAppVersion: null },
  }
}

async function openStatus(page: Page) {
  await signedInSuperAdmin(page, 'status')
  const answer = page.waitForResponse((r) => isStatus(r.url()))
  await page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Tizim holati' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Tizim holati' })).toBeVisible()
  return (await (await answer).json()) as Status
}

const card = (page: Page, name: string) => page.getByRole('main').getByRole('region', { name, exact: true })

test.describe('admin system status', () => {
  test('the real answer: each card’s state, the scheduled jobs by name, the versions', async ({ page }) => {
    const s = await openStatus(page)
    await expect(page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Tizim holati' })).toHaveAttribute('aria-current', 'page')
    for (const [name, key] of [
      ['API', 'api'],
      ['Ma’lumotlar bazasi', 'database'],
      ['Fon ishlari', 'worker'],
      ['Fayl ombori', 'storage'],
      ['OpenAI', 'openai'],
    ] as const) {
      await expect(card(page, name), name).toContainText(STATE[s[key].state])
    }
    await expect(card(page, 'API')).toContainText(s.api.version)
    const rows = card(page, 'Rejali ishlar').locator('tbody tr')
    await expect(rows).toHaveCount(s.jobs.length)
    for (const [i, j] of s.jobs.entries()) await expect(rows.nth(i)).toContainText(JOB[j.kind])
    await expect(card(page, 'Versiyalar')).toContainText(s.versions.server)
    await expect(card(page, 'Versiyalar')).toContainText(String(s.versions.schema))
  })

  test('every state and figure as the answer gives them, in Tashkent time', async ({ page }) => {
    await page.route('**/api/admin/v1/status', async (route) => {
      await route.fulfill({ json: sample((await (await route.fetch()).json()) as Status), headers: { 'cache-control': 'no-store' } })
    })
    await openStatus(page)
    await expect(page.getByRole('main')).toContainText('Tekshirildi: 05.12.2026 15:30')

    await expect(card(page, 'API')).toContainText('Ishlayapti')
    await expect(card(page, 'API')).toContainText('Versiya: 1.4.0')
    await expect(card(page, 'API')).toContainText('Ishga tushgan: 01.12.2026 08:00')
    await expect(card(page, 'Ma’lumotlar bazasi')).toContainText('Sekin')
    await expect(card(page, 'Ma’lumotlar bazasi')).toContainText('Javob vaqti: 340 ms')
    await expect(card(page, 'Fon ishlari')).toContainText('Ishlamayapti')
    await expect(card(page, 'Fon ishlari')).toContainText('Yetakchi yo‘q')
    await expect(card(page, 'Fayl ombori')).toContainText('Ishlayapti')
    await expect(card(page, 'Fayl ombori')).toContainText('Tekshiruv: 12 ms')
    await expect(card(page, 'Fayl ombori')).toContainText('Tekshirilgan: 05.12.2026 15:29')
    await expect(card(page, 'OpenAI')).toContainText('Ma’lumot yo‘q')
    await expect(card(page, 'OpenAI')).toContainText('So‘nggi 15 daqiqada so‘rov yo‘q')

    const rows = card(page, 'Rejali ishlar').locator('tbody tr')
    await expect(rows).toHaveText([
      'Eski yozuvlarni tozalashHar 1 soatda05.12.2026 15:00Ishlayapti',
      'Keraksiz rasmlarni tozalashHar 6 soatdaHali bajarilmaganIshlamayapti',
      'AI byudjetini tekshirishHar 15 daqiqadaHali bajarilmaganMa’lumot yo‘q',
    ])
    const queue = card(page, 'Navbat')
    await expect(queue.getByRole('term')).toHaveText(['Kutmoqda', 'Qayta urinilmoqda', 'Xato (24 soat)'])
    await expect(queue.getByRole('definition')).toHaveText(['3', '1', '1 250'])
    const versions = card(page, 'Versiyalar')
    await expect(versions.getByRole('term')).toHaveText(['Server', 'Ma’lumotlar bazasi sxemasi', 'Ilovaning eng eski versiyasi'])
    await expect(versions.getByRole('definition')).toHaveText(['1.4.0', '42', 'Belgilanmagan'])
  })

  test('the worker leading and OpenAI in use: until when, the calls, the failures and the median', async ({ page }) => {
    await page.route('**/api/admin/v1/status', async (route) => {
      const s = sample((await (await route.fetch()).json()) as Status)
      await route.fulfill({
        json: {
          ...s,
          worker: { state: 'ok', leaderUntil: '2026-12-05T10:31:00Z' },
          openai: { state: 'slow', calls: 1204, failed: 300, medianMs: 16250 },
          versions: { ...s.versions, minAppVersion: '1.2.0' },
        },
        headers: { 'cache-control': 'no-store' },
      })
    })
    await openStatus(page)
    await expect(card(page, 'Fon ishlari')).toContainText('Yetakchi: 05.12.2026 15:31 gacha')
    await expect(card(page, 'OpenAI')).toContainText('Sekin')
    await expect(card(page, 'OpenAI')).toContainText('So‘nggi 15 daqiqa: 1 204 so‘rov, 300 xato')
    await expect(card(page, 'OpenAI')).toContainText('Mediana: 16 250 ms')
    await expect(card(page, 'Versiyalar').getByRole('definition').last()).toHaveText('1.2.0')
  })

  test('"Yangilash" and every 30 seconds: the page asks again and shows the new answer', async ({ page }) => {
    await page.clock.install()
    let n = 0
    await page.route('**/api/admin/v1/status', async (route) => {
      n += 1
      const s = sample((await (await route.fetch()).json()) as Status)
      await route.fulfill({ json: { ...s, database: { state: 'ok', pingMs: n } }, headers: { 'cache-control': 'no-store' } })
    })
    await openStatus(page)
    const first = n // the dashboard's own status card asked first
    await expect(card(page, 'Ma’lumotlar bazasi')).toContainText(`Javob vaqti: ${first} ms`)
    await expect(page.getByRole('main')).toContainText('Har 30 soniyada yangilanadi')

    await page.getByRole('button', { name: 'Yangilash' }).click()
    await expect(card(page, 'Ma’lumotlar bazasi')).toContainText(`Javob vaqti: ${first + 1} ms`)

    await page.clock.fastForward('00:31')
    await expect(card(page, 'Ma’lumotlar bazasi')).toContainText(`Javob vaqti: ${first + 2} ms`)
    await page.clock.fastForward('00:31')
    await expect(card(page, 'Ma’lumotlar bazasi')).toContainText(`Javob vaqti: ${first + 3} ms`)
  })

  test('a failed answer offers "Qayta urinish"; the retry shows the page', async ({ page }) => {
    await signedInSuperAdmin(page, 'status-fail') // the dashboard asks for the status too: fail only the page's answer
    let failures = 1
    await page.route('**/api/admin/v1/status', async (route) => {
      if (failures-- > 0) await route.fulfill({ status: 500, json: { error: 'Serverda xatolik yuz berdi. Keyinroq qayta urinib ko‘ring.', code: 'INTERNAL', requestId: 'req-e2e' } })
      else await route.continue()
    })
    await page.goto('/admin/status')
    await expect(page.getByRole('main').getByRole('alert')).toContainText('Ma’lumotlarni yuklab bo‘lmadi')
    await page.getByRole('button', { name: 'Qayta urinish' }).click()
    await expect(card(page, 'Rejali ishlar')).toBeVisible()
  })

  test('nothing runs past the page at 1440, 1280, 768 and 390 px; no axe violations', async ({ page }) => {
    await page.route('**/api/admin/v1/status', async (route) => {
      await route.fulfill({ json: sample((await (await route.fetch()).json()) as Status), headers: { 'cache-control': 'no-store' } })
    })
    await page.setViewportSize({ width: 1440, height: 900 })
    await openStatus(page)
    for (const width of [1440, 1280, 768, 390]) {
      await page.setViewportSize({ width, height: 900 })
      for (const name of ['API', 'Ma’lumotlar bazasi', 'Fon ishlari', 'Fayl ombori', 'OpenAI']) {
        const title = page.getByRole('main').getByRole('heading', { level: 2, name, exact: true })
        expect(await title.evaluate((el) => el.scrollWidth <= el.clientWidth), `${name} at ${width}`).toBe(true)
      }
      expect(await page.evaluate(() => document.documentElement.scrollWidth), `width ${width}`).toBeLessThanOrEqual(width)
      expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations, `axe at ${width}`).toEqual([])
    }
  })
})
