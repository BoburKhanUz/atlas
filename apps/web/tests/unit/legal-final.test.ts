/**
 * A production website refuses to start while the legal texts are drafts
 * (D7): src/lib/legal/final.ts decides, src/instrumentation.ts stops the
 * server at start-up. The texts here are written for this test only.
 */
import { readFileSync } from 'node:fs'
import path from 'node:path'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { register } from '@/instrumentation'
import { legalBundle } from '@/lib/legal/documents'
import { hasPlaceholder, legalStartRefusal, legalTextsProblem, type LegalTexts } from '@/lib/legal/final'
import { refuseDraftLegalTextsInProduction } from '@/lib/legal/start-guard'

function clean(): LegalTexts {
  return {
    version: '2027-01-10.1',
    effectiveDate: '2027-01-10',
    draft: false,
    documents: [
      {
        id: 'privacy',
        title: 'Fixture policy',
        sections: [
          { heading: 'First', paragraphs: ['Plain text (with parentheses).', '• A list item.'] },
          { heading: 'Second', paragraphs: ['More plain text.'] },
        ],
      },
      {
        id: 'terms',
        title: 'Fixture terms',
        sections: [{ heading: 'Only', paragraphs: ['See https://example.com/terms or write to support@example.com.'] }],
      },
    ],
  }
}

// Mutable copies for the cases below.
type Editable = { -readonly [K in keyof LegalTexts]: LegalTexts[K] extends readonly (infer T)[] ? T[] : LegalTexts[K] }
const edited = (edit: (t: Editable) => void): LegalTexts => {
  const t = structuredClone(clean()) as Editable
  edit(t)
  return t
}

/** Texts counsel has not approved: a draft version, marked as a draft. */
const draftTexts = () =>
  edited((t) => {
    t.version = '2027-01-10.1-draft'
    t.draft = true
  })

describe('placeholders', () => {
  const golden = JSON.parse(
    readFileSync(path.resolve(__dirname, '../../../api/testdata/golden/legal-placeholders.json'), 'utf8'),
  ) as { cases: { text: string; placeholder: boolean }[] }

  it('are found as the Go server finds them (the shared cases)', () => {
    expect(golden.cases.filter((c) => c.placeholder).length).toBeGreaterThanOrEqual(10)
    expect(golden.cases.filter((c) => !c.placeholder).length).toBeGreaterThanOrEqual(5)
    for (const c of golden.cases) expect([c.text, hasPlaceholder(c.text)]).toEqual([c.text, c.placeholder])
  })

  it('include Markdown links, which neither client renders', () => {
    expect(hasPlaceholder('[Kompaniya nomi](tbd)')).toBe(true)
    expect(hasPlaceholder('See https://example.com/terms or write to support@example.com.')).toBe(false)
    expect(legalTextsProblem(edited((t) => (t.documents[1].sections[0].paragraphs = ['See [Kompaniya nomi](tbd).'])))).toContain(
      '"[Kompaniya nomi]" at documents[1].sections[0].paragraphs[0]',
    )
  })
})

describe('section headings', () => {
  it('carry no number of their own: the website and the app both number the sections', () => {
    const headings = legalBundle().documents.flatMap((d) => d.sections.map((s) => s.heading))
    expect(headings.length).toBeGreaterThan(0)
    expect(headings.filter((h) => /^\d/.test(h))).toEqual([])
  })
})

describe('legalTextsProblem', () => {
  it('finds nothing in final texts', () => {
    expect(legalTextsProblem(clean())).toBeNull()
  })

  it.each(['2027-01-10.1-draft', '2027-01-10.1-DRAFT', 'draft'])('refuses the draft version %s', (version) => {
    expect(legalTextsProblem(edited((t) => (t.version = version)))).toContain(`the version "${version}" is a draft`)
  })

  it('refuses texts marked as a draft', () => {
    expect(legalTextsProblem(edited((t) => (t.draft = true)))).toContain('the texts are marked as a draft (draft: true)')
  })

  it.each([
    ['title', (t: Editable) => (t.documents[1].title = '[Title]'), 'documents[1].title'],
    ['heading', (t: Editable) => (t.documents[0].sections[1].heading = 'About [Kompaniya nomi]'), 'documents[0].sections[1].heading'],
    ['paragraph', (t: Editable) => (t.documents[0].sections[0].paragraphs[1] = '[aloqa email manzili]'), 'documents[0].sections[0].paragraphs[1]'],
    ['effective date', (t: Editable) => (t.effectiveDate = '[date]'), 'effectiveDate'],
    ['document id', (t: Editable) => ((t.documents[0] as { id: string }).id = '[id]'), 'documents[0].id'],
  ])('finds a placeholder in a %s', (_, edit, where) => {
    const problem = legalTextsProblem(edited(edit))
    expect(problem).toContain('a placeholder in 1 texts')
    expect(problem).toContain(` at ${where}`)
  })

  it('counts the texts with a placeholder and names the first', () => {
    const problem = legalTextsProblem(
      edited((t) => {
        t.documents[0].sections[0].paragraphs = ['Text before [one] and [two]', '[three]']
        t.documents[1].sections[0].paragraphs = ['Unclosed [four']
      }),
    )
    expect(problem).toContain('a placeholder in 3 texts, the first "[one]" at documents[0].sections[0].paragraphs[0]')
  })

  it('refuses texts without documents', () => {
    expect(legalTextsProblem(edited((t) => (t.documents = [])))).toBe('the legal texts cannot be read: no documents')
  })

  // A production website starts with them (docs/release/legal-update.md).
  it('finds the current texts to be final', () => {
    expect(legalTextsProblem(legalBundle())).toBeNull()
  })
})

describe('legalStartRefusal', () => {
  const drafts = draftTexts()

  it('refuses production with draft texts, naming the reason and the runbook', () => {
    for (const env of ['production', ' production\n']) {
      const refusal = legalStartRefusal(env, drafts)
      expect(refusal).toMatch(/^LOOKLY_ENV=production refuses to start: the legal texts are not final: /)
      expect(refusal).toContain('"2027-01-10.1-draft" is a draft')
      expect(refusal).toContain('docs/release/legal-update.md')
    }
    expect(legalStartRefusal('production', edited((t) => (t.documents[0].title = '[x]')))).toContain('placeholder')
  })

  it('lets production start with final texts, the current ones among them', () => {
    expect(legalStartRefusal('production', clean())).toBeNull()
    expect(legalStartRefusal('production', legalBundle())).toBeNull()
  })

  it('lets staging, development, test and an unset environment serve the drafts', () => {
    for (const env of ['staging', 'development', 'test', '', '  ', undefined]) {
      expect(legalStartRefusal(env, drafts)).toBeNull()
    }
  })

  it('refuses an environment it does not know, as the Go server does', () => {
    for (const env of ['Production', 'prod', 'live', 'staging,production']) {
      expect(legalStartRefusal(env, clean())).toBe(
        'LOOKLY_ENV must be production, staging, development or test (or unset outside a server)',
      )
    }
  })
})

describe('start-up', () => {
  afterEach(() => {
    vi.restoreAllMocks()
    vi.unstubAllEnvs()
  })

  function spies() {
    const exit = vi.spyOn(process, 'exit').mockImplementation(((code?: number) => {
      throw new Error(`exit ${code}`)
    }) as typeof process.exit)
    const error = vi.spyOn(console, 'error').mockImplementation(() => {})
    return { exit, error }
  }

  it('stops the process with one message in production with draft texts', () => {
    const { exit, error } = spies()
    expect(() => refuseDraftLegalTextsInProduction('production', draftTexts())).toThrow('exit 1')
    expect(exit).toHaveBeenCalledWith(1)
    expect(error).toHaveBeenCalledTimes(1)
    expect(String(error.mock.calls[0][0])).toMatch(/^LOOKLY_ENV=production refuses to start: /)
  })

  it('goes on in staging and in production with final texts', () => {
    const { exit, error } = spies()
    refuseDraftLegalTextsInProduction('staging', draftTexts())
    refuseDraftLegalTextsInProduction('production', clean())
    expect(exit).not.toHaveBeenCalled()
    expect(error).not.toHaveBeenCalled()
  })

  it('is what the Next.js server runs at start-up (instrumentation), with the current texts', async () => {
    const { exit } = spies()
    vi.stubEnv('NEXT_RUNTIME', 'nodejs')
    vi.stubEnv('LOOKLY_ENV', 'staging')
    await register()
    expect(exit).not.toHaveBeenCalled()
    vi.stubEnv('LOOKLY_ENV', 'production')
    await register()
    expect(exit).not.toHaveBeenCalled()
    vi.stubEnv('LOOKLY_ENV', 'prod')
    await expect(register()).rejects.toThrow('exit 1')
    expect(exit).toHaveBeenCalledWith(1)
  })
})
