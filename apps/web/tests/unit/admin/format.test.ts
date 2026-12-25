import { describe, expect, it } from 'vitest'
import {
  beatAge,
  formatChange,
  formatCount,
  formatDecimal,
  formatInterval,
  formatPercent,
  formatSeconds,
  formatUsd,
  bucketLabel,
  monthName,
  tashkentDate,
  tashkentDateTime,
  tashkentDay,
  auditTime,
  accountName,
  formatPhone,
  normalizeUzPhone,
} from '@/lib/admin/format'

const nb = ' ' // the thousands separator: a space that never breaks a number across lines

describe('admin number and time formats (docs/plan/B8.md: "1 232", Tashkent time)', () => {
  it('counts get a space between thousands', () => {
    expect(formatCount(0)).toBe('0')
    expect(formatCount(7)).toBe('7')
    expect(formatCount(999)).toBe('999')
    expect(formatCount(1000)).toBe(`1${nb}000`)
    expect(formatCount(1232)).toBe(`1${nb}232`)
    expect(formatCount(28420)).toBe(`28${nb}420`)
    expect(formatCount(1234567)).toBe(`1${nb}234${nb}567`)
  })

  it('shares are percents with one decimal place, a decimal comma, no trailing ,0', () => {
    expect(formatPercent(0)).toBe('0%')
    expect(formatPercent(1)).toBe('100%')
    expect(formatPercent(0.125)).toBe('12,5%')
    expect(formatPercent(1 / 3)).toBe('33,3%')
    expect(formatPercent(0.0049)).toBe('0,5%')
    expect(formatPercent(0.0004)).toBe('0%')
    expect(formatPercent(12.34)).toBe(`1${nb}234%`)
  })

  it('a figure with at most one decimal, a decimal comma: an average wardrobe of 9 870 items over 908 owners', () => {
    expect(formatDecimal(9870 / 908)).toBe('10,9')
    expect(formatDecimal(1)).toBe('1')
    expect(formatDecimal(2.95)).toBe('3')
    expect(formatDecimal(1234.56)).toBe(`1${nb}234,6`)
  })

  it('the change against the period before; none when the period before had nothing', () => {
    expect(formatChange(110, 100)).toEqual({ text: '+10%', direction: 'up' })
    expect(formatChange(90, 100)).toEqual({ text: '−10%', direction: 'down' })
    expect(formatChange(100, 100)).toEqual({ text: '0%', direction: 'flat' })
    expect(formatChange(1, 3)).toEqual({ text: '−66,7%', direction: 'down' })
    expect(formatChange(5, 0)).toBeNull()
    expect(formatChange(0, 0)).toBeNull()
  })

  it('dollars with cents, a decimal comma and the thousands space', () => {
    expect(formatUsd(0)).toBe('$0,00')
    expect(formatUsd(12.3456)).toBe('$12,35')
    expect(formatUsd(0.004)).toBe('$0,00')
    expect(formatUsd(0.005)).toBe('$0,01')
    expect(formatUsd(1234.5)).toBe(`$1${nb}234,50`)
    expect(formatUsd(99.999)).toBe('$100,00')
  })

  it('milliseconds as seconds with one decimal place', () => {
    expect(formatSeconds(0)).toBe('0 s')
    expect(formatSeconds(1234)).toBe('1,2 s')
    expect(formatSeconds(950)).toBe('1 s')
    expect(formatSeconds(12_000)).toBe('12 s')
  })

  it('a scheduled job’s interval: minutes below an hour, whole hours as hours', () => {
    expect(formatInterval(1)).toBe('Har 1 daqiqada')
    expect(formatInterval(15)).toBe('Har 15 daqiqada')
    expect(formatInterval(60)).toBe('Har 1 soatda')
    expect(formatInterval(90)).toBe('Har 90 daqiqada')
    expect(formatInterval(360)).toBe('Har 6 soatda')
    expect(formatInterval(1440)).toBe('Har 24 soatda')
  })

  it('times in Tashkent (UTC+5, no daylight saving)', () => {
    expect(tashkentDateTime('2026-12-05T09:03:00Z')).toBe('05.12.2026 14:03')
    expect(tashkentDate('2026-12-05T09:03:00Z')).toBe('05.12.2026')
    expect(tashkentDate('2026-12-31T19:00:00Z')).toBe('01.01.2027') // already the next day in Tashkent
    expect(tashkentDate('2026-12-31T18:59:59Z')).toBe('31.12.2026')
    expect(tashkentDateTime('2026-12-31T19:00:00Z')).toBe('01.01.2027 00:00') // the next day already in Tashkent
    expect(tashkentDateTime('2026-06-15T23:59:59.999Z')).toBe('16.06.2026 04:59')
  })

  it("chart labels: the hour for today's buckets, the day and month for the others", () => {
    expect(bucketLabel('2026-12-05T09:00:00Z', 'hour')).toBe('14:00')
    expect(bucketLabel('2026-12-04T19:00:00Z', 'hour')).toBe('00:00')
    expect(bucketLabel('2026-12-04T19:00:00Z', 'day')).toBe('5-dek') // a Tashkent day starts at 19:00 UTC
    expect(bucketLabel('2026-01-01T19:00:00Z', 'day')).toBe('2-yan')
    expect(bucketLabel('2026-11-28T19:00:00Z', 'day')).toBe('29-noy')
  })

  it('month names', () => {
    expect(monthName('2026-01')).toBe('yanvar')
    expect(monthName('2026-05')).toBe('may')
    expect(monthName('2026-12')).toBe('dekabr')
  })

  it('names the Tashkent day under the page title: weekday and date', () => {
    expect(tashkentDay(new Date('2026-12-04T10:00:00Z'))).toBe('Juma, 4-dekabr')
    expect(tashkentDay(new Date('2026-12-05T18:59:00Z'))).toBe('Shanba, 5-dekabr')
    expect(tashkentDay(new Date('2026-12-05T19:00:00Z'))).toBe('Yakshanba, 6-dekabr') // midnight in Tashkent
    expect(tashkentDay(new Date('2026-11-30T12:00:00Z'))).toBe('Dushanba, 30-noyabr')
  })

  it('times an audit entry: the clock today, the date before, the year in another year (Tashkent)', () => {
    const now = new Date('2026-12-05T09:00:00Z') // 14:00 in Tashkent
    expect(auditTime('2026-12-05T05:42:00Z', now)).toBe('10:42')
    expect(auditTime('2026-12-04T19:00:00Z', now)).toBe('00:00') // already 5 December in Tashkent
    expect(auditTime('2026-12-04T18:59:00Z', now)).toBe('04.12 23:59')
    expect(auditTime('2026-11-05T05:42:00Z', now)).toBe('05.11 10:42') // the same day of an earlier month
    expect(auditTime('2025-12-31T10:00:00Z', now)).toBe('31.12.2025 15:00')
  })
})

describe('phone numbers in the admin panel (B9: +998 numbers only)', () => {
  it('shows a stored number in groups, and anything else as it is', () => {
    expect(formatPhone('+998901234567')).toBe('+998 90 123 45 67')
    expect(formatPhone('+99890123456')).toBe('+99890123456')
  })

  it('reads a typed number as the server does', () => {
    for (const typed of ['+998901234567', ' +998 90 123 45 67 ', '998901234567', '90 123 45 67', '(90) 123-45-67', '+998 (90) 123-45-67']) {
      expect(normalizeUzPhone(typed), typed).toBe('+998901234567')
    }
    for (const typed of ['', '+901234567', '+7 901 234 56 78', '99890123456', '9989012345678', '+998+901234567', '(+998901234567', '90.123.45.67', '٩٠١٢٣٤٥٦٧', 'a90 123 45 67']) {
      expect(normalizeUzPhone(typed), typed).toBeNull()
    }
  })

  it('names an account by its e-mail, else its number', () => {
    expect(accountName({ id: 'u1', email: 'a@example.test', phone: '+998901234567' })).toBe('a@example.test')
    expect(accountName({ id: 'u1', email: null, phone: '+998901234567' })).toBe('+998 90 123 45 67')
    expect(accountName({ id: 'u1', email: null, phone: null })).toBe('u1')
  })

  // The worker's heartbeat (P0-A): its age at the status's checkedAt, whole units, rounded down.
  it('a heartbeat’s age reads in seconds, minutes, hours, then days', () => {
    const checked = '2026-12-05T10:30:00Z'
    expect(beatAge('2026-12-05T10:30:00Z', checked)).toBe('0 soniya')
    expect(beatAge('2026-12-05T10:29:35Z', checked)).toBe('25 soniya')
    expect(beatAge('2026-12-05T10:29:00.001Z', checked)).toBe('59 soniya')
    expect(beatAge('2026-12-05T10:29:00Z', checked)).toBe('1 daqiqa')
    expect(beatAge('2026-12-05T10:27:59Z', checked)).toBe('2 daqiqa')
    expect(beatAge('2026-12-05T09:30:01Z', checked)).toBe('59 daqiqa')
    expect(beatAge('2026-12-05T09:30:00Z', checked)).toBe('1 soat')
    expect(beatAge('2026-12-03T10:30:01Z', checked)).toBe('47 soat')
    expect(beatAge('2026-12-03T10:30:00Z', checked)).toBe('2 kun')
    expect(beatAge('2025-12-05T10:30:00Z', checked)).toBe(`365 kun`)
    expect(beatAge('2022-12-05T10:30:00Z', checked)).toBe(`1${nb}461 kun`)
    // a beat stamped after checkedAt (clocks a little apart) reads as just now
    expect(beatAge('2026-12-05T10:30:02Z', checked)).toBe('0 soniya')
  })
})
