import AxeBuilder from '@axe-core/playwright'
import type { Page, Response } from '@playwright/test'
import { expect, test } from './fixtures'
import { signedInSuperAdmin } from './admin-helpers'

// The admin insights (docs/plan/P1-admin-insights.md): Analitika, Xatoliklar and the AI centre's speed and error types.
// Every figure is the API's: the real answer first, then answers built from it with known figures.
type Day = { users: number | null; share: number | null }
type Analytics = {
  from: string
  to: string
  activeUsers: { today: number; week: number; month: number; stickiness: number | null }
  days: { day: string; active: number; newUsers: number }[]
  retention: { from: string; to: string; size: number; day1: Day; day7: Day; day30: Day }[]
  clients: { web: number; mobile: number }
  funnel: { step: string; users: number; share: number | null }[]
  purchaseChecks: { days: { day: string; checks: number; ready: number; added: number }[]; checks: number; ready: number; added: number; addedShare: number | null }
}
type ClientErrors = {
  period: { key: string; from: string; to: string }
  reports: { current: number; previous: number }
  fatal: number
  platforms: { platform: string; reports: number }[]
  appVersions: { appVersion: string; reports: number }[]
  series: { unit: 'hour' | 'day'; buckets: { start: string; reports: number }[] }
  groups: { platform: string; kind: string; errorType: string; message: string; reports: number; fatal: number; lastAt: string; appVersion: string }[]
}
type AiCentre = {
  parts: { feature: string }[]
  latency: { feature: string; calls: number; p50Ms: number | null; p95Ms: number | null }[]
  errorCodes: { feature: string; outcome: 'timeout' | 'error'; errorCode: string; calls: number }[]
}

const card = (page: Page, name: string) => page.getByRole('region', { name, exact: true })
const menu = (page: Page) => page.getByRole('navigation', { name: 'Asosiy menyu' })
const isPath = (r: Response, path: string, period?: string) => {
  const url = new URL(r.url())
  return url.pathname === path && (period === undefined || (url.searchParams.get('period') ?? '7d') === period)
}
const NO_STORE = { 'cache-control': 'no-store' }

const STEPS = ['registered', 'profile', 'wardrobe', 'outfit', 'saved', 'stylist']

/** Known figures on the real answer's days. */
function analyticsAnswer(real: Analytics): Analytics {
  const funnel = [400, 300, 250, 200, 120, 80]
  return {
    ...real,
    activeUsers: { today: 120, week: 640, month: 1500, stickiness: 0.18 },
    days: real.days.map((d, i) => ({ ...d, active: 100 + i, newUsers: 10 })),
    retention: real.retention.map((c, i) => {
      if (i === 0) return { ...c, size: 150, day1: { users: null, share: null }, day7: { users: null, share: null }, day30: { users: null, share: null } }
      if (i === 1) return { ...c, size: 200, day1: { users: 80, share: 0.4 }, day7: { users: 50, share: 0.25 }, day30: { users: null, share: null } }
      if (i === 7) return { ...c, size: 0, day1: { users: 0, share: null }, day7: { users: 0, share: null }, day30: { users: 0, share: null } }
      return { ...c, size: 100, day1: { users: 30, share: 0.3 }, day7: { users: 20, share: 0.2 }, day30: { users: 10, share: 0.1 } }
    }),
    clients: { web: 900, mobile: 1100 },
    funnel: STEPS.map((step, i) => ({ step, users: funnel[i], share: funnel[i] / 400 })),
    purchaseChecks: {
      days: real.purchaseChecks.days.map((d, i) => ({ ...d, checks: 20 + i, ready: 18 + i, added: i })),
      checks: 1250,
      ready: 1200,
      added: 300,
      addedShare: 0.25,
    },
  }
}

async function openAnalytics(page: Page) {
  await signedInSuperAdmin(page, 'analytics')
  const answer = page.waitForResponse((r) => isPath(r, '/api/admin/v1/analytics'))
  await menu(page).getByRole('link', { name: 'Analitika' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Analitika' })).toBeVisible()
  return (await (await answer).json()) as Analytics
}

async function openClientErrors(page: Page) {
  await signedInSuperAdmin(page, 'errors')
  const answer = page.waitForResponse((r) => isPath(r, '/api/admin/v1/client-errors', '7d'))
  await menu(page).getByRole('link', { name: 'Xatoliklar' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Xatoliklar' })).toBeVisible()
  return (await (await answer).json()) as ClientErrors
}

test.describe('admin analytics', () => {
  test('the real answer: the notice, 30 days, 8 cohorts and the menu link', async ({ page }) => {
    const a = await openAnalytics(page)
    await expect(menu(page).getByRole('link', { name: 'Analitika' })).toHaveAttribute('aria-current', 'page')
    await expect(page.getByRole('note')).toHaveText('Foydalanuvchilar ko‘rsatilmaydi: faqat sonlar va ulushlar')
    expect(a.days).toHaveLength(30)
    expect(a.retention).toHaveLength(8)
    expect(a.funnel.map((s) => s.step)).toEqual(STEPS)
    // Xarid maslahati: the 7 days a check is kept.
    expect(a.purchaseChecks.days).toHaveLength(7)
    expect(a.purchaseChecks.days.at(-1)?.day).toBe(a.days.at(-1)?.day)
    // No period switch: the page is always the last 30 days.
    await expect(page.getByRole('button', { name: '7 kun' })).toHaveCount(0)
  })

  test('every card shows the answer’s figures', async ({ page }) => {
    await page.route('**/api/admin/v1/analytics', async (route) => {
      await route.fulfill({ json: analyticsAnswer((await (await route.fetch()).json()) as Analytics), headers: NO_STORE })
    })
    await openAnalytics(page)
    await expect(card(page, 'Bugun faol')).toContainText('120')
    await expect(card(page, '7 kunda faol')).toContainText('640')
    await expect(card(page, '30 kunda faol')).toContainText('1 500')
    await expect(card(page, 'Qaytish darajasi (DAU/MAU)')).toContainText('18%')

    const chart = card(page, 'Faol va yangi foydalanuvchilar · 30 kun')
    await expect(chart.locator('[data-bucket]')).toHaveCount(30)

    const rows = card(page, 'Qaytib kelish').locator('tbody tr')
    await expect(rows).toHaveCount(8)
    // The newest week: nothing measured yet.
    await expect(rows.nth(0).getByRole('cell')).toHaveText(['150', 'hali emas', 'hali emas', 'hali emas'])
    await expect(rows.nth(1).getByRole('cell')).toHaveText(['200', '40%80', '25%50', 'hali emas'])
    await expect(rows.nth(2).getByRole('cell')).toHaveText(['100', '30%30', '20%20', '10%10'])
    // A week nobody signed up in: 0, not a share.
    await expect(rows.nth(7).getByRole('cell')).toHaveText(['0', '0', '0', '0'])

    const clients = card(page, 'Qayerdan foydalanadi · 30 kun')
    await expect(clients.locator('dt')).toHaveText(['Veb-sayt', 'Mobil ilova'])
    await expect(clients.locator('dd')).toHaveText(['900', '1 100'])

    await expect(card(page, 'Yangi foydalanuvchilarning birinchi qadamlari · 30 kun').getByRole('listitem')).toHaveText([
      'Ro‘yxatdan o‘tdi400(100%)',
      'Profilni to‘ldirdi300(75%)',
      'Kiyim qo‘shdi250(62,5%)',
      'Obraz oldi200(50%)',
      'Obraz saqladi120(30%)',
      'Stilistga yozdi80(20%)',
    ])

    const checks = card(page, 'Xarid maslahati · 7 kun')
    await expect(checks.locator('dt')).toHaveText(['Tekshiruvlar', 'Tahlil qilingan', '«Sotib oldim» bilan qo‘shilgan', 'Qo‘shilganlar ulushiTahlil qilingan tekshiruvlardan'])
    await expect(checks.locator('dd')).toHaveText(['1 250', '1 200', '300', '25%'])
    await expect(checks.locator('[data-bucket]')).toHaveCount(7)
  })

  test('Xarid maslahati: nothing analysed yet is no share, not 0%', async ({ page }) => {
    await page.route('**/api/admin/v1/analytics', async (route) => {
      const real = (await (await route.fetch()).json()) as Analytics
      const days = real.purchaseChecks.days.map((d, i) => ({ ...d, checks: i === 6 ? 2 : 0, ready: 0, added: 0 }))
      await route.fulfill({ json: { ...real, purchaseChecks: { days, checks: 2, ready: 0, added: 0, addedShare: null } }, headers: NO_STORE })
    })
    await openAnalytics(page)
    await expect(card(page, 'Xarid maslahati · 7 kun').locator('dd')).toHaveText(['2', '0', '0', 'tahlil qilingani yo‘q'])
  })

  test('nothing yet: the cards say "Hozircha ma’lumot yo‘q"', async ({ page }) => {
    await page.route('**/api/admin/v1/analytics', async (route) => {
      const real = (await (await route.fetch()).json()) as Analytics
      const empty: Analytics = {
        ...real,
        activeUsers: { today: 0, week: 0, month: 0, stickiness: null },
        days: real.days.map((d) => ({ ...d, active: 0, newUsers: 0 })),
        retention: real.retention.map((c) => ({ ...c, size: 0 })),
        clients: { web: 0, mobile: 0 },
        funnel: STEPS.map((step) => ({ step, users: 0, share: null })),
        purchaseChecks: { days: real.purchaseChecks.days.map((d) => ({ ...d, checks: 0, ready: 0, added: 0 })), checks: 0, ready: 0, added: 0, addedShare: null },
      }
      await route.fulfill({ json: empty, headers: NO_STORE })
    })
    await openAnalytics(page)
    for (const name of ['Bugun faol', 'Qaytish darajasi (DAU/MAU)', 'Faol va yangi foydalanuvchilar · 30 kun', 'Qaytib kelish', 'Qayerdan foydalanadi · 30 kun', 'Xarid maslahati · 7 kun']) {
      await expect(card(page, name)).toContainText('Hozircha ma’lumot yo‘q')
    }
  })

  test('nothing runs past the page at 1440, 768 and 390 px; no axe violations', async ({ page }) => {
    await page.route('**/api/admin/v1/analytics', async (route) => {
      await route.fulfill({ json: analyticsAnswer((await (await route.fetch()).json()) as Analytics), headers: NO_STORE })
    })
    await page.setViewportSize({ width: 1440, height: 900 })
    await openAnalytics(page)
    await expect(card(page, 'Qaytib kelish').locator('tbody tr')).toHaveCount(8)
    for (const width of [1440, 768, 390]) {
      await page.setViewportSize({ width, height: 900 })
      expect(await page.evaluate(() => document.documentElement.scrollWidth), `width ${width}`).toBeLessThanOrEqual(width)
      expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations, `axe at ${width}`).toEqual([])
    }
  })
})

/** Known figures on the real answer's period and buckets. */
function errorsAnswer(real: ClientErrors): ClientErrors {
  return {
    ...real,
    reports: { current: 1500, previous: 1000 },
    fatal: 12,
    platforms: [
      { platform: 'android', reports: 900 },
      { platform: 'ios', reports: 500 },
      { platform: 'web', reports: 100 },
    ],
    appVersions: [
      { appVersion: '1.2.0+15', reports: 800 },
      { appVersion: '1.1.0+9', reports: 700 },
    ],
    series: { ...real.series, buckets: real.series.buckets.map((b) => ({ ...b, reports: 5 })) },
    groups: [
      { platform: 'android', kind: 'flutter', errorType: 'StateError', message: 'Bad state: no element', reports: 900, fatal: 0, lastAt: '2026-12-06T07:30:00Z', appVersion: '1.2.0+15' },
      { platform: 'ios', kind: 'dart', errorType: 'TypeError', message: '', reports: 12, fatal: 12, lastAt: '2026-12-05T19:05:00Z', appVersion: '1.1.0+9' },
    ],
  }
}

test.describe('admin client errors', () => {
  test('the real answer: the notice, three platforms, the period switch asks for its period', async ({ page }) => {
    const e = await openClientErrors(page)
    await expect(menu(page).getByRole('link', { name: 'Xatoliklar' })).toHaveAttribute('aria-current', 'page')
    await expect(page.getByRole('note')).toHaveText('Hisobotlarda foydalanuvchi va stack yo‘q; ular 90 kun saqlanadi')
    expect(e.platforms.map((p) => p.platform)).toEqual(['android', 'ios', 'web'])
    const answer = page.waitForResponse((r) => isPath(r, '/api/admin/v1/client-errors', '30d'))
    await page.getByRole('button', { name: '30 kun' }).click()
    expect(((await (await answer).json()) as ClientErrors).period.key).toBe('30d')
    await expect(page).toHaveURL(/[?&]period=30d/)
    await expect(card(page, 'Xato hisobotlari · 30 kun')).toBeVisible()
  })

  test('every card shows the answer’s figures; more errors is red', async ({ page }) => {
    await page.route('**/api/admin/v1/client-errors*', async (route) => {
      await route.fulfill({ json: errorsAnswer((await (await route.fetch()).json()) as ClientErrors), headers: NO_STORE })
    })
    await openClientErrors(page)
    const reports = card(page, 'Xato hisobotlari')
    await expect(reports).toContainText('1 500')
    await expect(reports).toContainText('+50%')
    await expect(reports).toContainText('Oldingi davr: 1 000')
    await expect(reports.locator('.text-destructive')).toHaveCount(1)
    await expect(card(page, 'Ilovani to‘xtatgan')).toContainText('12')
    await expect(card(page, 'Platformalar bo‘yicha').getByRole('listitem')).toHaveText(['Android900(60%)', 'iOS500(33,3%)', 'Veb-sayt100(6,7%)'])
    await expect(card(page, 'Ilova versiyalari bo‘yicha').getByRole('listitem')).toHaveText(['1.2.0+15800(53,3%)', '1.1.0+9700(46,7%)'])
    await expect(card(page, 'Xato hisobotlari · 7 kun').locator('[data-bucket]')).toHaveCount(7)

    const rows = card(page, 'Eng ko‘p uchragan xatolar').locator('tbody tr')
    await expect(rows).toHaveCount(2)
    await expect(rows.nth(0).getByRole('cell')).toHaveText(['StateErrorBad state: no element', 'Androidflutter · Versiya 1.2.0+15', '900', '06.12.2026 12:30'])
    await expect(rows.nth(1).getByRole('cell')).toHaveText(['TypeError12 tasi ilovani to‘xtatgan', 'iOSdart · Versiya 1.1.0+9', '12', '06.12.2026 00:05'])
  })

  test('nothing yet: the cards say "Hozircha ma’lumot yo‘q"; nothing runs past the page at 390 px; no axe violations', async ({ page }) => {
    await page.route('**/api/admin/v1/client-errors*', async (route) => {
      const real = (await (await route.fetch()).json()) as ClientErrors
      const empty: ClientErrors = {
        ...real,
        reports: { current: 0, previous: 0 },
        fatal: 0,
        platforms: real.platforms.map((p) => ({ ...p, reports: 0 })),
        appVersions: [],
        series: { ...real.series, buckets: real.series.buckets.map((b) => ({ ...b, reports: 0 })) },
        groups: [],
      }
      await route.fulfill({ json: empty, headers: NO_STORE })
    })
    await openClientErrors(page)
    for (const name of ['Xato hisobotlari', 'Platformalar bo‘yicha', 'Ilova versiyalari bo‘yicha', 'Eng ko‘p uchragan xatolar']) {
      await expect(card(page, name)).toContainText('Hozircha ma’lumot yo‘q')
    }
    await page.unroute('**/api/admin/v1/client-errors*')
    await page.route('**/api/admin/v1/client-errors*', async (route) => {
      await route.fulfill({ json: errorsAnswer((await (await route.fetch()).json()) as ClientErrors), headers: NO_STORE })
    })
    await page.getByRole('button', { name: '30 kun' }).click()
    await expect(card(page, 'Eng ko‘p uchragan xatolar').locator('tbody tr')).toHaveCount(2)
    for (const width of [1440, 390]) {
      await page.setViewportSize({ width, height: 900 })
      expect(await page.evaluate(() => document.documentElement.scrollWidth), `width ${width}`).toBeLessThanOrEqual(width)
      expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations, `axe at ${width}`).toEqual([])
    }
  })
})

test.describe('admin AI centre: speed and error types', () => {
  test('each part’s median and 95th percentile, the error types with their labels', async ({ page }) => {
    await page.route('**/api/admin/v1/ai*', async (route) => {
      const real = (await (await route.fetch()).json()) as AiCentre
      const latency = real.parts.map((p) =>
        p.feature === 'stylist_chat' ? { feature: p.feature, calls: 40, p50Ms: 1200, p95Ms: 4300 } : { feature: p.feature, calls: 0, p50Ms: null, p95Ms: null },
      )
      const errorCodes: AiCentre['errorCodes'] = [
        { feature: 'stylist_chat', outcome: 'error', errorCode: 'rate_limited', calls: 7 },
        { feature: 'clothing_analysis', outcome: 'timeout', errorCode: 'timeout', calls: 2 },
        { feature: 'outfit_explanation', outcome: 'error', errorCode: 'unknown', calls: 1 },
      ]
      await route.fulfill({ json: { ...real, latency, errorCodes }, headers: NO_STORE })
    })
    await signedInSuperAdmin(page, 'ai-speed')
    const answer = page.waitForResponse((r) => isPath(r, '/api/admin/v1/ai', '7d'))
    await menu(page).getByRole('link', { name: 'AI markazi' }).click()
    const real = (await (await answer).json()) as AiCentre
    expect(real.latency).toHaveLength(real.parts.length)

    const speed = card(page, 'Javob tezligi')
    await expect(speed).toContainText('Muvaffaqiyatli so‘rovlar: median va 95-persentil')
    const stylist = speed.getByRole('row', { name: /Stilist suhbati/ })
    await expect(stylist.getByRole('cell')).toHaveText(['40', '1,2 s', '4,3 s'])
    await expect(speed.getByRole('row', { name: /Kiyim tahlili/ }).getByRole('cell')).toHaveText(['0', 'Hozircha ma’lumot yo‘q', 'Hozircha ma’lumot yo‘q'])

    const rows = card(page, 'Xato turlari').locator('tbody tr')
    await expect(rows).toHaveCount(3)
    await expect(rows.nth(0).getByRole('cell')).toHaveText(['Stilist suhbati', 'Xato', 'So‘rovlar chegarasirate_limited', '7'])
    await expect(rows.nth(1).getByRole('cell')).toHaveText(['Kiyim tahlili', 'Vaqt tugadi', 'Vaqt tugaditimeout', '2'])
    await expect(rows.nth(2).getByRole('cell')).toHaveText(['Obraz tushuntirishi', 'Xato', 'Noma’lumunknown', '1'])
    // Both cards at a phone's width: nothing runs past the page; no axe violations.
    await page.setViewportSize({ width: 390, height: 900 })
    expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(390)
    expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations).toEqual([])
  })
})
