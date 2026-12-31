import AxeBuilder from '@axe-core/playwright'
import { expect, test } from './fixtures'

/**
 * Automated accessibility check of every page of the website (axe-core, the WCAG 2.1 A
 * and AA rules), at a computer's width and a phone's. A finding fails the test with
 * its rule, its help text and the elements it found; nothing is excluded.
 */
const PAGES = ['/', '/?lang=ru', '/?lang=en', '/privacy', '/terms', '/delete-account', '/reset-password?token=e2e', '/reset-password?token=e2e&lang=en', '/reset-password?token=e2e&lang=ru', '/no-such-page', '/admin/login', '/admin/invite#token=e2e', '/premium', '/premium/return?order=cteh29jqcc0fgu98iiokay2hf']
const WIDTHS = [
  { name: 'desktop', width: 1280, height: 900 },
  { name: 'phone', width: 360, height: 780 },
]

for (const size of WIDTHS) {
  test.describe(`accessibility at ${size.name} width`, () => {
    test.use({ viewport: { width: size.width, height: size.height } })
    for (const path of PAGES) {
      test(`${path} has no WCAG A/AA violation`, async ({ page }) => {
        await page.goto(path)
        await page.waitForLoadState('networkidle')
        const { violations } = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze()
        const found = violations.map((v) => `${v.id} (${v.impact}): ${v.help} — ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`)
        expect(found, `axe findings on ${path}`).toEqual([])
      })
    }
  })
}
