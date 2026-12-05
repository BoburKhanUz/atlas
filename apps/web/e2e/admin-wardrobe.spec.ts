import AxeBuilder from '@axe-core/playwright'
import type { Page, Response } from '@playwright/test'
import { expect, test } from './fixtures'
import { signedInSuperAdmin } from './admin-helpers'

// Garderob statistikasi (docs/plan/B8.md: Page map, story 16), built to design/admin-wardrobe-approved.webp: every figure is the API's.
type Count = { current: number; previous: number }
type Wardrobe = {
  period: { key: string; from: string; to: string }
  items: { total: number; owners: number; averagePerOwner: number | null; added: Count }
  categories: { category: string; items: number; share: number | null }[]
  colors: { itemsWithColor: number; top: { color: string; items: number; share: number | null }[]; other: { items: number; share: number | null } }
  corrections: { category: string; analysedItems: number; correctedItems: number; correctedShare: number | null }[]
  series: { unit: 'hour' | 'day'; buckets: { start: string; itemsAdded: number }[] }
}

const CATEGORIES = ['Ustki kiyim', 'Ko‘ylak / Rubashka', 'Shim', 'Ko‘ylak (ayol)', 'Oyoq kiyim', 'Sumka', 'Aksessuar']
const CATEGORY_IDS = ['outerwear', 'shirt', 'pants', 'dress', 'shoes', 'bag', 'accessory']
const isWardrobe = (r: Response, period = '7d') => {
  const url = new URL(r.url())
  return url.pathname === '/api/admin/v1/wardrobe' && (url.searchParams.get('period') ?? '7d') === period
}
/** "1 232": the panel's thousands separator, worked out here apart from the page's code. */
const spaced = (n: number) => String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ' ')

/** The design's figures, made consistent: 9 870 items, the seven colours and Boshqa 1 232. */
function designAnswer(real: Wardrobe): Wardrobe {
  const counts = [2430, 1842, 1720, 1284, 1356, 642, 596]
  const total = counts.reduce((a, b) => a + b, 0) // 9 870
  const top = [
    ['black', 2461],
    ['white', 1983],
    ['gray', 1142],
    ['blue', 1034],
    ['purple', 789],
    ['green', 642],
    ['red', 587],
  ] as const
  return {
    ...real,
    items: { total, owners: 908, averagePerOwner: total / 908, added: { current: 1942, previous: 1517 } },
    categories: CATEGORY_IDS.map((category, i) => ({ category, items: counts[i], share: counts[i] / total })),
    colors: { itemsWithColor: total, top: top.map(([color, items]) => ({ color, items, share: items / total })), other: { items: 1232, share: 1232 / total } },
    corrections: CATEGORY_IDS.map((category, i) =>
      i === 5 ? { category, analysedItems: 0, correctedItems: 0, correctedShare: null } : { category, analysedItems: 500, correctedItems: i + 3, correctedShare: (i + 3) / 500 },
    ),
    series: { ...real.series, buckets: real.series.buckets.map((b, i) => ({ ...b, itemsAdded: 200 + 10 * i })) },
  }
}

async function openWardrobe(page: Page) {
  await signedInSuperAdmin(page, 'wardrobe')
  const answer = page.waitForResponse((r) => isWardrobe(r))
  await page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Garderob statistikasi' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Garderob statistikasi' })).toBeVisible()
  return (await (await answer).json()) as Wardrobe
}

const card = (page: Page, name: string) => page.getByRole('region', { name, exact: true })

test.describe('admin wardrobe statistics', () => {
  test('the real answer: the notice, the KPIs and the seven categories; the period switch asks for its period', async ({ page }) => {
    const w = await openWardrobe(page)
    await expect(page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Garderob statistikasi' })).toHaveAttribute('aria-current', 'page')
    await expect(page.getByRole('note')).toHaveText('Shaxsiy kiyimlar ko‘rsatilmaydi')
    await expect(page.getByRole('button', { name: '7 kun' })).toHaveAttribute('aria-pressed', 'true')
    await expect(card(page, 'Jami kiyimlar')).toContainText(w.items.total === 0 ? 'Hozircha ma’lumot yo‘q' : spaced(w.items.total))
    await expect(card(page, 'Garderobdagi kiyimlar · 7 kun').locator('[data-bucket]')).toHaveCount(w.series.buckets.some((b) => b.itemsAdded > 0) ? w.series.buckets.length : 0)

    const answer = page.waitForResponse((r) => isWardrobe(r, '30d'))
    await page.getByRole('button', { name: '30 kun' }).click()
    expect(((await (await answer).json()) as Wardrobe).period.key).toBe('30d')
    await expect(page).toHaveURL(/[?&]period=30d/)
    await expect(card(page, 'Garderobdagi kiyimlar · 30 kun')).toBeVisible()

    // Today is drawn per hour: the real answer's hours, each given an item so the chart is drawn whatever the clock says.
    await page.route('**/api/admin/v1/wardrobe?period=today', async (route) => {
      const real = (await (await route.fetch()).json()) as Wardrobe
      await route.fulfill({ json: { ...real, series: { ...real.series, buckets: real.series.buckets.map((b) => ({ ...b, itemsAdded: 1 })) } }, headers: { 'cache-control': 'no-store' } })
    })
    const today = page.waitForResponse((r) => isWardrobe(r, 'today'))
    await page.getByRole('button', { name: 'Bugun' }).click()
    const t = (await (await today).json()) as Wardrobe
    expect(t.period.key).toBe('today')
    expect(t.series.unit).toBe('hour')
    expect(t.series.buckets.length).toBeGreaterThan(0)
    await expect(page).toHaveURL(/[?&]period=today/)
    await expect(card(page, 'Garderobdagi kiyimlar · Bugun').locator('[data-bucket]')).toHaveCount(t.series.buckets.length)
  })

  test('every card shows the answer’s figures: KPIs, categories with shares, the colours with Boshqa, AI quality per category, the chart', async ({ page }) => {
    let answer: Wardrobe | null = null
    await page.route('**/api/admin/v1/wardrobe*', async (route) => {
      answer = designAnswer((await (await route.fetch()).json()) as Wardrobe)
      await route.fulfill({ json: answer, headers: { 'cache-control': 'no-store' } })
    })
    await openWardrobe(page)
    const w = answer!

    await expect(card(page, 'Jami kiyimlar')).toContainText('9 870')
    await expect(card(page, 'Jami kiyimlar')).toContainText('+1 942 shu davrda')
    await expect(card(page, 'Kiyim qo‘shgan foydalanuvchilar')).toContainText('908')
    await expect(card(page, 'O‘rtacha garderob hajmi')).toContainText('10,9 ta')
    await expect(card(page, 'O‘rtacha garderob hajmi')).toContainText('Bir foydalanuvchiga')
    await expect(card(page, 'Yangi qo‘shilgan kiyimlar')).toContainText('1 942')
    await expect(card(page, 'Yangi qo‘shilgan kiyimlar')).toContainText('+28%') // 1 942 against 1 517
    await expect(card(page, 'Yangi qo‘shilgan kiyimlar')).toContainText('Oldingi davr: 1 517')

    // the categories in the catalog's order, each count and its share of all items
    const rows = card(page, 'Toifalar bo‘yicha kiyimlar').getByRole('listitem')
    // each bar against the largest category (Ustki kiyim 2 430): Ko‘ylak / Rubashka 1 842 / 2 430
    const bar = (row: number) => rows.nth(row).locator('[data-bar]')
    await expect(bar(0)).toHaveAttribute('style', /width: 100%/)
    expect(Number((await bar(1).getAttribute('style'))!.match(/width: ([\d.]+)%/)![1])).toBeCloseTo(75.802, 2)
    await expect(rows).toHaveText([
      'Ustki kiyim2 430(24,6%)',
      'Ko‘ylak / Rubashka1 842(18,7%)',
      'Shim1 720(17,4%)',
      'Ko‘ylak (ayol)1 284(13%)',
      'Oyoq kiyim1 356(13,7%)',
      'Sumka642(6,5%)',
      'Aksessuar596(6%)',
    ])

    // the donut: seven colours and Boshqa, the legend in the same order, the items with a colour in the middle
    const colours = card(page, 'Eng ko‘p ranglar')
    await expect(colours.getByRole('listitem')).toHaveText([
      'Qora2 461(24,9%)',
      'Oq1 983(20,1%)',
      'Kulrang1 142(11,6%)',
      'Ko‘k1 034(10,5%)',
      'Binafsha789(8%)',
      'Yashil642(6,5%)',
      'Qizil587(5,9%)',
      'Boshqa1 232(12,5%)',
    ])
    await expect(colours.locator('[data-segment]')).toHaveCount(8)
    await expect(colours).toContainText('9 870kiyim')

    // AI quality per category: a share with no analysed item has no data and no bar; each bar against the largest share (Aksessuar 9 of 500)
    const quality = card(page, 'AI aniqlash sifati')
    await expect(quality).toContainText('Foydalanuvchilar tomonidan tuzatilgan aniqlashlar ulushi')
    const line = quality.locator('tbody tr')
    await expect(line).toHaveCount(7)
    // 3, 4, 5, 6, 7 and 9 of 500 corrected; Sumka not analysed
    const shares = ['0,6%', '0,8%', '1%', '1,2%', '1,4%', 'Hozircha ma’lumot yo‘q', '1,8%']
    for (const [i, share] of shares.entries()) {
      await expect(line.nth(i).getByRole('cell').first()).toHaveText(CATEGORIES[i])
      await expect(line.nth(i).getByRole('cell').last()).toHaveText(share)
    }
    await expect(line.nth(5).locator('[data-bar]')).toHaveCount(0) // no share: no bar, not an empty one
    await expect(line.nth(6).locator('[data-bar]')).toHaveAttribute('style', /width: 100%/)
    expect(Number((await line.nth(0).locator('[data-bar]').getAttribute('style'))!.match(/width: ([\d.]+)%/)![1])).toBeCloseTo(33.333, 2) // 3 of 9

    const chart = card(page, 'Garderobdagi kiyimlar · 7 kun')
    await expect(chart.locator('[data-bucket]')).toHaveCount(w.series.buckets.length)
    await expect(chart).toContainText(`Jami: ${spaced(w.series.buckets.reduce((a, b) => a + b.itemsAdded, 0))}`)
  })

  test('Boshqa always ends the legend: 0 when every colour is in the top; the whole ring when no colour is', async ({ page }) => {
    await page.route('**/api/admin/v1/wardrobe*', async (route) => {
      const real = (await (await route.fetch()).json()) as Wardrobe
      const few = new URL(route.request().url()).searchParams.get('period') !== '30d'
      const colors: Wardrobe['colors'] = few
        ? {
            itemsWithColor: 100,
            top: [
              { color: 'black', items: 60, share: 0.6 },
              { color: 'white', items: 30, share: 0.3 },
              { color: 'red', items: 10, share: 0.1 },
            ],
            other: { items: 0, share: 0 },
          }
        : { itemsWithColor: 40, top: [], other: { items: 40, share: 1 } }
      await route.fulfill({ json: { ...designAnswer(real), colors }, headers: { 'cache-control': 'no-store' } })
    })
    await openWardrobe(page)
    const colours = card(page, 'Eng ko‘p ranglar')
    await expect(colours.getByRole('listitem')).toHaveText(['Qora60(60%)', 'Oq30(30%)', 'Qizil10(10%)', 'Boshqa0(0%)'])
    await expect(colours.locator('[data-segment]')).toHaveCount(3) // Boshqa 0 is not drawn
    await expect(colours.locator('[data-segment="other"]')).toHaveCount(0)

    await page.getByRole('button', { name: '30 kun' }).click()
    await expect(colours.getByRole('listitem')).toHaveText(['Boshqa40(100%)'])
    const ring = colours.locator('[data-segment]')
    await expect(ring).toHaveCount(1)
    const [dash, rest] = (await ring.getAttribute('stroke-dasharray'))!.split(' ').map(Number)
    expect(dash).toBeCloseTo(2 * Math.PI * 40, 3) // the whole ring, no gap
    expect(rest).toBeCloseTo(2 * Math.PI * 40, 3)
    expect(Number(await ring.getAttribute('stroke-dashoffset'))).toBe(0)
  })

  test('nothing yet: each card says "Hozircha ma’lumot yo‘q", not zeros as if measured', async ({ page }) => {
    await page.route('**/api/admin/v1/wardrobe*', async (route) => {
      const real = (await (await route.fetch()).json()) as Wardrobe
      const empty: Wardrobe = {
        ...real,
        items: { total: 0, owners: 0, averagePerOwner: null, added: { current: 0, previous: 0 } },
        categories: CATEGORY_IDS.map((category) => ({ category, items: 0, share: null })),
        colors: { itemsWithColor: 0, top: [], other: { items: 0, share: null } },
        corrections: CATEGORY_IDS.map((category) => ({ category, analysedItems: 0, correctedItems: 0, correctedShare: null })),
        series: { ...real.series, buckets: real.series.buckets.map((b) => ({ ...b, itemsAdded: 0 })) },
      }
      await route.fulfill({ json: empty, headers: { 'cache-control': 'no-store' } })
    })
    await openWardrobe(page)
    for (const name of [
      'Jami kiyimlar',
      'Kiyim qo‘shgan foydalanuvchilar',
      'O‘rtacha garderob hajmi',
      'Yangi qo‘shilgan kiyimlar',
      'Toifalar bo‘yicha kiyimlar',
      'Eng ko‘p ranglar',
      'AI aniqlash sifati',
      'Garderobdagi kiyimlar · 7 kun',
    ]) {
      await expect(card(page, name), name).toContainText('Hozircha ma’lumot yo‘q')
    }
    await expect(page.locator('[data-segment], [data-bucket]')).toHaveCount(0)
    await expect(page.getByRole('note')).toHaveText('Shaxsiy kiyimlar ko‘rsatilmaydi') // the notice stays
  })

  test('a failed answer offers "Qayta urinish"; the retry shows the page', async ({ page }) => {
    let failures = 1
    await page.route('**/api/admin/v1/wardrobe*', async (route) => {
      if (failures-- > 0) await route.fulfill({ status: 500, json: { error: 'Ichki xatolik', code: 'INTERNAL', requestId: 'req-e2e' } })
      else await route.continue()
    })
    await signedInSuperAdmin(page, 'wardrobe-fail')
    await page.goto('/admin/wardrobe')
    await expect(page.getByRole('main').getByRole('alert')).toContainText('Ma’lumotlarni yuklab bo‘lmadi')
    await page.getByRole('button', { name: 'Qayta urinish' }).click()
    await expect(card(page, 'Toifalar bo‘yicha kiyimlar')).toBeVisible()
    await expect(page.getByRole('note')).toHaveText('Shaxsiy kiyimlar ko‘rsatilmaydi')
  })

  test('no title is cut at 1440, 1280, 768 and 390 px; nothing runs past the page; no axe violations', async ({ page }) => {
    await page.route('**/api/admin/v1/wardrobe*', async (route) => {
      await route.fulfill({ json: designAnswer((await (await route.fetch()).json()) as Wardrobe), headers: { 'cache-control': 'no-store' } })
    })
    await page.setViewportSize({ width: 1440, height: 900 })
    await openWardrobe(page)
    for (const width of [1440, 1280, 768, 390]) {
      await page.setViewportSize({ width, height: 900 })
      for (const name of ['Jami kiyimlar', 'Kiyim qo‘shgan foydalanuvchilar', 'O‘rtacha garderob hajmi', 'Yangi qo‘shilgan kiyimlar']) {
        const title = page.getByRole('heading', { level: 2, name, exact: true })
        expect(await title.evaluate((el) => el.scrollWidth <= el.clientWidth), `${name} at ${width}`).toBe(true)
      }
      expect(await page.evaluate(() => document.documentElement.scrollWidth), `width ${width}`).toBeLessThanOrEqual(width)
      expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations, `axe at ${width}`).toEqual([])
    }
  })
})
