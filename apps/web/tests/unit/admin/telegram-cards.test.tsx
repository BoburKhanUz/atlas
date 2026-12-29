import { NextIntlClientProvider } from 'next-intl'
import { renderToStaticMarkup } from 'react-dom/server'
import { describe, expect, it } from 'vitest'
import messages from '../../../messages/uz.json'
import { NoticesCard, SignInCard } from '@/components/admin/telegram-bot'
import type { AdminTelegram } from '@/lib/admin/types'

// The cards of the Telegram bot page. The sign-in's while SMS sign-in is off (docs/plan/TG-telegram-bot.md, TG2 design): who can still
// come in through the bot, and who cannot.
const NO_SMS =
  'SMS orqali kirish hozir ishlamaydi. Telegram orqali yangi foydalanuvchilar va Telegrami hisobiga ulanganlar kira oladi. Raqamida hisob bor, lekin Telegrami ulanmagan odam kira olmaydi: unga e-mail kerak.'

const state: AdminTelegram = {
  available: true,
  bot: { username: 'lookly_bot', name: 'Lookly', connectedAt: '2026-12-29T10:00:00Z', lastUpdateAt: null, testChat: null, testLink: false },
  signIn: { enabled: true, ios: false, working: true, linkedAccounts: 3 },
  notifications: { enabled: true, kinds: { newSignIn: true, premium: false, morningOutfit: true, garmentAnalysis: false }, blockedAccounts: 2 },
}
const draw = (sms: boolean, editable = true) =>
  renderToStaticMarkup(
    <NextIntlClientProvider locale="uz" messages={messages} timeZone="Asia/Tashkent">
      <SignInCard state={state} sms={sms} editable={editable} onState={() => {}} />
    </NextIntlClientProvider>,
  )

describe('signing in through the bot without SMS', () => {
  it('is explained to a Super Admin and to an Admin', () => {
    expect(draw(false)).toContain(NO_SMS)
    expect(draw(false, false)).toContain(NO_SMS)
  })

  it('is not mentioned while SMS sign-in works', () => {
    expect(draw(true)).not.toContain(NO_SMS)
  })
})

describe('the bot’s notifications', () => {
  const show = (editable: boolean, over: Partial<AdminTelegram> = {}) =>
    renderToStaticMarkup(
      <NextIntlClientProvider locale="uz" messages={messages} timeZone="Asia/Tashkent">
        <NoticesCard state={{ ...state, ...over }} editable={editable} onState={() => {}} />
      </NextIntlClientProvider>,
    )

  it('are five switches for a Super Admin, words for an Admin', () => {
    expect(show(true).match(/role="switch"/g)).toHaveLength(5)
    expect(show(false)).not.toContain('role="switch"')
    expect(show(false).match(/Yoqilgan/g)).toHaveLength(3)
  })

  it('say why nothing is sent', () => {
    expect(show(true, { bot: null })).toContain('Avval botni ulang: usiz xabarlarni yoqib bo‘lmaydi.')
    expect(show(true, { signIn: { ...state.signIn, working: false } })).toContain('Hozir xabar yuborilmaydi')
  })
})
