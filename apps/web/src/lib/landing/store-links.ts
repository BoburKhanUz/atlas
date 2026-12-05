/**
 * Where the landing page's store badges lead (docs/plan/W0.md, B8.6). A Super Admin
 * sets the links in the admin panel; the Go server serves them at the public
 * GET /api/v1/app/landing, which the page reads on the server for every request.
 * A link not set, or an answer that does not come, leaves the badge on "Tez kunda".
 */
export interface StoreLinks {
  googlePlay: string | null
  appStore: string | null
}

const NONE: StoreLinks = { googlePlay: null, appStore: null }

/** How long the page waits for the API before it shows "Tez kunda". */
export const STORE_LINKS_TIMEOUT_MS = 1500

/** Printable ASCII, 1 to 2048 characters: the API's rule for a link (appsettings, the contract's pattern). */
const PRINTABLE_LINK = /^[!-~]{1,2048}$/

/**
 * A store link is used only as the API accepts it (appsettings.Valid): printable
 * ASCII of at most 2048 characters, an https address on exactly the store's host,
 * no port and no user, its path starting right after the host. Anything else is
 * dropped.
 */
export function storeLink(url: unknown, host: 'play.google.com' | 'apps.apple.com'): string | null {
  if (typeof url !== 'string' || !PRINTABLE_LINK.test(url) || !url.startsWith(`https://${host}/`)) return null
  try {
    const u = new URL(url)
    return u.protocol === 'https:' && u.host === host && !u.username && !u.password ? url : null
  } catch {
    return null
  }
}

/**
 * Reads the store links from the Go server. base is the API's address as the web
 * server reaches it (LOOKLY_API_INTERNAL_URL: http://api:8080 in the Compose stack);
 * without it nothing is asked. Never throws: any failure is logged (without the
 * address) and every badge waits.
 */
export async function fetchStoreLinks({
  base = process.env.LOOKLY_API_INTERNAL_URL,
  fetch: fetchFn = fetch,
  timeoutMs = STORE_LINKS_TIMEOUT_MS,
  log = console,
}: {
  base?: string
  fetch?: (url: string, init: RequestInit) => Promise<Response>
  timeoutMs?: number
  log?: Pick<Console, 'warn'>
} = {}): Promise<StoreLinks> {
  if (!base) return NONE
  try {
    const answer = await fetchFn(`${base.replace(/\/+$/, '')}/api/v1/app/landing`, {
      cache: 'no-store',
      redirect: 'error',
      headers: { Accept: 'application/json' },
      signal: AbortSignal.timeout(timeoutMs),
    })
    if (!answer.ok) {
      log.warn('store links: the API answered', answer.status)
      return NONE
    }
    let body: unknown
    try {
      body = await answer.json()
    } catch (err) {
      if (err instanceof Error && (err.name === 'AbortError' || err.name === 'TimeoutError')) throw err
      log.warn('store links: the API answer is not JSON')
      return NONE
    }
    if (typeof body !== 'object' || body === null || Array.isArray(body)) {
      log.warn('store links: the API answer is not an object')
      return NONE
    }
    const { googlePlay, appStore } = body as Record<string, unknown>
    return { googlePlay: storeLink(googlePlay, 'play.google.com'), appStore: storeLink(appStore, 'apps.apple.com') }
  } catch (err) {
    log.warn('store links: the API did not answer:', causeOf(err))
    return NONE
  }
}

/** The error's name and, for a network failure, its code (ECONNREFUSED, ENOTFOUND): never its message, which holds the address. */
function causeOf(err: unknown): string {
  if (!(err instanceof Error)) return 'unknown error'
  const code = (err.cause as { code?: unknown } | undefined)?.code
  return typeof code === 'string' ? `${err.name} ${code}` : err.name
}
