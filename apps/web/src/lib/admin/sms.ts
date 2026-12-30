/** The daily limit the panel offers when the gateway is connected: enough to begin with, and little to lose. */
export const SMS_PER_DAY_SUGGESTED = 50

const MAX_PER_DAY = 1_000_000

/** A typed daily limit as a number from 1 to 1 000 000, or null. */
export function smsPerDay(typed: string): number | null {
  if (!/^\d{1,7}$/.test(typed)) return null
  const n = Number(typed)
  return n >= 1 && n <= MAX_PER_DAY ? n : null
}
