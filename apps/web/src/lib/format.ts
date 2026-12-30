/**
 * Formats shared by the website and the admin panel: money in so‘m, phone numbers and the
 * Tashkent day (UTC+5 all year, no daylight saving), whatever the computer's
 * own time zone.
 */

/** Tiyin as so‘m with a no-break space between thousands: "49 000 so‘m". */
export function formatSom(tiyin: number): string {
  return `${String(Math.floor(tiyin / 100)).replace(/\B(?=(\d{3})+(?!\d))/g, '\u00a0')} so‘m`
}

/** "05.12.2026", the Tashkent day of a moment. */
export function tashkentDate(iso: string): string {
  const d = new Date(Date.parse(iso) + 5 * 60 * 60 * 1000)
  const two = (n: number) => String(n).padStart(2, '0')
  return `${two(d.getUTCDate())}.${two(d.getUTCMonth() + 1)}.${d.getUTCFullYear()}`
}

/** A number as the API stores it ("+998901234567", B9) shown in groups: "+998 90 123 45 67". Anything else is shown as it is. */
export function formatPhone(phone: string): string {
  const m = /^\+998(\d{2})(\d{3})(\d{2})(\d{2})$/.exec(phone)
  return m ? `+998 ${m[1]} ${m[2]} ${m[3]} ${m[4]}` : phone
}

/**
 * A typed Uzbek number read as the server reads it (platform.NormalizeUzPhone): spaces, dashes and parentheses are
 * ignored, a "+" may only come first (after spaces), and what is left must be 998 and 9 digits, or (without the "+")
 * the 9 digits alone. Returns "+998XXXXXXXXX", or null.
 */
export function normalizeUzPhone(input: string): string | null {
  const plus = /^ *\+/.test(input)
  const rest = input.replace(/^ *\+/, '')
  if (!/^[0-9 ()-]*$/.test(rest)) return null
  const digits = rest.replace(/[ ()-]/g, '')
  if (digits.length === 12 && digits.startsWith('998')) return `+${digits}`
  if (digits.length === 9 && !plus) return `+998${digits}`
  return null
}
