/**
 * Browser-side API calls (src/lib/api-client.ts): a call asks the server for
 * the page's language (uz, en or ru) whatever the browser's own language;
 * refusals keep the server's message and code, and the page's own fallbacks
 * are in the page's language.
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
  for (const locale of ['uz', 'en', 'ru'] as const) {
    it(`asks for answers in the page's language (${locale}) and sends the body as JSON`, async () => {
      fetchMock.mockResolvedValue(new Response('{"ok":true}', { status: 200 }))
      await expect(postJson('/api/v1/auth/password/reset', { token: 't', password: 'p' }, locale)).resolves.toEqual({ ok: true })
      const [url, init] = fetchMock.mock.calls[0]
      expect(url).toBe('/api/v1/auth/password/reset')
      const headers = (init as RequestInit).headers as Record<string, string>
      expect(headers['Accept-Language']).toBe(locale)
      expect(headers['Content-Type']).toBe('application/json')
      expect((init as RequestInit).body).toBe('{"token":"t","password":"p"}')
    })
  }

  for (const [locale, network, request] of [
    ['uz', 'Tarmoq xatosi yuz berdi', "So'rov xatosi (502)"],
    ['en', 'A network error occurred', 'Request error (502)'],
    ['ru', 'Произошла ошибка сети', 'Ошибка запроса (502)'],
  ] as const) {
    it(`says what went wrong in the page's language when the server cannot (${locale})`, async () => {
      fetchMock.mockRejectedValueOnce(new TypeError('Failed to fetch'))
      const offline = await postJson('/api/v1/auth/password/reset', {}, locale).catch((e: unknown) => e)
      expect(offline).toBeInstanceOf(ApiError)
      expect((offline as ApiError).message).toBe(network)
      expect((offline as ApiError).code).toBe('NETWORK_ERROR')

      fetchMock.mockResolvedValueOnce(new Response('<html>Bad Gateway</html>', { status: 502 }))
      const proxyPage = await postJson('/api/v1/auth/password/reset', {}, locale).catch((e: unknown) => e)
      expect((proxyPage as ApiError).message).toBe(request)
      expect((proxyPage as ApiError).code).toBe('HTTP_502')
    })
  }

  it("throws the server's message and code on a refusal", async () => {
    fetchMock.mockResolvedValue(
      new Response('{"error":"Parol juda uzun.","code":"VALIDATION_ERROR","requestId":"r"}', { status: 400 }),
    )
    const err = await postJson('/api/v1/auth/password/reset', {}, 'uz').catch((e: unknown) => e)
    expect(err).toBeInstanceOf(ApiError)
    expect((err as ApiError).message).toBe('Parol juda uzun.')
    expect((err as ApiError).code).toBe('VALIDATION_ERROR')
  })
})
