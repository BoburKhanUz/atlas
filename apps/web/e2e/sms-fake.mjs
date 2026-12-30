#!/usr/bin/env node
// Test-only stand-in for the SMS gateway (docs/plan/SP-sms-panel.md): it takes one key and keeps what was sent, for
// the specs to read at GET /state. It sends nothing. Never deployed.
//
//   SMS_PORT=3150 node e2e/sms-fake.mjs
import http from 'node:http'

const PORT = Number(process.env.SMS_PORT)
if (!Number.isInteger(PORT) || PORT < 1 || PORT > 65535) throw new Error('SMS_PORT must be a port')

const KEY = 'sk_e2e_stand_in_key_for_the_specs_0001'
const sent = []

const server = http.createServer(async (req, res) => {
  const answer = (status, body) => {
    res.writeHead(status, { 'content-type': 'application/json' })
    res.end(JSON.stringify(body))
  }
  let raw = ''
  for await (const chunk of req) raw += chunk
  if (req.url === '/state') return answer(200, { sent })
  if (req.method !== 'POST' || req.url !== '/v1/sms') return answer(404, { detail: 'Not Found' })
  if (req.headers['x-api-key'] !== KEY) return answer(401, { detail: 'API kalit noto‘g‘ri' })
  sent.push(JSON.parse(raw))
  answer(201, { id: `m${sent.length}` })
})
server.listen(PORT, '127.0.0.1')
for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => server.close(() => process.exit(0)))
