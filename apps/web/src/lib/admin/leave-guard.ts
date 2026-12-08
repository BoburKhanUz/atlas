/**
 * A page with unsaved edits (Tizim sozlamalari, docs/plan/W3.md) asks before the panel leaves it by its own code: the
 * top bar's search and "Chiqish". The menu's links, a reload and closing the tab are asked by the page itself.
 */
let guard: (() => boolean) | null = null

/** Sets what is asked before leaving, or, with null, clears it. */
export function setLeaveGuard(ask: (() => boolean) | null) {
  guard = ask
}

/** True when no page holds unsaved edits, or the admin agreed to lose them. */
export function mayLeave(): boolean {
  return guard === null || guard()
}
