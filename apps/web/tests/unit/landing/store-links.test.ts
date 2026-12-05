import { describe, expect, it, vi } from 'vitest'
import { fetchStoreLinks, storeLink } from '@/lib/landing/store-links'

const GP = 'https://play.google.com/store/apps/details?id=uz.lookly.app'
const AS = 'https://apps.apple.com/uz/app/lookly/id6740000000'
const NONE = { googlePlay: null, appStore: null }

/** A fetch that answers once with this status and body, and records the call. */
function answering(status: number, body: unknown) {
  return vi.fn(async () => new Response(typeof body === 'string' ? body : JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } }))
}

const quiet = { warn: vi.fn() }

describe('fetchStoreLinks', () => {
  it('without the API address it asks nothing and every badge waits', async () => {
    const fetch = answering(200, { googlePlay: GP, appStore: AS })
    expect(await fetchStoreLinks({ base: undefined, fetch, log: quiet })).toEqual(NONE)
    expect(await fetchStoreLinks({ base: '', fetch, log: quiet })).toEqual(NONE)
    expect(fetch).not.toHaveBeenCalled()
  })

  it('asks GET /api/v1/app/landing on the API, never from a cache, and takes both links', async () => {
    const fetch = answering(200, { googlePlay: GP, appStore: AS })
    expect(await fetchStoreLinks({ base: 'http://api:8080/', fetch, log: quiet })).toEqual({ googlePlay: GP, appStore: AS })
    expect(fetch).toHaveBeenCalledTimes(1)
    const [url, init] = fetch.mock.calls[0] as unknown as [string, RequestInit]
    expect(url).toBe('http://api:8080/api/v1/app/landing')
    expect(init.cache).toBe('no-store')
    expect(init.signal).toBeInstanceOf(AbortSignal)
  })

  it('one link set: only that one', async () => {
    const fetch = answering(200, { googlePlay: null, appStore: AS })
    expect(await fetchStoreLinks({ base: 'http://api:8080', fetch, log: quiet })).toEqual({ googlePlay: null, appStore: AS })
  })

  it('a link that is not its store’s own https address is dropped', async () => {
    const fetch = answering(200, { googlePlay: 'https://play.google.com.evil.example/x', appStore: 'javascript:alert(1)' })
    expect(await fetchStoreLinks({ base: 'http://api:8080', fetch, log: quiet })).toEqual(NONE)
  })

  it('whatever goes wrong, the badges wait ("Tez kunda") and the cause is logged without the address', async () => {
    for (const [what, fetch] of [
      ['a 500', answering(500, { code: 'INTERNAL' })],
      ['not JSON', answering(200, '<html>')],
      ['not an object', answering(200, [GP, AS])],
      ['wrong types', answering(200, { googlePlay: 5, appStore: { url: AS } })],
      ['the network', vi.fn(async () => { throw new TypeError('fetch failed') })],
    ] as const) {
      const log = { warn: vi.fn() }
      expect(await fetchStoreLinks({ base: 'http://api:8080', fetch, log }), what).toEqual(NONE)
      if (what !== 'wrong types') {
        expect(log.warn, what).toHaveBeenCalledTimes(1)
        expect(JSON.stringify(log.warn.mock.calls), what).not.toContain('api:8080')
      }
    }
  })

  it('a slow API is given up on after the timeout', async () => {
    const fetch = vi.fn((_url: string, init: RequestInit) => new Promise<Response>((_resolve, reject) => {
      init.signal?.addEventListener('abort', () => reject(new DOMException('aborted', 'AbortError')))
    }))
    const started = Date.now()
    expect(await fetchStoreLinks({ base: 'http://api:8080', fetch, log: quiet, timeoutMs: 50 })).toEqual(NONE)
    expect(Date.now() - started).toBeLessThan(1000)
  })
})

describe('storeLink', () => {
  it('takes exactly what the API serves: https on the store’s own host, the path right after it', () => {
    expect(storeLink(GP, 'play.google.com')).toBe(GP)
    expect(storeLink(AS, 'apps.apple.com')).toBe(AS)
    for (const bad of [
      'https://play.google.com',
      'https://play.google.com?id=x',
      'https://play.google.com:8443/x',
      'https://user@play.google.com/x',
      'https://PLAY.GOOGLE.COM/x',
    ]) {
      expect(storeLink(bad, 'play.google.com'), bad).toBeNull()
    }
  })
})
