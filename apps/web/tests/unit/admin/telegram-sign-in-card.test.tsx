import { NextIntlClientProvider } from 'next-intl'
import { renderToStaticMarkup } from 'react-dom/server'
import { describe, expect, it } from 'vitest'
import messages from '../../../messages/uz.json'
import { SignInCard } from '@/components/admin/telegram-bot'
import type { AdminTelegram } from '@/lib/admin/types'

// The card "Telegram orqali kirish" while SMS sign-in is off (docs/plan/TG-telegram-bot.md, TG2 design): who can still
// come in through the bot, and who cannot.
const NO_SMS =
  'SMS orqali kirish hozir ishlamaydi. Telegram orqali yangi foydalanuvchilar va Telegrami hisobiga ulanganlar kira oladi. Raqamida hisob bor, lekin Telegrami ulanmagan odam kira olmaydi: unga e-mail kerak.'

const state: AdminTelegram = {
  available: true,
  bot: { username: 'lookly_bot', name: 'Lookly', connectedAt: '2026-12-29T10:00:00Z', lastUpdateAt: null, testChat: null, testLink: false },
  signIn: { enabled: true, ios: false, working: true, linkedAccounts: 3 },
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
