/**
 * Browser-side API calls (src/lib/api-client.ts): the reset page is Uzbek
 * only, so every call asks the server for Uzbek whatever the browser's own
 * language; refusals keep the server's message and code.
 */
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { ApiError, postJson } from '@/lib/api-client'

const fetchMock = vi.fn()

beforeEach(() => {
  fetchMock.mockReset()
  vi.stubGlobal('fetch', fetchMock)
})
afterEach(() => {
  vi.unstubAllGlobals()
})

describe('postJson', () => {
  it('asks for Uzbek answers and sends the body as JSON', async () => {
    fetchMock.mockResolvedValue(new Response('{"ok":true}', { status: 200 }))
    await expect(postJson('/api/v1/auth/password/reset', { token: 't', password: 'p' })).resolves.toEqual({ ok: true })
    const [url, init] = fetchMock.mock.calls[0]
    expect(url).toBe('/api/v1/auth/password/reset')
    const headers = (init as RequestInit).headers as Record<string, string>
    expect(headers['Accept-Language']).toBe('uz')
    expect(headers['Content-Type']).toBe('application/json')
    expect((init as RequestInit).body).toBe('{"token":"t","password":"p"}')
  })

  it("throws the server's message and code on a refusal", async () => {
    fetchMock.mockResolvedValue(
      new Response('{"error":"Parol juda uzun.","code":"VALIDATION_ERROR","requestId":"r"}', { status: 400 }),
    )
    const err = await postJson('/api/v1/auth/password/reset', {}).catch((e: unknown) => e)
    expect(err).toBeInstanceOf(ApiError)
    expect((err as ApiError).message).toBe('Parol juda uzun.')
    expect((err as ApiError).code).toBe('VALIDATION_ERROR')
  })
})
