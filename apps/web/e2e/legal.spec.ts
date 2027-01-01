import { LEGAL_VERSION } from '../src/lib/legal/version'
import { expect, test } from './fixtures'

test.describe('legal pages', () => {
  for (const [path, title] of [['/privacy', /Maxfiylik/], ['/terms', /Foydalanish shartlari/]] as const) {
    test(`${path} shows its document and version without signing in`, async ({ page }) => {
      await page.goto(path)
      await expect(page.getByRole('heading', { level: 1 })).toHaveText(title)
      await expect(page.getByRole('main')).toContainText(LEGAL_VERSION)
      // Numbered once, as in the app: the texts refer to sections by number.
      await expect(page.getByRole('heading', { level: 2 }).first()).toHaveText(/^1\. \D/)
    })
  }
})

test.describe('the account deletion page (the stores ask for it)', () => {
  test('says how to delete in the app, what goes, and how to ask without the app', async ({ page }) => {
    const res = await page.goto('/delete-account')
    expect(res?.status()).toBe(200)
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Hisobni o‘chirish')
    const main = page.getByRole('main')
    for (const heading of ['Ilovada', 'Nimalar o‘chiriladi', 'Ilovasiz']) {
      await expect(main.getByRole('heading', { level: 2, name: heading })).toBeVisible()
    }
    // The steps name the app's own buttons.
    await expect(main.getByRole('listitem')).toHaveCount(4)
    await expect(main).toContainText('“Hisobni butunlay o‘chirish”')
    await expect(main).toContainText('7 kun ichida')
    const mail = main.getByRole('link', { name: 'support@lookly.uz' })
    await expect(mail).toHaveAttribute('href', `mailto:support@lookly.uz?subject=${encodeURIComponent('Hisobni o‘chirish')}`)
    await main.getByRole('link', { name: 'Maxfiylik siyosati' }).click()
    await expect(page).toHaveURL(/\/privacy$/)
  })

  test('the landing page links to it from its footer', async ({ page }) => {
    await page.goto('/')
    await page.getByRole('contentinfo').getByRole('link', { name: 'Hisobni o‘chirish' }).click()
    await expect(page).toHaveURL(/\/delete-account$/)
    await expect(page.getByRole('heading', { level: 1 })).toHaveText('Hisobni o‘chirish')
  })
})
