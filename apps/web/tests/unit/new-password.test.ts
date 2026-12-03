import { describe, expect, it } from 'vitest'
import { isAcceptableNewPassword } from '@/lib/new-password'
import messages from '../../messages/uz.json'

/**
 * The reset page checks a new password by the server's rule (owner decision,
 * 2026-11-28; apps/api internal/auth AcceptableNewPassword): at least 8
 * characters as JavaScript counts them, a letter of any script and a digit
 * 0-9. The cases are the Go rule's own.
 */
describe('the new-password rule', () => {
  const cases: [string, boolean][] = [
    ['parol123', true],
    ['a1234567', true],
    ['1234567a', true],
    ['PAROL-2026', true],
    ['парол123', true],
    ['o‘zbek12', true],
    ['😀😀😀a1', true], // 3 characters outside the basic plane count 6
    ['        a1', true], // spaces count; nothing is trimmed
    ['parol12', false], // 7 characters
    ['😀😀a1', false], // 6 units
    ['parolsiz', false], // no digit
    ['12345678', false], // no letter
    ['!@#$%^&*()', false],
    ['٣٣٣٣٣٣٣a', false], // Arabic-Indic digits are not 0-9
    ['', false],
  ]
  for (const [password, ok] of cases) {
    it(`${JSON.stringify(password)}: ${ok ? 'taken' : 'refused'}`, () => {
      expect(isAcceptableNewPassword(password)).toBe(ok)
    })
  }

  it("is refused in the server's words", () => {
    expect(messages.passwordReset.weakPassword).toBe('Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.')
    expect(messages.auth.passwordHint).toBe('Kamida 8 belgi, harf va raqam')
  })
})
