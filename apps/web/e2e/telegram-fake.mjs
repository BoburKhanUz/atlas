#!/usr/bin/env node
// Test-only stand-in for Telegram's Bot API (docs/plan/TG-telegram-bot.md):
// one bot, known by two tokens (before and after a replacement). It keeps the webhook the server set and the
// messages it sent, for the specs to read at GET /state. Never deployed.
//
//   TELEGRAM_PORT=3140 node e2e/telegram-fake.mjs
import http from 'node:http'

const PORT = Number(process.env.TELEGRAM_PORT)
if (!Number.isInteger(PORT) || PORT < 1 || PORT > 65535) throw new Error('TELEGRAM_PORT must be a port')

const TOKENS = ['123456789:AAe2e_stand_in_token_for_the_specs_0001', '123456789:AAe2e_stand_in_token_for_the_specs_0003']
const BOT = { id: 123456789, is_bot: true, first_name: 'Lookly sinov', username: 'lookly_e2e_bot' }
let webhook = null
let trouble = {} // what a spec put with POST /trouble: getWebhookInfo tells it
const sent = []

const METHODS = {
  getMe: () => BOT,
  setMyCommands: () => true,
  setMyDescription: () => true,
  setWebhook: (params) => {
    webhook = params
    return true
  },
  deleteWebhook: () => {
    webhook = null
    return true
  },
  getWebhookInfo: () => ({ url: webhook?.url ?? '', pending_update_count: 0, ...trouble }),
  sendMessage: (params) => {
    sent.push(params)
    return { message_id: sent.length }
  },
}

const server = http.createServer(async (req, res) => {
  const answer = (status, body) => {
    res.writeHead(status, { 'content-type': 'application/json' })
    res.end(JSON.stringify(body))
  }
  let raw = ''
  for await (const chunk of req) raw += chunk
  if (req.url === '/state') return answer(200, { webhook, sent })
  if (req.url === '/trouble') return answer(200, (trouble = JSON.parse(raw)))
  const [, token, method] = /^\/bot([^/]+)\/(\w+)$/.exec(req.url ?? '') ?? []
  if (token === undefined) return answer(404, { ok: false, error_code: 404, description: 'Not Found' })
  if (!TOKENS.includes(decodeURIComponent(token))) return answer(401, { ok: false, error_code: 401, description: 'Unauthorized' })
  const run = METHODS[method]
  if (!run) return answer(404, { ok: false, error_code: 404, description: `Not Found: ${method}` })
  answer(200, { ok: true, result: run(raw ? JSON.parse(raw) : {}) })
})
server.listen(PORT, '127.0.0.1')
for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => server.close(() => process.exit(0)))
