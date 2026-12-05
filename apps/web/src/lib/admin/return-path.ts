/**
 * Where the panel goes after a sign-in (docs/plan/B8.md, story 6): back to
 * the panel page that was asked for, never anywhere else. A return address
 * that is not a plain path under /admin, or that leads to the sign-in or
 * invite pages, gives the dashboard: it can never send the admin to another
 * site (an open redirect).
 */
export const DASHBOARD = '/admin'
const MAX_LENGTH = 2048

export function returnPath(next: string | null | undefined): string {
  if (!next || next.length > MAX_LENGTH) return DASHBOARD
  // Letters, digits and URL punctuation only: no backslash, no space or control character.
  if (!/^\/admin(?:[/?#][A-Za-z0-9\-._~!$&'()*+,;=:@/?#%]*)?$/.test(next)) return DASHBOARD
  const pathname = next.split(/[?#]/, 1)[0]
  let decoded: string
  try {
    decoded = decodeURIComponent(pathname)
  } catch {
    return DASHBOARD
  }
  if (decoded.split('/').some((part) => part === '.' || part === '..')) return DASHBOARD
  if (/^\/admin\/(login|invite)(\/|$)/.test(decoded)) return DASHBOARD
  return next
}

/** The sign-in page's address that returns to `path` afterwards. */
export function signInPath(path: string, ended = false): string {
  const params = new URLSearchParams()
  const back = returnPath(path)
  if (back !== DASHBOARD) params.set('next', back)
  if (ended) params.set('ended', '1')
  const query = params.toString()
  return `/admin/login${query ? `?${query}` : ''}`
}
