import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { recallAnswer } from '@/lib/admin/answers'
import { adminGet, adminGetKept, adminSend } from '@/lib/admin/api'

const json = (status: number, body: unknown) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } })
const refusal = (status: number) => json(status, { error: 'Xato', code: 'X', requestId: 'r' })

const fetch = vi.fn()

beforeEach(async () => {
  vi.stubGlobal('fetch', fetch)
  // Every test starts as after a sign-in: nothing kept.
  fetch.mockImplementation(async () => json(200, {}))
  await adminSend('POST', '/auth/code', { code: '123456' })
})

afterEach(() => {
  vi.unstubAllGlobals()
  vi.useRealTimers()
  fetch.mockReset()
})

/** Asks for `path` and has the server answer `body`. */
async function seen(path: string, body: unknown) {
  fetch.mockImplementationOnce(async () => json(200, body))
  await adminGetKept(path)
}

/** Asks for `path`; the server's answer waits for the returned function. */
function asking(path: string) {
  let answer!: (r: Response) => void
  fetch.mockImplementationOnce(() => new Promise<Response>((r) => (answer = r)))
  const done = adminGetKept(path).catch(() => undefined)
  return async (r: Response) => {
    answer(r)
    await done
  }
}

describe("the pages' last answers", () => {
  it('an answer is kept for its own path and filter only, and the newest one replaces it', async () => {
    expect(recallAnswer('/users?status=all&page=1')).toBeUndefined()
    await seen('/users?status=all&page=1', { total: 3 })
    expect(recallAnswer('/users?status=all&page=1')).toEqual({ total: 3 })
    expect(recallAnswer('/users?status=blocked&page=1')).toBeUndefined()
    expect(recallAnswer('/users?status=all&page=2')).toBeUndefined()
    expect(recallAnswer('/users')).toBeUndefined()
    await seen('/users?status=all&page=1', { total: 4 })
    expect(recallAnswer('/users?status=all&page=1')).toEqual({ total: 4 })
  })

  it('an answer asked for without keeping it is not kept', async () => {
    fetch.mockImplementationOnce(async () => json(200, { support: 'x' }))
    await adminGet('/settings')
    expect(recallAnswer('/settings')).toBeUndefined()
  })

  it.each([
    ['a change', '/users/u1/block', async () => json(200, {})],
    ['a refused change', '/users/u1/block', async () => refusal(409)],
    ['a change whose answer never came (it may have been made)', '/users/u1/block', async () => Promise.reject(new TypeError('offline'))],
    ['a sign-out', '/auth/logout', async () => new Response(null, { status: 204 })],
    ['a sign-in', '/auth/login', async () => json(200, { step: 'code' })],
  ])('%s empties everything', async (_, path, answer) => {
    await seen('/users', { total: 3 })
    await seen('/audit', { total: 9 })
    fetch.mockImplementationOnce(answer)
    await adminSend('POST', path, {}).catch(() => undefined)
    expect(recallAnswer('/users')).toBeUndefined()
    expect(recallAnswer('/audit')).toBeUndefined()
  })

  it('an answer asked for before a change and come after it is not kept', async () => {
    const arrive = asking('/users')
    await adminSend('POST', '/users/u1/block', {})
    await arrive(json(200, { status: 'active' }))
    expect(recallAnswer('/users')).toBeUndefined()
    await seen('/users', { status: 'blocked' })
    expect(recallAnswer('/users')).toEqual({ status: 'blocked' })
  })

  it('an ended session (401) empties everything', async () => {
    await seen('/users', { total: 3 })
    fetch.mockImplementationOnce(async () => refusal(401))
    await expect(adminGet('/dashboard')).rejects.toMatchObject({ status: 401 })
    expect(recallAnswer('/users')).toBeUndefined()
  })

  it('a failed refresh drops that answer and no other', async () => {
    await seen('/users', { total: 3 })
    await seen('/audit', { total: 9 })
    fetch.mockImplementationOnce(async () => refusal(500))
    await expect(adminGetKept('/users')).rejects.toMatchObject({ status: 500 })
    expect(recallAnswer('/users')).toBeUndefined()
    expect(recallAnswer('/audit')).toEqual({ total: 9 })
  })

  it('a slow older answer does not replace a newer one', async () => {
    vi.useFakeTimers({ now: 1_000 })
    const arrive = asking('/users')
    vi.setSystemTime(2_000)
    await seen('/users', { total: 4 })
    await arrive(json(200, { total: 3 }))
    expect(recallAnswer('/users')).toEqual({ total: 4 })
  })

  it('an answer older than the 30 idle minutes that end a session is not shown', async () => {
    vi.useFakeTimers({ now: 0 })
    await seen('/users', { total: 3 })
    vi.setSystemTime(30 * 60_000 - 1)
    expect(recallAnswer('/users')).toEqual({ total: 3 })
    vi.setSystemTime(30 * 60_000)
    expect(recallAnswer('/users')).toBeUndefined()
  })
})
