/**
 * Whether the legal texts are the lawyer's final ones (D7). A production
 * website refuses to start while they are not (src/instrumentation.ts); the Go
 * server applies the same rules to its copy (apps/api/internal/legal/final.go),
 * and the two share their placeholder cases
 * (apps/api/testdata/golden/legal-placeholders.json).
 */
import type { LegalDocument } from './documents'

export interface LegalTexts {
  version: string
  effectiveDate: string
  draft: boolean
  documents: readonly LegalDocument[]
}

// A Markdown link: a text of one or more characters without square brackets,
// then at once a target of one or more characters without parentheses or
// ASCII white space (spelled out: JavaScript's \s also takes Unicode spaces,
// Go's does not).
const MARKDOWN_LINK = /\[[^[\]]+\]\([^()\t\n\f\r ]+\)/g
const BRACKETED = /\[[^[\]]*\]/
const AROUND_BRACKET = /.{0,20}[[\]].{0,20}/

/**
 * Whether text holds a placeholder for counsel to fill in, such as
 * "[Kompaniya nomi]": with every Markdown link set aside, a square bracket is
 * left. An unclosed bracket counts too. Final texts use parentheses, never
 * square brackets, outside links.
 */
export function hasPlaceholder(text: string): boolean {
  return /[[\]]/.test(text.replace(MARKDOWN_LINK, ''))
}

function placeholderIn(text: string): string {
  const rest = text.replace(MARKDOWN_LINK, '')
  return BRACKETED.exec(rest)?.[0] ?? AROUND_BRACKET.exec(rest)?.[0] ?? ''
}

// Every string in a JSON value with its path (documents[0].sections[1].heading),
// object keys in sorted order, as the Go server walks its copy.
function walkStrings(value: unknown, at: string, visit: (at: string, text: string) => void): void {
  if (typeof value === 'string') {
    visit(at, value)
  } else if (Array.isArray(value)) {
    value.forEach((item, i) => walkStrings(item, `${at}[${i}]`, visit))
  } else if (value !== null && typeof value === 'object') {
    for (const key of Object.keys(value).sort()) {
      walkStrings((value as Record<string, unknown>)[key], at ? `${at}.${key}` : key, visit)
    }
  }
}

/**
 * Null when the texts are final; otherwise every reason they are not: the
 * version or the texts are marked as a draft, or a text anywhere (a title, a
 * heading, a paragraph, any other field) holds a placeholder.
 */
export function legalTextsProblem(texts: LegalTexts): string | null {
  if (texts.documents.length === 0) return 'the legal texts cannot be read: no documents'
  const reasons: string[] = []
  if (texts.version.toLowerCase().includes('draft')) reasons.push(`the version ${JSON.stringify(texts.version)} is a draft`)
  if (texts.draft) reasons.push('the texts are marked as a draft (draft: true)')
  let count = 0
  let first = ''
  walkStrings(texts, '', (at, text) => {
    if (!hasPlaceholder(text)) return
    if (++count === 1) first = `${JSON.stringify(placeholderIn(text))} at ${at}`
  })
  if (count > 0) reasons.push(`a placeholder in ${count} texts, the first ${first}`)
  return reasons.length > 0 ? `the legal texts are not final: ${reasons.join('; ')}` : null
}

const ENVIRONMENTS = new Set(['production', 'staging', 'development', 'test'])

/**
 * Why the website must not start in the environment LOOKLY_ENV names, or
 * null. Production refuses texts that are not final; staging, development and
 * test serve the drafts. Unset (a local `next dev` or `next start`, the e2e
 * runs) is not a server: the Compose file gives the website the API's
 * LOOKLY_ENV. A value it does not know is refused, as the Go server refuses it.
 */
export function legalStartRefusal(environment: string | undefined, texts: LegalTexts): string | null {
  const env = (environment ?? '').trim()
  if (env === '') return null
  if (!ENVIRONMENTS.has(env)) return 'LOOKLY_ENV must be production, staging, development or test (or unset outside a server)'
  if (env !== 'production') return null
  const problem = legalTextsProblem(texts)
  return problem === null
    ? null
    : `LOOKLY_ENV=production refuses to start: ${problem} (put in the lawyer's final texts: docs/release/legal-update.md)`
}
