/**
 * Browser-side calls to the Go API on the same origin: `/api/*` is the Go
 * server's (behind Caddy in the deployment, B7.7; behind e2e/go-front.mjs in the
 * browser suite). The web app keeps no session: its only call is the password
 * reset an e-mailed link opens, a POST.
 *
 * Every call asks for the page's language (`Accept-Language: uz`, `en` or
 * `ru`; the server answers in the request's language since B10, and a browser
 * set to Russian would otherwise get Russian refusals on an English page).
 *
 * Errors are thrown as ApiError with the server's `error` message and
 * machine-readable `code` (the envelope { error, code, details?, requestId? }).
 */

import { createTranslator } from 'next-intl'
import type { AppLocale } from '@/i18n/config'
import enMessages from '../../messages/en.json'
import ruMessages from '../../messages/ru.json'
import uzMessages from '../../messages/uz.json'

// Fallback strings come from the message catalogue (errors namespace). The
// client runs outside React here, so we build a translator directly.
const catalogs = { uz: uzMessages.errors, en: enMessages.errors, ru: ruMessages.errors }
const errorsIn = (locale: AppLocale) => createTranslator({ locale, messages: { errors: catalogs[locale] }, namespace: 'errors' })

export class ApiError extends Error {
  code: string
  constructor(message: string, code: string) {
    super(message)
    this.name = 'ApiError'
    this.code = code
  }
}

async function parseBody(res: Response): Promise<unknown> {
  const text = await res.text()
  if (!text) return null
  try {
    return JSON.parse(text)
  } catch {
    return text
  }
}

function toApiError(res: Response, data: unknown, locale: AppLocale): ApiError {
  const obj = data && typeof data === 'object' ? (data as Record<string, unknown>) : null
  const message = (obj && typeof obj.error === 'string' && obj.error) || errorsIn(locale)('request', { status: res.status })
  const code = (obj && typeof obj.code === 'string' && obj.code) || `HTTP_${res.status}`
  return new ApiError(message, code)
}

/** POSTs `body` as JSON to `path`, asking for answers in `locale`; the answer's JSON, or an ApiError. */
export async function postJson<T = unknown>(path: string, body: unknown, locale: AppLocale): Promise<T> {
  let res: Response
  try {
    res = await fetch(path, { method: 'POST', credentials: 'omit', headers: { 'Content-Type': 'application/json', 'Accept-Language': locale }, body: JSON.stringify(body) })
  } catch {
    throw new ApiError(errorsIn(locale)('network'), 'NETWORK_ERROR')
  }
  const data = await parseBody(res)
  if (!res.ok) throw toApiError(res, data, locale)
  return data as T
}
