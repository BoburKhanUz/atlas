import { expect, test } from './fixtures'

// The pages' headers are set in next.config.ts; HSTS is Caddy's (B7.7) and the
// API's are the Go server's (apps/api).
test.describe('security headers of the pages', () => {
  test('nosniff, no framing, referrer policy, no x-powered-by', async ({ request }) => {
    for (const path of ['/', '/privacy', '/terms', '/delete-account', '/reset-password', '/admin', '/admin/login', '/admin/invite']) {
      const res = await request.get(path, { maxRedirects: 0 })
      expect(res.status(), path).toBe(200)
      const headers = res.headers()
      expect(headers['x-content-type-options'], path).toBe('nosniff')
      expect(headers['x-frame-options'], path).toBe('DENY')
      const csp = headers['content-security-policy'] ?? ''
      expect(csp, path).toContain("frame-ancestors 'none'")
      expect(csp, path).toMatch(/script-src 'self' 'nonce-[A-Za-z0-9+/=]+' 'strict-dynamic'/)
      expect(csp, path).toContain("object-src 'none'")
      expect(csp, path).toContain("base-uri 'self'")
      expect(csp, path).not.toContain('unsafe-eval')
      expect(headers['x-powered-by'], path).toBeUndefined()
    }
    for (const path of ['/', '/privacy', '/terms']) {
      expect((await request.get(path)).headers()['referrer-policy'], path).toBe('strict-origin-when-cross-origin')
    }
  })

  test('the reset page sends no referrer at all', async ({ request }) => {
    const res = await request.get('/reset-password?token=e2e')
    expect(res.status()).toBe(200)
    expect(res.headers()['referrer-policy']).toBe('no-referrer')
  })

  test('the admin pages are kept out of search engines; the others are not', async ({ request }) => {
    for (const path of ['/admin', '/admin/login', '/admin/invite', '/admin/password']) {
      expect((await request.get(path)).headers()['x-robots-tag'], path).toBe('noindex, nofollow')
    }
    for (const path of ['/', '/privacy', '/terms']) {
      expect((await request.get(path)).headers()['x-robots-tag'], path).toBeUndefined()
    }
  })

  test('the nonce is new on every request', async ({ request }) => {
    const nonce = async () => /'nonce-([^']+)'/.exec((await request.get('/')).headers()['content-security-policy'] ?? '')?.[1]
    const [a, b] = [await nonce(), await nonce()]
    expect(a).toBeTruthy()
    expect(a).not.toBe(b)
  })

  test('no page breaks its own policy: every script runs under the nonce', async ({ page }) => {
    await page.addInitScript(() => {
      const seen: string[] = []
      ;(window as unknown as { __csp: string[] }).__csp = seen
      document.addEventListener('securitypolicyviolation', (e) => seen.push(`${e.violatedDirective} ${e.blockedURI}`))
    })
    for (const path of ['/', '/privacy', '/terms', '/reset-password?token=e2e', '/no-such-page', '/admin/login', '/admin/invite#token=e2e']) {
      await page.goto(path)
      await page.waitForLoadState('networkidle')
      expect(await page.evaluate(() => (window as unknown as { __csp: string[] }).__csp), path).toEqual([])
    }
    // The scripts did run: the reset form checks its fields in the page (no request).
    await page.goto(`/reset-password?token=${'a'.repeat(43)}`)
    await page.getByLabel('Yangi parol').fill('qisqa1')
    await page.getByLabel('Parolni takrorlang').fill('qisqa1')
    await page.getByRole('button', { name: 'Parolni saqlash' }).click()
    await expect(page.getByRole('main').getByRole('alert')).toHaveText('Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.')
  })
})

