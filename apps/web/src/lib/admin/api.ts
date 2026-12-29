/**
 * The browser's calls to the Go admin API (`/api/admin/v1`, docs/plan/B8.md)
 * on the same origin. The session is the HttpOnly admin cookie, sent by the
 * browser on same-origin requests only (it is limited to /api/admin and
 * SameSite=Strict); the page never sees it. The browser stores no answer; the
 * reading pages' last ones stay in memory for a while (answers.ts).
 *
 * Refusals are thrown as AdminApiError with the server's Uzbek words. A 401
 * on a signed-in request means the session ended (30 idle minutes, 12 hours,
 * a disabled admin): the panel is told through onSessionEnded and shows the
 * sign-in page. The sign-in steps' own 401s are answers to show, not an
 * ended session.
 */
import { createTranslator } from 'next-intl'
import uzMessages from '../../../messages/uz.json'
import { askAndKeep, forgetAnswers } from './answers'
import type { AdminMeResponse } from './types'

const tErrors = createTranslator({ locale: 'uz', messages: uzMessages, namespace: 'errors' })
const tAdmin = createTranslator({ locale: 'uz', messages: uzMessages, namespace: 'admin.errors' })

const BASE = '/api/admin/v1'

/** A refusal's detail: the request member it is about ("appStore") and its Uzbek words. */
type AdminErrorDetail = { path: string; message: string }

export class AdminApiError extends Error {
  readonly code: string
  readonly status: number
  readonly details: AdminErrorDetail[]
  constructor(message: string, code: string, status: number, details: AdminErrorDetail[] = []) {
    super(message)
    this.name = 'AdminApiError'
    this.code = code
    this.status = status
    this.details = details
  }
}

let sessionEnded: (() => void) | null = null

/** Sets (or, with null, clears) what the panel does when a signed-in request answers 401. */
export function onSessionEnded(handler: (() => void) | null) {
  sessionEnded = handler
}

async function readBody(res: Response): Promise<unknown> {
  const text = await res.text()
  if (!text) return null
  try {
    return JSON.parse(text)
  } catch {
    return null
  }
}

function refusal(res: Response, body: unknown): AdminApiError {
  const envelope = body && typeof body === 'object' ? (body as Record<string, unknown>) : null
  const code = typeof envelope?.code === 'string' ? envelope.code : `HTTP_${res.status}`
  let message = typeof envelope?.error === 'string' && envelope.error ? envelope.error : tErrors('request', { status: res.status })
  if (res.status === 429) {
    const seconds = Number(res.headers.get('retry-after'))
    if (Number.isFinite(seconds) && seconds > 0) message = tAdmin('tooManyAttempts', { minutes: Math.ceil(seconds / 60) })
  }
  const details = Array.isArray(envelope?.details)
    ? envelope.details.filter((d): d is AdminErrorDetail => typeof d?.path === 'string' && typeof d?.message === 'string')
    : []
  return new AdminApiError(message, code, res.status, details)
}

async function call<T>(method: string, path: string, body?: unknown, reportEnded = true): Promise<T> {
  try {
    return await request<T>(method, path, body)
  } catch (err) {
    if (err instanceof AdminApiError && err.status === 401) {
      forgetAnswers()
      if (reportEnded && !path.startsWith('/auth/')) sessionEnded?.()
    }
    throw err
  } finally {
    // Whatever came of it: a change whose answer was lost may have been made.
    if (method !== 'GET') forgetAnswers()
  }
}

async function request<T>(method: string, path: string, body?: unknown): Promise<T> {
  let res: Response
  try {
    res = await fetch(`${BASE}${path}`, {
      method,
      credentials: 'same-origin',
      cache: 'no-store',
      headers: body === undefined ? undefined : { 'Content-Type': 'application/json' },
      body: body === undefined ? undefined : JSON.stringify(body),
    })
  } catch {
    throw new AdminApiError(tErrors('network'), 'NETWORK_ERROR', 0)
  }
  const data = await readBody(res)
  if (!res.ok) throw refusal(res, data)
  return data as T
}

/** A failure's words for the page: an AdminApiError's are the server's (or the network's) Uzbek message. */
export function errorText(err: unknown): string {
  return err instanceof Error ? err.message : String(err)
}

/** The signed-in admin: the panel's first question. Its 401 means no session yet, which is not an ended one, so only the caller hears it. */
export function adminMe(): Promise<AdminMeResponse> {
  return call<AdminMeResponse>('GET', '/me', undefined, false)
}

/** GETs an admin API path ("/dashboard?period=7d"). */
export function adminGet<T>(path: string): Promise<T> {
  return call<T>('GET', path)
}

/** The same, for a page that only shows: its answer is kept, to be shown the next time while a fresh one is asked for. */
export function adminGetKept<T>(path: string): Promise<T> {
  return askAndKeep(path, () => adminGet<T>(path))
}

/** Sends a JSON body (or, for an operation that takes none, nothing) to an admin API path. */
export function adminSend<T>(method: 'POST' | 'PUT', path: string, body?: unknown): Promise<T> {
  return call<T>(method, path, body)
}
