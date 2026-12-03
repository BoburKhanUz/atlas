/** The shortest password that can be set, in UTF-16 units (as `String.length` counts). */
export const MIN_NEW_PASSWORD = 8

/**
 * Whether `password` may be set as a new password: the server's rule (owner
 * decision, 2026-11-28; apps/api `auth.AcceptableNewPassword`), checked here
 * so the page says what is wrong before any request. At least 8 characters,
 * a letter of any script and a digit 0-9. Sign-in never applies it. The
 * server alone checks the 72-byte limit of the hash.
 */
export function isAcceptableNewPassword(password: string): boolean {
  return password.length >= MIN_NEW_PASSWORD && /\p{L}/u.test(password) && /[0-9]/.test(password)
}
