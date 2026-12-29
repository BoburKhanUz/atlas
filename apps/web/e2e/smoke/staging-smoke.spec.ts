import { promises as fs } from 'fs'
import { expect, test, type APIRequestContext } from '@playwright/test'
import { renderSynthetic, syntheticVisionItems } from '../../scripts/ai-eval/synthetic-vision'
import { uniqueUser } from '../helpers'
import { checkSmokeLog, goDashboard, isMockProviderName, smokeMode } from './smoke-mode'

// Phase 5.0 staging smoke (docs/ai/staging.md): one end-to-end pass over the
// AI surface, API level, signed in as the phone app is (X-Atlas-Client: mobile,
// bearer tokens). In the browser suite it targets the Go server with mock
// providers (playwright.config.ts); against staging it runs through
// playwright.staging.config.ts. A real provider needs an explicit opt-in and
// never runs in CI (smokeMode refuses). The log check reads the target's log
// through `lookly ai-monitor` (LOOKLY_BINARY).

const mode = smokeMode(process.env)
const real = mode.provider === 'real'

/** Synthetic garments (no real photos): the file name drives the mock, the pixels a real provider. */
const GARMENTS = [
  { synthetic: 'tshirt_white', name: 'white-shirt.png', category: 'shirt' },
  { synthetic: 'jeans_blue', name: 'blue-jeans.png', category: 'pants' },
  { synthetic: 'shoes_white', name: 'white-sneaker.png', category: 'shoes' },
] as const

const WEATHER = { temperature: 18, feelsLike: 18, condition: 'cloudy', precipitationProbability: 10, humidity: 60, windSpeed: 8, uvIndex: 2 }
const MESSAGE = 'Bugun ofisga nima kiyay?'
const MOBILE = { 'X-Atlas-Client': 'mobile' }
/** Text that would reveal an internal detail in a public error. */
const INTERNAL = /gemini|openai|api[_-]?key|stack|prisma|ECONN|at \w+ \(|goroutine|panic|\.go:\d+/i

async function errorCode(res: Awaited<ReturnType<APIRequestContext['get']>>) {
  const text = await res.text()
  expect(text, 'public error leaks nothing internal').not.toMatch(INTERNAL)
  return (JSON.parse(text) as { code?: string }).code
}

test.describe('staging smoke', () => {
  test.describe.configure({ mode: 'serial', timeout: real ? 300_000 : 90_000 })

  test(`AI surface end to end (${mode.provider} provider)`, async ({ request }) => {
    test.info().annotations.push({ type: 'provider', description: mode.provider })
    const started = new Date().toISOString()
    const forbidden: string[] = []

    let legalVersion = ''
    await test.step('health and config', async () => {
      const health = await request.get('/api/health')
      expect(health.status()).toBe(200)
      expect(await health.json()).toMatchObject({ status: 'ok', database: 'ok' })
      expect((await request.get('/api/v1/openapi.json')).status()).toBe(200)
      // Registration accepts the target's current document version, not this checkout's.
      const legal = await request.get('/api/v1/legal')
      expect(legal.status()).toBe(200)
      legalVersion = ((await legal.json()) as { version: string }).version
    })

    const user = mode.account ?? uniqueUser('smoke')
    // Every call after sign-in carries the phone's bearer token.
    let auth: Record<string, string> = {}
    await test.step('auth', async () => {
      const anonymous = await request.get('/api/v1/auth/me', { headers: MOBILE })
      expect(anonymous.status()).toBe(401)
      const res = mode.account
        ? await request.post('/api/v1/auth/login', { headers: MOBILE, data: { email: user.email, password: user.password } })
        : await request.post('/api/v1/auth/register', { headers: MOBILE, data: { ...user, acceptedLegalVersion: legalVersion, ageConfirmed: true, birthDate: '1990-05-17', aiProcessingConsent: true, crossBorderConsent: true } })
      expect(res.status(), 'sign in').toBe(mode.account ? 200 : 201)
      const { accessToken } = (await res.json()) as { accessToken: string }
      auth = { ...MOBILE, Authorization: `Bearer ${accessToken}` }
      expect((await request.get('/api/v1/auth/me', { headers: auth })).status()).toBe(200)
      forbidden.push(user.email, user.password, accessToken)
    })

    const items: string[] = []
    await test.step('wardrobe upload and vision', async () => {
      for (const g of GARMENTS) {
        const buffer = await renderSynthetic(syntheticVisionItems().find((i) => i.id === g.synthetic)!)
        const res = await request.post('/api/v1/wardrobe/items', { headers: auth, multipart: { file: { name: g.name, mimeType: 'image/png', buffer } } })
        // Accepted at once; the worker analyses it (docs/plan/B12.md).
        expect(res.status(), `upload ${g.synthetic}`).toBe(202)
        const { upload } = (await res.json()) as { upload: { id: string; state: string } }
        expect(upload.state).toBe('analysing')
        forbidden.push(upload.id)
        // Until the upload is an item, or ended without one.
        let outcome = 'analysing'
        await expect
          .poll(
            async () => {
              const isItem = async () => (await request.get(`/api/v1/wardrobe/items/${upload.id}`, { headers: auth })).status() === 200
              if (await isItem()) return (outcome = 'item')
              const list = (await (await request.get('/api/v1/wardrobe/uploads', { headers: auth })).json()) as { uploads: Array<{ id: string; state: string; reason: string | null }> }
              const mine = list.uploads.find((u) => u.id === upload.id)
              if (mine) return (outcome = mine.reason ? `${mine.state}: ${mine.reason}` : mine.state)
              // Not in the list any more: it may have become an item between the two questions.
              return (outcome = (await isItem()) ? 'item' : 'gone')
            },
            { message: `the analysis of ${g.synthetic}`, timeout: 60_000, intervals: [500, 1000, 2000] },
          )
          .not.toBe('analysing')
        if (real && outcome.startsWith('rejected')) {
          // A real provider may refuse a synthetic drawing; that is a controlled answer, not a failure.
          test.info().annotations.push({ type: 'vision', description: `${g.synthetic}: ${outcome}` })
          continue
        }
        expect(outcome, `the analysis of ${g.synthetic}`).toBe('item')
        // Mock or real shows in the monitoring step (the providers on ai.request); the mock's category is the file name's.
        if (!real) {
          const { item } = (await (await request.get(`/api/v1/wardrobe/items/${upload.id}`, { headers: auth })).json()) as { item: { category: string } }
          expect(item.category).toBe(g.category)
        }
        items.push(upload.id)
      }
    })

    // Off on every deployed server until the legal review (owner decision of 2026-12-28): refused before the body is read.
    await test.step('colour profile: off', async () => {
      const version = (await (await request.get('/api/v1/app/version', { headers: MOBILE })).json()) as { features: { colorProfile: boolean } }
      expect(version.features.colorProfile).toBe(false)
      const res = await request.post('/api/v1/color-profile/analyze', {
        headers: auth,
        multipart: { file: { name: 'selfie.jpg', mimeType: 'image/jpeg', buffer: Buffer.from('never read') } },
      })
      expect(res.status()).toBe(503)
      expect(await errorCode(res)).toBe('FEATURE_DISABLED')
    })

    await test.step('stylist', async () => {
      const res = await request.post('/api/v1/stylist/chat', { headers: auth, data: { message: MESSAGE } })
      if (res.status() === 503) {
        expect(await errorCode(res)).toBe('AI_UNAVAILABLE')
        throw new Error('stylist answered AI_UNAVAILABLE: the feature is off or this user is outside the rollout (see docs/ai/staging.md)')
      }
      // Accepted at once; the worker answers it (docs/plan/B12-2.md).
      expect(res.status()).toBe(202)
      const { conversationId, message } = (await res.json()) as { conversationId: string; message: { id: string; replyState: string } }
      expect(message.replyState).toBe('answering')
      forbidden.push(conversationId, message.id, MESSAGE)
      type Shown = { id: string; role: string; content: string; replyState: string | null }
      let messages: Shown[] = []
      await expect
        .poll(
          async () => {
            const one = await request.get(`/api/v1/stylist/conversations/${conversationId}`, { headers: auth })
            expect(one.status()).toBe(200)
            messages = ((await one.json()) as { conversation: { messages: Shown[] } }).conversation.messages
            return messages.find((m) => m.id === message.id)?.replyState
          },
          { message: 'the stylist’s answer', timeout: real ? 180_000 : 30_000, intervals: [500, 1000, 2000] },
        )
        .not.toBe('answering')
      expect(messages.find((m) => m.id === message.id)?.replyState, 'the answer (not failed)').toBe('answered')
      const answer = messages.find((m) => m.role === 'assistant')
      expect(answer?.content.trim().length).toBeGreaterThan(0)
    })

    await test.step('outfit generation and AI explanation', async () => {
      const res = await request.post('/api/v1/outfits/generate', { headers: auth, data: { occasion: 'work', weather: WEATHER } })
      expect(res.status()).toBe(200)
      const body = (await res.json()) as { outfits: Array<{ explanation: string; items: unknown[] }>; pickId: string | null }
      if (items.length === GARMENTS.length) expect(body.outfits.length).toBeGreaterThan(0)
      for (const o of body.outfits) expect(o.explanation.trim().length).toBeGreaterThan(0)
      // The outfits are always the engine's, at once; the stylist's choice comes by pickId (B12 part 2).
      expect(Object.keys(body)).not.toContain('fallback')
      // Mock: no choice. Real: a choice is asked for, unless the day's limit was reached.
      if (!real) expect(body.pickId).toBeNull()
      else if (body.outfits.length > 0) expect.soft(typeof body.pickId, 'real provider: the stylist is asked for its choice').toBe('string')
    })

    await test.step('failure behaviour (controlled, nothing internal)', async () => {
      const empty = await request.post('/api/v1/stylist/chat', { headers: auth, data: { message: '' } })
      expect(empty.status()).toBe(400)
      expect(await errorCode(empty)).toBe('VALIDATION_ERROR')
      const notImage = await request.post('/api/v1/wardrobe/items', { headers: auth, multipart: { file: { name: 'notes.png', mimeType: 'image/png', buffer: Buffer.from('not an image') } } })
      expect(notImage.status()).toBeGreaterThanOrEqual(400)
      expect(notImage.status()).toBeLessThan(500)
      expect(await errorCode(notImage)).toBeTruthy()
    })

    await test.step('monitoring, quota and privacy (target log)', async () => {
      if (!mode.logFile) {
        test.info().annotations.push({ type: 'monitoring', description: 'skipped: no STAGING_SMOKE_LOG_FILE' })
        return
      }
      const binary = process.env.LOOKLY_BINARY
      if (!binary) throw new Error('STAGING_SMOKE_LOG_FILE needs LOOKLY_BINARY: the Go binary reads the log (lookly ai-monitor)')
      const verdict = checkSmokeLog(await fs.readFile(mode.logFile, 'utf8'), forbidden, goDashboard(binary, mode.logFile, started))
      expect(verdict.features).toEqual(expect.arrayContaining(['clothing_analysis', 'outfit_explanation', 'stylist_chat']))
      expect(verdict.providers.every(isMockProviderName), 'providers on ai.request match the mode').toBe(!real)
      // The mock never uses an AI provider's quota; a real provider is charged for
      // the stylist turn. The colour analysis is off, so none is counted.
      if (real) expect(verdict.quotaCharged).toBeGreaterThan(0)
      else expect(verdict.quotaCharged).toBe(0)
      expect(verdict.colorAnalysesCharged).toBe(0)
      expect(verdict.leaks, 'no email, password, id or message text in the log').toEqual([])
    })

    await test.step('cleanup', async () => {
      if (mode.account) {
        for (const id of items) expect((await request.delete(`/api/v1/wardrobe/items/${id}`, { headers: auth })).status()).toBe(200)
        expect((await request.delete('/api/v1/color-profile', { headers: auth })).status()).toBe(200)
      } else {
        expect((await request.delete('/api/v1/account', { headers: auth })).status()).toBe(200)
      }
    })
  })
})
