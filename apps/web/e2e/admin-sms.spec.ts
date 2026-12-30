import { expect, test, type Page } from '@playwright/test'
import { accessible, nextCode, signedInSuperAdmin, wrongCode } from './admin-helpers'

// Tizim sozlamalari → SMS xizmati (docs/plan/SP-sms-panel.md), against a stand-in for the gateway (sms-fake.mjs).
// The server has one gateway, so its life is one test. The SMS sign-in switch is the whole server's, and other specs
// read it (admin-features.spec.ts), so its answers are made here and its own saves tested there.

const KEY = 'sk_e2e_stand_in_key_for_the_specs_0001'
const GATEWAY = `http://127.0.0.1:${Number(process.env.E2E_PORT ?? 3100) + 50}`
const PHONE = `90${String(Date.now()).slice(-7)}`

const card = (page: Page, name: string) => page.getByRole('region', { name, exact: true })
const fact = (page: Page, term: string) => card(page, 'SMS xizmati').locator('dl > div', { has: page.getByRole('term').filter({ hasText: term }) }).getByRole('definition')

test('the SMS gateway is connected, sends a test SMS, and is disconnected', async ({ page }) => {
  test.setTimeout(240_000) // each confirmation needs a new authenticator code: up to half a minute each
  const sent = async () => ((await (await page.request.get(`${GATEWAY}/state`)).json()) as { sent: { phone: string; text: string }[] }).sent.filter((m) => m.phone === `+998${PHONE}`)
  const admin = await signedInSuperAdmin(page, 'sms')
  await page.goto('/admin/settings#sms')
  const sms = card(page, 'SMS xizmati')
  const signIn = card(page, 'SMS orqali kirish')
  await expect(sms.getByText('Ulanmagan', { exact: true })).toBeVisible()
  await expect(card(page, 'Sinov SMS')).toHaveCount(0)
  await expect(signIn.getByRole('switch')).toHaveCount(1)
  await expect(signIn).toContainText('SMS xizmati ulanmagan')

  // What is no key, and a wrong code, are said in the dialog, and nothing is saved.
  await page.getByRole('button', { name: 'Kalitni ulash' }).click()
  const dialog = page.getByRole('dialog', { name: 'Kalitni ulash' })
  const submit = dialog.getByRole('button', { name: 'Kalitni ulash' })
  await expect(submit).toBeDisabled()
  await expect(dialog.getByLabel('API kalit')).toHaveAttribute('type', 'password')
  await expect(dialog.getByLabel('Kunlik chegara')).toHaveValue('50')
  await dialog.getByLabel('API kalit').fill('not a key')
  await dialog.getByLabel('Tasdiqlash kodi').fill(wrongCode(admin))
  await accessible(page)
  await submit.click()
  await expect(dialog.getByRole('alert')).toContainText('Kalit noto‘g‘ri')
  await dialog.getByLabel('API kalit').fill(KEY)
  await submit.click()
  await expect(dialog.getByRole('alert')).toContainText('Kod noto‘g‘ri')
  await dialog.getByLabel('Tasdiqlash kodi').fill(await nextCode(admin))
  await submit.click()
  await expect(dialog).toBeHidden()
  await expect(page.getByRole('status').filter({ hasText: 'Kalit saqlandi.' })).toBeVisible()
  await expect(sms.getByText('Ulangan', { exact: true })).toBeVisible()
  await expect(fact(page, 'Kunlik chegara')).toHaveText('50 ta SMS')
  await expect(signIn).not.toContainText('SMS xizmati ulanmagan')
  expect(await page.content()).not.toContain(KEY)

  // One real message, once: a second to the same number has to wait.
  const trial = card(page, 'Sinov SMS')
  await expect(trial.getByRole('button', { name: 'Sinov SMS yuborish' })).toBeDisabled()
  await trial.getByLabel('Telefon raqami').fill(PHONE)
  await trial.getByRole('button', { name: 'Sinov SMS yuborish' }).click()
  await expect(trial.getByRole('status')).toContainText('raqamiga SMS navbatga qo‘yildi')
  expect((await sent()).map((m) => m.text)).toEqual(['Lookly: sinov xabari. SMS xizmati ulangan.'])
  await trial.getByRole('button', { name: 'Sinov SMS yuborish' }).click()
  await expect(trial.getByRole('alert')).toBeVisible()
  expect(await sent()).toHaveLength(1)
  await accessible(page)
  await page.setViewportSize({ width: 390, height: 844 })
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(390)
  await page.setViewportSize({ width: 1280, height: 900 })

  // The limit alone, without the key.
  await page.getByRole('button', { name: 'Chegarani o‘zgartirish' }).click()
  const limit = page.getByRole('dialog', { name: 'Chegarani o‘zgartirish' })
  await expect(limit.getByLabel('API kalit')).toHaveCount(0)
  await limit.getByLabel('Kunlik chegara').fill('200')
  await limit.getByLabel('Tasdiqlash kodi').fill(await nextCode(admin))
  await limit.getByRole('button', { name: 'Saqlash' }).click()
  await expect(fact(page, 'Kunlik chegara')).toHaveText('200 ta SMS')

  // An Admin sees the service and changes nothing.
  await page.route('**/api/admin/v1/me', async (route) => {
    const real = (await (await route.fetch()).json()) as { admin: Record<string, unknown> }
    await route.fulfill({ json: { admin: { ...real.admin, role: 'admin' } } })
  })
  await page.reload()
  await expect(fact(page, 'Kunlik chegara')).toHaveText('200 ta SMS')
  await expect(sms.getByRole('button')).toHaveCount(0)
  await expect(signIn.getByRole('switch')).toHaveCount(0)
  await expect(trial).toHaveCount(0)
  await page.unroute('**/api/admin/v1/me')
  await page.reload()

  await page.getByRole('button', { name: 'Uzish' }).click()
  const leave = page.getByRole('dialog', { name: 'Uzish' })
  await leave.getByLabel('Tasdiqlash kodi').fill(await nextCode(admin))
  await leave.getByRole('button', { name: 'Uzish' }).click()
  await expect(page.getByRole('status').filter({ hasText: 'SMS xizmati uzildi.' })).toBeVisible()
  await expect(sms.getByText('Ulanmagan', { exact: true })).toBeVisible()
  await expect(signIn).toContainText('SMS xizmati ulanmagan')

  for (const [action, label] of [['sms.connected', 'SMS xizmati ulandi'], ['sms.test_message_sent', 'Sinov SMS yuborildi']]) {
    await page.goto(`/admin/audit?action=${action}`)
    await expect(page.getByRole('cell', { name: label }).first()).toBeVisible()
    expect(await page.content()).not.toContain(KEY)
  }
})

test('the sign-in switch of the SMS tab is the one of Tezkor boshqaruv', async ({ page }) => {
  await signedInSuperAdmin(page, 'sms-switch')
  let settings = { features: {} as Record<string, unknown> }
  await page.route('**/api/admin/v1/settings', async (route) => {
    const real = (await (await route.fetch()).json()) as typeof settings
    settings = { ...real, features: { ...real.features, smsSignIn: false, serverSms: true } }
    await route.fulfill({ json: settings })
  })
  await page.route('**/api/admin/v1/sms', (route) => route.fulfill({ json: { source: 'panel', ready: true, perDay: 50, connectedAt: '2026-12-30T10:00:00.000Z' } }))
  const asked: Record<string, unknown>[] = []
  await page.route('**/api/admin/v1/settings/features', async (route) => {
    asked.push(route.request().postDataJSON() as Record<string, unknown>)
    await route.fulfill({ json: { ...settings, features: { ...settings.features, smsSignIn: true } } })
  })
  await page.goto('/admin/settings#sms')
  const own = card(page, 'SMS orqali kirish').getByRole('switch', { name: 'SMS orqali kirish' })
  await own.click()
  const confirm = page.getByRole('dialog', { name: 'Saqlashni tasdiqlang' })
  await expect(confirm).toContainText('pullik SMS')
  await confirm.getByRole('button', { name: 'Ha, yoqish' }).click()
  await expect(own).toBeChecked()
  expect(asked.map((a) => a.smsSignIn)).toEqual([true])
  await page.getByRole('tab', { name: 'Tezkor boshqaruv' }).click()
  await expect(page.getByRole('tabpanel', { name: 'Tezkor boshqaruv' }).getByRole('switch', { name: 'SMS orqali kirish' })).toBeChecked()
})
