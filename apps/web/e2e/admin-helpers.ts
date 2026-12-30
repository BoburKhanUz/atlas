import AxeBuilder from '@axe-core/playwright'
/**
 * Admins of the browser suite: made with the server command (`lookly admin
 * create`, as the owner makes the first one), signed in through the pages,
 * with authenticator codes computed here (RFC 6238, independently of the Go
 * server's code).
 */
import { spawnSync } from 'node:child_process'
import { createHmac } from 'node:crypto'
import { readdirSync, readFileSync } from 'node:fs'
import path from 'node:path'
import { expect, type Page } from '@playwright/test'

export const ADMIN_PASSWORD = 'e2e-Admin-Passw0rd'

export type TestAdmin = {
  email: string
  name: string
  password: string
  /** The authenticator's text key, once enrolled. */
  key?: string
  /** The last code step used: a code works once, so the next one is later. */
  lastStep?: number
}

let seq = 0
function unique(label: string) {
  seq += 1
  return `${label}-${Date.now().toString(36)}${process.pid}${seq}${Math.random().toString(36).slice(2, 6)}`
}

/** A new Super Admin, made by the server command; the authenticator is set at the first sign-in. */
export function createSuperAdmin(label = 'sa'): TestAdmin {
  const admin = { email: `e2e-${unique(label)}@example.test`, name: `E2E ${label}`, password: ADMIN_PASSWORD }
  const done = spawnSync(process.env.E2E_GO_BINARY!, ['admin', 'create', '--email', admin.email, '--name', admin.name], {
    env: { PATH: process.env.PATH, LOOKLY_ENV: 'test', DATABASE_URL: process.env.E2E_DATABASE_URL, ADMIN_PASSWORD: admin.password, NODE_ENV: 'test' },
    encoding: 'utf8',
  })
  expect(done.status, `lookly admin create: ${done.stderr}`).toBe(0)
  return admin
}

/** A new address for an admin added through the panel. */
export function newAdminEmail(label = 'invited') {
  return `e2e-${unique(label)}@example.test`
}

function base32(key: string): Buffer {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'
  let bits = ''
  for (const ch of key.replace(/=+$/, '').toUpperCase()) {
    const v = alphabet.indexOf(ch)
    if (v < 0) throw new Error(`not base32: ${ch}`)
    bits += v.toString(2).padStart(5, '0')
  }
  const bytes: number[] = []
  for (let i = 0; i + 8 <= bits.length; i += 8) bytes.push(parseInt(bits.slice(i, i + 8), 2))
  return Buffer.from(bytes)
}

/** The 6-digit code of a 30-second step (RFC 6238 with SHA-1). */
export function totpCode(key: string, step: number): string {
  const counter = Buffer.alloc(8)
  counter.writeBigUInt64BE(BigInt(step))
  const mac = createHmac('sha1', base32(key)).update(counter).digest()
  const offset = mac[mac.length - 1] & 0x0f
  const value = (mac.readUInt32BE(offset) & 0x7fffffff) % 1_000_000
  return String(value).padStart(6, '0')
}

const stepNow = () => Math.floor(Date.now() / 30_000)

/** How much of this step must be left to send a code of the step before, which stops working when this step ends. */
const OLD_STEP_MARGIN_MS = 10_000

/**
 * A code the server takes now: a step later than the last one used, within
 * the one step of drift the server accepts; waits for the next step when
 * every such step was used. The step before is used only while at least
 * OLD_STEP_MARGIN_MS of this one is left: its code stops working when this
 * step ends, and a busy machine can take seconds to fill the form and send it.
 */
export async function nextCode(admin: TestAdmin): Promise<string> {
  if (!admin.key) throw new Error(`${admin.email} has no authenticator yet`)
  for (;;) {
    const ms = Date.now()
    const now = Math.floor(ms / 30_000)
    const left = (now + 1) * 30_000 - ms
    const oldest = left >= OLD_STEP_MARGIN_MS ? now - 1 : now
    const step = Math.max(oldest, (admin.lastStep ?? -Infinity) + 1)
    if (step <= now + 1) {
      admin.lastStep = step
      return totpCode(admin.key, step)
    }
    await new Promise((r) => setTimeout(r, 1_000))
  }
}

/** A code that is right for no step near now (for the wrong-code paths). */
export function wrongCode(admin: TestAdmin): string {
  const now = stepNow()
  const near = new Set([-2, -1, 0, 1, 2].map((d) => totpCode(admin.key!, now + d)))
  for (let n = 0; ; n++) {
    const code = String(n).padStart(6, '0')
    if (!near.has(code)) return code
  }
}

/** Fills the sign-in form's first step. */
export async function enterPassword(page: Page, admin: TestAdmin, password = admin.password) {
  // exact: the panel's top bar has an e-mail search too, and the page may not have left the panel yet
  await page.getByLabel('E-mail', { exact: true }).fill(admin.email)
  await page.getByLabel('Parol', { exact: true }).fill(password)
  await page.getByRole('button', { name: 'Kirish' }).click()
}

/** Reads the text key the enrolment step shows and remembers it. */
export async function readEnrolmentKey(page: Page, admin: TestAdmin) {
  const key = (await page.getByTestId('admin-enrolment-key').textContent())!.replace(/\s+/g, '')
  expect(key).toMatch(/^[A-Z2-7]{16,}$/)
  admin.key = key
}

/** The first sign-in of an admin made by the command: password, then the authenticator. */
export async function firstSignIn(page: Page, admin: TestAdmin) {
  await page.goto('/admin/login')
  await enterPassword(page, admin)
  await expect(page.getByRole('heading', { name: 'Autentifikatorni ulang' })).toBeVisible()
  await readEnrolmentKey(page, admin)
  await page.getByLabel('Kodni kiriting').fill(await nextCode(admin))
  await page.getByRole('button', { name: 'Tasdiqlash' }).click()
  await expect(page.getByRole('heading', { level: 1, name: 'Boshqaruv paneli' })).toBeVisible()
}

/** The sign-in of an enrolled admin, from the sign-in page already open. */
export async function signInWithCode(page: Page, admin: TestAdmin) {
  await enterPassword(page, admin)
  await page.getByLabel('Tasdiqlash kodi').fill(await nextCode(admin))
  await page.getByRole('button', { name: 'Tasdiqlash' }).click()
}

/** A Super Admin made, enrolled and signed in on the page. */
export async function signedInSuperAdmin(page: Page, label = 'sa'): Promise<TestAdmin> {
  const admin = createSuperAdmin(label)
  await firstSignIn(page, admin)
  return admin
}

/** The invite links e-mailed to `to`, oldest first, as the path and fragment. */
export function inviteLinksFor(to: string): string[] {
  const outbox = process.env.E2E_MAIL_OUTBOX_DIR!
  return readdirSync(outbox)
    .sort()
    .map((f) => JSON.parse(readFileSync(path.join(outbox, f), 'utf8')) as { to: string; text: string })
    .filter((m) => m.to === to && m.text.includes('/admin/invite#'))
    .map((m) => {
      const url = new URL(m.text.match(/https?:\/\/\S+/)![0])
      return `${url.pathname}${url.hash}`
    })
}

/** No axe violations, read once the colour changes have ended: axe reads the colours drawn at that moment. */
export async function accessible(page: Page) {
  await page.evaluate(() => Promise.allSettled(document.getAnimations().filter((a) => a.effect?.getComputedTiming().iterations !== Infinity).map((a) => a.finished)))
  expect((await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()).violations).toEqual([])
}
