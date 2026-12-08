import { describe, expect, it } from 'vitest'
import { isoFromTashkentText, tashkentTextValue } from '@/lib/admin/app-policy'
import { saveInRounds } from '@/lib/admin/save-rounds'

describe('the Tashkent time as typed (kk.oo.yyyy ss:dd)', () => {
  it('shows a stored UTC time in Tashkent time, and nothing for none', () => {
    expect(tashkentTextValue('2026-12-10T21:00:00Z')).toBe('11.12.2026 02:00')
    expect(tashkentTextValue('2026-12-31T19:05:00Z')).toBe('01.01.2027 00:05')
    expect(tashkentTextValue(null)).toBe('')
  })

  it('reads a typed Tashkent time as UTC; one-digit day, month and hour are taken; spaces around are dropped', () => {
    expect(isoFromTashkentText('11.12.2026 02:00')).toBe('2026-12-10T21:00:00.000Z')
    expect(isoFromTashkentText(' 1.1.2027 0:05 ')).toBe('2026-12-31T19:05:00.000Z')
    expect(isoFromTashkentText('')).toBeNull()
    expect(isoFromTashkentText('   ')).toBeNull()
  })

  it('refuses another form and a day or hour that does not exist', () => {
    for (const text of ['2026-12-11 02:00', '11.12.2026', '11/12/2026 02:00', '31.02.2027 10:00', '11.12.2026 25:00', '11.12.2026 02:60', 'ertaga']) {
      expect(() => isoFromTashkentText(text), text).toThrow('kk.oo.yyyy ss:dd')
    }
  })
})

describe('saveInRounds', () => {
  const part = (key: string, log: string[], refuseUntil: () => boolean) => ({
    key,
    send: async () => {
      log.push(key)
      if (refuseUntil()) throw new Error(`${key} refused`)
    },
  })

  it('sends each part once when all are taken, in the given order', async () => {
    const log: string[] = []
    const refused = await saveInRounds([part('a', log, () => false), part('b', log, () => false)])
    expect(log).toEqual(['a', 'b'])
    expect(refused.size).toBe(0)
  })

  it('sends a refused part again after another was taken (a store link cleared after the force update it served is turned off)', async () => {
    const log: string[] = []
    let forceOff = false
    const refused = await saveInRounds([
      part('stores', log, () => !forceOff),
      { key: 'android', send: async () => void (log.push('android'), (forceOff = true)) },
    ])
    expect(log).toEqual(['stores', 'android', 'stores'])
    expect(refused.size).toBe(0)
  })

  it('stops when a round takes nothing more, and gives each part still refused with its last refusal', async () => {
    const log: string[] = []
    const refused = await saveInRounds([part('a', log, () => true), part('b', log, () => false), part('c', log, () => true)])
    expect(log).toEqual(['a', 'b', 'c', 'a', 'c'])
    expect([...refused.keys()]).toEqual(['a', 'c'])
    expect((refused.get('a') as Error).message).toBe('a refused')
  })

  it('takes nothing and sends nothing for no parts', async () => {
    expect((await saveInRounds([])).size).toBe(0)
  })
})
