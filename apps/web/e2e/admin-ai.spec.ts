import AxeBuilder from '@axe-core/playwright'
import type { Page, Response } from '@playwright/test'
import { expect, test } from './fixtures'
import { signedInSuperAdmin } from './admin-helpers'

// AI markazi (docs/plan/B8.md: Page map, B8.4): every figure is the API's; the mocked answers keep to the contract.
type Figures = { calls: number; failures: number; failureShare: number | null; avgLatencyMs: number | null; inputTokens: number; outputTokens: number; costUsd: number | null }
type Part = 'clothing_analysis' | 'outfit_explanation' | 'stylist_chat' | 'color_analysis' | 'purchase_check'
type Centre = {
  period: { key: string; from: string; to: string }
  totals: Figures
  previous: Figures
  parts: { feature: Part; figures: Figures }[]
  models: { provider: string; model: string; figures: Figures }[]
  recentFailures: { at: string; feature: Part; provider: string; model: string; outcome: 'timeout' | 'error'; errorCode: string; latencyMs: number }[]
  budget: { month: string; costUsd: number | null; budgetUsd: number | null; share: number | null }
  settings: {
    routes: { feature: Part; provider: string; model: string }[]
    keys: { provider: string; set: boolean }[]
    promptVersions: Record<'stylist' | 'clothingAnalysis' | 'outfitRanking' | 'outfitEngine' | 'colorAnalysis', string>
    dailyLimits: { feature: Part; limit: number; premiumLimit?: number }[]
  }
}

const headers = { 'cache-control': 'no-store' }
const NONE = 'Hozircha ma’lumot yo‘q'
const PART_NAMES: Record<Part, string> = {
  clothing_analysis: 'Kiyim tahlili',
  outfit_explanation: 'Obraz tushuntirishi',
  stylist_chat: 'Stilist suhbati',
  color_analysis: 'Rang tahlili',
  purchase_check: 'Xarid maslahati',
}
const PROVIDER_NAMES: Record<string, string> = { openai: 'OpenAI', gemini: 'Gemini', mock: 'Sinov (mock)', deterministic: 'Ilovaning o‘zi' }
const spaced = (n: number) => String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ' ')
const isCentre = (r: Response, period = '7d') => {
  const url = new URL(r.url())
  return url.pathname === '/api/admin/v1/ai' && (url.searchParams.get('period') ?? '7d') === period
}

const fig = (calls: number, failures: number, avgLatencyMs: number | null, inputTokens: number, outputTokens: number, costUsd: number | null): Figures => ({
  calls,
  failures,
  failureShare: calls === 0 ? null : failures / calls,
  avgLatencyMs,
  inputTokens,
  outputTokens,
  costUsd,
})

const COLOR_MODEL = 'color-analysis-v2'

/**
 * Figures worked out by hand. The buying advisor (BA2, off by default) has made no call; the other four parts add up to the totals: 500 + 400 + 300 + 50 = 1 250 calls, 10 + 6 + 9 + 0 = 25 failures
 * (2%), 60 000 + 40 000 + 20 000 = 120 000 tokens in, 20 000 + 15 000 + 10 000 = 45 000 out, $6 + $4 + $2.50 = $12.50; the average
 * time (500·3 000 + 400·1 500 + 300·2 100 + 50·400) / 1 250 = 2 200 ms, of the OpenAI model (the first three parts) 2 730 000 / 1 200 = 2 275 ms.
 * The colour analysis is the app's own: its model is the analysis' version, as Go sends it.
 */
function sample(real: Centre): Centre {
  return {
    ...real,
    totals: fig(1250, 25, 2200, 120_000, 45_000, 12.5),
    previous: fig(1000, 30, 2000, 100_000, 40_000, 10),
    parts: [
      { feature: 'clothing_analysis', figures: fig(500, 10, 3000, 60_000, 20_000, 6) },
      { feature: 'outfit_explanation', figures: fig(400, 6, 1500, 40_000, 15_000, 4) },
      { feature: 'stylist_chat', figures: fig(300, 9, 2100, 20_000, 10_000, 2.5) },
      { feature: 'color_analysis', figures: fig(50, 0, 400, 0, 0, 0) },
      { feature: 'purchase_check', figures: fig(0, 0, null, 0, 0, 0) },
    ],
    models: [
      { provider: 'openai', model: 'gpt-4.1-mini', figures: fig(1200, 25, 2275, 120_000, 45_000, 12.5) },
      { provider: 'deterministic', model: COLOR_MODEL, figures: fig(50, 0, 400, 0, 0, 0) },
    ],
    recentFailures: [
      { at: '2026-12-01T10:15:00Z', feature: 'stylist_chat', provider: 'openai', model: 'gpt-4.1-mini', outcome: 'timeout', errorCode: 'timeout', latencyMs: 30_000 },
      { at: '2026-11-30T21:05:00Z', feature: 'clothing_analysis', provider: 'openai', model: 'gpt-4.1-mini', outcome: 'error', errorCode: 'quota_new_kind', latencyMs: 850 },
    ],
    budget: { month: real.budget.month, costUsd: 12.5, budgetUsd: 100, share: 0.125 },
    settings: {
      ...real.settings,
      routes: [
        { feature: 'clothing_analysis', provider: 'openai', model: 'gpt-4.1-mini' },
        { feature: 'outfit_explanation', provider: 'openai', model: 'gpt-4.1-mini' },
        { feature: 'stylist_chat', provider: 'openai', model: 'gpt-4.1-mini' },
        { feature: 'color_analysis', provider: 'deterministic', model: COLOR_MODEL },
        { feature: 'purchase_check', provider: 'openai', model: 'gpt-4.1-mini' },
      ],
      keys: [
        { provider: 'openai', set: true },
        { provider: 'gemini', set: false },
      ],
      dailyLimits: [
        { feature: 'clothing_analysis', limit: 1500 },
        { feature: 'outfit_explanation', limit: 30 },
        { feature: 'stylist_chat', limit: 20 },
        { feature: 'color_analysis', limit: 5 },
        { feature: 'purchase_check', limit: 5 },
      ],
    },
  }
}

/** Serves the real answer changed by `change` (every period). */
async function serve(page: Page, change: (real: Centre) => Centre) {
  await page.route('**/api/admin/v1/ai?*', async (route) => {
    await route.fulfill({ json: change((await (await route.fetch()).json()) as Centre), headers })
  })
}

async function openCentre(page: Page, label = 'ai') {
  await signedInSuperAdmin(page, label)
  const answer = page.waitForResponse((r) => isCentre(r))
  await page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'AI markazi' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'AI markazi' })).toBeVisible()
  return (await (await answer).json()) as Centre
}

const card = (page: Page, name: string) => page.getByRole('main').getByRole('region', { name, exact: true })
const section = (page: Page, name: string) => card(page, 'Sozlamalar').getByRole('group', { name, exact: true })
const BUDGET = /^AI xarajati \([a-z‘]+\)$/

test.describe('admin AI centre', () => {
  test('the real answer: the menu item, the KPIs and the server’s settings; the period switch asks for its period', async ({ page }) => {
    const c = await openCentre(page)
    await expect(page.getByRole('navigation', { name: 'Asosiy menyu' }).getByRole('link', { name: 'AI markazi' })).toHaveAttribute('aria-current', 'page')
    await expect(page.getByRole('button', { name: '7 kun' })).toHaveAttribute('aria-pressed', 'true')
    expect(c.period.key).toBe('7d')
    const empty = c.totals.calls === 0 && c.previous.calls === 0
    await expect(card(page, 'So‘rovlar')).toContainText(empty ? NONE : spaced(c.totals.calls))
    // the five parts, in the contract's order
    await expect(card(page, 'Bo‘limlar bo‘yicha').getByRole('rowheader')).toHaveText(Object.values(PART_NAMES))
    // the server's settings as sent: who answers each part, the prompt versions, the daily limits
    await expect(section(page, 'Bo‘limlar va modellar').getByRole('definition')).toHaveText(
      c.settings.routes.map((r) => (r.model ? `${PROVIDER_NAMES[r.provider]} · ${r.model}` : PROVIDER_NAMES[r.provider])),
    )
    const v = c.settings.promptVersions
    await expect(section(page, 'Prompt versiyalari').getByRole('definition')).toHaveText([v.stylist, v.clothingAnalysis, v.outfitRanking, v.outfitEngine, v.colorAnalysis])
    await expect(section(page, 'Kunlik limit (bir foydalanuvchiga)').getByRole('definition')).toHaveText(
      c.settings.dailyLimits.map((l) => (l.premiumLimit === undefined ? `Kuniga ${spaced(l.limit)} ta` : `Bepul: kuniga ${spaced(l.limit)} ta · Premium: kuniga ${spaced(l.premiumLimit)} ta`)),
    )
    if (c.settings.keys.length === 0) await expect(section(page, 'API kalitlari')).toContainText('Haqiqiy provayder ishlatilmaydi')
    else {
      await expect(section(page, 'API kalitlari').getByRole('term')).toHaveText(c.settings.keys.map((k) => PROVIDER_NAMES[k.provider] ?? k.provider))
      await expect(section(page, 'API kalitlari').getByRole('definition')).toHaveText(c.settings.keys.map((k) => (k.set ? 'Kalit o‘rnatilgan' : 'Kalit o‘rnatilmagan')))
    }

    const answer = page.waitForResponse((r) => isCentre(r, 'today'))
    await page.getByRole('button', { name: 'Bugun' }).click()
    expect(((await (await answer).json()) as Centre).period.key).toBe('today')
    await expect(page).toHaveURL(/[?&]period=today/)
    await expect(page.getByRole('button', { name: 'Bugun' })).toHaveAttribute('aria-pressed', 'true')
  })

  test('every card shows the answer’s figures: the KPIs, the parts, the models, the last failures, the budget and the keys', async ({ page }) => {
    await serve(page, sample)
    await openCentre(page, 'ai-figures')

    await expect(card(page, 'So‘rovlar')).toContainText('1 250')
    await expect(card(page, 'So‘rovlar')).toContainText('+25%')
    await expect(card(page, 'So‘rovlar')).toContainText('Oldingi davr: 1 000')
    await expect(card(page, 'Tokenlar (kirish / chiqish)')).toContainText('120 000 / 45 000')
    await expect(card(page, 'Tokenlar (kirish / chiqish)')).toContainText('Oldingi davr: 100 000 / 40 000')
    await expect(card(page, 'Xarajat')).toContainText('$12,50')
    await expect(card(page, 'Xarajat')).toContainText('Oldingi davr: $10,00')
    await expect(card(page, 'Xatolar ulushi').getByText('2%', { exact: true })).toBeVisible()
    await expect(card(page, 'Xatolar ulushi')).toContainText('25 ta xato; bekor qilingan so‘rovlar hisoblanmaydi')
    await expect(card(page, 'O‘rtacha javob vaqti').getByText('2,2 s', { exact: true })).toBeVisible()
    await expect(card(page, 'O‘rtacha javob vaqti')).toContainText('Oldingi davr: 2 s')

    const parts = card(page, 'Bo‘limlar bo‘yicha').getByRole('table', { name: 'Bo‘limlar bo‘yicha' })
    await expect(parts.getByRole('columnheader')).toHaveText(['Bo‘lim', 'So‘rovlar', 'Xatolar', 'O‘rtacha vaqt', 'Tokenlar', 'Xarajat'])
    const row = (table: typeof parts, name: string) =>
      table
        .getByRole('row')
        .filter({ has: page.getByRole('rowheader', { name }) })
        .getByRole('cell')
    await expect(row(parts, 'Kiyim tahlili')).toHaveText(['500', '10 (2%)', '3 s', '60 000 / 20 000', '$6,00'])
    await expect(row(parts, 'Obraz tushuntirishi')).toHaveText(['400', '6 (1,5%)', '1,5 s', '40 000 / 15 000', '$4,00'])
    await expect(row(parts, 'Stilist suhbati')).toHaveText(['300', '9 (3%)', '2,1 s', '20 000 / 10 000', '$2,50'])
    await expect(row(parts, 'Rang tahlili')).toHaveText(['50', '0 (0%)', '0,4 s', '0 / 0', '$0,00'])
    // no check made yet: no time and no cost to show
    await expect(row(parts, 'Xarid maslahati')).toHaveText(['0', '0', NONE, '0 / 0', NONE])

    const models = card(page, 'Modellar bo‘yicha').getByRole('table')
    await expect(models.getByRole('rowheader')).toHaveText(['gpt-4.1-miniOpenAI', 'color-analysis-v2Ilovaning o‘zi'])
    await expect(row(models, 'gpt-4.1-mini')).toHaveText(['1 200', '25 (2,1%)', '2,3 s', '120 000 / 45 000', '$12,50'])

    // newest first, in Tashkent time (UTC+5); a code the panel has no words for is shown as sent
    const failures = card(page, 'So‘nggi xatolar').getByRole('row')
    await expect(failures.nth(1).getByRole('cell')).toHaveText(['01.12.2026 15:15', 'Stilist suhbati', 'gpt-4.1-miniOpenAI', 'Vaqt tugaditimeout', '30 s'])
    await expect(failures.nth(2).getByRole('cell')).toHaveText(['01.12.2026 02:05', 'Kiyim tahlili', 'gpt-4.1-miniOpenAI', 'quota_new_kindquota_new_kind', '0,9 s'])

    const budget = page.getByRole('region', { name: BUDGET })
    await expect(budget).toContainText('$12,50 / $100,00')
    await expect(budget.getByTestId('budget-share')).toHaveText('12,5%')

    await expect(section(page, 'Bo‘limlar va modellar').getByRole('definition')).toHaveText([
      'OpenAI · gpt-4.1-mini',
      'OpenAI · gpt-4.1-mini',
      'OpenAI · gpt-4.1-mini',
      'Ilovaning o‘zi · color-analysis-v2',
      'OpenAI · gpt-4.1-mini',
    ])
    await expect(section(page, 'API kalitlari').getByRole('term')).toHaveText(['OpenAI', 'Gemini'])
    await expect(section(page, 'API kalitlari').getByRole('definition')).toHaveText(['Kalit o‘rnatilgan', 'Kalit o‘rnatilmagan'])
    await expect(section(page, 'Kunlik limit (bir foydalanuvchiga)').getByRole('definition')).toHaveText(['Kuniga 1 500 ta', 'Kuniga 30 ta', 'Kuniga 20 ta', 'Kuniga 5 ta', 'Kuniga 5 ta'])
    // no key's value ever reaches the page: the answer has none to send
    await expect(card(page, 'Sozlamalar')).not.toContainText('sk-')
  })

  test('while payments are on (B11) each part shows the free and the Premium limit', async ({ page }) => {
    await serve(page, (real) => {
      const s = sample(real)
      return { ...s, settings: { ...s.settings, dailyLimits: s.settings.dailyLimits.map((l, i) => ({ ...l, premiumLimit: [3000, 60, 40, 10, 20][i] })) } }
    })
    await openCentre(page, 'ai-tiers')
    await expect(section(page, 'Kunlik limit (bir foydalanuvchiga)').getByRole('definition')).toHaveText([
      'Bepul: kuniga 1 500 ta · Premium: kuniga 3 000 ta',
      'Bepul: kuniga 30 ta · Premium: kuniga 60 ta',
      'Bepul: kuniga 20 ta · Premium: kuniga 40 ta',
      'Bepul: kuniga 5 ta · Premium: kuniga 10 ta',
      'Bepul: kuniga 5 ta · Premium: kuniga 20 ta',
    ])
  })

  test('no call in either period: the KPIs say "Hozircha ma’lumot yo‘q", not zeros as if measured; no model; "Xato yo‘q"', async ({ page }) => {
    await serve(page, (real) => {
      const zero = fig(0, 0, null, 0, 0, 0)
      return { ...real, totals: zero, previous: zero, parts: real.parts.map((p) => ({ ...p, figures: zero })), models: [], recentFailures: [] }
    })
    await openCentre(page, 'ai-empty')
    for (const name of ['So‘rovlar', 'Tokenlar (kirish / chiqish)', 'Xarajat', 'Xatolar ulushi', 'O‘rtacha javob vaqti']) {
      await expect(card(page, name), name).toContainText(NONE)
    }
    await expect(card(page, 'Xarajat')).not.toContainText('$0,00')
    await expect(card(page, 'Modellar bo‘yicha')).toContainText(NONE)
    await expect(card(page, 'Modellar bo‘yicha').getByRole('table')).toHaveCount(0)
    await expect(card(page, 'So‘nggi xatolar')).toContainText('Xato yo‘q')
    // the parts' rows have no time and no cost to show
    const parts = card(page, 'Bo‘limlar bo‘yicha')
      .getByRole('row')
      .filter({ has: page.getByRole('rowheader', { name: 'Kiyim tahlili' }) })
      .getByRole('cell')
    await expect(parts).toHaveText(['0', '0', NONE, '0 / 0', NONE])
    expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations).toEqual([])
  })

  test('nothing now but calls before: the count is 0 against the period before; all calls cancelled: no failure share; an earlier cost unknown', async ({ page }) => {
    let now = fig(0, 0, null, 0, 0, 0)
    await serve(page, (real) => ({ ...real, totals: now, previous: fig(40, 2, 1800, 4000, 1500, null) }))
    await openCentre(page, 'ai-before')
    await expect(card(page, 'So‘rovlar').getByText('0', { exact: true })).toBeVisible()
    await expect(card(page, 'So‘rovlar')).toContainText('−100%')
    await expect(card(page, 'So‘rovlar')).toContainText('Oldingi davr: 40')
    await expect(card(page, 'Xarajat').getByText('$0,00', { exact: true })).toBeVisible()
    await expect(card(page, 'Xarajat')).toContainText('Oldingi davr: Narx noma’lum')
    await expect(card(page, 'Xatolar ulushi')).toContainText(NONE)
    await expect(card(page, 'O‘rtacha javob vaqti')).toContainText(NONE)

    // five calls, all cancelled (the users left): calls counted, no share and no time measured
    now = { calls: 5, failures: 0, failureShare: null, avgLatencyMs: null, inputTokens: 0, outputTokens: 0, costUsd: 0 }
    await page.reload()
    await expect(card(page, 'So‘rovlar').getByText('5', { exact: true })).toBeVisible()
    await expect(card(page, 'Xatolar ulushi')).toContainText(NONE)
    await expect(card(page, 'Xatolar ulushi')).not.toContainText('%')
    await expect(card(page, 'O‘rtacha javob vaqti')).toContainText(NONE)
  })

  test('a cost the server cannot work out is "Narx noma’lum", never $0', async ({ page }) => {
    await serve(page, (real) => {
      const s = sample(real)
      return {
        ...s,
        totals: { ...s.totals, costUsd: null },
        parts: s.parts.map((p) => (p.feature === 'stylist_chat' ? { ...p, figures: { ...p.figures, costUsd: null } } : p)),
        models: s.models.map((m) => (m.provider === 'openai' ? { ...m, figures: { ...m.figures, costUsd: null } } : m)),
      }
    })
    await openCentre(page, 'ai-cost')
    await expect(card(page, 'Xarajat')).toContainText('Narx noma’lum')
    await expect(card(page, 'Xarajat')).toContainText('Narxni hisoblash uchun ma’lumot yetarli emas')
    await expect(card(page, 'Xarajat')).not.toContainText('$')
    const row = card(page, 'Bo‘limlar bo‘yicha')
      .getByRole('row')
      .filter({ has: page.getByRole('rowheader', { name: 'Stilist suhbati' }) })
      .getByRole('cell')
    await expect(row.last()).toHaveText('Narx noma’lum')
    const model = card(page, 'Modellar bo‘yicha')
      .getByRole('row')
      .filter({ has: page.getByRole('rowheader', { name: 'gpt-4.1-mini' }) })
      .getByRole('cell')
    await expect(model.last()).toHaveText('Narx noma’lum')
  })

  test('a Super Admin goes from the budget to its setting, set or not; the red box from 90%; the dashboard’s card has no such link', async ({ page }) => {
    let budget$: Centre['budget'] = { month: '', costUsd: 95, budgetUsd: 100, share: 0.95 }
    await serve(page, (real) => ({ ...sample(real), budget: { ...budget$, month: real.budget.month } }))
    await openCentre(page, 'ai-budget')
    const budget = page.getByRole('region', { name: BUDGET })
    await expect(budget.getByTestId('budget-share')).toHaveText('95%')
    await expect(budget).toContainText('Oylik byudjetning 90% i ishlatildi')
    await budget.getByRole('link', { name: 'Byudjetni o‘zgartirish' }).click()
    await expect(page).toHaveURL(/\/admin\/settings#ai-budget$/)
    await expect(page.getByRole('main').getByRole('region', { name: 'AI byudjeti', exact: true })).toBeVisible()

    budget$ = { month: '', costUsd: 12.5, budgetUsd: null, share: null }
    await page.goto('/admin/ai')
    await expect(budget).toContainText('Byudjet belgilanmagan')
    await expect(budget.getByRole('link', { name: 'Tizim sozlamalarida' })).toHaveAttribute('href', '/admin/settings#ai-budget')
    await expect(budget.getByRole('link', { name: 'Byudjetni o‘zgartirish' })).toHaveAttribute('href', '/admin/settings#ai-budget')

    await page.goto('/admin')
    await expect(budget).toBeVisible()
    await expect(budget.getByRole('link', { name: 'Byudjetni o‘zgartirish' })).toHaveCount(0)
  })

  test('an Admin sees the same figures but no way to change the budget', async ({ page }) => {
    await page.route('**/api/admin/v1/me', async (route) => {
      const real = (await (await route.fetch()).json()) as { admin: Record<string, unknown> }
      await route.fulfill({ json: { admin: { ...real.admin, role: 'admin' } }, headers })
    })
    await serve(page, sample)
    await openCentre(page, 'ai-admin')
    const budget = page.getByRole('region', { name: BUDGET })
    await expect(budget).toContainText('$12,50 / $100,00')
    await expect(budget.getByRole('link')).toHaveCount(0)
    await expect(card(page, 'So‘rovlar')).toContainText('1 250')
  })

  test('a failed answer offers "Qayta urinish"; the retry shows the page', async ({ page }) => {
    let failures = 1
    await page.route('**/api/admin/v1/ai?*', async (route) => {
      if (failures-- > 0) await route.fulfill({ status: 500, json: { error: 'Serverda xatolik yuz berdi. Keyinroq qayta urinib ko‘ring.', code: 'INTERNAL', requestId: 'req-e2e' } })
      else await route.continue()
    })
    await signedInSuperAdmin(page, 'ai-fail')
    await page.goto('/admin/ai')
    await expect(page.getByRole('main').getByRole('alert')).toContainText('Ma’lumotlarni yuklab bo‘lmadi')
    await page.getByRole('button', { name: 'Qayta urinish' }).click()
    await expect(card(page, 'Sozlamalar')).toBeVisible()
  })

  test('no title is cut at 1440, 1280, 768 and 390 px; the tables scroll inside their cards, from the keyboard too; no axe violations', async ({ page }) => {
    await serve(page, sample)
    await page.setViewportSize({ width: 1440, height: 900 })
    await openCentre(page, 'ai-widths')
    for (const width of [1440, 1280, 768, 390]) {
      await page.setViewportSize({ width, height: 900 })
      for (const name of ['So‘rovlar', 'Tokenlar (kirish / chiqish)', 'Xarajat', 'Xatolar ulushi', 'O‘rtacha javob vaqti']) {
        const title = page.getByRole('heading', { level: 2, name, exact: true })
        expect(await title.evaluate((el) => el.scrollWidth <= el.clientWidth), `${name} at ${width}`).toBe(true)
      }
      expect(await page.evaluate(() => document.documentElement.scrollWidth), `width ${width}`).toBeLessThanOrEqual(width)
      if (width >= 1280) {
        for (const name of ['Bo‘limlar bo‘yicha', 'Modellar bo‘yicha', 'So‘nggi xatolar']) {
          const group = card(page, name).getByRole('group', { name })
          expect(await group.evaluate((el) => el.scrollWidth <= el.clientWidth), `${name} fits at ${width}`).toBe(true)
        }
      }
      expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations, `axe at ${width}`).toEqual([])
    }
    // at 390 px the parts' table is wider than its card: its group scrolls and takes the keyboard's focus
    const scroll = card(page, 'Bo‘limlar bo‘yicha').getByRole('group', { name: 'Bo‘limlar bo‘yicha' })
    expect(await scroll.evaluate((el) => el.scrollWidth > el.clientWidth)).toBe(true)
    await scroll.focus()
    await page.keyboard.press('ArrowRight')
    await expect.poll(() => scroll.evaluate((el) => el.scrollLeft)).toBeGreaterThan(0)
  })
})
