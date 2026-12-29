import AxeBuilder from '@axe-core/playwright'
import { expect, test, type Page } from '@playwright/test'
import { nextCode, signedInSuperAdmin, wrongCode } from './admin-helpers'
import { registerViaApi, uniqueUser } from './helpers'

// Tizim sozlamalari → Telegram bot (docs/plan/TG-telegram-bot.md, TG1), against a stand-in for Telegram
// (telegram-fake.mjs), signing in through it (TG2) and its notifications (TG3). The server has one bot, so its life is one test.

const TOKEN = '123456789:AAe2e_stand_in_token_for_the_specs_0001'
const NEW_TOKEN = '123456789:AAe2e_stand_in_token_for_the_specs_0003'
const TELEGRAM = `http://127.0.0.1:${Number(process.env.E2E_PORT ?? 3100) + 40}`

type State = { webhook: { url: string; secret_token: string } | null; sent: { chat_id: number; text: string; reply_markup?: unknown }[] }

const card = (page: Page, name: string) => page.getByRole('region', { name, exact: true })
const fact = (page: Page, region: string, term: string) => card(page, region).locator('dl > div', { has: page.getByRole('term').filter({ hasText: term }) }).getByRole('definition')
const accessible = async (page: Page) => expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations).toEqual([])

test.describe.configure({ mode: 'serial' })

test('the bot is connected, sends a test message, and is disconnected', async ({ page }) => {
  test.setTimeout(330_000) // each confirmation needs a new authenticator code: up to half a minute each; the notifications go once a minute
  const state = async () => (await (await page.request.get(`${TELEGRAM}/state`)).json()) as State
  const admin = await signedInSuperAdmin(page, 'telegram')
  await page.goto('/admin/settings#telegram-bot')
  await expect(card(page, 'Telegram bot').getByText('Ulanmagan', { exact: true })).toBeVisible()
  await expect(card(page, 'Sinov xabari')).toHaveCount(0)
  const signIn = card(page, 'Telegram orqali kirish')
  const main = signIn.getByRole('switch', { name: 'Telegram orqali kirish' })
  const iphone = signIn.getByRole('switch', { name: 'iPhone’da ham' })
  const offered = async (platform: string) =>
    ((await (await page.request.get('/api/v1/app/version', { headers: { 'X-Lookly-Platform': platform } })).json()) as { features: { telegramSignIn: boolean } }).features.telegramSignIn
  // Without a bot the sign-in through it is explained and cannot be turned on.
  await expect(signIn).toContainText('Avval botni ulang')
  for (const s of [main, iphone]) {
    await expect(s).not.toBeChecked()
    await expect(s).toBeDisabled()
  }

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

  // SMS sign-in is off here: the card says who can come in all the same.
  await expect(signIn).toContainText('Raqamida hisob bor, lekin Telegrami ulanmagan odam kira olmaydi')

  // Signing in through it: the main switch, then the iPhones' own; each is saved as it is turned.
  await expect(signIn).not.toContainText('Avval botni ulang')
  await main.click()
  await expect(signIn.getByRole('status')).toHaveText('Saqlandi')
  await expect(main).toBeChecked()
  await expect(iphone).not.toBeChecked()
  await expect.poll(() => offered('android'), { timeout: 20_000 }).toBe(true) // the policy is read every 15 seconds
  expect(await offered('ios')).toBe(false)
  await iphone.click()
  await expect(iphone).toBeChecked()
  await expect.poll(() => offered('ios'), { timeout: 20_000 }).toBe(true)
  await accessible(page)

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

  // A new user signs in through the bot: the link, the number, the code the worker sends, the account.
  const mobile = { 'X-Atlas-Client': 'mobile' }
  const begun = await page.request.post('/api/v1/auth/telegram/start', { headers: mobile, data: { language: 'uz' } })
  expect(begun.status()).toBe(200)
  const attempt = (await begun.json()) as { attemptId: string; secret: string; url: string }
  expect(attempt.url).toBe(`https://t.me/lookly_e2e_bot?start=${attempt.attemptId}`)
  const person = { id: Date.now(), is_bot: false, first_name: 'Yangi', language_code: 'uz' }
  const told = async (n: number, timeout = 20_000) => {
    const toPerson = async () => (await state()).sent.filter((m) => m.chat_id === person.id)
    await expect.poll(async () => (await toPerson()).length, { timeout }).toBe(n)
    return (await toPerson())[n - 1]
  }
  const says = async (n: number, message: Record<string, unknown>) => {
    const data = { update_id: update.update_id + n, message: { message_id: n, date: update.message.date, chat: { id: person.id, type: 'private' }, from: person, ...message } }
    const answer = await page.request.post(webhook!.url, { data, headers: { 'X-Telegram-Bot-Api-Secret-Token': webhook!.secret_token } })
    expect(answer.status()).toBe(200)
    expect(await answer.json()).toEqual({}) // the worker says the rest
  }
  await says(100, { text: `/start ${attempt.attemptId}` })
  expect((await told(1)).reply_markup).toMatchObject({ keyboard: [[{ text: 'Raqamni ulashish', request_contact: true }]] })
  const phone = `99890${String(Date.now()).slice(-7)}`
  await says(101, { contact: { phone_number: phone, first_name: 'Yangi', user_id: person.id } })
  const code = /Kirish kodingiz: (\d{6})/.exec((await told(2)).text)?.[1]
  expect(code).toBeTruthy()
  const entered = await page.request.post('/api/v1/auth/telegram/verify', { headers: mobile, data: { attemptId: attempt.attemptId, secret: attempt.secret, code } })
  expect(entered.status()).toBe(201)
  expect(((await entered.json()) as { user: { phone: string } }).user.phone).toBe(`+${phone}`)
  await page.reload()
  await expect(fact(page, 'Telegram orqali kirish', 'Telegram ulangan hisoblar')).toHaveText(/^[1-9]\d*$/)
  await accessible(page)
  await page.setViewportSize({ width: 390, height: 844 })
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(390)
  await page.setViewportSize({ width: 1280, height: 900 })

  // The notifications: the main switch, which also offers linking in the app, and a kind's own.
  const notices = card(page, 'Bildirishnomalar')
  for (const name of ['Bildirishnomalar va Telegramni ulash', 'Yangi kirish']) {
    await expect(notices.getByRole('switch', { name })).not.toBeChecked()
    await notices.getByRole('switch', { name }).click()
    await expect(notices.getByRole('switch', { name })).toBeChecked()
  }
  await expect(notices.getByRole('status')).toHaveText('Saqlandi')
  await accessible(page)
  const features = async () => ((await (await page.request.get('/api/v1/app/version')).json()) as { features: Record<string, boolean> }).features
  await expect.poll(async () => (await features()).telegramNotifications, { timeout: 20_000 }).toBe(true)
  // A user links their Telegram in the profile, signs in again, and the worker tells both.
  const user = uniqueUser('telegram-notices')
  await registerViaApi(page.request, user)
  const signsIn = async () => {
    const answer = await page.request.post('/api/v1/auth/login', { headers: mobile, data: { email: user.email, password: user.password } })
    expect(answer.status()).toBe(200)
    return (await answer.json()) as { accessToken: string }
  }
  const signedIn = { ...mobile, authorization: `Bearer ${(await signsIn()).accessToken}` }
  const linking = await page.request.post('/api/v1/profile/telegram/link', { headers: signedIn })
  expect(linking.status()).toBe(200)
  const begin = ((await linking.json()) as { url: string }).url.split('start=')[1]
  person.id += 1
  await says(102, { text: `/start ${begin}` })
  const linkCode = /\b(\d{6})\b/.exec((await told(1)).text)?.[1]
  const linked = await page.request.post('/api/v1/profile/telegram/link/verify', { headers: signedIn, data: { code: linkCode } })
  expect(linked.status()).toBe(200)
  expect(await linked.json()).toMatchObject({ linked: true, blocked: false, offered: { newSignIn: true, morningOutfit: false } })
  await signsIn()
  await told(3, 80_000)
  const texts = (await state()).sent.filter((m) => m.chat_id === person.id).map((m) => m.text).slice(1) // sent side by side, in no order
  expect(texts.filter((text) => text.startsWith('Bu Telegram Lookly hisobiga ulandi.'))).toHaveLength(1)
  expect(texts.filter((text) => text.startsWith('Lookly hisobingizga kirildi: '))).toHaveLength(1)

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
  await expect(signIn.getByRole('switch')).toHaveCount(0)
  await expect(fact(page, 'Telegram orqali kirish', 'iPhone’da ham')).toHaveText('Yoqilgan')
  await page.unroute('**/api/admin/v1/me')
  await page.reload()

  // Turning it off asks first, naming who can no longer sign in; the iPhones' switch does not.
  await main.click()
  const off = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
  await expect(off).toContainText('Foydalanuvchilar Telegram orqali kira olmaydi')
  await accessible(page)
  await off.getByRole('button', { name: 'Bekor qilish' }).last().click() // the first is the dialog's cross
  await expect(main).toBeChecked()
  await main.click()
  await off.getByRole('button', { name: 'Ha, o‘chirish' }).click()
  await expect(main).not.toBeChecked()
  await expect.poll(() => offered('android'), { timeout: 20_000 }).toBe(false)

  await page.getByRole('button', { name: 'Uzish' }).click()
  const leave = page.getByRole('dialog', { name: 'Uzish' })
  await leave.getByLabel('Tasdiqlash kodi').fill(await nextCode(admin))
  await leave.getByRole('button', { name: 'Uzish' }).click()
  await expect(leave).toBeHidden()
  await expect(page.getByRole('status').filter({ hasText: 'Bot uzildi.' })).toBeVisible()
  await expect(card(page, 'Telegram bot').getByText('Ulanmagan', { exact: true })).toBeVisible()
  expect((await state()).webhook).toBeNull()
  // What is on can be turned off without a bot, and not on again.
  await expect(main).toBeDisabled()
  await iphone.click()
  await expect(iphone).not.toBeChecked()
  await expect(iphone).toBeDisabled()

  // Asked by action: the specs beside this one write to the same record, which shows its 50 newest entries.
  for (const [action, label] of [['telegram.connected', 'Telegram bot ulandi'], ['telegram.disconnected', 'Telegram bot uzildi']]) {
    await page.goto(`/admin/audit?action=${action}`)
    await expect(page.getByRole('cell', { name: label }).first()).toBeVisible()
    expect(await page.content()).not.toContain(TOKEN)
    expect(await page.content()).not.toContain(NEW_TOKEN)
  }
})

// What Telegram said of the bot is applied to the sign-in's card once, when it comes: a newer state is not undone by it.
test('an old answer about the webhook does not undo a newer state', async ({ page }) => {
  await signedInSuperAdmin(page, 'telegram-webhook')
  const state = {
    available: true,
    bot: { username: 'lookly_e2e_bot', name: 'Lookly', connectedAt: '2026-12-29T10:00:00.000Z', lastUpdateAt: null, testChat: 'Egasi', testLink: false },
    signIn: { enabled: true, ios: false, working: false, linkedAccounts: 0 },
    notifications: { enabled: false, kinds: { newSignIn: false, premium: false, morningOutfit: false, garmentAnalysis: false }, blockedAccounts: 0 },
  }
  await page.route('**/api/admin/v1/telegram', (route) => route.fulfill({ json: state }))
  await page.route('**/api/admin/v1/telegram/webhook', (route) => route.fulfill({ json: { tokenValid: true, ours: true, pendingUpdates: 0, lastErrorAt: null, lastErrorMessage: null } }))
  await page.route('**/api/admin/v1/telegram/test-message', (route) => route.fulfill({ status: 503, json: { error: 'Telegram javob bermadi.', code: 'TELEGRAM_UNAVAILABLE', requestId: 'r' } }))
  await page.goto('/admin/settings#telegram-bot')
  const signIn = card(page, 'Telegram orqali kirish')
  const notWorking = 'Hozir ilovada ko‘rinmaydi'
  // The state said "not working", and Telegram's own answer after it is newer.
  await expect(fact(page, 'Telegram bot', 'Telegram bilan aloqa')).toHaveText('Ishlayapti')
  await expect(signIn).toContainText('Bu bepul')
  await expect(signIn).not.toContainText(notWorking)
  // A test message fails, and the state asked for after it says that the bot stopped working.
  await page.getByRole('button', { name: 'Sinov xabari yuborish' }).click()
  await expect(card(page, 'Sinov xabari')).toContainText('Telegram javob bermadi.')
  await expect(signIn).toContainText(notWorking)
})
