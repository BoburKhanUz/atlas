import AxeBuilder from '@axe-core/playwright'
import { expect, test, type Page } from '@playwright/test'
import { nextCode, signedInSuperAdmin, wrongCode } from './admin-helpers'

// Tizim sozlamalari → Telegram bot (docs/plan/TG-telegram-bot.md, TG1), against a stand-in for Telegram
// (telegram-fake.mjs). The server has one bot, so its life is one test.

const TOKEN = '123456789:AAe2e_stand_in_token_for_the_specs_0001'
const NEW_TOKEN = '123456789:AAe2e_stand_in_token_for_the_specs_0003'
const TELEGRAM = `http://127.0.0.1:${Number(process.env.E2E_PORT ?? 3100) + 40}`

type State = { webhook: { url: string; secret_token: string } | null; sent: { chat_id: number; text: string }[] }

const card = (page: Page, name: string) => page.getByRole('region', { name, exact: true })
const fact = (page: Page, region: string, term: string) => card(page, region).locator('dl > div', { has: page.getByRole('term').filter({ hasText: term }) }).getByRole('definition')
const accessible = async (page: Page) => expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations).toEqual([])

test.describe.configure({ mode: 'serial' })

test('the bot is connected, sends a test message, and is disconnected', async ({ page }) => {
  test.setTimeout(240_000) // each confirmation needs a new authenticator code: up to half a minute each
  const state = async () => (await (await page.request.get(`${TELEGRAM}/state`)).json()) as State
  const admin = await signedInSuperAdmin(page, 'telegram')
  await page.goto('/admin/settings#telegram-bot')
  await expect(card(page, 'Telegram bot').getByText('Ulanmagan', { exact: true })).toBeVisible()
  await expect(card(page, 'Sinov xabari')).toHaveCount(0)

  // A wrong token and a wrong code are said in the dialog, and nothing is saved.
  await page.getByRole('button', { name: 'Botni ulash' }).click()
  const dialog = page.getByRole('dialog', { name: 'Botni ulash' })
  const submit = dialog.getByRole('button', { name: 'Botni ulash' })
  await expect(submit).toBeDisabled()
  await dialog.getByLabel('Bot username’i').fill('@lookly_e2e_bot')
  await expect(dialog.getByLabel('Token')).toHaveAttribute('type', 'password')
  await dialog.getByLabel('Token').fill('123456789:AAe2e_stand_in_token_nobody_knows_0002')
  await dialog.getByLabel('Tasdiqlash kodi').fill(wrongCode(admin))
  await accessible(page)
  await submit.click()
  await expect(dialog.getByRole('alert')).toContainText('Token noto‘g‘ri')
  await dialog.getByLabel('Token').fill(TOKEN)
  await submit.click()
  await expect(dialog.getByRole('alert')).toContainText('Kod noto‘g‘ri')
  expect((await state()).webhook).toBeNull()

  await dialog.getByLabel('Tasdiqlash kodi').fill(await nextCode(admin))
  await submit.click()
  await expect(dialog).toBeHidden()
  await expect(page.getByRole('status').filter({ hasText: 'Bot ulandi.' })).toBeVisible()
  await expect(fact(page, 'Telegram bot', 'Bot')).toContainText('@lookly_e2e_bot')
  await expect(fact(page, 'Telegram bot', 'Oxirgi xabar')).toHaveText('hali kelmagan')
  await expect(fact(page, 'Telegram bot', 'Telegram bilan aloqa')).toHaveText('Ishlayapti')
  expect(await page.content()).not.toContain(TOKEN)

  // The test chat: its link is opened in Telegram, which tells the server; the page notices by itself.
  await page.getByRole('button', { name: 'Sinov chatini ulash' }).click()
  const link = await page.getByRole('link', { name: 'Botni ochish' }).getAttribute('href')
  const start = /^https:\/\/t\.me\/lookly_e2e_bot\?start=([\w-]+)$/.exec(link ?? '')?.[1]
  expect(start, link ?? 'no link').toBeTruthy()
  const { webhook } = await state()
  const update = {
    update_id: Date.now(),
    message: {
      message_id: 1,
      date: Math.floor(Date.now() / 1000),
      chat: { id: 77, type: 'private', first_name: 'Egasi' },
      from: { id: 77, is_bot: false, first_name: 'Egasi', language_code: 'uz' },
      text: `/start ${start}`,
    },
  }
  expect((await page.request.post(webhook!.url, { data: update })).status()).toBe(401)
  expect((await page.request.post(webhook!.url, { data: update, headers: { 'X-Telegram-Bot-Api-Secret-Token': webhook!.secret_token } })).status()).toBe(200)
  await expect(fact(page, 'Sinov xabari', 'Sinov chati')).toHaveText('Egasi')
  await expect(page.getByRole('link', { name: 'Botni ochish' })).toHaveCount(0)
  const before = (await state()).sent.length // the stand-in keeps an earlier attempt's messages
  await page.getByRole('button', { name: 'Sinov xabari yuborish' }).click()
  await expect(page.getByRole('status').filter({ hasText: 'Sinov xabari yuborildi.' })).toBeVisible()
  expect((await state()).sent.slice(before).map((m) => m.chat_id)).toEqual([77])
  await accessible(page)
  await page.setViewportSize({ width: 390, height: 844 })
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(390)
  await page.setViewportSize({ width: 1280, height: 900 })

  // Another person's phone: the same card, a new chat, noticed by itself too.
  await page.getByRole('button', { name: 'Boshqa chatni ulash' }).click()
  const again = await page.getByRole('link', { name: 'Botni ochish' }).getAttribute('href')
  const second = { ...update, update_id: update.update_id + 1, message: { ...update.message, text: `/start ${again!.split('start=')[1]}` } }
  expect((await page.request.post(webhook!.url, { data: second, headers: { 'X-Telegram-Bot-Api-Secret-Token': webhook!.secret_token } })).status()).toBe(200)
  await expect(page.getByRole('link', { name: 'Botni ochish' })).toHaveCount(0) // the same person again: used all the same

  // Telegram cannot reach the server: the card says so, not "works".
  await page.request.post(`${TELEGRAM}/trouble`, { data: { pending_update_count: 3, last_error_date: Math.floor(Date.now() / 1000) + 60, last_error_message: 'Connection timed out' } })
  await page.reload()
  await expect(fact(page, 'Telegram bot', 'Telegram bilan aloqa')).toContainText('Xabarlar yetib kelmayapti')
  await expect(card(page, 'Telegram bot')).toContainText('Connection timed out')
  await accessible(page)
  await page.request.post(`${TELEGRAM}/trouble`, { data: {} })

  // A new token of the same bot: the chat and the webhook's secret stay.
  await page.getByRole('button', { name: 'Tokenni almashtirish' }).click()
  const replace = page.getByRole('dialog', { name: 'Tokenni almashtirish' })
  await replace.getByLabel('Token').fill(NEW_TOKEN)
  await replace.getByLabel('Tasdiqlash kodi').fill(await nextCode(admin))
  await replace.getByRole('button', { name: 'Tokenni almashtirish' }).click()
  await expect(replace).toBeHidden()
  await expect(fact(page, 'Sinov xabari', 'Sinov chati')).toHaveText('Egasi')
  expect((await state()).webhook!.secret_token).toBe(webhook!.secret_token)

  // An Admin sees the bot and changes nothing.
  await page.route('**/api/admin/v1/me', async (route) => {
    const real = (await (await route.fetch()).json()) as { admin: Record<string, unknown> }
    await route.fulfill({ json: { admin: { ...real.admin, role: 'admin' } } })
  })
  await page.reload()
  await expect(fact(page, 'Telegram bot', 'Bot')).toContainText('@lookly_e2e_bot')
  for (const name of ['Tokenni almashtirish', 'Uzish', 'Boshqa chatni ulash', 'Sinov xabari yuborish']) await expect(page.getByRole('button', { name })).toHaveCount(0)
  await page.unroute('**/api/admin/v1/me')
  await page.reload()

  await page.getByRole('button', { name: 'Uzish' }).click()
  const leave = page.getByRole('dialog', { name: 'Uzish' })
  await leave.getByLabel('Tasdiqlash kodi').fill(await nextCode(admin))
  await leave.getByRole('button', { name: 'Uzish' }).click()
  await expect(leave).toBeHidden()
  await expect(page.getByRole('status').filter({ hasText: 'Bot uzildi.' })).toBeVisible()
  await expect(card(page, 'Telegram bot').getByText('Ulanmagan', { exact: true })).toBeVisible()
  expect((await state()).webhook).toBeNull()

  // Asked by action: the specs beside this one write to the same record, which shows its 50 newest entries.
  for (const [action, label] of [['telegram.connected', 'Telegram bot ulandi'], ['telegram.disconnected', 'Telegram bot uzildi']]) {
    await page.goto(`/admin/audit?action=${action}`)
    await expect(page.getByRole('cell', { name: label }).first()).toBeVisible()
    expect(await page.content()).not.toContain(TOKEN)
    expect(await page.content()).not.toContain(NEW_TOKEN)
  }
})
