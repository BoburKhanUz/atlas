import { describe, expect, it } from 'vitest'
import { returnPath } from '@/lib/admin/return-path'

// After a sign-in the panel goes back to the page asked for (story 6), but only to a panel page:
// a return address is never a way out of the site (an open redirect) or back to the sign-in.
describe('the return address after a sign-in', () => {
  it('a panel page, with its query and fragment, is kept', () => {
    expect(returnPath('/admin')).toBe('/admin')
    expect(returnPath('/admin?period=30d')).toBe('/admin?period=30d')
    expect(returnPath('/admin/users?search=ali&page=2')).toBe('/admin/users?search=ali&page=2')
    expect(returnPath('/admin/users/abc#block')).toBe('/admin/users/abc#block')
    expect(returnPath('/admin/password')).toBe('/admin/password')
  })

  it('nothing, another site, another page of the site, or the sign-in pages: the dashboard', () => {
    for (const next of [
      null,
      undefined,
      '',
      'admin',
      'https://evil.example/admin',
      '//evil.example/admin',
      '/\\evil.example/admin',
      '/admin\\..\\privacy',
      '/admin/../privacy',
      '/admin/%2e%2e/privacy',
      '/administrator',
      '/privacy',
      '/',
      '/admin/login',
      '/admin/login?next=/admin',
      '/admin/invite',
      '/admin/invite#token=x',
      'javascript:alert(1)',
      '/admin\nhttps://evil.example',
      `/admin/${'a'.repeat(2100)}`,
    ]) {
      expect(returnPath(next), String(next)).toBe('/admin')
    }
  })
})
