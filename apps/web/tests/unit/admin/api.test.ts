import { afterEach, describe, expect, it, vi } from 'vitest'
import { AdminApiError, adminGet, adminMe, adminSend, onSessionEnded } from '@/lib/admin/api'

function answer(status: number, body: unknown, headers: Record<string, string> = {}) {
  return new Response(body === null ? null : JSON.stringify(body), { status, headers: { 'content-type': 'application/json', ...headers } })
}

afterEach(() => {
  vi.unstubAllGlobals()
  onSessionEnded(null)
})

describe('the admin API client', () => {
  it('sends the cookie on the same site only, asks for no cache, and returns the JSON', async () => {
    const fetch = vi.fn().mockImplementation(async () => answer(200, { ok: true }))
    vi.stubGlobal('fetch', fetch)
    expect(await adminGet('/dashboard?period=7d')).toEqual({ ok: true })
    const [url, init] = fetch.mock.calls[0]
    expect(url).toBe('/api/admin/v1/dashboard?period=7d')
    expect(init).toMatchObject({ method: 'GET', credentials: 'same-origin', cache: 'no-store' })

    await adminSend('POST', '/auth/login', { email: 'a@b.uz', password: 'x' })
    expect(fetch.mock.calls[1][1]).toMatchObject({ method: 'POST', credentials: 'same-origin', body: '{"email":"a@b.uz","password":"x"}' })
    expect(fetch.mock.calls[1][1].headers).toMatchObject({ 'Content-Type': 'application/json' })
  })

  it("a refusal carries the server's words, its code and status", async () => {
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue(answer(400, { error: 'Kod noto‘g‘ri', code: 'VALIDATION_ERROR', requestId: 'r' })))
    const err = await adminSend('POST', '/auth/code', { code: '000000' }).catch((e) => e)
    expect(err).toBeInstanceOf(AdminApiError)
    expect(err).toMatchObject({ message: 'Kod noto‘g‘ri', code: 'VALIDATION_ERROR', status: 400 })
  })

  it('too many attempts: the wait in whole minutes, rounded up, from Retry-After', async () => {
    for (const [seconds, text] of [
      ['61', 'Juda ko‘p urinish. 2 daqiqadan so‘ng qayta urinib ko‘ring.'],
      ['60', 'Juda ko‘p urinish. 1 daqiqadan so‘ng qayta urinib ko‘ring.'],
      ['1', 'Juda ko‘p urinish. 1 daqiqadan so‘ng qayta urinib ko‘ring.'],
      ['900', 'Juda ko‘p urinish. 15 daqiqadan so‘ng qayta urinib ko‘ring.'],
    ]) {
      vi.stubGlobal('fetch', vi.fn().mockResolvedValue(answer(429, { error: 'Juda ko‘p urinish.', code: 'RATE_LIMITED', requestId: 'r' }, { 'retry-after': seconds })))
      const err = (await adminSend('POST', '/auth/login', {}).catch((e) => e)) as AdminApiError
      expect(err.message, seconds).toBe(text)
    }
    // without a readable header: the server's own words
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue(answer(429, { error: 'Juda ko‘p urinish.', code: 'RATE_LIMITED', requestId: 'r' })))
    expect(((await adminSend('POST', '/auth/login', {}).catch((e) => e)) as AdminApiError).message).toBe('Juda ko‘p urinish.')
  })

  it('a 401 on a signed-in request tells the panel the session ended; the sign-in steps do not', async () => {
    const ended = vi.fn()
    onSessionEnded(ended)
    vi.stubGlobal('fetch', vi.fn().mockImplementation(async () => answer(401, { error: 'Avtorizatsiya talab qilinadi', code: 'UNAUTHORIZED', requestId: 'r' })))
    await expect(adminGet('/dashboard')).rejects.toMatchObject({ status: 401 })
    expect(ended).toHaveBeenCalledTimes(1)
    await expect(adminSend('POST', '/auth/code', { code: '123456' })).rejects.toMatchObject({ status: 401 })
    await expect(adminSend('POST', '/auth/login', {})).rejects.toMatchObject({ status: 401 })
    expect(ended).toHaveBeenCalledTimes(1)
  })

  it('the panel\'s first question (who is signed in) answers 401 to its caller only: no session yet is not an ended one', async () => {
    const ended = vi.fn()
    onSessionEnded(ended)
    vi.stubGlobal('fetch', vi.fn().mockImplementation(async () => answer(401, { error: 'Avtorizatsiya talab qilinadi', code: 'UNAUTHORIZED', requestId: 'r' })))
    await expect(adminMe()).rejects.toMatchObject({ status: 401 })
    expect(ended).not.toHaveBeenCalled()
    expect(vi.mocked(fetch).mock.calls[0][0]).toBe('/api/admin/v1/me')
  })

  it('no answer, or one that is not the envelope: a message in Uzbek all the same', async () => {
    vi.stubGlobal('fetch', vi.fn().mockRejectedValue(new TypeError('Failed to fetch')))
    expect(await adminGet('/me').catch((e) => e)).toMatchObject({ code: 'NETWORK_ERROR', message: 'Tarmoq xatosi yuz berdi' })
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue(new Response('<html>bad gateway</html>', { status: 502 })))
    expect(await adminGet('/me').catch((e) => e)).toMatchObject({ code: 'HTTP_502', status: 502 })
  })
})
