import { expect, test } from './fixtures'
import {
  createSuperAdmin,
  enterPassword,
  firstSignIn,
  inviteLinksFor,
  newAdminEmail,
  nextCode,
  readEnrolmentKey,
  signInWithCode,
  wrongCode,
  type TestAdmin,
} from './admin-helpers'

// The admin panel's sign-in (docs/plan/B8.md: Kirish, stories 2–6, 28) against the Go admin API.
const WRONG_CREDENTIALS = 'E-mail yoki parol noto‘g‘ri'

test.describe('admin sign-in', () => {
  test('first sign-in: password, then the authenticator from the QR code or the text key; a wrong code is refused; sign-out', async ({ page }) => {
    const admin = createSuperAdmin('first')
    await page.goto('/admin')
    await expect(page).toHaveURL(/\/admin\/login/) // no session: the sign-in page
    await expect(page.getByRole('heading', { name: 'Admin panelga kirish' })).toBeVisible()
    await expect(page.getByRole('main').getByRole('status')).toHaveCount(0) // a first visit is not an ended session
    expect(new URL(page.url()).searchParams.get('ended')).toBeNull()

    const answer = page.waitForResponse((r) => r.url().endsWith('/api/admin/v1/auth/login'))
    await enterPassword(page, admin)
    const step = (await (await answer).json()) as { step: string; enrolment: { key: string; uri: string } }
    expect(step.step).toBe('enrol')

    await expect(page.getByRole('heading', { name: 'Autentifikatorni ulang' })).toBeVisible()
    const qr = page.getByRole('img', { name: 'Autentifikator uchun QR kod' })
    await expect(qr).toBeVisible()
    expect(await qr.getAttribute('data-uri')).toBe(step.enrolment.uri) // the QR code is drawn from the server's otpauth URI
    await readEnrolmentKey(page, admin)
    expect(admin.key).toBe(step.enrolment.key)

    await page.getByLabel('Kodni kiriting').fill(wrongCode(admin))
    await page.getByRole('button', { name: 'Tasdiqlash' }).click()
    await expect(page.getByRole('main').getByRole('alert')).toHaveText('Kod noto‘g‘ri')
    await page.getByLabel('Kodni kiriting').fill(await nextCode(admin))
    await page.getByRole('button', { name: 'Tasdiqlash' }).click()

    await expect(page.getByRole('heading', { level: 1, name: 'Boshqaruv paneli' })).toBeVisible()
    await expect(page).toHaveURL(/\/admin$/)
    const menu = page.getByRole('navigation', { name: 'Asosiy menyu' })
    await expect(menu.getByRole('link', { name: 'Boshqaruv paneli' })).toHaveAttribute('aria-current', 'page')
    const me = page.getByTestId('admin-me')
    await expect(me).toContainText(admin.name)
    await expect(me).toContainText('Super Admin')
    await expect(me).toContainText('2FA yoqilgan')
    await expect(me.getByRole('link', { name: 'Parolni o‘zgartirish' })).toHaveAttribute('href', '/admin/password')
    // payments came with B11 (docs/plan/B11.md): a working item, never a disabled one
    await expect(menu.locator('[aria-disabled="true"]')).toHaveCount(0)
    await expect(menu.getByRole('link', { name: 'Obuna va to‘lovlar' })).toHaveAttribute('href', '/admin/payments')
    await expect(menu).not.toContainText('Tez kunda')

    await me.getByRole('button', { name: 'Chiqish' }).click()
    await expect(page.getByRole('heading', { name: 'Admin panelga kirish' })).toBeVisible()
    await expect(page.getByRole('main').getByRole('status')).toHaveCount(0) // signing out is not an ended session
    expect((await page.request.get('/api/admin/v1/me')).status()).toBe(401) // the session is gone on the server
    await page.goto('/admin')
    await expect(page).toHaveURL(/\/admin\/login/)
  })

  test('a later sign-in asks for the code and comes back to the page asked for', async ({ page }) => {
    const admin = createSuperAdmin('again')
    await firstSignIn(page, admin)
    await page.getByTestId('admin-me').getByRole('button', { name: 'Chiqish' }).click()
    await expect(page.getByRole('heading', { name: 'Admin panelga kirish' })).toBeVisible()

    await page.goto('/admin?period=30d')
    await expect(page).toHaveURL(/\/admin\/login\?next=/)
    await enterPassword(page, admin)
    await expect(page.getByRole('heading', { name: 'Ikki bosqichli tasdiqlash' })).toBeVisible()
    await page.getByLabel('Tasdiqlash kodi').fill(wrongCode(admin))
    await page.getByRole('button', { name: 'Tasdiqlash' }).click()
    await expect(page.getByRole('main').getByRole('alert')).toHaveText('Kod noto‘g‘ri')
    await page.getByLabel('Tasdiqlash kodi').fill(await nextCode(admin))
    await page.getByRole('button', { name: 'Tasdiqlash' }).click()

    await expect(page.getByRole('heading', { level: 1, name: 'Boshqaruv paneli' })).toBeVisible()
    expect(new URL(page.url()).pathname + new URL(page.url()).search).toBe('/admin?period=30d')
    await expect(page.getByRole('button', { name: '30 kun' })).toHaveAttribute('aria-pressed', 'true')
  })

  test('a return address outside the panel is ignored', async ({ page }) => {
    const admin = createSuperAdmin('next')
    // (each value's sign-in spends a code; the rules' other cases are unit tests: tests/unit/admin/return-path.test.ts)
    for (const next of ['https://evil.example/admin', '//evil.example/admin', '/privacy']) {
      await page.context().clearCookies()
      await page.goto(`/admin/login?next=${encodeURIComponent(next)}`)
      if (!admin.key) {
        await enterPassword(page, admin)
        await readEnrolmentKey(page, admin)
        await page.getByLabel('Kodni kiriting').fill(await nextCode(admin))
        await page.getByRole('button', { name: 'Tasdiqlash' }).click()
      } else {
        await signInWithCode(page, admin)
      }
      await expect(page.getByRole('heading', { level: 1, name: 'Boshqaruv paneli' }), next).toBeVisible()
      expect(new URL(page.url()).href, next).toBe(new URL('/admin', page.url()).href)
    }
  })

  test('a wrong password and an unknown e-mail get one answer; after 5 failures the wait is told in minutes', async ({ page }) => {
    const admin = createSuperAdmin('limit')
    await page.goto('/admin/login')
    await enterPassword(page, { ...admin, email: newAdminEmail('nobody') })
    await expect(page.getByRole('main').getByRole('alert')).toHaveText(WRONG_CREDENTIALS)
    for (let i = 0; i < 5; i++) {
      const refused = page.waitForResponse((r) => r.url().endsWith('/api/admin/v1/auth/login'))
      await enterPassword(page, admin, 'wrong-Passw0rd-1')
      expect((await refused).status()).toBe(401)
      await expect(page.getByRole('main').getByRole('alert')).toHaveText(WRONG_CREDENTIALS)
    }
    const answer = page.waitForResponse((r) => r.url().endsWith('/api/admin/v1/auth/login'))
    await enterPassword(page, admin) // even the right password waits
    const res = await answer
    expect(res.status()).toBe(429)
    const minutes = Math.ceil(Number(res.headers()['retry-after']) / 60)
    expect(minutes).toBeGreaterThanOrEqual(1)
    await expect(page.getByRole('main').getByRole('alert')).toHaveText(`Juda ko‘p urinish. ${minutes} daqiqadan so‘ng qayta urinib ko‘ring.`)
  })

  test('an ended session: the next request shows the sign-in with "Seans tugadi", then the same page again', async ({ page }) => {
    const admin = createSuperAdmin('ended')
    await firstSignIn(page, admin)
    // The page's own first questions are answered: one still on its way would end the session before the click.
    await expect(page.locator('[aria-busy="true"]')).toHaveCount(0)
    await page.context().clearCookies() // as when the 30 idle minutes or the 12 hours run out
    await page.getByRole('button', { name: 'Bugun' }).click()

    await expect(page.getByRole('heading', { name: 'Admin panelga kirish' })).toBeVisible()
    await expect(page.getByRole('main').getByRole('status')).toHaveText('Seans tugadi, qayta kiring')
    await signInWithCode(page, admin)
    await expect(page.getByRole('heading', { level: 1, name: 'Boshqaruv paneli' })).toBeVisible()
    expect(new URL(page.url()).search).toBe('?period=today')
    await expect(page.getByRole('button', { name: 'Bugun' })).toHaveAttribute('aria-pressed', 'true')
  })

  test('the invite link: the password twice, then the authenticator; the link works once', async ({ page, browser }) => {
    await firstSignIn(page, createSuperAdmin('inviter'))
    const invited: TestAdmin = { email: newAdminEmail(), name: 'E2E Taklif', password: 'e2e-Invited-Passw0rd' }
    const added = await page.request.post('/api/admin/v1/admins', { data: { email: invited.email, name: invited.name, role: 'admin' } })
    expect(added.status()).toBe(200)
    await expect.poll(() => inviteLinksFor(invited.email).length, { timeout: 15_000 }).toBe(1)
    const link = inviteLinksFor(invited.email)[0]
    expect(link).toMatch(/^\/admin\/invite#token=/)

    const context = await browser.newContext({ locale: 'uz-UZ' })
    const guest = await context.newPage()
    // A tab still open on an older link gets the new one pasted in: only the fragment changes, the page takes the new token.
    await guest.goto('/admin/invite#token=an-older-link')
    await expect(guest.getByRole('heading', { name: 'Parol o‘rnating' })).toBeVisible()
    // the page takes the token out of the address once it runs (after the heading is drawn): wait for it, as below
    await expect.poll(() => new URL(guest.url()).hash).toBe('')
    await guest.evaluate((hash) => {
      window.location.hash = hash
    }, link.slice(link.indexOf('#')))
    await expect.poll(() => new URL(guest.url()).hash).toBe('') // the token left the address bar

    await guest.getByLabel('Yangi parol').fill(invited.password)
    await guest.getByLabel('Parolni takrorlang').fill(`${invited.password}x`)
    await guest.getByRole('button', { name: 'Parolni saqlash' }).click()
    await expect(guest.getByRole('main').getByRole('alert')).toHaveText('Parollar bir xil emas.')
    await guest.getByLabel('Yangi parol').fill('qisqa-par1') // 10 characters: the server's rule refuses it
    await guest.getByLabel('Parolni takrorlang').fill('qisqa-par1')
    await guest.getByRole('button', { name: 'Parolni saqlash' }).click()
    await expect(guest.getByRole('main').getByRole('alert')).toHaveText('Parol kamida 12 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin (72 baytdan oshmasin).')

    await guest.getByLabel('Yangi parol').fill(invited.password)
    await guest.getByLabel('Parolni takrorlang').fill(invited.password)
    await guest.getByRole('button', { name: 'Parolni saqlash' }).click()
    await expect(guest.getByRole('heading', { name: 'Autentifikatorni ulang' })).toBeVisible()
    await readEnrolmentKey(guest, invited)
    await guest.getByLabel('Kodni kiriting').fill(await nextCode(invited))
    await guest.getByRole('button', { name: 'Tasdiqlash' }).click()
    await expect(guest.getByRole('heading', { level: 1, name: 'Boshqaruv paneli' })).toBeVisible()
    await expect(guest.getByTestId('admin-me')).toContainText('E2E Taklif')
    await expect(guest.getByTestId('admin-me')).toContainText('Admin')
    await expect(guest.getByTestId('admin-me')).not.toContainText('Super Admin')

    // the link works once
    await guest.goto(link)
    await guest.getByLabel('Yangi parol').fill('e2e-Another-Passw0rd')
    await guest.getByLabel('Parolni takrorlang').fill('e2e-Another-Passw0rd')
    await guest.getByRole('button', { name: 'Parolni saqlash' }).click()
    await expect(guest.getByRole('main').getByRole('alert')).toHaveText(
      'Taklif havolasi yaroqsiz yoki muddati tugagan. Super Admindan taklifni qayta yuborishni so‘rang.',
    )
    // an admin who already set the password signs in from the sign-in page
    await expect(guest.getByRole('link', { name: 'Kirish sahifasiga o‘tish' })).toHaveAttribute('href', '/admin/login')
    await context.close()
  })

  test('the invite page: five wrong codes end its sign-in; the reason stays on the page with the way to sign in', async ({ page, browser }) => {
    await firstSignIn(page, createSuperAdmin('inviter2'))
    const invited: TestAdmin = { email: newAdminEmail('codes'), name: 'E2E Kodlar', password: 'e2e-Invited-Passw0rd' }
    expect((await page.request.post('/api/admin/v1/admins', { data: { email: invited.email, name: invited.name, role: 'admin' } })).status()).toBe(200)
    await expect.poll(() => inviteLinksFor(invited.email).length, { timeout: 15_000 }).toBe(1)
    const context = await browser.newContext({ locale: 'uz-UZ' })
    const guest = await context.newPage()
    await guest.goto(inviteLinksFor(invited.email)[0])
    await guest.getByLabel('Yangi parol').fill(invited.password)
    await guest.getByLabel('Parolni takrorlang').fill(invited.password)
    await guest.getByRole('button', { name: 'Parolni saqlash' }).click()
    await readEnrolmentKey(guest, invited)
    for (let i = 1; i <= 5; i++) {
      await guest.getByLabel('Kodni kiriting').fill(wrongCode(invited))
      const answer = guest.waitForResponse((r) => r.url().endsWith('/api/admin/v1/auth/code'))
      await guest.getByRole('button', { name: 'Tasdiqlash' }).click()
      expect((await answer).status()).toBe(i < 5 ? 400 : 401)
    }
    await expect(guest.getByRole('main').getByRole('alert')).toHaveText('Juda ko‘p noto‘g‘ri kod. Qaytadan kiring.')
    await guest.getByRole('link', { name: 'Kirish sahifasiga o‘tish' }).click()
    await expect(guest.getByRole('heading', { name: 'Admin panelga kirish' })).toBeVisible()
    // the codes counted like passwords: the e-mail waits out its 15 minutes before the next sign-in (which repeats the enrolment)
    await enterPassword(guest, invited)
    await expect(guest.getByRole('main').getByRole('alert')).toHaveText(/^Juda ko‘p urinish\. \d+ daqiqadan so‘ng qayta urinib ko‘ring\.$/)
    await context.close()
  })

  test('the code step: five wrong codes end the sign-in and the e-mail waits; "Boshqa hisob bilan kirish" goes back to the password', async ({ page }) => {
    const admin = createSuperAdmin('codes')
    await firstSignIn(page, admin)
    await page.context().clearCookies()
    await page.goto('/admin/login')
    await enterPassword(page, admin)
    await page.getByRole('button', { name: 'Boshqa hisob bilan kirish' }).click()
    await expect(page.getByRole('heading', { name: 'Admin panelga kirish' })).toBeVisible()
    await expect(page.getByLabel('E-mail')).toHaveValue(admin.email) // the e-mail stays typed; the password does not
    await expect(page.getByLabel('Parol', { exact: true })).toHaveValue('')

    await enterPassword(page, admin)
    for (let i = 1; i <= 5; i++) {
      await page.getByLabel('Tasdiqlash kodi').fill(wrongCode(admin))
      const answer = page.waitForResponse((r) => r.url().endsWith('/api/admin/v1/auth/code'))
      await page.getByRole('button', { name: 'Tasdiqlash' }).click()
      expect((await answer).status()).toBe(i < 5 ? 400 : 401)
      if (i < 5) await expect(page.getByRole('main').getByRole('alert')).toHaveText('Kod noto‘g‘ri')
    }
    await expect(page.getByRole('heading', { name: 'Admin panelga kirish' })).toBeVisible()
    await expect(page.getByRole('main').getByRole('alert')).toHaveText('Juda ko‘p noto‘g‘ri kod. Qaytadan kiring.')
    // a code counts like a password (5 per e-mail in 15 minutes): the next sign-in waits
    await enterPassword(page, admin)
    await expect(page.getByRole('main').getByRole('alert')).toHaveText(/^Juda ko‘p urinish\. \d+ daqiqadan so‘ng qayta urinib ko‘ring\.$/)
  })

  test('an invite page without a token says the link is not valid', async ({ page }) => {
    await page.goto('/admin/invite')
    await expect(page.getByRole('main').getByRole('alert')).toContainText('Taklif havolasi yaroqsiz')
    await expect(page.getByLabel('Yangi parol')).toHaveCount(0)
    await expect(page.getByRole('link', { name: 'Kirish sahifasiga o‘tish' })).toHaveAttribute('href', '/admin/login')
  })

  test('the own password: current, new and a code; the old one stops working', async ({ page }) => {
    const admin = createSuperAdmin('password')
    await firstSignIn(page, admin)
    await page.getByTestId('admin-me').getByRole('link', { name: 'Parolni o‘zgartirish' }).click()
    await expect(page.getByRole('heading', { level: 1, name: 'Parolni o‘zgartirish' })).toBeVisible()

    const fresh = 'e2e-Changed-Passw0rd'
    await page.getByLabel('Joriy parol').fill('wrong-Passw0rd-1')
    await page.getByLabel('Yangi parol').fill(fresh)
    await page.getByLabel('Parolni takrorlang').fill(fresh)
    await page.getByLabel('Tasdiqlash kodi').fill(wrongCode(admin))
    await page.getByRole('button', { name: 'Parolni saqlash' }).click()
    await expect(page.getByRole('main').getByRole('alert')).toHaveText('Joriy parol noto‘g‘ri') // the first fault the server names

    await page.getByLabel('Joriy parol').fill(admin.password)
    await page.getByLabel('Tasdiqlash kodi').fill(await nextCode(admin))
    await page.getByRole('button', { name: 'Parolni saqlash' }).click()
    await expect(page.getByRole('main').getByRole('status')).toHaveText('Parol o‘zgartirildi.')

    await page.getByTestId('admin-me').getByRole('button', { name: 'Chiqish' }).click()
    await enterPassword(page, admin)
    await expect(page.getByRole('main').getByRole('alert')).toHaveText(WRONG_CREDENTIALS)
    await signInWithCode(page, { ...admin, password: fresh })
    await expect(page.getByRole('heading', { level: 1, name: 'Boshqaruv paneli' })).toBeVisible()
  })
})
