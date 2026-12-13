import { expect, test, type Api } from './fixtures'
import { signUpMobile, upload, type MobileSession } from './helpers'

type Shown = { id: string; role: string; content: string; replyState: string | null }

/** The conversation's messages once the worker has answered `messageId` (the mock: a moment). */
async function answered(api: Api, s: MobileSession, conversationId: string, messageId: string): Promise<Shown[]> {
  let messages: Shown[] = []
  await expect
    .poll(
      async () => {
        const res = await api.get(`/api/v1/stylist/conversations/${conversationId}`, { bearer: s.accessToken })
        messages = (res.body.conversation as { messages: Shown[] }).messages
        return messages.find((m) => m.id === messageId)?.replyState
      },
      { message: `the answer to ${messageId}`, timeout: 20_000, intervals: [100, 250, 500] },
    )
    .toBe('answered')
  return messages
}

/** The stylist chat (the mock in the test environment) and its conversations (docs/plan/B12-2.md). */
test.describe('stylist', () => {
  test('a message is accepted at once and answered by the worker; the same key gives it back; a conversation is its owner’s', async ({ api }) => {
    const s = await signUpMobile(api, 'chat')
    await upload(api, s, 'shirt')
    const key = `api-e2e-chat-${Date.now()}`
    const first = await api.post('/api/v1/stylist/chat', { bearer: s.accessToken, headers: { 'Idempotency-Key': key }, data: { message: 'Ertaga ishga nima kiyay?' } })
    expect(first.status).toBe(202)
    const conversationId = first.body.conversationId as string
    const message = first.body.message as { id: string; content: string; replyState: string }
    expect([message.content, message.replyState]).toEqual(['Ertaga ishga nima kiyay?', 'answering'])

    const shown = await answered(api, s, conversationId, message.id)
    expect(shown.map((m) => m.role)).toEqual(['user', 'assistant'])
    expect(shown[1].content.trim().length).toBeGreaterThan(0)

    const replay = await api.post('/api/v1/stylist/chat', { bearer: s.accessToken, headers: { 'Idempotency-Key': key }, data: { message: 'Ertaga ishga nima kiyay?' } })
    expect(replay.status).toBe(202)
    expect(replay.headers['idempotent-replayed']).toBe('true')
    expect(replay.body.conversationId).toBe(conversationId)
    expect(replay.body.message).toMatchObject({ id: message.id, replyState: 'answered' })

    const next = await api.post('/api/v1/stylist/chat', { bearer: s.accessToken, data: { message: 'Kechqurun-chi?', conversationId } })
    expect(next.status).toBe(202)
    expect(await answered(api, s, conversationId, (next.body.message as { id: string }).id)).toHaveLength(4)

    const list = await api.get('/api/v1/stylist/conversations', { bearer: s.accessToken })
    expect((list.body.conversations as Array<{ id: string }>).map((c) => c.id)).toEqual([conversationId])

    const stranger = await signUpMobile(api, 'str')
    expect((await api.get(`/api/v1/stylist/conversations/${conversationId}`, { bearer: stranger.accessToken })).status).toBe(404)
    const intrude = await api.post('/api/v1/stylist/chat', { bearer: stranger.accessToken, data: { message: 'Salom', conversationId } })
    expect([intrude.status, intrude.body.code]).toEqual([404, 'NOT_FOUND'])
    const retry = await api.post(`/api/v1/stylist/messages/${message.id}/retry`, { bearer: stranger.accessToken })
    expect([retry.status, retry.body.code]).toEqual([404, 'NOT_FOUND'])
    // An answered message is not asked again.
    const again = await api.post(`/api/v1/stylist/messages/${message.id}/retry`, { bearer: s.accessToken })
    expect([again.status, again.body.code]).toEqual([409, 'CONFLICT'])
  })
})
