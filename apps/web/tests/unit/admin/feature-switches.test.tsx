import { NextIntlClientProvider } from 'next-intl'
import { renderToStaticMarkup } from 'react-dom/server'
import { describe, expect, it } from 'vitest'
import messages from '../../../messages/uz.json'
import { FeatureSwitches } from '@/components/admin/feature-switches'
import type { AdminFeatureSettings } from '@/lib/admin/types'

// The Funksiyalar card as drawn (docs/plan/B9-email.md): the e-mail code's switch beside SMS sign-in, its hint about the
// minimum app version, and the note and the lock while the server cannot send mail.
const LABEL = 'Emailni kod bilan tasdiqlash'
const VERSION_HINT = 'Yoqishdan oldin ilovaning eng past versiyasini ko‘taring: eski ilovalar kodsiz ro‘yxatdan o‘ta olmaydi.'
const NO_MAIL = 'Serverda pochta sozlanmagan: avval MAIL_TRANSPORT ni sozlang.'

const features = (over: Partial<AdminFeatureSettings> = {}): AdminFeatureSettings => ({
  stylist: true,
  colorProfile: true,
  visionAi: true,
  outfitAi: true,
  smsSignIn: false,
  demoSignIn: false,
  emailVerification: false,
  buyingAdvisor: false,
  serverAi: { stylist: true, visionAi: true, outfitAi: true },
  serverSms: true,
  serverMail: true,
  serverColorProfile: true,
  ...over,
})

const draw = (f: AdminFeatureSettings, editable = true) =>
  renderToStaticMarkup(
    <NextIntlClientProvider locale="uz" messages={messages} timeZone="Asia/Tashkent">
      <FeatureSwitches features={f} editable={editable} onSaved={() => {}} />
    </NextIntlClientProvider>,
  )

/** The attributes of the <input role="switch"> labelled `label` (the label wraps the input), without its class. */
function switchOf(html: string, label: string): string {
  const at = html.indexOf(`>${label}<input`)
  if (at < 0) throw new Error(`no switch "${label}"`)
  return html.slice(at, html.indexOf('/>', at) + 2).replace(/ class="[^"]*"/, '')
}

describe('the e-mail code switch', () => {
  it('is drawn after SMS sign-in, off, turnable, with the version hint and no mail note when the server can send mail', () => {
    const html = draw(features())
    expect(html.match(/role="switch"/g)).toHaveLength(8)
    expect(html.indexOf('SMS orqali kirish')).toBeLessThan(html.indexOf(LABEL))
    const input = switchOf(html, LABEL)
    expect(input).not.toContain('checked=""')
    expect(input).not.toContain('disabled=""')
    expect(html).toContain(VERSION_HINT)
    expect(html).not.toContain(NO_MAIL)
  })

  it('on: drawn checked', () => {
    expect(switchOf(draw(features({ emailVerification: true })), LABEL)).toContain('checked=""')
  })

  it('without mail on the server: off and locked, with the note; the other switches stay turnable', () => {
    const html = draw(features({ serverMail: false }))
    expect(switchOf(html, LABEL)).toContain('disabled=""')
    expect(html).toContain(NO_MAIL)
    expect(html.match(/disabled=""/g)).toHaveLength(1)
    expect(switchOf(html, 'SMS orqali kirish')).not.toContain('disabled=""')
  })

  it('without mail but already on: it can still be turned off, and the note is shown', () => {
    const html = draw(features({ serverMail: false, emailVerification: true }))
    expect(switchOf(html, LABEL)).not.toContain('disabled=""')
    expect(html).toContain(NO_MAIL)
  })

  it('an Admin sees its value and the note, no switch', () => {
    const html = draw(features({ serverMail: false }), false)
    expect(html).not.toContain('role="switch"')
    expect(html).toContain(LABEL)
    expect(html).toContain(NO_MAIL)
  })
})

describe('the colour profile switch', () => {
  const COLOUR = 'Rang profili'
  const NO_FLAG = 'Serverda rang profiliga ruxsat berilmagan'
  it('without the server’s flag: off and locked, with the note', () => {
    const html = draw(features({ colorProfile: false, serverColorProfile: false }))
    expect(switchOf(html, COLOUR)).toContain('disabled=""')
    expect(html).toContain(NO_FLAG)
    expect(html.match(/disabled=""/g)).toHaveLength(1)
  })

  it('with the flag: turnable, no note', () => {
    const html = draw(features({ colorProfile: false }))
    expect(switchOf(html, COLOUR)).not.toContain('disabled=""')
    expect(html).not.toContain(NO_FLAG)
  })
})

// The buying advisor's switch (docs/plan/BA2.md): after the AI switches, off until turned on, with its hint naming the
// vision AI it needs; the server's note while its own vision AI is off.
describe('the buying advisor switch', () => {
  const ADVISOR = 'Xarid maslahati'
  it('is drawn after the outfit AI and before SMS sign-in, off and turnable, with its hint', () => {
    const html = draw(features())
    expect(html.indexOf('Obraz izohlarida AI')).toBeLessThan(html.indexOf(ADVISOR))
    expect(html.indexOf(ADVISOR)).toBeLessThan(html.indexOf('SMS orqali kirish'))
    const input = switchOf(html, ADVISOR)
    expect(input).not.toContain('checked=""')
    expect(input).not.toContain('disabled=""')
    expect(html).toContain('Faqat “Kiyim tahlilida AI” yoqilganda ishlaydi')
  })

  it('on: drawn checked; the server’s vision AI off: its note', () => {
    expect(switchOf(draw(features({ buyingAdvisor: true })), ADVISOR)).toContain('checked=""')
    const html = draw(features({ serverAi: { stylist: true, visionAi: false, outfitAi: true } }), false)
    expect(html).toContain(ADVISOR)
    expect(html.match(/Serverning o‘z AI sozlamasi o‘chiq/g)).toHaveLength(2)
  })
})
