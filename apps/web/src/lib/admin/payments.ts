import type { AdminTierLimits } from './types'

/**
 * Obuna va to‘lovlar (docs/plan/B11.md): prices are typed in whole so‘m and
 * sent as tiyin (so‘m × 100), never as a float; the limits are whole numbers
 * in the API's ranges (apps/api/internal/appsettings/billing.go).
 */

/** The prices' range in so‘m, as the API checks it in tiyin (100 000 … 1 000 000 000). */
export const MIN_PRICE_SOM = 1_000
export const MAX_PRICE_SOM = 10_000_000
/** A tier's daily limit of an AI part. */
export const MIN_TIER_LIMIT = 1
export const MAX_TIER_LIMIT = 1000
/** The free wardrobe's limit. */
export const MIN_FREE_WARDROBE = 10
export const MAX_FREE_WARDROBE = 1000

/** The four AI parts of a tier, in the page's order. */
export const LIMIT_KINDS = ['stylistChat', 'outfitExplanation', 'clothingAnalysis', 'colorAnalysis'] as const satisfies readonly (keyof AdminTierLimits)[]

/** A whole number typed in a box (spaces between thousands allowed), or null. */
export function wholeNumber(text: string): number | null {
  const plain = text.replace(/[\s\u00a0\u202f]/g, '')
  if (!/^\d{1,10}$/.test(plain)) return null
  return Number(plain)
}

/** A price typed in so‘m as tiyin, or null when it is not a whole number of so‘m in range. */
export function somToTiyin(text: string): number | null {
  const som = wholeNumber(text)
  if (som === null || som < MIN_PRICE_SOM || som > MAX_PRICE_SOM) return null
  return som * 100
}

/** Tiyin as whole so‘m for a box ("49000"); the API keeps prices whole so‘m. */
export function tiyinToSomText(tiyin: number | null): string {
  return tiyin === null ? '' : String(Math.floor(tiyin / 100))
}

/** Tiyin shown as so‘m with thin spaces between thousands: "49 000 so‘m". */
export function formatSom(tiyin: number): string {
  const som = Math.floor(tiyin / 100)
  return `${String(som).replace(/\B(?=(\d{3})+(?!\d))/g, '\u00a0')} so‘m`
}

/** A limit typed in a box, or null when outside [min, max]. */
export function limitOf(text: string, min: number, max: number): number | null {
  const n = wholeNumber(text)
  return n === null || n < min || n > max ? null : n
}

export type LimitsDraft = { free: Record<keyof AdminTierLimits, string>; premium: Record<keyof AdminTierLimits, string>; freeWardrobeItems: string }

export function limitsDraft(limits: { free: AdminTierLimits; premium: AdminTierLimits }, freeWardrobeItems: number): LimitsDraft {
  const text = (l: AdminTierLimits) => Object.fromEntries(LIMIT_KINDS.map((k) => [k, String(l[k])])) as Record<keyof AdminTierLimits, string>
  return { free: text(limits.free), premium: text(limits.premium), freeWardrobeItems: String(freeWardrobeItems) }
}

/** The limits' request, or the boxes that are wrong ("free.stylistChat", "freeWardrobeItems"). */
export function limitsRequest(draft: LimitsDraft): { body: { free: AdminTierLimits; premium: AdminTierLimits; freeWardrobeItems: number } } | { wrong: string[] } {
  const wrong: string[] = []
  const tier = (name: 'free' | 'premium') => {
    const out = {} as AdminTierLimits
    for (const k of LIMIT_KINDS) {
      const n = limitOf(draft[name][k], MIN_TIER_LIMIT, MAX_TIER_LIMIT)
      if (n === null) wrong.push(`${name}.${k}`)
      else out[k] = n
    }
    return out
  }
  const free = tier('free')
  const premium = tier('premium')
  const wardrobe = limitOf(draft.freeWardrobeItems, MIN_FREE_WARDROBE, MAX_FREE_WARDROBE)
  if (wardrobe === null) wrong.push('freeWardrobeItems')
  return wrong.length > 0 || wardrobe === null ? { wrong } : { body: { free, premium, freeWardrobeItems: wardrobe } }
}
