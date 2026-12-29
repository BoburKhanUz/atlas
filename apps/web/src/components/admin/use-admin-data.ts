'use client'

import { useCallback, useEffect, useState } from 'react'
import { recallAnswer } from '@/lib/admin/answers'
import { adminGet, adminGetKept, errorText } from '@/lib/admin/api'
import { showRefreshing } from './refreshing'

export type Loaded<T> = { state: 'loading' } | { state: 'error'; message: string; status: number } | { state: 'ready'; data: T }

/** What is shown and for which request; `key` is null for the last visit's answer, on screen until this visit's comes. */
type Shown<T> = { key: string | null; path: string; result: Loaded<T> }

function lastVisit<T>(path: string): Shown<T> | null {
  const data = recallAnswer<T>(path)
  return data === undefined ? null : { key: null, path, result: { state: 'ready', data } }
}

/**
 * One admin API answer for a card or a page, loaded again when `path`
 * changes or on retry. A 401 leaves it loading: the panel is already on its
 * way to the sign-in page (the shell's session handler).
 *
 * `reload` asks again but keeps the answer on screen until the new one comes
 * (a page with an open action keeps its place and its focus); `update`
 * changes the shown answer from an action's own answer, without asking again.
 *
 * With `remember` the answer is kept (src/lib/admin/answers.ts): the next
 * visit shows it at once and still asks; a refresh that fails takes its place.
 * Only for what is read: a page that edits what it loaded, or acts on it,
 * must start from the server's present answer.
 */
export function useAdminData<T>(path: string, { remember = false }: { remember?: boolean } = {}): { result: Loaded<T>; retry: () => void; reload: () => void; update: (change: (data: T) => T) => void } {
  const [loaded, setLoaded] = useState<Shown<T> | null>(() => (remember ? lastVisit<T>(path) : null))
  const [shownPath, setShownPath] = useState(path)
  const [attempt, setAttempt] = useState({ n: 0, keep: false })
  const key = `${path}#${attempt.n}`

  if (shownPath !== path) {
    setShownPath(path)
    setLoaded(remember ? lastVisit<T>(path) : null)
  }

  useEffect(() => {
    let alive = true
    const ask = remember ? adminGetKept : adminGet
    ask<T>(path).then(
      (data) => alive && setLoaded({ key, path, result: { state: 'ready', data } }),
      (err) => {
        if (!alive) return
        if (err?.status === 401) {
          setLoaded((prev) => (prev?.key === null ? null : prev)) // the last visit's answer goes with the session
          return
        }
        const status = typeof err?.status === 'number' ? err.status : 0
        setLoaded({ key, path, result: { state: 'error', message: errorText(err), status } })
      },
    )
    return () => {
      alive = false
    }
  }, [key, path, remember])

  const fromLastVisit = loaded?.key === null && loaded.path === path
  useEffect(() => (fromLastVisit ? showRefreshing() : undefined), [fromLastVisit])

  const retry = useCallback(() => setAttempt((a) => ({ n: a.n + 1, keep: false })), [])
  const reload = useCallback(() => setAttempt((a) => ({ n: a.n + 1, keep: true })), [])
  const update = useCallback(
    (change: (data: T) => T) => setLoaded((prev) => (prev && prev.key === key && prev.result.state === 'ready' ? { ...prev, result: { state: 'ready', data: change(prev.result.data) } } : prev)),
    [key],
  )

  let result: Loaded<T> = { state: 'loading' }
  if (loaded?.key === key || fromLastVisit) result = loaded.result
  // A reload of the same path: the answer shown so far stays until the new one comes.
  else if (attempt.keep && loaded?.path === path && loaded.result.state === 'ready') result = loaded.result
  return { result, retry, reload, update }
}
