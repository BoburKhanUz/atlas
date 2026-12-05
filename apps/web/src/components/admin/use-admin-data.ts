'use client'

import { useCallback, useEffect, useState } from 'react'
import { adminGet } from '@/lib/admin/api'

export type Loaded<T> = { state: 'loading' } | { state: 'error'; message: string } | { state: 'ready'; data: T }

/**
 * One admin API answer for a card or a page, loaded again when `path`
 * changes or on retry. A 401 leaves it loading: the panel is already on its
 * way to the sign-in page (the shell's session handler).
 */
export function useAdminData<T>(path: string): { result: Loaded<T>; retry: () => void } {
  const [loaded, setLoaded] = useState<{ key: string; result: Loaded<T> } | null>(null)
  const [attempt, setAttempt] = useState(0)
  const key = `${path}#${attempt}`

  useEffect(() => {
    let alive = true
    adminGet<T>(path).then(
      (data) => alive && setLoaded({ key, result: { state: 'ready', data } }),
      (err) => {
        if (!alive || err?.status === 401) return
        setLoaded({ key, result: { state: 'error', message: err instanceof Error ? err.message : String(err) } })
      },
    )
    return () => {
      alive = false
    }
  }, [key, path])

  const retry = useCallback(() => setAttempt((n) => n + 1), [])
  // An answer for another path or attempt is not this one's: loading until it comes.
  return { result: loaded?.key === key ? loaded.result : { state: 'loading' }, retry }
}
