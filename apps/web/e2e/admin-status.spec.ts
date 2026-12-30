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
  worker: { state: State; leaderUntil: string | null; beatAt: string | null }
  storage: { state: State; checkMs: number | null; checkedAt: string }
  openai: { state: State; calls: number; failed: number; medianMs: number | null }
  jobs: { kind: 'maintenance_cleanup' | 'storage_sweep' | 'ai_budget_check' | 'wardrobe_remove_rejected_uploads' | 'stylist_end_abandoned_answers' | 'telegram_webhook_check' | 'telegram_notices' | 'payx_check'; intervalMinutes: number; lastSuccessAt: string | null; state: State }[]
  queue: { waiting: number; retrying: number; failed24h: number }
  versions: { server: string; schema: number; minAppVersion: string | null; android: string | null; ios: string | null }
  appPolicy: { state: State; policy: 'ok' | 'stale' | 'unavailable'; since: string | null; invalidKeys: string[] }
}

const STATE: Record<State, string> = { ok: 'Ishlayapti', slow: 'Sekin', down: 'Ishlamayapti', unknown: 'Ma’lumot yo‘q' }
const JOB: Record<Status['jobs'][number]['kind'], string> = {
  maintenance_cleanup: 'Eski yozuvlarni tozalash',
  storage_sweep: 'Keraksiz rasmlarni tozalash',
  ai_budget_check: 'AI byudjetini tekshirish',
  wardrobe_remove_rejected_uploads: 'Kiyim deb tanilmagan rasmlarni o‘chirish',
  stylist_end_abandoned_answers: 'Javobsiz qolgan stilist xabarlari va kiyim tanlovlarini yakunlash',
  telegram_webhook_check: 'Telegram bot aloqasini tekshirish',
  telegram_notices: 'Telegram bildirishnomalarini yuborish',
  payx_check: 'PayX to‘lovlarini tekshirish',
}
const isStatus = (url: string) => new URL(url).pathname === '/api/admin/v1/status'

/** Every state once, with figures worked out by hand (Tashkent is UTC+5). */
function sample(real: Status): Status {
  return {
    ...real,
    checkedAt: '2026-12-05T10:30:00Z',
    api: { state: 'ok', version: '1.4.0', startedAt: '2026-12-01T03:00:00Z' },
    database: { state: 'slow', pingMs: 340 },
    worker: { state: 'down', leaderUntil: null, beatAt: '2026-12-05T10:27:59Z' },
    storage: { state: 'ok', checkMs: 12, checkedAt: '2026-12-05T10:29:40Z' },
    openai: { state: 'unknown', calls: 0, failed: 0, medianMs: null },
    jobs: [
      { kind: 'maintenance_cleanup', intervalMinutes: 60, lastSuccessAt: '2026-12-05T10:00:00Z', state: 'ok' },
      { kind: 'storage_sweep', intervalMinutes: 360, lastSuccessAt: null, state: 'down' },
      { kind: 'ai_budget_check', intervalMinutes: 15, lastSuccessAt: null, state: 'unknown' },
      { kind: 'wardrobe_remove_rejected_uploads', intervalMinutes: 60, lastSuccessAt: '2026-12-05T10:05:00Z', state: 'ok' },
      { kind: 'stylist_end_abandoned_answers', intervalMinutes: 5, lastSuccessAt: '2026-12-05T10:08:00Z', state: 'ok' },
      { kind: 'telegram_webhook_check', intervalMinutes: 5, lastSuccessAt: '2026-12-05T10:26:00Z', state: 'ok' },
      { kind: 'telegram_notices', intervalMinutes: 1, lastSuccessAt: '2026-12-05T10:29:00Z', state: 'ok' },
    ],
    queue: { waiting: 3, retrying: 1, failed24h: 1250 },
    versions: { server: '1.4.0', schema: 42, minAppVersion: null, android: '1.1.0', ios: null },
    appPolicy: { state: 'down', policy: 'stale', since: '2026-12-05T10:20:00Z', invalidKeys: [] },
  }
}

/** Signed in on the dashboard, its own status card answered (so a later answer is the status page's own). */
async function onDashboard(page: Page, label: string) {
  await signedInSuperAdmin(page, label)
  await expect(page.getByRole('region', { name: 'Tizim holati' }).getByRole('listitem').first()).toBeVisible()
}

async function openStatus(page: Page) {
  await onDashboard(page, 'status')
  const answer = page.waitForResponse((r) => isStatus(r.url()))
  await page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Tizim holati' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Tizim holati' })).toBeVisible()
  return (await (await answer).json()) as Status
}

const card = (page: Page, name: string) => page.getByRole('main').getByRole('region', { name, exact: true })

test.describe('admin system status', () => {
  test('the real answer: each card’s state, the scheduled jobs by name, the versions', async ({ page }) => {
    const s = await openStatus(page)
    const menu = page.getByRole('navigation', { name: 'Asosiy menyu' })
    await expect(menu.getByRole('link', { name: 'Tizim holati' })).toHaveAttribute('aria-current', 'page')
    // in the menu right after Tizim sozlamalari (docs/plan/B8.md: Menu and top bar; W3.md)
    const items = await menu.getByRole('listitem').allTextContents()
    expect(items.indexOf('Tizim holati')).toBe(items.indexOf('Tizim sozlamalari') + 1)
    expect(items.indexOf('Tizim sozlamalari')).toBeGreaterThan(0)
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
    // The suite's worker beats from its start (P0-A).
    expect(s.worker.beatAt).not.toBeNull()
    await expect(card(page, 'Fon ishlari')).toContainText('Oxirgi signal:')
    const rows = card(page, 'Rejali ishlar').locator('tbody tr')
    await expect(rows).toHaveCount(s.jobs.length)
    for (const [i, j] of s.jobs.entries()) await expect(rows.nth(i)).toContainText(JOB[j.kind])
    await expect(card(page, 'Versiyalar').getByRole('definition')).toHaveText([
      s.versions.server,
      String(s.versions.schema),
      s.versions.android ?? 'Belgilanmagan',
      s.versions.ios ?? 'Belgilanmagan',
      s.versions.minAppVersion ?? 'Belgilanmagan',
    ])
    await expect(card(page, 'Ilova siyosati')).toContainText(STATE[s.appPolicy.state])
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
    await expect(card(page, 'Fon ishlari')).toContainText('Oxirgi signal: 2 daqiqa oldin') // 10:27:59 to 10:30:00, rounded down
    await expect(card(page, 'Fayl ombori')).toContainText('Ishlayapti')
    await expect(card(page, 'Fayl ombori')).toContainText('Tekshiruv: 12 ms')
    await expect(card(page, 'Fayl ombori')).toContainText('Tekshirilgan: 05.12.2026 15:29')
    await expect(card(page, 'OpenAI')).toContainText('Ma’lumot yo‘q')
    await expect(card(page, 'OpenAI')).toContainText('So‘nggi 15 daqiqada so‘rov yo‘q')

    const rows = card(page, 'Rejali ishlar').locator('tbody tr')
    await expect(rows).toHaveText([
      'Eski yozuvlarni tozalashHar 1 soatda05.12.2026 15:00Ishlayapti',
      'Keraksiz rasmlarni tozalashHar 6 soatdaHozircha ma’lumot yo‘qIshlamayapti',
      'AI byudjetini tekshirishHar 15 daqiqadaHozircha ma’lumot yo‘qMa’lumot yo‘q',
      'Kiyim deb tanilmagan rasmlarni o‘chirishHar 1 soatda05.12.2026 15:05Ishlayapti',
      'Javobsiz qolgan stilist xabarlari va kiyim tanlovlarini yakunlashHar 5 daqiqada05.12.2026 15:08Ishlayapti',
      'Telegram bot aloqasini tekshirishHar 5 daqiqada05.12.2026 15:26Ishlayapti',
      'Telegram bildirishnomalarini yuborishHar 1 daqiqada05.12.2026 15:29Ishlayapti',
    ])
    const queue = card(page, 'Navbat')
    await expect(queue.getByRole('term')).toHaveText(['Kutmoqda', 'Qayta urinilmoqda', 'Xato (24 soat)'])
    await expect(queue.getByRole('definition')).toHaveText(['3', '1', '1 250'])
    const versions = card(page, 'Versiyalar')
    await expect(versions.getByRole('term')).toHaveText([
      'Server',
      'Ma’lumotlar bazasi sxemasi',
      'Android: majburiy minimal versiya',
      'iOS: majburiy minimal versiya',
      'Platformasiz so‘rovlar: eng eski versiya (server sozlamasi)',
    ])
    await expect(versions.getByRole('definition')).toHaveText(['1.4.0', '42', '1.1.0', 'Belgilanmagan', 'Belgilanmagan'])
    // Ilova siyosati (docs/plan/P0-app-policy.md): the policy the server uses is not the saved one, since when.
    const policy = card(page, 'Ilova siyosati')
    await expect(policy).toContainText('Ishlamayapti')
    await expect(policy).toContainText('Sozlamalar o‘qilmadi: oxirgi to‘g‘ri qiymat ishlatilmoqda')
    await expect(policy).toContainText('05.12.2026 15:20 dan beri')
  })

  test('Ilova siyosati: a stored setting that is not valid is named, by the settings page’s words', async ({ page }) => {
    await page.route('**/api/admin/v1/status', async (route) => {
      const s = sample((await (await route.fetch()).json()) as Status)
      await route.fulfill({
        json: { ...s, appPolicy: { state: 'slow', policy: 'ok', since: '2026-12-05T10:00:00Z', invalidKeys: ['app.android.forceUpdate'] } },
        headers: { 'cache-control': 'no-store' },
      })
    })
    await openStatus(page)
    const policy = card(page, 'Ilova siyosati')
    await expect(policy).toContainText('Sekin')
    await expect(policy).toContainText('Siyosat ishlayapti')
    await expect(policy).toContainText('Android: majburiy yangilash')
  })

  test('the worker leading and OpenAI in use: until when, the calls, the failures and the median', async ({ page }) => {
    await page.route('**/api/admin/v1/status', async (route) => {
      const s = sample((await (await route.fetch()).json()) as Status)
      await route.fulfill({
        json: {
          ...s,
          worker: { state: 'ok', leaderUntil: '2026-12-05T10:31:00Z', beatAt: '2026-12-05T10:29:35Z' },
          openai: { state: 'slow', calls: 1204, failed: 300, medianMs: 16250 },
          versions: { ...s.versions, minAppVersion: '1.2.0' },
        },
        headers: { 'cache-control': 'no-store' },
      })
    })
    await openStatus(page)
    await expect(card(page, 'Fon ishlari')).toContainText('Yetakchi: 05.12.2026 15:31 gacha')
    await expect(card(page, 'Fon ishlari')).toContainText('Oxirgi signal: 25 soniya oldin')
    await expect(card(page, 'OpenAI')).toContainText('Sekin')
    await expect(card(page, 'OpenAI')).toContainText('So‘nggi 15 daqiqa: 1 204 so‘rov, 300 xato (24,9%)') // 300 of 1 204
    await expect(card(page, 'OpenAI')).toContainText('Mediana: 16 250 ms')
    await expect(card(page, 'Versiyalar').getByRole('definition').last()).toHaveText('1.2.0')
  })

  test('figures the answer does not have: no answer, no check yet, a lease that ended, calls with no median, no job', async ({ page }) => {
    await page.route('**/api/admin/v1/status', async (route) => {
      const s = sample((await (await route.fetch()).json()) as Status)
      await route.fulfill({
        json: {
          ...s,
          database: { state: 'down', pingMs: null },
          worker: { state: 'down', leaderUntil: '2026-12-05T10:20:00Z', beatAt: null }, // ended before checkedAt 10:30; no heartbeat yet
          storage: { state: 'unknown', checkMs: null, checkedAt: '2026-12-05T10:30:00Z' },
          openai: { state: 'down', calls: 3, failed: 3, medianMs: null },
          jobs: [],
        },
        headers: { 'cache-control': 'no-store' },
      })
    })
    await openStatus(page)
    await expect(card(page, 'Ma’lumotlar bazasi')).toContainText('Javob yo‘q')
    await expect(card(page, 'Fon ishlari')).toContainText('Yetakchi yo‘q (muddati 05.12.2026 15:20 da tugagan)')
    await expect(card(page, 'Fon ishlari')).toContainText('Signal yo‘q')
    await expect(card(page, 'Fayl ombori')).toContainText('Hozircha ma’lumot yo‘q')
    await expect(card(page, 'Fayl ombori')).not.toContainText('Javob yo‘q')
    await expect(card(page, 'OpenAI')).toContainText('So‘nggi 15 daqiqa: 3 so‘rov, 3 xato (100%)')
    await expect(card(page, 'OpenAI')).not.toContainText('Mediana')
    await expect(card(page, 'Rejali ishlar')).toContainText('Hozircha ma’lumot yo‘q')
    await expect(card(page, 'Rejali ishlar').locator('table')).toHaveCount(0)
  })

  test('the storage not answering reads "Javob yo‘q"', async ({ page }) => {
    await page.route('**/api/admin/v1/status', async (route) => {
      const s = sample((await (await route.fetch()).json()) as Status)
      await route.fulfill({ json: { ...s, storage: { state: 'down', checkMs: null, checkedAt: s.checkedAt } }, headers: { 'cache-control': 'no-store' } })
    })
    await openStatus(page)
    await expect(card(page, 'Fayl ombori')).toContainText('Ishlamayapti')
    await expect(card(page, 'Fayl ombori')).toContainText('Javob yo‘q')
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

  test('the refresh stops after 10 minutes with no use of the page and while the tab is hidden, so a forgotten tab does not keep the session open', async ({ page }) => {
    await page.clock.install()
    let n = 0
    await page.route('**/api/admin/v1/status', async (route) => {
      n += 1
      const s = sample((await (await route.fetch()).json()) as Status)
      await route.fulfill({ json: { ...s, database: { state: 'ok', pingMs: n } }, headers: { 'cache-control': 'no-store' } })
    })
    await openStatus(page)
    const db = card(page, 'Ma’lumotlar bazasi')
    await expect(db).toContainText(`Javob vaqti: ${n} ms`)

    // no click, key or scroll: every 30 s a refresh, until 10 minutes have passed; then the refreshes stop and the page says so
    const note = page.getByRole('main').getByRole('status')
    const start = n
    let ticks = 0
    while (!(await note.textContent())?.includes('to‘xtatildi')) {
      expect(ticks, 'stopped by now').toBeLessThan(25)
      const before = n
      await page.clock.fastForward('00:30')
      ticks += 1
      await expect.poll(async () => n > before || (await note.textContent())?.includes('to‘xtatildi')).toBe(true)
      if (n > before) await expect(db).toContainText(`Javob vaqti: ${n} ms`)
    }
    expect(ticks * 30).toBeGreaterThanOrEqual(600) // not before 10 minutes
    expect(n - start).toBeGreaterThanOrEqual(19) // and it refreshed until then
    const stopped = n
    await expect(note).toContainText('Avtomatik yangilash to‘xtatildi')
    await page.clock.fastForward('02:00')
    expect(n).toBe(stopped)

    // "Yangilash" asks at once and starts the refreshes again
    await page.getByRole('button', { name: 'Yangilash' }).click()
    await expect(db).toContainText(`Javob vaqti: ${stopped + 1} ms`)
    await expect(page.getByRole('main').getByRole('status')).not.toContainText('to‘xtatildi')
    await page.clock.fastForward('00:31')
    await expect(db).toContainText(`Javob vaqti: ${stopped + 2} ms`)

    // a hidden tab asks nothing; shown again, it asks at once
    await page.evaluate(() => {
      Object.defineProperty(document, 'hidden', { configurable: true, get: () => true })
      document.dispatchEvent(new Event('visibilitychange'))
    })
    const hidden = n
    await page.clock.fastForward('02:00')
    expect(n).toBe(hidden)
    await page.evaluate(() => {
      Object.defineProperty(document, 'hidden', { configurable: true, get: () => false })
      document.dispatchEvent(new Event('visibilitychange'))
    })
    await expect(db).toContainText(`Javob vaqti: ${hidden + 1} ms`)
  })

  test('after a failed answer the page does not ask again by itself: the alert and "Qayta urinish" stay', async ({ page }) => {
    await page.clock.install()
    await onDashboard(page, 'status-fail-timer')
    let asked = 0
    await page.route('**/api/admin/v1/status', async (route) => {
      asked += 1
      await route.fulfill({ status: 500, json: { error: 'Serverda xatolik yuz berdi. Keyinroq qayta urinib ko‘ring.', code: 'INTERNAL', requestId: 'req-e2e' } })
    })
    await page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Tizim holati' }).click()
    await expect(page.getByRole('main').getByRole('alert')).toContainText('Ma’lumotlarni yuklab bo‘lmadi')
    const after = asked
    await page.clock.fastForward('01:30')
    expect(asked).toBe(after)
    await expect(page.getByRole('button', { name: 'Qayta urinish' })).toBeVisible()
  })

  test('a failed answer offers "Qayta urinish"; the retry shows the page', async ({ page }) => {
    await onDashboard(page, 'status-fail') // the dashboard asks for the status too: fail only the page's answer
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
      for (const name of ['API', 'Ma’lumotlar bazasi', 'Fon ishlari', 'Fayl ombori', 'OpenAI', 'Navbat', 'Versiyalar']) {
        expect(await card(page, name).evaluate((el) => el.scrollWidth <= el.clientWidth), `${name} at ${width}`).toBe(true)
      }
      expect(await page.evaluate(() => document.documentElement.scrollWidth), `width ${width}`).toBeLessThanOrEqual(width)
      expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations, `axe at ${width}`).toEqual([])
    }
  })
})
