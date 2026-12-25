/**
 * Number and time formats of the admin panel (docs/plan/B8.md, Page map):
 * a space between thousands ("1 232", a no-break space so a number never
 * wraps), a decimal comma, and Tashkent time (UTC+5 all year, no daylight
 * saving) whatever the computer's own time zone.
 */
const NB = ' '
const TASHKENT_OFFSET_MS = 5 * 60 * 60 * 1000
const MONTHS = ['yanvar', 'fevral', 'mart', 'aprel', 'may', 'iyun', 'iyul', 'avgust', 'sentabr', 'oktabr', 'noyabr', 'dekabr']
const MONTHS_SHORT = ['yan', 'fev', 'mar', 'apr', 'may', 'iyn', 'iyl', 'avg', 'sen', 'okt', 'noy', 'dek']

const group = (digits: string) => digits.replace(/\B(?=(\d{3})+(?!\d))/g, NB)

/** A whole count: "28 420". */
export function formatCount(n: number): string {
  return (n < 0 ? '−' : '') + group(String(Math.round(Math.abs(n))))
}

/** A number with at most `places` decimals, a decimal comma and no trailing zeros: "12,5", "100". */
function decimal(n: number, places: number): string {
  const factor = 10 ** places
  // Rounded half up on the decimal value (toFixed alone rounds 0.95 down: 0.95 is 0.9499… in binary).
  const [whole, fraction = ''] = (Math.round(Math.abs(n) * factor + 1e-9) / factor).toFixed(places).split('.')
  const kept = fraction.replace(/0+$/, '')
  const text = group(whole) + (kept ? `,${kept}` : '')
  return n < 0 && text !== '0' ? `−${text}` : text
}

/** A figure with at most `places` decimals: "10,9". */
export function formatDecimal(n: number, places = 1): string {
  return decimal(n, places)
}

/** A share (0..1, or more) as a percent with one decimal: "12,5%". */
export function formatPercent(share: number): string {
  return `${decimal(share * 100, 1)}%`
}

export type Change = { text: string; direction: 'up' | 'down' | 'flat' }

/** The change against the period before, or null when the period before had nothing (no base to compare with). */
export function formatChange(current: number, previous: number): Change | null {
  if (previous <= 0) return null
  const change = (current - previous) / previous
  const text = decimal(change * 100, 1)
  if (text === '0') return { text: '0%', direction: 'flat' }
  return change > 0 ? { text: `+${text}%`, direction: 'up' } : { text: `${text}%`, direction: 'down' }
}

/** Dollars with cents: "$1 234,50". */
export function formatUsd(usd: number): string {
  const cents = Math.round(usd * 100 + 1e-9)
  const whole = Math.floor(cents / 100)
  return `$${group(String(whole))},${String(cents % 100).padStart(2, '0')}`
}

/** A scheduled job's interval: "Har 15 daqiqada", whole hours as "Har 6 soatda". */
export function formatInterval(minutes: number): string {
  return minutes >= 60 && minutes % 60 === 0 ? `Har ${minutes / 60} soatda` : `Har ${minutes} daqiqada`
}

/**
 * How long before checkedAt the worker's last heartbeat was (P0-A), in the largest whole unit up to days, rounded
 * down: "25 soniya", "2 daqiqa", "47 soat", "2 kun". A beat stamped after checkedAt reads "0 soniya".
 */
export function beatAge(beatAt: string, checkedAt: string): string {
  const seconds = Math.max(0, Math.floor((Date.parse(checkedAt) - Date.parse(beatAt)) / 1000))
  if (seconds < 60) return `${seconds} soniya`
  if (seconds < 3600) return `${Math.floor(seconds / 60)} daqiqa`
  if (seconds < 48 * 3600) return `${Math.floor(seconds / 3600)} soat`
  return `${formatCount(Math.floor(seconds / 86400))} kun`
}

/** Milliseconds as seconds with one decimal: "1,2 s". */
export function formatSeconds(ms: number): string {
  return `${decimal(ms / 1000, 1)} s`
}

/** The parts of a moment's Tashkent wall clock. */
function tashkent(iso: string) {
  const d = new Date(new Date(iso).getTime() + TASHKENT_OFFSET_MS)
  return { year: d.getUTCFullYear(), month: d.getUTCMonth(), day: d.getUTCDate(), hour: d.getUTCHours(), minute: d.getUTCMinutes() }
}

const two = (n: number) => String(n).padStart(2, '0')

export { tashkentDate } from '@/lib/format'

/** "05.12.2026 14:03", Tashkent time. */
export function tashkentDateTime(iso: string): string {
  const t = tashkent(iso)
  return `${two(t.day)}.${two(t.month + 1)}.${t.year} ${two(t.hour)}:${two(t.minute)}`
}

/** A chart bucket's label: the Tashkent hour ("14:00") or day ("5-dek"). */
export function bucketLabel(start: string, unit: 'hour' | 'day'): string {
  const t = tashkent(start)
  return unit === 'hour' ? `${two(t.hour)}:00` : `${t.day}-${MONTHS_SHORT[t.month]}`
}

/** The name of a "YYYY-MM" month: "dekabr". */
export function monthName(month: string): string {
  return MONTHS[Number(month.slice(5, 7)) - 1] ?? month
}

const WEEKDAYS = ['Yakshanba', 'Dushanba', 'Seshanba', 'Chorshanba', 'Payshanba', 'Juma', 'Shanba']

/** The Tashkent day under a page's title: "Juma, 4-dekabr". */
export function tashkentDay(now: Date): string {
  const d = new Date(now.getTime() + TASHKENT_OFFSET_MS)
  return `${WEEKDAYS[d.getUTCDay()]}, ${d.getUTCDate()}-${MONTHS[d.getUTCMonth()]}`
}

/** When an audit entry was made, Tashkent time: "10:42" today, "04.12 23:59" earlier this year, the full date before. */
export function auditTime(iso: string, now: Date): string {
  const t = tashkent(iso)
  const n = tashkent(now.toISOString())
  const clock = `${two(t.hour)}:${two(t.minute)}`
  if (t.year !== n.year) return tashkentDateTime(iso)
  if (t.month === n.month && t.day === n.day) return clock
  return `${two(t.day)}.${two(t.month + 1)} ${clock}`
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

/** How the admin panel names a user's account: the e-mail, else the phone number (a phone-only account, B9). */
export function accountName(user: { id: string; email: string | null; phone: string | null }): string {
  return user.email ?? (user.phone ? formatPhone(user.phone) : user.id)
}
