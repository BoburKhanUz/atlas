#!/usr/bin/env node
// Test-only: connects the stand-in's bot (telegram-fake.mjs) to a local
// server and turns on signing in through it, as a Super Admin does in the
// panel, for the suites that have no browser (the app's
// test/integration/backend_telegram_sign_in_test.dart). It makes an admin of
// its own with `lookly admin create`. Never for a real server or bot.
//
//   GO_BINARY=<lookly> DATABASE_URL=<itest_* database> BASE_URL=http://127.0.0.1:3100 node e2e/telegram-connect.mjs
import { spawnSync } from 'node:child_process'
import { createHmac, randomBytes } from 'node:crypto'

const { GO_BINARY, DATABASE_URL, BASE_URL } = process.env
if (!GO_BINARY || !DATABASE_URL || !BASE_URL) throw new Error('GO_BINARY, DATABASE_URL and BASE_URL must be set')
if (!['127.0.0.1', 'localhost'].includes(new URL(BASE_URL).hostname)) throw new Error('BASE_URL must be this computer')

const email = `it-${randomBytes(6).toString('hex')}@example.test`
const password = `It-${randomBytes(12).toString('hex')}1`
const made = spawnSync(GO_BINARY, ['admin', 'create', '--email', email, '--name', 'IT'], {
  env: { PATH: process.env.PATH, LOOKLY_ENV: 'test', DATABASE_URL, ADMIN_PASSWORD: password },
  encoding: 'utf8',
})
if (made.status !== 0) throw new Error(`lookly admin create: ${made.stderr}`)

/** The 6-digit code of a 30-second step (RFC 6238 with SHA-1). */
function totp(key, step) {
  const bits = [...key].map((c) => 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'.indexOf(c).toString(2).padStart(5, '0')).join('')
  const counter = Buffer.alloc(8)
  counter.writeBigUInt64BE(BigInt(step))
  const mac = createHmac('sha1', Buffer.from(bits.match(/.{8}/g).map((b) => parseInt(b, 2)))).update(counter).digest()
  return String((mac.readUInt32BE(mac[mac.length - 1] & 0x0f) & 0x7fffffff) % 1_000_000).padStart(6, '0')
}

const cookies = new Map()
async function ask(method, path, body) {
  const res = await fetch(`${BASE_URL}/api/admin/v1${path}`, {
    method,
    headers: { 'content-type': 'application/json', origin: BASE_URL, cookie: [...cookies].map(([k, v]) => `${k}=${v}`).join('; ') },
    body: JSON.stringify(body),
  })
  for (const c of res.headers.getSetCookie()) cookies.set(...c.split(';')[0].split(/=(.*)/s, 2))
  if (!res.ok) throw new Error(`${method} ${path}: ${res.status} ${await res.text()}`)
  return res.json()
}

const { enrolment } = await ask('POST', '/auth/login', { email, password })
// A code works once: the present step's for the sign-in, the next one's for the bot (one step of drift is accepted).
const step = Math.floor(Date.now() / 30_000)
await ask('POST', '/auth/code', { code: totp(enrolment.key, step) })
await ask('PUT', '/telegram', { username: 'lookly_e2e_bot', token: '123456789:AAe2e_stand_in_token_for_the_specs_0001', code: totp(enrolment.key, step + 1) })
await ask('PUT', '/telegram/sign-in', { enabled: true, ios: true })
console.log('the stand-in bot is connected and signs in')
