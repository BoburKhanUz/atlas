import { readFileSync } from 'fs'
import path from 'path'
import { NextIntlClientProvider } from 'next-intl'
import { renderToStaticMarkup } from 'react-dom/server'
import { describe, expect, it } from 'vitest'
import messages from '../../../messages/uz.json'
import { AiReportContent, AiReportNote, AiReportStatus } from '@/components/admin/ai-report-content'
import { CONTRAST_LABELS, SEASON_LABELS, SKIN_TONE_LABELS, UNDERTONE_LABELS } from '@/lib/admin/labels'
import type { AdminAiReportContent } from '@/lib/admin/types'

// A report's content as Shikoyatlar draws it (docs/plan/R4.md: A report): each kind's parts under their Uzbek names,
// every text as plain text with its line breaks kept, never HTML, markdown or links.
const draw = (content: AdminAiReportContent) =>
  renderToStaticMarkup(
    <NextIntlClientProvider locale="uz" messages={messages} timeZone="Asia/Tashkent">
      <AiReportContent content={content} />
    </NextIntlClientProvider>,
  )

/** The text of the page as a reader gets it: tags dropped, entities read. */
const text = (html: string) =>
  html
    .replace(/<[^>]+>/g, ' ')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#x27;/g, "'")
    .replace(/&amp;/g, '&')
    .replace(/\s+/g, ' ')
    .trim()

const HOSTILE = 'Salom <b>qalin</b> [havola](https://evil.example) https://evil.example/x <script>alert(1)</script>\nIkkinchi qator'

describe('a stylist answer', () => {
  it('the user’s question, then the stylist’s answer and when it answered (Tashkent time)', () => {
    const html = draw({ kind: 'stylist_answer', question: 'Ertaga ishga nima kiyay?', answer: 'Oq ko‘ylak va ko‘k shim.', answeredAt: '2026-12-23T09:05:00Z' })
    const t = text(html)
    expect(t).toContain('Foydalanuvchining savoli Ertaga ishga nima kiyay?')
    expect(t).toContain('Stilist javobi Oq ko‘ylak va ko‘k shim.')
    expect(t.indexOf('Foydalanuvchining savoli')).toBeLessThan(t.indexOf('Stilist javobi'))
    expect(t).toContain('23.12.2026 14:05')
  })

  it('no question before it: said so', () => {
    expect(text(draw({ kind: 'stylist_answer', question: null, answer: 'Javob', answeredAt: '2026-12-23T09:05:00Z' }))).toContain('Foydalanuvchining savoli Savol yo‘q')
  })

  it('tags, markdown and links in the texts are shown as text: no element, no link; line breaks kept', () => {
    const html = draw({ kind: 'stylist_answer', question: HOSTILE, answer: HOSTILE, answeredAt: '2026-12-23T09:05:00Z' })
    expect(html).not.toMatch(/<b>|<a |<script/)
    expect(html).toContain('Salom &lt;b&gt;qalin&lt;/b&gt; [havola](https://evil.example) https://evil.example/x &lt;script&gt;alert(1)&lt;/script&gt;\nIkkinchi qator')
    expect(html).toMatch(/<dd class="whitespace-pre-wrap[^"]*"><bdi dir="auto">Salom &lt;b&gt;/)
  })
})

describe('the stylist’s choice', () => {
  it('its explanation, the occasion and when the outfits were made', () => {
    const t = text(draw({ kind: 'outfit_choice', explanation: 'Bu obraz ish uchun mos.', occasion: 'work', generatedAt: '2026-12-22T20:30:00Z' }))
    expect(t).toContain('Stilist izohi Bu obraz ish uchun mos.')
    expect(t).toContain('Tadbir Ish')
    expect(t).toContain('23.12.2026 01:30')
  })

  it('no occasion said so; an occasion the panel does not know shown as sent', () => {
    expect(text(draw({ kind: 'outfit_choice', explanation: 'x', occasion: null, generatedAt: '2026-12-22T20:30:00Z' }))).toContain('Tadbir Ko‘rsatilmagan')
    expect(text(draw({ kind: 'outfit_choice', explanation: 'x', occasion: 'picnic', generatedAt: '2026-12-22T20:30:00Z' }))).toContain('Tadbir picnic')
  })

  it('the explanation as text', () => {
    const html = draw({ kind: 'outfit_choice', explanation: HOSTILE, occasion: 'date', generatedAt: '2026-12-22T20:30:00Z' })
    expect(html).not.toMatch(/<b>|<a |<script/)
    expect(html).toMatch(/<dd class="whitespace-pre-wrap[^"]*"><bdi dir="auto">Salom &lt;b&gt;/)
  })
})

describe('a saved outfit', () => {
  it('its explanation, its name, its source and the question it answered', () => {
    const t = text(draw({ kind: 'saved_outfit', explanation: 'Yengil va qulay.', name: 'Juma kuni', source: 'stylist_answer', question: 'Dam olishga nima kiyay?' }))
    expect(t).toContain('Obraz izohi Yengil va qulay.')
    expect(t).toContain('Nomi Juma kuni')
    expect(t).toContain('Manba Stilist javobidan')
    expect(t).toContain('Foydalanuvchining savoli Dam olishga nima kiyay?')
  })

  it('from a choice: no question shown; no name said so', () => {
    const t = text(draw({ kind: 'saved_outfit', explanation: 'x', name: null, source: 'outfit_choice', question: null }))
    expect(t).toContain('Manba Stilist tanlovidan')
    expect(t).toContain('Nomi Nomsiz')
    expect(t).not.toContain('Foydalanuvchining savoli')
  })

  it('the name and the explanation as text', () => {
    const html = draw({ kind: 'saved_outfit', explanation: HOSTILE, name: '<i>Nom</i>', source: 'outfit_choice', question: null })
    expect(html).not.toMatch(/<b>|<i>|<a |<script/)
    expect(html).toContain('&lt;i&gt;Nom&lt;/i&gt;')
  })
})

describe('the colour profile', () => {
  const profile: Extract<AdminAiReportContent, { kind: 'color_profile' }> = {
    kind: 'color_profile',
    season: 'autumn',
    secondarySeason: 'spring',
    undertone: 'neutral_warm',
    contrastLevel: 'medium',
    skinTone: 'tan',
    hairColor: 'brown',
    eyeColor: 'black',
    recommendedColors: ['olive', 'mustard', 'rust'],
    neutralColors: ['cream', 'beige'],
    cautionColors: ['pink'],
    confidence: 0.62,
    analyzedAt: '2026-12-23T04:00:00Z',
  }

  it('each value under the app’s name for it, with its Uzbek label; under it, that no AI makes it', () => {
    const t = text(draw(profile))
    for (const line of [
      'Mavsum Kuz',
      'Yaqin variant Bahor',
      'Ton Neytral-iliq',
      'Kontrast O‘rta',
      'Teri Qoramtir',
      'Soch Jigarron',
      'Ko‘z Qora',
      'Sizga mos ranglar Zaytun, Xantal, Zang (rust)',
      'Neytral ranglar Krem, Bej',
      'Ehtiyot bo‘ling Pushti',
      'Ishonch 62%',
      'Aniqlangan 23.12.2026 09:00',
    ]) {
      expect(t).toContain(line)
    }
    expect(t).toContain('Rang profili avtomatik tahlil bilan aniqlanadi, AI emas.')
  })

  it('a value without a label shown as it is; nothing found said so', () => {
    const t = text(draw({ ...profile, season: 'deep_winter', secondarySeason: null, undertone: 'unknown', hairColor: null, eyeColor: 'violet', cautionColors: [], confidence: null }))
    expect(t).toContain('Mavsum deep_winter')
    expect(t).toContain('Yaqin variant Aniqlanmadi')
    expect(t).toContain('Ton Aniqlanmadi')
    expect(t).toContain('Soch Aniqlanmadi')
    expect(t).toContain('Ko‘z violet')
    expect(t).toContain('Ehtiyot bo‘ling Yo‘q')
    expect(t).toContain('Ishonch Aniqlanmadi')
  })

  it('the labels are the app’s (apps/mobile ProfileLabels)', () => {
    const dart = readFileSync(path.resolve(__dirname, '../../../../mobile/lib/features/profile/presentation/profile_labels.dart'), 'utf8')
    const mapOf = (fn: string) => {
      const body = dart.slice(dart.indexOf(`static String ${fn}(`), dart.indexOf('}[v]', dart.indexOf(`static String ${fn}(`)))
      return Object.fromEntries([...body.matchAll(/'([a-z_]+)': '([^']+)'/g)].map((m) => [m[1], m[2]]))
    }
    const capital = (o: Record<string, string>) => Object.fromEntries(Object.entries(o).map(([k, v]) => [k, v.charAt(0).toUpperCase() + v.slice(1)]))
    expect(SEASON_LABELS).toEqual(mapOf('season'))
    expect(UNDERTONE_LABELS).toEqual(capital(mapOf('undertone')))
    expect(CONTRAST_LABELS).toEqual(mapOf('contrast'))
    expect(SKIN_TONE_LABELS).toEqual(mapOf('skinTone'))
  })
})

describe('a report’s state', () => {
  const drawStatus = (props: Parameters<typeof AiReportStatus>[0]) =>
    text(
      renderToStaticMarkup(
        <NextIntlClientProvider locale="uz" messages={messages} timeZone="Asia/Tashkent">
          <AiReportStatus {...props} />
        </NextIntlClientProvider>,
      ),
    )
  it('Ochiq, or Ko‘rib chiqildi with its date (Tashkent time)', () => {
    expect(drawStatus({ status: 'open', reviewedAt: null })).toBe('Ochiq')
    expect(drawStatus({ status: 'reviewed', reviewedAt: '2026-12-23T10:15:00Z' })).toBe('Ko‘rib chiqildi 23.12.2026 15:15')
  })
})

// A text with a bidi override (U+202E) must not reorder the labels around it: every user- or AI-written text sits in
// its own direction-isolating element (<bdi dir="auto">).
const RLO = '\u202E'
/** The innermost element around `needle`, its opening tag. */
function isolatedBy(html: string, needle: string): string {
  const at = html.indexOf(needle)
  if (at < 0) throw new Error(`not drawn: ${JSON.stringify(needle)}`)
  return html.slice(html.lastIndexOf('<', at), html.indexOf('>', html.lastIndexOf('<', at)) + 1)
}
const BDI = '<bdi dir="auto"'

describe('direction isolation of written text', () => {
  const wrapped = (node: React.ReactNode) =>
    renderToStaticMarkup(
      <NextIntlClientProvider locale="uz" messages={messages} timeZone="Asia/Tashkent">
        {node}
      </NextIntlClientProvider>,
    )

  it('the user’s note with U+202E sits inside an isolating element', () => {
    const html = wrapped(<AiReportNote note={`Izoh ${RLO}txet ters`} />)
    expect(isolatedBy(html, `Izoh ${RLO}txet ters`)).toContain(BDI)
    expect(wrapped(<AiReportNote note={null} />)).toContain('Izoh yo‘q')
  })

  it('the question, the answer, the explanations and the outfit name are isolated', () => {
    let html = draw({ kind: 'stylist_answer', question: `Savol ${RLO}a`, answer: `Javob ${RLO}b`, answeredAt: '2026-12-23T09:05:00Z' })
    expect(isolatedBy(html, `Savol ${RLO}a`)).toContain(BDI)
    expect(isolatedBy(html, `Javob ${RLO}b`)).toContain(BDI)
    html = draw({ kind: 'outfit_choice', explanation: `Izoh ${RLO}c`, occasion: `${RLO}picnic`, generatedAt: '2026-12-22T20:30:00Z' })
    expect(isolatedBy(html, `Izoh ${RLO}c`)).toContain(BDI)
    expect(isolatedBy(html, `${RLO}picnic`)).toContain(BDI)
    html = draw({ kind: 'saved_outfit', explanation: `Obraz ${RLO}d`, name: `Nom ${RLO}e`, source: 'stylist_answer', question: `Savol ${RLO}f` })
    for (const t of [`Obraz ${RLO}d`, `Nom ${RLO}e`, `Savol ${RLO}f`]) expect(isolatedBy(html, t)).toContain(BDI)
  })

  it('the colour values, as sent or labelled, are isolated', () => {
    const html = draw({
      kind: 'color_profile',
      season: `${RLO}winter`,
      secondarySeason: 'spring',
      undertone: 'warm',
      contrastLevel: 'low',
      skinTone: 'light',
      hairColor: `${RLO}hair`,
      eyeColor: 'black',
      recommendedColors: ['olive', `${RLO}x`],
      neutralColors: [],
      cautionColors: [],
      confidence: 0.5,
      analyzedAt: '2026-12-23T04:00:00Z',
    })
    expect(isolatedBy(html, `${RLO}winter`)).toContain(BDI)
    expect(isolatedBy(html, 'Bahor')).toContain(BDI)
    expect(isolatedBy(html, `${RLO}hair`)).toContain(BDI)
    expect(isolatedBy(html, `Zaytun, ${RLO}x`)).toContain(BDI)
  })
})

describe('the definition lists', () => {
  // A <dl> holds <dt>/<dd> groups directly or wrapped in one <div> each (HTML; axe: definition-list, dlitem): never a
  // group two levels deep.
  const nestedGroup = /<dl[^>]*>(?:(?!<\/dl>)[\s\S])*?<div[^>]*>\s*<div[^>]*>\s*<dt/
  it('every kind’s content keeps its terms one level under the list', () => {
    const shapes: AdminAiReportContent[] = [
      { kind: 'stylist_answer', question: 'q', answer: 'a', answeredAt: '2026-12-23T09:05:00Z' },
      { kind: 'outfit_choice', explanation: 'e', occasion: 'work', generatedAt: '2026-12-22T20:30:00Z' },
      { kind: 'saved_outfit', explanation: 'e', name: 'n', source: 'stylist_answer', question: 'q' },
      { kind: 'saved_outfit', explanation: 'e', name: null, source: 'outfit_choice', question: null },
    ]
    for (const c of shapes) expect(draw(c), c.kind).not.toMatch(nestedGroup)
  })
})
