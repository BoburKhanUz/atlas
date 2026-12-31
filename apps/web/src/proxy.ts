import { NextResponse, type NextRequest } from 'next/server'
import { LOCALE_HEADER, pageLocale } from '@/i18n/config'

/**
 * The pages' Content-Security-Policy, with a fresh nonce for every request:
 * Next.js reads it from the request's policy and puts it on its own scripts
 * (every page here renders per request), so no other script can run. Styles
 * stay 'unsafe-inline' (React's style attributes); nothing else is loaded
 * from another origin (fonts are self-hosted by next/font). The API answers
 * are the Go server's and carry its own headers.
 */
export function contentSecurityPolicy(nonce: string, dev = process.env.NODE_ENV === 'development'): string {
  return [
    "default-src 'self'",
    // 'strict-dynamic': scripts loaded by a nonced script may run; dev's fast refresh needs eval.
    `script-src 'self' 'nonce-${nonce}' 'strict-dynamic'${dev ? " 'unsafe-eval'" : ''}`,
    "style-src 'self' 'unsafe-inline'",
    "img-src 'self' data: blob:",
    "font-src 'self'",
    `connect-src 'self'${dev ? ' ws:' : ''}`,
    "object-src 'none'",
    "base-uri 'self'",
    "form-action 'self'",
    "frame-ancestors 'none'",
  ].join('; ')
}

/**
 * Every page gets a fresh nonce policy and its locale: the landing and reset
 * pages' from the address's `lang`, every other page Uzbek (src/i18n/config.ts). The locale
 * header is always set here, so one the client sent is overwritten.
 */
export function proxy(request: NextRequest) {
  const nonce = btoa(crypto.randomUUID())
  const policy = contentSecurityPolicy(nonce)
  const headers = new Headers(request.headers)
  headers.set('Content-Security-Policy', policy)
  headers.set(LOCALE_HEADER, pageLocale(request.nextUrl.pathname, request.nextUrl.searchParams.get('lang')))
  const response = NextResponse.next({ request: { headers } })
  response.headers.set('Content-Security-Policy', policy)
  return response
}

export const config = {
  // Pages only: not the build's static files, not the API (Go's).
  matcher: [{ source: '/((?!api/|_next/static|_next/image|favicon.ico|icon|apple-icon|robots.txt).*)' }],
}
