/**
 * The order the settings page's save bar sends its groups in (docs/plan/W3.md: One save bar). Some groups depend on
 * each other on the server (a store link and the force update it serves), and which must go first depends on the
 * change; so every part is tried in the given order, and the parts refused are tried again after the others, round
 * after round, until a round takes nothing more.
 */
export type SavePart<K> = { key: K; send: () => Promise<void> }

/** Sends the parts; gives each part still refused at the end with its last refusal (empty when all were taken). */
export async function saveInRounds<K>(parts: SavePart<K>[]): Promise<Map<K, unknown>> {
  let pending = parts
  for (;;) {
    const refused = new Map<K, unknown>()
    const again: SavePart<K>[] = []
    for (const part of pending) {
      try {
        await part.send()
      } catch (err) {
        refused.set(part.key, err)
        again.push(part)
      }
    }
    if (again.length === 0 || again.length === pending.length) return refused
    pending = again
  }
}
