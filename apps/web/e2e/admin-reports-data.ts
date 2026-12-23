/**
 * Reports of AI content (docs/plan/R4.md) made the way a user makes them: through the Go API as the phone app calls it
 * (X-Atlas-Client: mobile, a bearer token), on content the server itself holds: a stylist answer of the mock stylist,
 * an outfit saved from that answer, and a colour profile analysed from a synthetic selfie. The suite's server runs the
 * mock AI, which makes no stylist choice among generated outfits, so an outfit_choice report cannot be made here.
 */
import { expect, type APIRequestContext } from '@playwright/test'
import sharp from 'sharp'
import { selfie } from '../tests/unit/ai/selfie-fixtures'
import { CONSENT, uniqueUser } from './helpers'

export type Reporter = { email: string; name: string; id: string; token: string }
type Reason = 'offensive' | 'dangerous' | 'wrong' | 'other'
type Kind = 'stylist_answer' | 'outfit_choice' | 'saved_outfit' | 'color_profile'
export type StoredReport = { id: string; kind: Kind; reason: Reason; createdAt: string }

const mobile = (token: string) => ({ 'X-Atlas-Client': 'mobile', Authorization: `Bearer ${token}` })

/** A new user signed up as the phone app does, with its access token. */
export async function reporter(request: APIRequestContext, label: string): Promise<Reporter> {
  const user = uniqueUser(label)
  const res = await request.post('/api/v1/auth/register', { headers: { 'X-Atlas-Client': 'mobile' }, data: { ...user, ...CONSENT } })
  expect(res.status(), 'register').toBe(201)
  const body = (await res.json()) as { accessToken: string; user: { id: string } }
  return { email: user.email, name: user.name, id: body.user.id, token: body.accessToken }
}

/** Plain garment pictures whose file names steer the mock garment analysis (as api-e2e/helpers.ts). */
const GARMENTS = {
  shirt: ['white-shirt.png', [245, 245, 245]],
  jeans: ['blue-jeans.png', [40, 70, 150]],
  sneaker: ['white-sneaker.png', [240, 240, 240]],
} as const

/** Uploads one garment and waits until the worker made it an item. */
export async function addItem(request: APIRequestContext, u: Reporter, kind: keyof typeof GARMENTS) {
  const [name, [r, g, b]] = GARMENTS[kind]
  const buffer = await sharp({ create: { width: 320, height: 400, channels: 3, background: { r, g, b } } })
    .png()
    .toBuffer()
  const res = await request.post('/api/v1/wardrobe/items', { headers: mobile(u.token), multipart: { file: { name, mimeType: 'image/png', buffer } } })
  expect(res.status(), `upload ${name}`).toBe(202)
  const id = ((await res.json()) as { upload: { id: string } }).upload.id
  await expect
    .poll(async () => (await request.get(`/api/v1/wardrobe/items/${id}`, { headers: mobile(u.token) })).status(), { message: `the analysis of ${name}`, timeout: 30_000, intervals: [200, 500, 1000] })
    .toBe(200)
}

/** Asks the stylist `question` and waits for the answer; returns the answer's id and text. */
export async function stylistAnswer(request: APIRequestContext, u: Reporter, question: string): Promise<{ id: string; text: string }> {
  const res = await request.post('/api/v1/stylist/chat', { headers: mobile(u.token), data: { message: question } })
  expect(res.status(), 'stylist chat').toBe(202)
  const { conversationId } = (await res.json()) as { conversationId: string }
  type Message = { id: string; role: string; content: string; replyState: string | null }
  let messages: Message[] = []
  await expect
    .poll(
      async () => {
        const read = await request.get(`/api/v1/stylist/conversations/${conversationId}`, { headers: mobile(u.token) })
        messages = ((await read.json()) as { conversation: { messages: Message[] } }).conversation.messages
        return messages.find((m) => m.role === 'user')?.replyState
      },
      { message: 'the stylist’s answer', timeout: 30_000, intervals: [200, 500, 1000] },
    )
    .toBe('answered')
  const answer = messages.find((m) => m.role === 'assistant')!
  return { id: answer.id, text: answer.content }
}

/** Saves the items of a stylist answer as an outfit ("Obraz sifatida saqlash"); returns the outfit's id and explanation. */
export async function saveAnswerAsOutfit(request: APIRequestContext, u: Reporter, answerId: string): Promise<{ id: string; explanation: string }> {
  const res = await request.post(`/api/v1/stylist/messages/${answerId}/outfit`, { headers: mobile(u.token) })
  expect([200, 201], 'save the answer as an outfit').toContain(res.status())
  const outfit = ((await res.json()) as { outfit: { id: string; explanation: string | null } }).outfit
  return { id: outfit.id, explanation: outfit.explanation ?? '' }
}

/** Analyses a synthetic selfie into the colour profile; returns what a report names: the id and its analyzedAt. */
export async function colorProfile(request: APIRequestContext, u: Reporter): Promise<{ id: string; analyzedAt: string }> {
  const buffer = await selfie({ skin: '#f1c9a5', hair: '#3b2416', eyes: '#5a3a22' })
  const res = await request.post('/api/v1/color-profile/analyze', { headers: mobile(u.token), multipart: { file: { name: 'selfie.jpg', mimeType: 'image/jpeg', buffer } } })
  expect(res.status(), 'colour analysis').toBe(200)
  const profile = ((await res.json()) as { colorProfile: { id: string; analyzedAt: string } }).colorProfile
  return { id: profile.id, analyzedAt: profile.analyzedAt }
}

/** Reports an object as the app's sheet sends it; a new report is 201. */
export async function report(
  request: APIRequestContext,
  u: Reporter,
  body: { kind: Kind; id: string; reason: Reason; note?: string | null; analyzedAt?: string },
): Promise<StoredReport> {
  const res = await request.post('/api/v1/ai-reports', { headers: mobile(u.token), data: body })
  expect(res.status(), `report ${body.kind}: ${await res.text()}`).toBe(201)
  return ((await res.json()) as { report: StoredReport }).report
}
