#!/usr/bin/env node
// Test-only stand-in for PayX (docs/plan/PX-payment-keys.md): it takes one sandbox token and makes invoices nobody
// pays. It moves no money. Never deployed.
//
//   PAYX_PORT=3160 node e2e/payx-fake.mjs
import http from 'node:http'
import { randomUUID } from 'node:crypto'

const PORT = Number(process.env.PAYX_PORT)
if (!Number.isInteger(PORT) || PORT < 1 || PORT > 65535) throw new Error('PAYX_PORT must be a port')

const TOKEN = 'payx_e2e_stand_in_token_0001'
const invoices = new Map()

const server = http.createServer(async (req, res) => {
  const answer = (status, body) => {
    res.writeHead(status, { 'content-type': 'application/json' })
    res.end(JSON.stringify(body))
  }
  let raw = ''
  for await (const chunk of req) raw += chunk
  if (req.url === '/state') return answer(200, { invoices: [...invoices.values()] })
  if (req.headers.authorization !== `Bearer ${TOKEN}`) return answer(401, { message: 'Unauthenticated.' })
  if (req.method === 'POST' && req.url === '/api/v1/invoice') {
    const uuid = randomUUID()
    invoices.set(uuid, { ...JSON.parse(raw), uuid, status: 'pending', is_sandbox: true })
    return answer(201, { uuid, pay_url: `https://payx.uz/pay/${uuid}`, sandbox: true })
  }
  const asked = req.method === 'GET' && invoices.get(req.url.replace('/api/v1/invoice/', ''))
  return asked ? answer(200, { data: asked }) : answer(404, { message: 'Not found' })
})
server.listen(PORT, '127.0.0.1')
for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => server.close(() => process.exit(0)))
