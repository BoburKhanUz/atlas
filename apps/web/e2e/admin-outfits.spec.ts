import AxeBuilder from '@axe-core/playwright'
import type { Page, Response } from '@playwright/test'
import { expect, test } from './fixtures'
import { signedInSuperAdmin } from './admin-helpers'

// Obrazlar statistikasi (docs/plan/B8.md: Page map), in the garderob page's style: every figure is the API's.
type Count = { current: number; previous: number }
type Outfits = {
  period: { key: string; from: string; to: string }
  candidates: Count
  savedOutfits: Count
  savedShare: number | null
  likedShare: number | null
  feedback: { liked: number; disliked: number; saved: number; rejected: number }
  occasions: { byOccasion: { occasion: string; candidates: number }[]; withoutOccasion: number }
  series: { unit: 'hour' | 'day'; buckets: { start: string; candidates: number; savedOutfits: number }[] }
}

const OCCASION_IDS = ['work', 'wedding', 'date', 'travel', 'casual', 'other']
const isOutfits = (r: Response, period = '7d') => {
  const url = new URL(r.url())
  return url.pathname === '/api/admin/v1/outfits' && (url.searchParams.get('period') ?? '7d') === period
}
const spaced = (n: number) => String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ' ')

/** Figures worked out by hand: 1 240 candidates, 1 302 saved (more than the candidates: saved outfits are not only saved candidates). */
function sample(real: Outfits): Outfits {
  const by = [300, 120, 90, 80, 450, 40] // + 160 without an occasion = 1 240
  return {
    ...real,
    candidates: { current: 1240, previous: 1000 },
    savedOutfits: { current: 1302, previous: 1200 },
    savedShare: 1302 / 1240,
    likedShare: 260 / 320,
    feedback: { liked: 260, disliked: 60, saved: 410, rejected: 95 },
    occasions: { byOccasion: OCCASION_IDS.map((occasion, i) => ({ occasion, candidates: by[i] })), withoutOccasion: 160 },
    series: { ...real.series, buckets: real.series.buckets.map((b, i) => ({ ...b, candidates: 150 + 10 * i, savedOutfits: 140 + 12 * i })) },
  }
}

async function openOutfits(page: Page) {
  await signedInSuperAdmin(page, 'outfits')
  const answer = page.waitForResponse((r) => isOutfits(r))
  await page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Obrazlar statistikasi' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Obrazlar statistikasi' })).toBeVisible()
  return (await (await answer).json()) as Outfits
}

const card = (page: Page, name: string) => page.getByRole('region', { name, exact: true })

test.describe('admin outfit statistics', () => {
  test('the real answer: the page and its period; the period switch asks for its period', async ({ page }) => {
    const o = await openOutfits(page)
    await expect(page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'Obrazlar statistikasi' })).toHaveAttribute('aria-current', 'page')
    await expect(page.getByRole('button', { name: '7 kun' })).toHaveAttribute('aria-pressed', 'true')
    const empty = o.candidates.current === 0 && o.candidates.previous === 0
    await expect(card(page, 'Obraz takliflari')).toContainText(empty ? 'Hozircha ma’lumot yo‘q' : spaced(o.candidates.current))
    await expect(card(page, 'Obrazlar · 7 kun').locator('[data-bucket]')).toHaveCount(o.series.buckets.some((b) => b.candidates + b.savedOutfits > 0) ? o.series.buckets.length : 0)

    // Today is drawn per hour: the real answer's hours, each given figures so the chart is drawn whatever the clock says.
    await page.route('**/api/admin/v1/outfits?period=today', async (route) => {
      const real = (await (await route.fetch()).json()) as Outfits
      await route.fulfill({
        json: { ...real, series: { ...real.series, buckets: real.series.buckets.map((b) => ({ ...b, candidates: 2, savedOutfits: 1 })) } },
        headers: { 'cache-control': 'no-store' },
      })
    })
    const answer = page.waitForResponse((r) => isOutfits(r, 'today'))
    await page.getByRole('button', { name: 'Bugun' }).click()
    const t = (await (await answer).json()) as Outfits
    expect(t.period.key).toBe('today')
    expect(t.series.unit).toBe('hour')
    expect(t.series.buckets.length).toBeGreaterThan(0)
    await expect(page).toHaveURL(/[?&]period=today/)
    await expect(card(page, 'Obrazlar · Bugun').locator('[data-bucket]')).toHaveCount(t.series.buckets.length)
  })

  test('every card shows the answer’s figures; Saqlash ulushi may pass 100% and says why', async ({ page }) => {
    let answer: Outfits | null = null
    await page.route('**/api/admin/v1/outfits*', async (route) => {
      answer = sample((await (await route.fetch()).json()) as Outfits)
      await route.fulfill({ json: answer, headers: { 'cache-control': 'no-store' } })
    })
    await openOutfits(page)
    const o = answer!

    await expect(card(page, 'Obraz takliflari')).toContainText('1 240')
    await expect(card(page, 'Obraz takliflari')).toContainText('+24%')
    await expect(card(page, 'Obraz takliflari')).toContainText('Oldingi davr: 1 000')
    await expect(card(page, 'Saqlangan obrazlar')).toContainText('1 302')
    await expect(card(page, 'Saqlangan obrazlar')).toContainText('+8,5%')
    await expect(card(page, 'Saqlangan obrazlar')).toContainText('Oldingi davr: 1 200')
    await expect(card(page, 'Saqlash ulushi')).toContainText('105%')
    await expect(card(page, 'Saqlash ulushi')).toContainText('100% dan oshishi mumkin')
    await expect(card(page, 'Yoqdi ulushi')).toContainText('81,3%') // 260 of 260 + 60

    const feedback = card(page, 'Fikrlar')
    const term = (label: string) => feedback.locator('div').filter({ has: page.getByRole('term').filter({ hasText: new RegExp(`^${label}$`) }) })
    await expect(term('Yoqdi')).toContainText('260')
    await expect(term('Yoqmadi')).toContainText('60')
    await expect(term('Saqlandi')).toContainText('410')
    await expect(term('Rad etildi')).toContainText('95')

    // the six occasions in the catalog's order and "Tadbir tanlanmagan": they add up to Obraz takliflari
    const occasions = card(page, 'Tadbirlar bo‘yicha').getByRole('listitem')
    await expect(occasions.nth(4).locator('[data-bar]')).toHaveAttribute('style', /width: 100%/) // Kundalik, the largest
    expect(Number((await occasions.nth(0).locator('[data-bar]').getAttribute('style'))!.match(/width: ([\d.]+)%/)![1])).toBeCloseTo(66.667, 2) // Ish 300 of 450
    await expect(occasions).toHaveText(['Ish300(24,2%)', 'To‘y120(9,7%)', 'Uchrashuv90(7,3%)', 'Sayohat80(6,5%)', 'Kundalik450(36,3%)', 'Boshqa40(3,2%)', 'Tadbir tanlanmagan160(12,9%)'])

    const chart = card(page, 'Obrazlar · 7 kun')
    await expect(chart.locator('[data-bucket]')).toHaveCount(o.series.buckets.length)
    const sum = (k: 'candidates' | 'savedOutfits') => spaced(o.series.buckets.reduce((a, b) => a + b[k], 0))
    await expect(chart.getByRole('listitem')).toHaveText([`Obraz takliflari${sum('candidates')}`, `Saqlangan obrazlar${sum('savedOutfits')}`])
    // the second line is dashed, in the legend too, so the two read apart without their colours
    await expect(chart.locator('[data-series="candidates"]')).not.toHaveAttribute('stroke-dasharray', /./)
    await expect(chart.locator('[data-series="saved"]')).toHaveAttribute('stroke-dasharray', /\d/)
    await expect(chart.getByRole('listitem').nth(1).locator('[data-swatch]')).toHaveAttribute('data-swatch', 'dashed')
    await expect(chart.getByRole('listitem').nth(0).locator('[data-swatch]')).toHaveAttribute('data-swatch', 'solid')
  })

  // Coverage of a state the contract allows (savedShare is null with no candidates), not of a change: the page handled it already.
  test('saved outfits but no candidates (outfits put together by hand): Saqlash ulushi has no data, the count shows', async ({ page }) => {
    await page.route('**/api/admin/v1/outfits*', async (route) => {
      const real = sample((await (await route.fetch()).json()) as Outfits)
      await route.fulfill({
        json: {
          ...real,
          candidates: { current: 0, previous: 0 },
          savedOutfits: { current: 12, previous: 5 },
          savedShare: null,
          occasions: { ...real.occasions, byOccasion: real.occasions.byOccasion.map((r) => ({ ...r, candidates: 0 })), withoutOccasion: 0 },
        },
        headers: { 'cache-control': 'no-store' },
      })
    })
    await openOutfits(page)
    await expect(card(page, 'Saqlangan obrazlar')).toContainText('12')
    await expect(card(page, 'Saqlangan obrazlar')).toContainText('Oldingi davr: 5')
    await expect(card(page, 'Saqlash ulushi')).toContainText('Hozircha ma’lumot yo‘q')
    await expect(card(page, 'Saqlash ulushi')).not.toContainText('%')
    await expect(card(page, 'Obraz takliflari')).toContainText('Hozircha ma’lumot yo‘q')
    await expect(card(page, 'Tadbirlar bo‘yicha')).toContainText('Hozircha ma’lumot yo‘q')
  })

  test('nothing yet: each card says "Hozircha ma’lumot yo‘q", not zeros as if measured', async ({ page }) => {
    await page.route('**/api/admin/v1/outfits*', async (route) => {
      const real = (await (await route.fetch()).json()) as Outfits
      const empty: Outfits = {
        ...real,
        candidates: { current: 0, previous: 0 },
        savedOutfits: { current: 0, previous: 0 },
        savedShare: null,
        likedShare: null,
        feedback: { liked: 0, disliked: 0, saved: 0, rejected: 0 },
        occasions: { byOccasion: OCCASION_IDS.map((occasion) => ({ occasion, candidates: 0 })), withoutOccasion: 0 },
        series: { ...real.series, buckets: real.series.buckets.map((b) => ({ ...b, candidates: 0, savedOutfits: 0 })) },
      }
      await route.fulfill({ json: empty, headers: { 'cache-control': 'no-store' } })
    })
    await openOutfits(page)
    for (const name of ['Obraz takliflari', 'Saqlangan obrazlar', 'Saqlash ulushi', 'Yoqdi ulushi', 'Fikrlar', 'Tadbirlar bo‘yicha', 'Obrazlar · 7 kun']) {
      await expect(card(page, name), name).toContainText('Hozircha ma’lumot yo‘q')
    }
    await expect(page.locator('[data-bucket]')).toHaveCount(0)
  })

  test('a failed answer offers "Qayta urinish"; the retry shows the page', async ({ page }) => {
    let failures = 1
    await page.route('**/api/admin/v1/outfits*', async (route) => {
      if (failures-- > 0) await route.fulfill({ status: 500, json: { error: 'Serverda xatolik yuz berdi. Keyinroq qayta urinib ko‘ring.', code: 'INTERNAL', requestId: 'req-e2e' } })
      else await route.continue()
    })
    await signedInSuperAdmin(page, 'outfits-fail')
    await page.goto('/admin/outfits')
    await expect(page.getByRole('main').getByRole('alert')).toContainText('Ma’lumotlarni yuklab bo‘lmadi')
    await page.getByRole('button', { name: 'Qayta urinish' }).click()
    await expect(card(page, 'Fikrlar')).toBeVisible()
  })

  test('no title is cut at 1440, 1280, 768 and 390 px; nothing runs past the page; no axe violations', async ({ page }) => {
    await page.route('**/api/admin/v1/outfits*', async (route) => {
      await route.fulfill({ json: sample((await (await route.fetch()).json()) as Outfits), headers: { 'cache-control': 'no-store' } })
    })
    await page.setViewportSize({ width: 1440, height: 900 })
    await openOutfits(page)
    for (const width of [1440, 1280, 768, 390]) {
      await page.setViewportSize({ width, height: 900 })
      for (const name of ['Obraz takliflari', 'Saqlangan obrazlar', 'Saqlash ulushi', 'Yoqdi ulushi']) {
        const title = page.getByRole('heading', { level: 2, name, exact: true })
        expect(await title.evaluate((el) => el.scrollWidth <= el.clientWidth), `${name} at ${width}`).toBe(true)
      }
      expect(await page.evaluate(() => document.documentElement.scrollWidth), `width ${width}`).toBeLessThanOrEqual(width)
      expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations, `axe at ${width}`).toEqual([])
    }
  })
})
