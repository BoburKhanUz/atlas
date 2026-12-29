/**
 * The last answers of the panel's reading pages, so a page seen before shows at once while a fresh answer is asked for
 * (components/admin/use-admin-data.ts). They are personal data: held in this tab's memory only, never in a storage.
 *
 * Everything is forgotten when anything is sent to the admin API (a change makes old values wrong; signing in and out
 * are sends too) and when the session has ended (src/lib/admin/api.ts), in the panel's other open tabs as well.
 */

/** 30 idle minutes end the session: what was asked for before that is not shown again. */
const MAX_AGE_MS = 30 * 60_000

type Answer = { data: unknown; askedAt: number }
let answers = new Map<string, Answer>()

const fresh = (a: Answer | undefined): a is Answer => a !== undefined && Date.now() - a.askedAt < MAX_AGE_MS

// The message says only "forget": no data goes through it.
const otherTabs = typeof window === 'undefined' ? null : new BroadcastChannel('lookly-admin-forget')
otherTabs?.addEventListener('message', () => {
  answers = new Map()
})

export function forgetAnswers() {
  answers = new Map()
  otherTabs?.postMessage(null)
}

/** The last answer for exactly this path (its filters included), if there is one to show. */
export function recallAnswer<T>(path: string): T | undefined {
  const last = answers.get(path)
  return fresh(last) ? (last.data as T) : undefined
}

/** Asks, and keeps the answer; a refused or failed request drops the one kept before. */
export async function askAndKeep<T>(path: string, ask: () => Promise<T>): Promise<T> {
  // What is forgotten while the request is under way stays forgotten: its answer goes to the map of its own time.
  const kept = answers
  const askedAt = Date.now()
  try {
    const data = await ask()
    for (const [key, a] of kept) if (!fresh(a)) kept.delete(key)
    const last = kept.get(path)
    if (!last || last.askedAt <= askedAt) kept.set(path, { data, askedAt })
    return data
  } catch (err) {
    kept.delete(path)
    throw err
  }
}
