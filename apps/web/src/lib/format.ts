/**
 * Formats shared by the website and the admin panel: money in so‘m and the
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
