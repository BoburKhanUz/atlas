'use client'

import { useCallback, useEffect, useState } from 'react'
import { adminGet } from '@/lib/admin/api'

export type Loaded<T> = { state: 'loading' } | { state: 'error'; message: string; status: number } | { state: 'ready'; data: T }

/**
 * One admin API answer for a card or a page, loaded again when `path`
 * changes or on retry. A 401 leaves it loading: the panel is already on its
 * way to the sign-in page (the shell's session handler).
 *
 * `reload` asks again but keeps the answer on screen until the new one comes
 * (a page with an open action keeps its place and its focus); `update`
 * changes the shown answer from an action's own answer, without asking again.
 */
export function useAdminData<T>(path: string): { result: Loaded<T>; retry: () => void; reload: () => void; update: (change: (data: T) => T) => void } {
  const [loaded, setLoaded] = useState<{ key: string; path: string; result: Loaded<T> } | null>(null)
  const [attempt, setAttempt] = useState({ n: 0, keep: false })
  const key = `${path}#${attempt.n}`

  useEffect(() => {
    let alive = true
    adminGet<T>(path).then(
      (data) => alive && setLoaded({ key, path, result: { state: 'ready', data } }),
      (err) => {
        if (!alive || err?.status === 401) return
        const status = typeof err?.status === 'number' ? err.status : 0
        setLoaded({ key, path, result: { state: 'error', message: err instanceof Error ? err.message : String(err), status } })
      },
    )
    return () => {
      alive = false
    }
  }, [key, path])

  const retry = useCallback(() => setAttempt((a) => ({ n: a.n + 1, keep: false })), [])
  const reload = useCallback(() => setAttempt((a) => ({ n: a.n + 1, keep: true })), [])
  const update = useCallback(
    (change: (data: T) => T) => setLoaded((prev) => (prev && prev.key === key && prev.result.state === 'ready' ? { ...prev, result: { state: 'ready', data: change(prev.result.data) } } : prev)),
    [key],
  )

  let result: Loaded<T> = { state: 'loading' }
  if (loaded?.key === key) result = loaded.result
  // A reload of the same path: the answer shown so far stays until the new one comes.
  else if (attempt.keep && loaded?.path === path && loaded.result.state === 'ready') result = loaded.result
  return { result, retry, reload, update }
}
